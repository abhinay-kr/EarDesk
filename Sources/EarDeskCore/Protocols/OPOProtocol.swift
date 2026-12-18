import Foundation

/// Protocol driver for OnePlus, OPPO, and realme earbuds (HeyMelody / OPOv1 protocol).
///
/// Transport:
/// - Primary BLE GATT Service UUID: `0000079A-D102-11E1-9B23-00025B00A5A5` (Write Without Response)
/// - Frame structure: `AA [LEN] 00 00 [CAT] [SUB] [SEQ] [FLAG] [DATA...]`
/// - Handshake: `HELLO` (`AA 07 00 00 00 01 23 00 00 12`) -> pause -> `REGISTER` (`B5 50 A0 69`).
public struct OPOProtocolDriver: EarphoneProtocolDriver {
    public static let opoServiceUUID = "0000079a-d102-11e1-9b23-00025b00a5a5"
    public static let fastPairServiceUUID = "0000fe2c-0000-1000-8000-00805f9b34fb"

    public let family: ProtocolFamily = .opoHeyMelody
    public let displayName: String = "OnePlus / OPPO OPOv1 Driver"
    public let rfcommServiceUUIDs: [String] = [OPOProtocolDriver.opoServiceUUID]
    public let bleServiceUUIDs: [String] = [
        OPOProtocolDriver.opoServiceUUID,
        OPOProtocolDriver.fastPairServiceUUID,
        "0000180F-0000-1000-8000-00805F9B34FB"
    ]

    public init() {}

    public static func buildFrame(
        category: UInt8,
        subcommand: UInt8,
        sequence: UInt8 = 0x01,
        flag: UInt8 = 0x00,
        payload: [UInt8] = []
    ) -> Data {
        let bodyLength = UInt8(4 + payload.count)
        var bytes: [UInt8] = [0xAA, bodyLength, 0x00, 0x00, category, subcommand, sequence, flag]
        bytes.append(contentsOf: payload)
        return Data(bytes)
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        let hello = Data([0xAA, 0x07, 0x00, 0x00, 0x00, 0x01, 0x23, 0x00, 0x00, 0x12])
        let register = Self.buildFrame(category: 0x01, subcommand: 0x01, sequence: 0x01, payload: [0xB5, 0x50, 0xA0, 0x69])
        let queryBattery = Self.buildFrame(category: 0x06, subcommand: 0x01, sequence: 0x02)
        let queryANC = Self.buildFrame(category: 0x04, subcommand: 0x01, sequence: 0x03)

        return [
            OutgoingProtocolPacket(
                data: hello,
                description: "OPOv1 HELLO Session Init",
                delayAfterSeconds: 1.2,
                requiresBLEWriteWithoutResponse: true
            ),
            OutgoingProtocolPacket(
                data: register,
                description: "OPOv1 REGISTER Device Token (B5 50 A0 69)",
                delayAfterSeconds: 1.0,
                requiresBLEWriteWithoutResponse: true
            ),
            OutgoingProtocolPacket(
                data: queryBattery,
                description: "Query L/R/Case Battery (0x0601)",
                delayAfterSeconds: 0.15,
                requiresBLEWriteWithoutResponse: true
            ),
            OutgoingProtocolPacket(
                data: queryANC,
                description: "Query Noise Control State (0x0401)",
                delayAfterSeconds: 0.1,
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x06, subcommand: 0x01, sequence: 0x10),
                description: "Poll OPO Battery (0x0601)",
                requiresBLEWriteWithoutResponse: true
            ),
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x04, subcommand: 0x01, sequence: 0x11),
                description: "Poll OPO ANC State (0x0401)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func pollListeningModePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x04, subcommand: 0x01, sequence: 0x11),
                description: "Sync OPO ANC State (0x0401)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        let modeByte: UInt8
        switch mode {
        case .off: modeByte = 0x01
        case .transparency: modeByte = 0x02
        case .noiseCancellation: modeByte = 0x04
        case .adaptive: modeByte = 0x05
        }
        let strengthByte: UInt8
        switch strength {
        case .mild: strengthByte = 0x01
        case .balanced: strengthByte = 0x02
        case .deep: strengthByte = 0x03
        case .adaptive: strengthByte = 0x04
        }

        let payload: [UInt8] = (mode == .noiseCancellation) ? [modeByte, strengthByte] : [modeByte]
        return [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x04, subcommand: 0x04, sequence: 0x20, payload: payload),
                description: "OPOv1 Set ANC -> \(mode.displayName) (0x0404)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x05, subcommand: 0x02, sequence: 0x21, payload: [preset.protocolCode]),
                description: "OPOv1 Set EQ -> \(preset.name) (0x0502)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x04, subcommand: 0x03, sequence: 0x22, payload: [enabled ? 0x01 : 0x00]),
                description: "OPOv1 Set Game Mode -> \(enabled ? "ON" : "OFF") (0x0403)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(category: 0x04, subcommand: 0x06, sequence: 0x23, payload: [enabled ? 0x01 : 0x00]),
                description: "OPOv1 Set In-Ear Detection -> \(enabled ? "ON" : "OFF") (0x0406)",
                requiresBLEWriteWithoutResponse: true
            )
        ]
    }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        OPOFrameDecoder()
    }

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard bytes.count >= 8, bytes[0] == 0xAA, bytes[2] == 0x00, bytes[3] == 0x00 else { return [] }
        let declaredTotal = 4 + Int(bytes[1])
        guard declaredTotal <= bytes.count, declaredTotal >= 8 else { return [] }

        let category = bytes[4] & 0x7F
        let subcommand = bytes[5]
        let payload = Array(bytes[8..<declaredTotal])

        switch category {
        case 0x01:
            return [.handshakeCompleted]
        case 0x04:
            if subcommand == 0x04 || subcommand == 0x01, let val = payload.first {
                let mode: ListeningMode
                switch val {
                case 0x01: mode = .off
                case 0x02: mode = .transparency
                case 0x04: mode = .noiseCancellation
                case 0x05: mode = .adaptive
                default: mode = .off
                }
                return [.listeningModeUpdated(mode)]
            } else if subcommand == 0x03, let val = payload.first {
                return [.lowLatencyUpdated(val != 0)]
            }
        case 0x05:
            if let code = payload.first {
                return [.eqPresetUpdated(code)]
            }
        case 0x06:
            // Battery payload often carries paired [id, value] or [left, right, case]
            if payload.count >= 3 {
                let left = payload[0] <= 100 ? BatteryLevel(percentage: Int(payload[0])) : nil
                let right = payload[1] <= 100 ? BatteryLevel(percentage: Int(payload[1])) : nil
                let caseBat = payload[2] <= 100 ? BatteryLevel(percentage: Int(payload[2])) : nil
                if left != nil || right != nil || caseBat != nil {
                    return [.batteryUpdated(EarphoneBatteryState(left: left, right: right, chargingCase: caseBat, source: "OPOv1 Protocol"))]
                }
            }
        default:
            break
        }

        return [.info("OPOv1 RX cat 0x\(String(format: "%02X", category)) sub 0x\(String(format: "%02X", subcommand))")]
    }
}
