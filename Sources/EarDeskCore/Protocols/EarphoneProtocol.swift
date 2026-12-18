import Foundation

// MARK: - Command Slots & Protocol Events

/// Logical control slots used for command coalescing, acknowledgement tracking, and timeouts.
public enum CommandSlot: String, CaseIterable, Hashable, Sendable {
    case listeningMode
    case eqPreset
    case spatialAudio
    case lowLatency
    case inEarDetection
    case generic
}

public enum EarphoneProtocolEvent: Sendable, Equatable {
    case batteryUpdated(EarphoneBatteryState)
    case listeningModeUpdated(ListeningMode)
    case ancStrengthUpdated(ANCStrength)
    case eqPresetUpdated(UInt8)
    case spatialAudioUpdated(Bool)
    case lowLatencyUpdated(Bool)
    case inEarDetectionUpdated(Bool)
    case wearStatusUpdated(leftInEar: Bool, rightInEar: Bool)
    case firmwareUpdated(String)
    case commandAcknowledged(slot: CommandSlot, succeeded: Bool, statusCode: UInt8)
    case handshakeCompleted
    case info(String)
}

public struct OutgoingProtocolPacket: Sendable, Equatable {
    public let data: Data
    /// Optional transport-specific payload for BLE GATT (e.g., Qualcomm GAIA over BLE omits the 4-byte Classic RFCOMM header).
    public let bleData: Data?
    public let description: String
    public let delayAfterSeconds: TimeInterval
    public let requiresBLEWriteWithoutResponse: Bool

    public init(
        data: Data,
        bleData: Data? = nil,
        description: String,
        delayAfterSeconds: TimeInterval = 0.08,
        requiresBLEWriteWithoutResponse: Bool = false
    ) {
        self.data = data
        self.bleData = bleData
        self.description = description
        self.delayAfterSeconds = delayAfterSeconds
        self.requiresBLEWriteWithoutResponse = requiresBLEWriteWithoutResponse
    }
}

public protocol EarphoneProtocolDriver: Sendable {
    var family: ProtocolFamily { get }
    var displayName: String { get }

    /// Preferred Bluetooth Classic RFCOMM Service UUIDs (128-bit lowercase).
    var rfcommServiceUUIDs: [String] { get }

    /// Preferred Bluetooth Low Energy GATT Service UUIDs.
    var bleServiceUUIDs: [String] { get }

    /// Initial handshake / state-query packets sent right after the transport opens.
    func handshakePackets() -> [OutgoingProtocolPacket]

    /// Command packets to poll battery & state on demand.
    func pollStatePackets() -> [OutgoingProtocolPacket]

    /// Lightweight listening-mode query for fast dual-device sync (e.g., when user switches ANC on phone or bud stem).
    func pollListeningModePackets() -> [OutgoingProtocolPacket]

    /// Encode a Listening Mode command (ANC / Off / Transparency / Adaptive).
    func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket]

    /// Encode an Equalizer Preset command.
    func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket]

    /// Encode Spatial / 3D Panoramic Audio toggle.
    func encodeSpatialAudio(_ enabled: Bool) -> [OutgoingProtocolPacket]

    /// Encode Low Latency / Game Mode toggle.
    func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket]

    /// Encode In-Ear Wearing Detection toggle.
    func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket]

    /// Whether this protocol driver exposes a direct Bluetooth toggle for Low Latency / Game Mode.
    var supportsDirectLowLatencyControl: Bool { get }

    /// Creates a stateful streaming frame decoder for byte-stream transports (Classic RFCOMM).
    /// Return `nil` if the driver does not use a framed byte stream.
    func makeStreamDecoder() -> (any ProtocolFrameDecoder)?

    /// Parse incoming raw bytes from RFCOMM (single complete frame) or BLE GATT notifications into structured events.
    func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent]
}

public extension EarphoneProtocolDriver {
    func pollListeningModePackets() -> [OutgoingProtocolPacket] { [] }
    func encodeSpatialAudio(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }
    func makeStreamDecoder() -> (any ProtocolFrameDecoder)? { nil }
    var supportsDirectLowLatencyControl: Bool { !encodeLowLatency(true).isEmpty }
}

// MARK: - Helper Utilities

public extension Data {
    var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    init?(hexString: String) {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "")
        guard cleaned.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(cleaned.count / 2)
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let nextIdx = cleaned.index(idx, offsetBy: 2)
            guard let byte = UInt8(cleaned[idx..<nextIdx], radix: 16) else { return nil }
            bytes.append(byte)
            idx = nextIdx
        }
        self.init(bytes)
    }
}

public enum EarphoneDriverRegistry {
    public static func driver(for family: ProtocolFamily) -> any EarphoneProtocolDriver {
        switch family {
        case .vivoGAIA:
            return VivoGAIAProtocolDriver()
        case .opoHeyMelody:
            return OPOProtocolDriver()
        case .nothingRFCOMM:
            return NothingProtocolDriver()
        case .sonyMDR:
            return SonyMDRProtocolDriver()
        case .samsungBuds:
            return GalaxyBudsProtocolDriver()
        case .soundcore:
            return SoundcoreProtocolDriver()
        case .appleAACP:
            return GenericBluetoothProtocolDriver(family: .appleAACP, displayName: "Apple Audio Ecosystem")
        case .genericBluetooth:
            return GenericBluetoothProtocolDriver(family: .genericBluetooth, displayName: "Standard Bluetooth Audio")
        }
    }

    /// All known vendor RFCOMM service UUIDs for passive service inspection.
    public static let knownVendorServiceNames: [String: String] = [
        "00000837-d102-11e1-9b23-00025b00a5a5": "vivo / iQOO GAIA Control",
        "00001100-d102-11e1-9b23-00025b00a5a5": "Qualcomm GAIA BLE Control",
        "df21fe2c-2515-4fdb-8886-f12c4d67927c": "Google Fast Pair RFCOMM",
        "0000079a-d102-11e1-9b23-00025b00a5a5": "OnePlus / OPPO OPOv1 Control",
        "aeac4a03-dff5-498f-843a-34487cf133eb": "Nothing / CMF Earphone Control",
        "96cc203e-5068-46ad-b32d-e316f5e069ba": "Sony MDR Control v1",
        "956c7b26-d49a-4ba8-b03f-b17d393cb6e2": "Sony MDR Control v2",
        "2e73a4ad-332d-41fc-90e2-16bef06523f2": "Samsung Galaxy Buds Control",
        "f8620674-a1ed-41ab-a8b9-de9ad655729d": "Samsung Auto-Switch SMEP",
        "011cf5da-0000-1000-8000-00805f9b34fb": "Anker Soundcore Control",
        "0000110b-0000-1000-8000-00805f9b34fb": "A2DP Audio Sink",
        "0000110e-0000-1000-8000-00805f9b34fb": "AVRCP Remote Control",
        "0000111e-0000-1000-8000-00805f9b34fb": "Hands-Free Profile (HFP)",
        "00001108-0000-1000-8000-00805f9b34fb": "Headset Profile (HSP)",
        "00001101-0000-1000-8000-00805f9b34fb": "Serial Port Profile (SPP)",
        "0000180f-0000-1000-8000-00805f9b34fb": "BLE Battery Service (BAS)",
        "0000180a-0000-1000-8000-00805f9b34fb": "BLE Device Information (DIS)",
        "0000fe2c-0000-1000-8000-00805f9b34fb": "Google Fast Pair Service"
    ]
}
