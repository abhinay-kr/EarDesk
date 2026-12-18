import Foundation

/// Protocol driver for Samsung Galaxy Buds (RFCOMM UUID `2e73a4ad-332d-41fc-90e2-16bef06523f2`).
public struct GalaxyBudsProtocolDriver: EarphoneProtocolDriver {
    public static let rfcommUUID = "2e73a4ad-332d-41fc-90e2-16bef06523f2"

    public let family: ProtocolFamily = .samsungBuds
    public let displayName: String = "Samsung Galaxy Buds Driver"
    public let rfcommServiceUUIDs: [String] = [GalaxyBudsProtocolDriver.rfcommUUID]
    public let bleServiceUUIDs: [String] = ["0000180F-0000-1000-8000-00805F9B34FB"]

    public init() {}

    /// Galaxy Buds frame: `[0xFD] [LEN_LO] [LEN_HI] [MSG_ID] [PAYLOAD...] [CRC16_CCITT_BE] [0xDD]`
    public static func buildFrame(messageID: UInt8, payload: [UInt8] = []) -> Data {
        let body: [UInt8] = [messageID] + payload
        let totalLen = UInt16(body.count + 2) // includes CRC16
        let crc = crc16CCITT(body)

        var bytes: [UInt8] = [
            0xFD,
            UInt8(totalLen & 0xFF),
            UInt8((totalLen >> 8) & 0xFF)
        ]
        bytes.append(contentsOf: body)
        bytes.append(UInt8((crc >> 8) & 0xFF))
        bytes.append(UInt8(crc & 0xFF))
        bytes.append(0xDD)
        return Data(bytes)
    }

    public static func crc16CCITT(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0x0000
        for b in bytes {
            crc ^= UInt16(b) << 8
            for _ in 0..<8 {
                if (crc & 0x8000) != 0 {
                    crc = (crc << 1) ^ 0x1021
                } else {
                    crc <<= 1
                }
            }
        }
        return crc
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(messageID: 0x61), // EXTENDED_STATUS_UPDATED request
                description: "Galaxy Buds Query Extended Status (0x61)"
            )
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] { handshakePackets() }

    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        let modeVal: UInt8
        switch mode {
        case .off: modeVal = 0x00
        case .noiseCancellation: modeVal = 0x01
        case .transparency: modeVal = 0x02
        case .adaptive: modeVal = 0x03
        }
        return [
            OutgoingProtocolPacket(
                data: Self.buildFrame(messageID: 0x78, payload: [modeVal]), // SET_NOISE_CONTROLS
                description: "Galaxy Buds Set Noise Control -> \(mode.displayName) (0x78)"
            )
        ]
    }

    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(messageID: 0x86, payload: [preset.protocolCode]),
                description: "Galaxy Buds Set EQ -> \(preset.name) (0x86)"
            )
        ]
    }

    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(messageID: 0x87, payload: [enabled ? 0x01 : 0x00]),
                description: "Galaxy Buds Set Gaming Mode -> \(enabled ? "ON" : "OFF") (0x87)"
            )
        ]
    }

    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        GalaxyBudsFrameDecoder()
    }

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard bytes.count >= 7, bytes.first == 0xFD, bytes.last == 0xDD else { return [] }
        let declaredBodyPlusCRC = Int(bytes[1]) | (Int(bytes[2]) << 8)
        guard 3 + declaredBodyPlusCRC + 1 == bytes.count else { return [] }
        let body = Array(bytes[3..<(bytes.count - 3)])
        let receivedCRC = (UInt16(bytes[bytes.count - 3]) << 8) | UInt16(bytes[bytes.count - 2])
        guard receivedCRC == Self.crc16CCITT(body) else { return [] }

        let msgID = bytes[3]
        let payload = Array(bytes[4..<(bytes.count - 3)])

        if (msgID == 0x60 || msgID == 0x61) && payload.count >= 7 {
            let left = payload[2] <= 100 ? BatteryLevel(percentage: Int(payload[2])) : nil
            let right = payload[3] <= 100 ? BatteryLevel(percentage: Int(payload[3])) : nil
            let caseBat = payload[6] <= 100 ? BatteryLevel(percentage: Int(payload[6])) : nil
            return [.batteryUpdated(EarphoneBatteryState(left: left, right: right, chargingCase: caseBat, source: "Galaxy Buds RFCOMM"))]
        } else if msgID == 0x77, let modeByte = payload.first {
            let mode: ListeningMode = modeByte == 1 ? .noiseCancellation : (modeByte == 2 ? .transparency : .off)
            return [.listeningModeUpdated(mode)]
        }

        return [.info("Galaxy Buds RX msg 0x\(String(format: "%02X", msgID))")]
    }
}

