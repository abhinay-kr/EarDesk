import Foundation

/// Protocol driver for Sony WH/WF series headphones (MDR v1/v2 over RFCOMM).
/// RFCOMM UUIDs: `96cc203e-5068-46ad-b32d-e316f5e069ba` (v1) / `956c7b26-d49a-4ba8-b03f-b17d393cb6e2` (v2).
public struct SonyMDRProtocolDriver: EarphoneProtocolDriver {
    public static let mdrV1UUID = "96cc203e-5068-46ad-b32d-e316f5e069ba"
    public static let mdrV2UUID = "956c7b26-d49a-4ba8-b03f-b17d393cb6e2"

    public let family: ProtocolFamily = .sonyMDR
    public let displayName: String = "Sony MDR Driver"
    public let rfcommServiceUUIDs: [String] = [SonyMDRProtocolDriver.mdrV2UUID, SonyMDRProtocolDriver.mdrV1UUID]
    public let bleServiceUUIDs: [String] = ["0000180F-0000-1000-8000-00805F9B34FB"]

    public init() {}

    /// Sony MDR framing: `[0x3E] [DATA_TYPE] [SEQ] [LEN_4B_BE] [PAYLOAD...] [CHECKSUM] [0x3C]`
    public static func buildFrame(dataType: UInt8 = 0x0C, seq: UInt8 = 0x00, payload: [UInt8]) -> Data {
        var body: [UInt8] = [
            dataType,
            seq,
            UInt8((payload.count >> 24) & 0xFF),
            UInt8((payload.count >> 16) & 0xFF),
            UInt8((payload.count >> 8) & 0xFF),
            UInt8(payload.count & 0xFF)
        ]
        body.append(contentsOf: payload)
        let checksum = body.reduce(UInt8(0)) { $0 &+ $1 }

        var framed: [UInt8] = [0x3E]
        for b in body + [checksum] {
            if b == 0x3C || b == 0x3D || b == 0x3E {
                framed.append(0x3D)
                framed.append(b & 0xEF)
            } else {
                framed.append(b)
            }
        }
        framed.append(0x3C)
        return Data(framed)
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(payload: [0x10, 0x01]), // BATTERY_GET_PARAM (Dual)
                description: "Sony MDR Query Battery (0x10)"
            ),
            OutgoingProtocolPacket(
                data: Self.buildFrame(payload: [0x66, 0x02]), // NCASM_GET_PARAM
                description: "Sony MDR Query NC/Ambient Mode (0x66)"
            )
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] {
        handshakePackets()
    }

    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        // NCASM_SET_PARAM (0x68): [0x68, 0x02, effectOnOff, ncAsmSettingType, asmId, asmLevel]
        let payload: [UInt8]
        switch mode {
        case .noiseCancellation:
            let ncMode: UInt8 = (strength == .mild) ? 0x01 : 0x02
            payload = [0x68, 0x02, 0x01, ncMode, 0x00, 0x00]
        case .transparency:
            payload = [0x68, 0x02, 0x01, 0x00, 0x00, 0x14] // Ambient Sound level 20
        case .off, .adaptive:
            payload = [0x68, 0x02, 0x00, 0x00, 0x00, 0x00]
        }

        return [
            OutgoingProtocolPacket(
                data: Self.buildFrame(payload: payload),
                description: "Sony MDR Set NC/ASM -> \(mode.displayName) (0x68)"
            )
        ]
    }

    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(payload: [0x58, 0x00, preset.protocolCode]),
                description: "Sony MDR Set EQ -> \(preset.name) (0x58)"
            )
        ]
    }

    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }
    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        SonyMDRFrameDecoder()
    }

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard SonyMDRFrameDecoder.isValidMDRFrame(bytes) else { return [] }
        // Unescape payload after start marker
        var raw: [UInt8] = []
        var i = 1
        while i < bytes.count - 1 {
            if bytes[i] == 0x3D, i + 1 < bytes.count - 1 {
                raw.append(bytes[i + 1] | 0x10)
                i += 2
            } else {
                raw.append(bytes[i])
                i += 1
            }
        }
        guard raw.count >= 8 else { return [] }
        let payload = Array(raw[6..<(raw.count - 1)])
        guard let cmd = payload.first else { return [] }

        switch cmd {
        case 0x11, 0x13: // BATTERY_RET_PARAM / NOTIFY
            if payload.count >= 6 {
                let left = payload[2] <= 100 ? BatteryLevel(percentage: Int(payload[2]), isCharging: payload[3] == 1) : nil
                let right = payload[4] <= 100 ? BatteryLevel(percentage: Int(payload[4]), isCharging: payload[5] == 1) : nil
                return [.batteryUpdated(EarphoneBatteryState(left: left, right: right, source: "Sony MDR"))]
            } else if payload.count >= 4, payload[2] <= 100 {
                return [.batteryUpdated(EarphoneBatteryState(combined: BatteryLevel(percentage: Int(payload[2]), isCharging: payload[3] == 1), source: "Sony MDR"))]
            }
        case 0x67, 0x69: // NCASM_RET_PARAM / NOTIFY
            if payload.count >= 6 {
                let effectOn = payload[2] != 0
                let ncVal = payload[3]
                let asmLevel = payload[5]
                let mode: ListeningMode
                if !effectOn {
                    mode = .off
                } else if ncVal > 0 {
                    mode = .noiseCancellation
                } else if asmLevel > 0 {
                    mode = .transparency
                } else {
                    mode = .off
                }
                return [.listeningModeUpdated(mode)]
            }
        default:
            break
        }
        return [.info("Sony MDR RX cmd 0x\(String(format: "%02X", cmd))")]
    }
}
