import Foundation

/// Protocol driver for Nothing Ear and CMF by Nothing earbuds.
/// RFCOMM UUID: `aeac4a03-dff5-498f-843a-34487cf133eb`.
public struct NothingProtocolDriver: EarphoneProtocolDriver {
    public static let rfcommUUID = "aeac4a03-dff5-498f-843a-34487cf133eb"

    public let family: ProtocolFamily = .nothingRFCOMM
    public let displayName: String = "Nothing / CMF RFCOMM Driver"
    public let rfcommServiceUUIDs: [String] = [NothingProtocolDriver.rfcommUUID]
    public let bleServiceUUIDs: [String] = ["0000180F-0000-1000-8000-00805F9B34FB"]

    public init() {}

    /// Nothing FastConnect frame: `[0x55, 0x60, 0x01, CMD_LO, CMD_HI, LEN, 0x00, SEQ, PAYLOAD..., CRC16_LO, CRC16_HI]`
    public static func buildFrame(command: UInt16, payload: [UInt8] = [], seq: UInt8 = 0x01) -> Data {
        var bytes: [UInt8] = [
            0x55, 0x60, 0x01,
            UInt8(command & 0xFF),
            UInt8((command >> 8) & 0xFF),
            UInt8(payload.count & 0xFF),
            0x00,
            seq
        ]
        bytes.append(contentsOf: payload)
        let crc = crc16Modbus(bytes)
        bytes.append(UInt8(crc & 0xFF))
        bytes.append(UInt8((crc >> 8) & 0xFF))
        return Data(bytes)
    }

    public static func crc16Modbus(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                if (crc & 0x0001) != 0 {
                    crc = (crc >> 1) ^ 0xA001
                } else {
                    crc >>= 1
                }
            }
        }
        return crc
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xC007, seq: 0x01),
                description: "Nothing Query Battery (0xC007)"
            ),
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xC01E, seq: 0x02),
                description: "Nothing Query ANC State (0xC01E)"
            )
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] {
        handshakePackets()
    }

    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        let modeByte: UInt8
        switch mode {
        case .noiseCancellation:
            switch strength {
            case .deep: modeByte = 0x01
            case .balanced: modeByte = 0x02
            case .mild: modeByte = 0x03
            case .adaptive: modeByte = 0x04
            }
        case .off: modeByte = 0x05
        case .transparency: modeByte = 0x07
        case .adaptive: modeByte = 0x04
        }

        return [
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xF00F, payload: [0x01, modeByte, 0x00], seq: 0x10),
                description: "Nothing Set ANC -> \(mode.displayName) (0xF00F [\(String(format: "%02X", modeByte))])"
            )
        ]
    }

    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xF01F, payload: [preset.protocolCode, 0x00], seq: 0x11),
                description: "Nothing Set EQ -> \(preset.name) (0xF01F)"
            )
        ]
    }

    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xF040, payload: [enabled ? 0x01 : 0x02, 0x00], seq: 0x12),
                description: "Nothing Set Low Lag -> \(enabled ? "ON" : "OFF") (0xF040)"
            )
        ]
    }

    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(command: 0xF004, payload: [0x01, 0x01, enabled ? 0x01 : 0x00], seq: 0x13),
                description: "Nothing Set In-Ear Detection -> \(enabled ? "ON" : "OFF") (0xF004)"
            )
        ]
    }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        NothingFrameDecoder()
    }

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard bytes.count >= 10, bytes[0] == 0x55, bytes[1] == 0x60 else { return [] }
        let cmd = UInt16(bytes[3]) | (UInt16(bytes[4]) << 8)
        let len = Int(bytes[5])
        let totalLen = 8 + len + 2
        guard totalLen <= bytes.count else { return [] }

        // Verify CRC16-Modbus before accepting frame
        let body = Array(bytes[0..<(totalLen - 2)])
        let receivedCRC = UInt16(bytes[totalLen - 2]) | (UInt16(bytes[totalLen - 1]) << 8)
        guard receivedCRC == Self.crc16Modbus(body) else { return [] }

        let payload = Array(bytes[8..<(8 + len)])

        if cmd == 0xC007 || cmd == 0xE001 {
            // Pairs of [deviceId, percentage|chargingBit]
            var left: BatteryLevel?
            var right: BatteryLevel?
            var caseBat: BatteryLevel?
            var idx = 1
            while idx + 1 < payload.count {
                let unit = payload[idx]
                let rawVal = payload[idx + 1]
                let pct = Int(rawVal & 0x7F)
                let charging = (rawVal & 0x80) != 0
                if pct <= 100 {
                    switch unit {
                    case 0x02: left = BatteryLevel(percentage: pct, isCharging: charging)
                    case 0x03: right = BatteryLevel(percentage: pct, isCharging: charging)
                    case 0x04: caseBat = BatteryLevel(percentage: pct, isCharging: charging)
                    default: break
                    }
                }
                idx += 2
            }
            if left != nil || right != nil || caseBat != nil {
                return [.batteryUpdated(EarphoneBatteryState(left: left, right: right, chargingCase: caseBat, source: "Nothing RFCOMM"))]
            }
        } else if cmd == 0xC01E, payload.count >= 2 {
            let mode: ListeningMode
            switch payload[1] {
            case 0x01, 0x02, 0x03: mode = .noiseCancellation
            case 0x04: mode = .adaptive
            case 0x07: mode = .transparency
            default: mode = .off
            }
            return [.listeningModeUpdated(mode)]
        }

        return [.info("Nothing RX cmd 0x\(String(format: "%04X", cmd))")]
    }
}