/// Protocol driver for Anker Soundcore headphones & earbuds (Liberty / Space / Life series).
public struct SoundcoreProtocolDriver: EarphoneProtocolDriver {
    public static let rfcommUUID = "011cf5da-0000-1000-8000-00805f9b34fb"

    public let family: ProtocolFamily = .soundcore
    public let displayName: String = "Anker Soundcore Driver"
    public let rfcommServiceUUIDs: [String] = [SoundcoreProtocolDriver.rfcommUUID]
    public let bleServiceUUIDs: [String] = ["0000180F-0000-1000-8000-00805F9B34FB"]

    public init() {}

    /// Soundcore frame: `[0x08, 0xEE, 0x00, 0x00, 0x00, CMD_GRP, CMD_ID, LEN_LO, LEN_HI, PAYLOAD..., CHECKSUM]`
    public static func buildFrame(group: UInt8, command: UInt8, payload: [UInt8] = []) -> Data {
        let totalLength = UInt16(10 + payload.count)
        var bytes: [UInt8] = [
            0x08, 0xEE, 0x00, 0x00, 0x00,
            group, command,
            UInt8(totalLength & 0xFF),
            UInt8((totalLength >> 8) & 0xFF)
        ]
        bytes.append(contentsOf: payload)
        let checksum = bytes.reduce(UInt8(0)) { $0 &+ $1 }
        bytes.append(checksum)
        return Data(bytes)
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(group: 0x01, command: 0x01),
                description: "Soundcore Query Device State (0x0101)"
            )
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] { handshakePackets() }

    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        let modeByte: UInt8
        switch mode {
        case .noiseCancellation: modeByte = 0x00
        case .transparency: modeByte = 0x01
        case .off: modeByte = 0x02
        case .adaptive: modeByte = 0x00
        }
        let subMode: UInt8 = (strength == .mild) ? 0x01 : (strength == .balanced ? 0x02 : 0x00)
        return [
            OutgoingProtocolPacket(
                data: Self.buildFrame(group: 0x06, command: 0x81, payload: [modeByte, subMode, 0x00, 0x00]),
                description: "Soundcore Set Sound Mode -> \(mode.displayName) (0x0681)"
            )
        ]
    }

    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            OutgoingProtocolPacket(
                data: Self.buildFrame(group: 0x02, command: 0x81, payload: [preset.protocolCode, 0x00]),
                description: "Soundcore Set EQ -> \(preset.name) (0x0281)"
            )
        ]
    }

    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }
    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        SoundcoreFrameDecoder()
    }

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard bytes.count >= 10, bytes[0] == 0x09, bytes[1] == 0xFF else { return [] }
        let declaredLen = Int(bytes[7]) | (Int(bytes[8]) << 8)
        guard declaredLen == bytes.count else { return [] }
        let expectedSum = bytes.dropLast().reduce(UInt8(0)) { $0 &+ $1 }
        guard expectedSum == bytes.last else { return [] }

        let group = bytes[5]
        let cmd = bytes[6]
        if group == 0x06, bytes.count >= 11 {
            let mode: ListeningMode = bytes[9] == 0 ? .noiseCancellation : (bytes[9] == 1 ? .transparency : .off)
            return [.listeningModeUpdated(mode)]
        }
        return [.info("Soundcore RX 0x\(String(format: "%02X%02X", group, cmd))")]
    }
}

/// Universal fallback driver for Apple AirPods/Beats and standard Bluetooth headphones.
public struct GenericBluetoothProtocolDriver: EarphoneProtocolDriver {
    public let family: ProtocolFamily
    public let displayName: String
    public let rfcommServiceUUIDs: [String] = []
    public let bleServiceUUIDs: [String] = [
        "0000180F-0000-1000-8000-00805F9B34FB", // Battery Service
        "0000180A-0000-1000-8000-00805F9B34FB"  // Device Info Service
    ]

    public init(family: ProtocolFamily = .genericBluetooth, displayName: String = "Standard Bluetooth Audio") {
        self.family = family
        self.displayName = displayName
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] { [] }
    public func pollStatePackets() -> [OutgoingProtocolPacket] { [] }
    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] { [] }
    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] { [] }
    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }
    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }
    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] { [] }
}
