import Foundation

public enum ConnectionChannelState: String, Sendable {
    case disconnected = "Not Connected"
    case connecting = "Connecting…"
    case connectedAudioOnly = "Connected (Audio)"
    case connectedProtocolActive = "Connected • Live Control"
    case previewMode = "Interactive Preview"

    public var isConnected: Bool {
        switch self {
        case .connectedAudioOnly, .connectedProtocolActive, .previewMode:
            return true
        case .disconnected, .connecting:
            return false
        }
    }

    public var supportsLiveHardwareCommands: Bool {
        self == .connectedProtocolActive || self == .previewMode
    }
}

public struct DiscoveredEarphone: Identifiable, Hashable, Sendable {
    public let id: String // Normalized MAC address or preview ID
    public var bluetoothAddress: String
    public var deviceName: String
    public var profile: EarphoneProfile
    public var connectionState: ConnectionChannelState
    public var isPairedInMacOS: Bool
    public var isPreviewDevice: Bool

    // Live Hardware States
    public var activeListeningMode: ListeningMode
    public var activeANCStrength: ANCStrength
    public var activeEQPresetID: String?
    public var isLowLatencyEnabled: Bool
    public var isSpatialAudioEnabled: Bool
    public var isInEarDetectionEnabled: Bool
    public var isWindNoiseReductionEnabled: Bool
    public var leftBudInEar: Bool?
    public var rightBudInEar: Bool?

    // Live Telemetry
    public var battery: EarphoneBatteryState
    public var audioTelemetry: CoreAudioTelemetry?
    public var rssi: Int? // dBm (e.g., -48)
    public var firmwareVersion: String?
    public var vendorID: UInt16?
    public var productID: UInt16?
    public var discoveredServices: [DiscoveredBluetoothService]
    public var activeDriverName: String
    public var lastSyncedAt: Date?

    public init(
        id: String,
        bluetoothAddress: String,
        deviceName: String,
        profile: EarphoneProfile,
        connectionState: ConnectionChannelState = .disconnected,
        isPairedInMacOS: Bool = true,
        isPreviewDevice: Bool = false,
        activeListeningMode: ListeningMode? = nil,
        activeANCStrength: ANCStrength = .balanced,
        activeEQPresetID: String? = nil,
        isLowLatencyEnabled: Bool = false,
        isSpatialAudioEnabled: Bool = false,
        isInEarDetectionEnabled: Bool = true,
        isWindNoiseReductionEnabled: Bool = false,
        leftBudInEar: Bool? = nil,
        rightBudInEar: Bool? = nil,
        battery: EarphoneBatteryState = EarphoneBatteryState(),
        audioTelemetry: CoreAudioTelemetry? = nil,
        rssi: Int? = nil,
        firmwareVersion: String? = nil,
        vendorID: UInt16? = nil,
        productID: UInt16? = nil,
        discoveredServices: [DiscoveredBluetoothService] = [],
        activeDriverName: String? = nil,
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.bluetoothAddress = bluetoothAddress
        self.deviceName = deviceName
        self.profile = profile
        self.connectionState = connectionState
        self.isPairedInMacOS = isPairedInMacOS
        self.isPreviewDevice = isPreviewDevice
        self.activeListeningMode = activeListeningMode ?? (profile.supportsANC ? .noiseCancellation : .off)
        self.activeANCStrength = activeANCStrength
        self.activeEQPresetID = activeEQPresetID ?? profile.eqPresets.first?.id
        self.isLowLatencyEnabled = isLowLatencyEnabled
        self.isSpatialAudioEnabled = isSpatialAudioEnabled
        self.isInEarDetectionEnabled = isInEarDetectionEnabled
        self.isWindNoiseReductionEnabled = isWindNoiseReductionEnabled
        self.leftBudInEar = leftBudInEar
        self.rightBudInEar = rightBudInEar
        self.battery = battery
        self.audioTelemetry = audioTelemetry
        self.rssi = rssi
        self.firmwareVersion = firmwareVersion
        self.vendorID = vendorID
        self.productID = productID
        self.discoveredServices = discoveredServices
        self.activeDriverName = activeDriverName ?? profile.protocolFamily.rawValue
        self.lastSyncedAt = lastSyncedAt
    }

    public var signalQualityLabel: String {
        guard let rssi else { return "Unavailable" }
        switch rssi {
        case -55...0: return "Excellent (\(rssi) dBm)"
        case -70 ..< -55: return "Strong (\(rssi) dBm)"
        case -82 ..< -70: return "Fair (\(rssi) dBm)"
        default: return "Weak (\(rssi) dBm)"
        }
    }

    public var signalBars: Int {
        guard let rssi else { return 0 }
        switch rssi {
        case -55...0: return 4
        case -68 ..< -55: return 3
        case -80 ..< -68: return 2
        default: return 1
        }
    }
}
