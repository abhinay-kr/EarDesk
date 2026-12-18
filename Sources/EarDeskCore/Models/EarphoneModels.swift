import Foundation

// MARK: - Listening & Noise Control

public enum ListeningMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case noiseCancellation = "anc"
    case off = "off"
    case transparency = "transparency"
    case adaptive = "adaptive"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .noiseCancellation: return "Noise Cancellation"
        case .off: return "Off"
        case .transparency: return "Transparency"
        case .adaptive: return "Adaptive"
        }
    }

    public var shortName: String {
        switch self {
        case .noiseCancellation: return "ANC"
        case .off: return "Off"
        case .transparency: return "Transparency"
        case .adaptive: return "Adaptive"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .noiseCancellation: return "person.crop.circle.badge.minus"
        case .off: return "person.crop.circle"
        case .transparency: return "person.wave.2"
        case .adaptive: return "waveform.badge.magnifyingglass"
        }
    }

    public var description: String {
        switch self {
        case .noiseCancellation:
            return "Actively cancels surrounding ambient noise for focused listening."
        case .off:
            return "Standard passive acoustic isolation with noise processing disabled."
        case .transparency:
            return "Lets outside voices and ambient sound pass through naturally."
        case .adaptive:
            return "Dynamically blends noise cancellation and transparency based on your environment."
        }
    }
}

public enum ANCStrength: String, CaseIterable, Codable, Identifiable, Sendable {
    case mild = "mild"
    case balanced = "balanced"
    case deep = "deep"
    case adaptive = "adaptive"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mild: return "Mild"
        case .balanced: return "Balanced"
        case .deep: return "Deep"
        case .adaptive: return "Smart"
        }
    }
}

// MARK: - Earphone Form Factor & Brand

public enum DeviceFormFactor: String, CaseIterable, Codable, Sendable {
    case stemEarbuds = "stem_earbuds"         // AirPods Pro, iQOO TWS 1e, OnePlus Nord Buds 2, Nothing Ear
    case stemlessEarbuds = "stemless_earbuds" // Galaxy Buds2 Pro, Sony WF-1000XM5, Bose QC Earbuds
    case overEar = "over_ear"                 // AirPods Max, Sony WH-1000XM5, Soundcore Q30
    case neckband = "neckband"                // iQOO Wireless Active, OnePlus Bullets Wireless Z2

    public var displayName: String {
        switch self {
        case .stemEarbuds: return "In-Ear TWS"
        case .stemlessEarbuds: return "Compact TWS"
        case .overEar: return "Over-Ear Headphones"
        case .neckband: return "Wireless Neckband"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .stemEarbuds: return "airpodspro"
        case .stemlessEarbuds: return "earbuds"
        case .overEar: return "headphones"
        case .neckband: return "beats.earphones"
        }
    }

    public var hasSeparateBudsAndCase: Bool {
        switch self {
        case .stemEarbuds, .stemlessEarbuds: return true
        case .overEar, .neckband: return false
        }
    }
}

public enum EarphoneBrand: String, CaseIterable, Codable, Identifiable, Sendable {
    case iqoo = "iQOO"
    case vivo = "vivo"
    case onePlus = "OnePlus"
    case oppo = "OPPO"
    case realme = "realme"
    case apple = "Apple"
    case beats = "Beats"
    case nothing = "Nothing"
    case cmf = "CMF by Nothing"
    case sony = "Sony"
    case samsung = "Samsung"
    case soundcore = "Soundcore"
    case bose = "Bose"
    case sennheiser = "Sennheiser"
    case jbl = "JBL"
    case huawei = "HUAWEI"
    case xiaomi = "Xiaomi"
    case generic = "Bluetooth Audio"

    public var id: String { rawValue }

    public var accentHex: String {
        switch self {
        case .iqoo: return "#F5B800"
        case .vivo: return "#415FFF"
        case .onePlus: return "#EB0028"
        case .oppo: return "#1EA860"
        case .realme: return "#FFC915"
        case .apple: return "#007AFF"
        case .beats: return "#E01E37"
        case .nothing: return "#D71921"
        case .cmf: return "#FF5C00"
        case .sony: return "#1F6FEB"
        case .samsung: return "#1428A0"
        case .soundcore: return "#00A9E0"
        case .bose: return "#5E5CE6"
        case .sennheiser: return "#0096D6"
        case .jbl: return "#FF5500"
        case .huawei: return "#CF0A2C"
        case .xiaomi: return "#FF6900"
        case .generic: return "#0A84FF"
        }
    }
}

public enum ProtocolFamily: String, CaseIterable, Codable, Sendable {
    case vivoGAIA = "vivo / iQOO GAIA"
    case opoHeyMelody = "OnePlus / OPPO OPOv1"
    case appleAACP = "Apple Audio Ecosystem"
    case nothingRFCOMM = "Nothing / CMF Control"
    case sonyMDR = "Sony MDR"
    case samsungBuds = "Samsung Galaxy Buds"
    case soundcore = "Anker Soundcore"
    case genericBluetooth = "Standard Bluetooth Audio"

    public var transportSummary: String {
        switch self {
        case .vivoGAIA: return "RFCOMM GAIA (00000837) + BLE"
        case .opoHeyMelody: return "BLE GATT (0000079A) + RFCOMM"
        case .appleAACP: return "CoreAudio + macOS System"
        case .nothingRFCOMM: return "RFCOMM (aeac4a03)"
        case .sonyMDR: return "RFCOMM MDR (96cc203e)"
        case .samsungBuds: return "RFCOMM SMEP (2e73a4ad)"
        case .soundcore: return "RFCOMM / BLE GATT"
        case .genericBluetooth: return "SDP / BLE BAS / CoreAudio"
        }
    }
}

// MARK: - Equalizer & Sound Effects

public struct EQPreset: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let protocolCode: UInt8
    public let bands: [Double] // 5-band visual preview (-6 to +6 dB)

    public init(id: String, name: String, subtitle: String, protocolCode: UInt8, bands: [Double]) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.protocolCode = protocolCode
        self.bands = bands
    }
}

// MARK: - Feature Capability Matrix & Provenance

public enum CapabilityConfidence: String, Codable, Hashable, Sendable {
    case verified = "Verified Profile"
    case reported = "Reported by Hardware"
    case inferred = "Brand Detected"
    case custom = "Custom Profile"
    case unknown = "Unverified Model"

    public var shortLabel: String {
        switch self {
        case .verified: return "Verified"
        case .reported: return "Live Reported"
        case .inferred: return "Inferred"
        case .custom: return "Custom"
        case .unknown: return "Unverified"
        }
    }

    public var explanation: String {
        switch self {
        case .verified:
            return "Matched to a known earphone model in EarDesk's catalog."
        case .reported:
            return "Capabilities confirmed from live responses sent by your earphones."
        case .inferred:
            return "Brand protocol detected, but exact model specs are unverified. Unconfirmed hardware features remain off until reported by the device or customized."
        case .custom:
            return "Capabilities customized manually by you."
        case .unknown:
            return "Standard Bluetooth audio fallback. Customize this profile or connect a supported vendor protocol to unlock extra features."
        }
    }
}

public enum FeatureStatus: String, Codable, Sendable {
    case liveControllable = "Live Control"
    case supportedHardware = "Supported"
    case macOSSystem = "macOS Audio"
    case unsupported = "Not Supported"

    public var isAvailable: Bool {
        self != .unsupported
    }
}

public enum FeatureCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case noiseControl = "Noise Control"
    case audioSound = "Audio & Acoustics"
    case smartFeatures = "Smart Features"
    case connectivity = "Connectivity & Durability"

    public var id: String { rawValue }
}

public struct FeatureCapabilityItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    public let category: FeatureCategory
    public let status: FeatureStatus
    public let highlightBadge: String?

    public init(
        id: String,
        title: String,
        detail: String,
        symbol: String,
        category: FeatureCategory,
        status: FeatureStatus,
        highlightBadge: String? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.category = category
        self.status = status
        self.highlightBadge = highlightBadge
    }
}

// MARK: - Touch Gesture Info

public struct TouchGestureSpec: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let gesture: String
    public let action: String

    public init(id: String = UUID().uuidString, gesture: String, action: String) {
        self.id = id
        self.gesture = gesture
        self.action = action
    }
}

// MARK: - Earphone Capability Profile

public struct EarphoneProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let brand: EarphoneBrand
    public let modelName: String
    public let matchKeywords: [String]
    public let bluetoothVendorIDs: [UInt16]
    public let formFactor: DeviceFormFactor
    public let protocolFamily: ProtocolFamily

    // Noise Control
    public let supportedListeningModes: [ListeningMode]
    public let supportsANCStrength: Bool
    public let ancDepthDB: Int?
    public let hasCallNoiseReduction: Bool

    // Audio & EQ
    public let driverSpec: String
    public let supportedCodecs: [String]
    public let eqPresets: [EQPreset]
    public let supportsSpatialAudio: Bool
    public let spatialAudioName: String?

    // Smart & Gaming Features
    public let supportsLowLatencyMode: Bool
    public let lowLatencyMS: Int?
    public let lowLatencyLabel: String
    public let supportsInEarDetection: Bool
    public let supportsDualDeviceMultipoint: Bool
    public let supportsFindMyEarphones: Bool
    public let supportsWindNoiseReduction: Bool

    // Hardware & Specs
    public let bluetoothVersion: String
    public let waterResistanceRating: String?
    public let batteryHoursBuds: String?
    public let batteryHoursTotal: String?
    public let defaultGestures: [TouchGestureSpec]
    public let isCustomProfile: Bool
    public let capabilityConfidence: CapabilityConfidence

    public init(
        id: String,
        brand: EarphoneBrand,
        modelName: String,
        matchKeywords: [String],
        bluetoothVendorIDs: [UInt16] = [],
        formFactor: DeviceFormFactor,
        protocolFamily: ProtocolFamily,
        supportedListeningModes: [ListeningMode],
        supportsANCStrength: Bool = false,
        ancDepthDB: Int? = nil,
        hasCallNoiseReduction: Bool = true,
        driverSpec: String,
        supportedCodecs: [String],
        eqPresets: [EQPreset],
        supportsSpatialAudio: Bool = false,
        spatialAudioName: String? = nil,
        supportsLowLatencyMode: Bool = false,
        lowLatencyMS: Int? = nil,
        lowLatencyLabel: String = "Low Latency Mode",
        supportsInEarDetection: Bool = false,
        supportsDualDeviceMultipoint: Bool = false,
        supportsFindMyEarphones: Bool = true,
        supportsWindNoiseReduction: Bool = false,
        bluetoothVersion: String = "Bluetooth 5.3",
        waterResistanceRating: String? = nil,
        batteryHoursBuds: String? = nil,
        batteryHoursTotal: String? = nil,
        defaultGestures: [TouchGestureSpec] = [],
        isCustomProfile: Bool = false,
        capabilityConfidence: CapabilityConfidence? = nil
    ) {
        self.id = id
        self.brand = brand
        self.modelName = modelName
        self.matchKeywords = matchKeywords
        self.bluetoothVendorIDs = bluetoothVendorIDs
        self.formFactor = formFactor
        self.protocolFamily = protocolFamily
        self.supportedListeningModes = supportedListeningModes
        self.supportsANCStrength = supportsANCStrength
        self.ancDepthDB = ancDepthDB
        self.hasCallNoiseReduction = hasCallNoiseReduction
        self.driverSpec = driverSpec
        self.supportedCodecs = supportedCodecs
        self.eqPresets = eqPresets
        self.supportsSpatialAudio = supportsSpatialAudio
        self.spatialAudioName = spatialAudioName
        self.supportsLowLatencyMode = supportsLowLatencyMode
        self.lowLatencyMS = lowLatencyMS
        self.lowLatencyLabel = lowLatencyLabel
        self.supportsInEarDetection = supportsInEarDetection
        self.supportsDualDeviceMultipoint = supportsDualDeviceMultipoint
        self.supportsFindMyEarphones = supportsFindMyEarphones
        self.supportsWindNoiseReduction = supportsWindNoiseReduction
        self.bluetoothVersion = bluetoothVersion
        self.waterResistanceRating = waterResistanceRating
        self.batteryHoursBuds = batteryHoursBuds
        self.batteryHoursTotal = batteryHoursTotal
        self.defaultGestures = defaultGestures
        self.isCustomProfile = isCustomProfile
        self.capabilityConfidence = capabilityConfidence ?? (isCustomProfile ? .custom : .verified)
    }

    private enum CodingKeys: String, CodingKey {
        case id, brand, modelName, matchKeywords, bluetoothVendorIDs, formFactor, protocolFamily
        case supportedListeningModes, supportsANCStrength, ancDepthDB, hasCallNoiseReduction
        case driverSpec, supportedCodecs, eqPresets, supportsSpatialAudio, spatialAudioName
        case supportsLowLatencyMode, lowLatencyMS, lowLatencyLabel, supportsInEarDetection
        case supportsDualDeviceMultipoint, supportsFindMyEarphones, supportsWindNoiseReduction
        case bluetoothVersion, waterResistanceRating, batteryHoursBuds, batteryHoursTotal
        case defaultGestures, isCustomProfile, capabilityConfidence
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        brand = try c.decode(EarphoneBrand.self, forKey: .brand)
        modelName = try c.decode(String.self, forKey: .modelName)
        matchKeywords = try c.decode([String].self, forKey: .matchKeywords)
        bluetoothVendorIDs = try c.decodeIfPresent([UInt16].self, forKey: .bluetoothVendorIDs) ?? []
        formFactor = try c.decode(DeviceFormFactor.self, forKey: .formFactor)
        protocolFamily = try c.decode(ProtocolFamily.self, forKey: .protocolFamily)
        supportedListeningModes = try c.decode([ListeningMode].self, forKey: .supportedListeningModes)
        supportsANCStrength = try c.decode(Bool.self, forKey: .supportsANCStrength)
        ancDepthDB = try c.decodeIfPresent(Int.self, forKey: .ancDepthDB)
        hasCallNoiseReduction = try c.decode(Bool.self, forKey: .hasCallNoiseReduction)
        driverSpec = try c.decode(String.self, forKey: .driverSpec)
        supportedCodecs = try c.decode([String].self, forKey: .supportedCodecs)
        eqPresets = try c.decode([EQPreset].self, forKey: .eqPresets)
        supportsSpatialAudio = try c.decode(Bool.self, forKey: .supportsSpatialAudio)
        spatialAudioName = try c.decodeIfPresent(String.self, forKey: .spatialAudioName)
        supportsLowLatencyMode = try c.decode(Bool.self, forKey: .supportsLowLatencyMode)
        lowLatencyMS = try c.decodeIfPresent(Int.self, forKey: .lowLatencyMS)
        lowLatencyLabel = try c.decode(String.self, forKey: .lowLatencyLabel)
        supportsInEarDetection = try c.decode(Bool.self, forKey: .supportsInEarDetection)
        supportsDualDeviceMultipoint = try c.decode(Bool.self, forKey: .supportsDualDeviceMultipoint)
        supportsFindMyEarphones = try c.decode(Bool.self, forKey: .supportsFindMyEarphones)
        supportsWindNoiseReduction = try c.decode(Bool.self, forKey: .supportsWindNoiseReduction)
        bluetoothVersion = try c.decode(String.self, forKey: .bluetoothVersion)
        waterResistanceRating = try c.decodeIfPresent(String.self, forKey: .waterResistanceRating)
        batteryHoursBuds = try c.decodeIfPresent(String.self, forKey: .batteryHoursBuds)
        batteryHoursTotal = try c.decodeIfPresent(String.self, forKey: .batteryHoursTotal)
        defaultGestures = try c.decodeIfPresent([TouchGestureSpec].self, forKey: .defaultGestures) ?? []
        isCustomProfile = try c.decodeIfPresent(Bool.self, forKey: .isCustomProfile) ?? false
        capabilityConfidence = try c.decodeIfPresent(CapabilityConfidence.self, forKey: .capabilityConfidence)
            ?? (isCustomProfile ? .custom : .verified)
    }

    /// Promotes an unverified/inferred profile when live hardware telemetry confirms a capability.
    public func promotingReportedCapability(
        listeningMode: ListeningMode? = nil,
        ancStrength: Bool = false,
        eqPresets reportedEQ: [EQPreset]? = nil,
        spatialAudio: Bool = false,
        inEarDetection: Bool = false,
        lowLatency: Bool = false
    ) -> EarphoneProfile {
        var modes = supportedListeningModes
        if let listeningMode {
            if listeningMode != .off {
                for standard: ListeningMode in [.noiseCancellation, .off, .transparency] where !modes.contains(standard) {
                    modes.append(standard)
                }
            }
            if !modes.contains(listeningMode) {
                modes.append(listeningMode)
            }
        }
        let nextEQ = (eqPresets.isEmpty && !(reportedEQ?.isEmpty ?? true)) ? (reportedEQ ?? eqPresets) : eqPresets
        let nextConfidence: CapabilityConfidence = (capabilityConfidence == .inferred || capabilityConfidence == .unknown)
            ? .reported
            : capabilityConfidence

        return EarphoneProfile(
            id: id,
            brand: brand,
            modelName: modelName,
            matchKeywords: matchKeywords,
            bluetoothVendorIDs: bluetoothVendorIDs,
            formFactor: formFactor,
            protocolFamily: protocolFamily,
            supportedListeningModes: modes,
            supportsANCStrength: supportsANCStrength || ancStrength,
            ancDepthDB: ancDepthDB,
            hasCallNoiseReduction: hasCallNoiseReduction,
            driverSpec: driverSpec,
            supportedCodecs: supportedCodecs,
            eqPresets: nextEQ,
            supportsSpatialAudio: supportsSpatialAudio || spatialAudio,
            spatialAudioName: spatialAudioName ?? (spatialAudio ? "Spatial Audio" : nil),
            supportsLowLatencyMode: supportsLowLatencyMode || lowLatency,
            lowLatencyMS: lowLatencyMS,
            lowLatencyLabel: lowLatencyLabel,
            supportsInEarDetection: supportsInEarDetection || inEarDetection,
            supportsDualDeviceMultipoint: supportsDualDeviceMultipoint,
            supportsFindMyEarphones: supportsFindMyEarphones,
            supportsWindNoiseReduction: supportsWindNoiseReduction,
            bluetoothVersion: bluetoothVersion,
            waterResistanceRating: waterResistanceRating,
            batteryHoursBuds: batteryHoursBuds,
            batteryHoursTotal: batteryHoursTotal,
            defaultGestures: defaultGestures,
            isCustomProfile: isCustomProfile,
            capabilityConfidence: nextConfidence
        )
    }

    public var supportsANC: Bool {
        supportedListeningModes.contains(.noiseCancellation)
    }

    public var supportsTransparency: Bool {
        supportedListeningModes.contains(.transparency)
    }

    public var supportsAdaptive: Bool {
        supportedListeningModes.contains(.adaptive)
    }

    /// Generates a structured, Apple-style capability list describing everything this earphone supports.
    public func featureCapabilities(isProtocolActive: Bool) -> [FeatureCapabilityItem] {
        let controlStatus: FeatureStatus = isProtocolActive ? .liveControllable : .supportedHardware

        var items: [FeatureCapabilityItem] = []

        // Noise Control
        items.append(FeatureCapabilityItem(
            id: "anc",
            title: "Active Noise Cancellation",
            detail: supportsANC
                ? (ancDepthDB.map { "Reduces ambient noise up to \($0) dB" } ?? "Active environmental noise cancellation")
                : "Passive noise isolation only",
            symbol: "waveform.path.ecg",
            category: .noiseControl,
            status: supportsANC ? controlStatus : .unsupported,
            highlightBadge: ancDepthDB.map { "Up to \($0) dB" }
        ))

        items.append(FeatureCapabilityItem(
            id: "transparency",
            title: "Transparency Mode",
            detail: supportsTransparency
                ? "Ambient sound pass-through for natural awareness"
                : "Not supported on this model",
            symbol: "person.wave.2",
            category: .noiseControl,
            status: supportsTransparency ? controlStatus : .unsupported
        ))

        if supportsAdaptive {
            items.append(FeatureCapabilityItem(
                id: "adaptive",
                title: "Adaptive Audio",
                detail: "Auto-adjusts noise control to your surroundings",
                symbol: "sparkles",
                category: .noiseControl,
                status: controlStatus
            ))
        }

        if supportsWindNoiseReduction {
            items.append(FeatureCapabilityItem(
                id: "wind",
                title: "Wind Noise Reduction",
                detail: "Filters outdoor wind rush during listening and calls",
                symbol: "wind",
                category: .noiseControl,
                status: controlStatus
            ))
        }

        items.append(FeatureCapabilityItem(
            id: "call_nr",
            title: "AI Call Noise Reduction",
            detail: hasCallNoiseReduction
                ? "Beamforming microphones isolate voice on calls"
                : "Standard microphone pickup",
            symbol: "mic.badge.plus",
            category: .noiseControl,
            status: hasCallNoiseReduction ? .supportedHardware : .unsupported
        ))

        // Audio & Acoustics
        items.append(FeatureCapabilityItem(
            id: "eq",
            title: "Sound Presets & Equalizer",
            detail: eqPresets.isEmpty
                ? "System CoreAudio playback only"
                : "\(eqPresets.count) acoustic presets (\(eqPresets.prefix(3).map(\.name).joined(separator: ", ")))",
            symbol: "slider.vertical.3",
            category: .audioSound,
            status: eqPresets.isEmpty ? .unsupported : controlStatus,
            highlightBadge: eqPresets.isEmpty ? nil : "\(eqPresets.count) Presets"
        ))

        items.append(FeatureCapabilityItem(
            id: "spatial",
            title: spatialAudioName ?? "Spatial Audio",
            detail: supportsSpatialAudio
                ? "Immersive multi-dimensional soundstage processing"
                : "Standard stereo soundstage",
            symbol: "dot.radiowaves.left.and.right",
            category: .audioSound,
            status: supportsSpatialAudio ? controlStatus : .unsupported
        ))

        items.append(FeatureCapabilityItem(
            id: "codecs",
            title: "Audio Codecs",
            detail: supportedCodecs.joined(separator: " • "),
            symbol: "hifispeaker",
            category: .audioSound,
            status: .macOSSystem,
            highlightBadge: supportedCodecs.last
        ))

        // Smart Features
        items.append(FeatureCapabilityItem(
            id: "low_latency",
            title: lowLatencyLabel,
            detail: supportsLowLatencyMode
                ? (lowLatencyMS.map { "Ultra-low \($0) ms latency for gaming & video sync" } ?? "Reduced Bluetooth audio delay")
                : "Standard Bluetooth audio latency",
            symbol: "gamecontroller",
            category: .smartFeatures,
            status: supportsLowLatencyMode ? controlStatus : .unsupported,
            highlightBadge: lowLatencyMS.map { "\($0) ms" }
        ))

        items.append(FeatureCapabilityItem(
            id: "wear_detect",
            title: "In-Ear Wearing Detection",
            detail: supportsInEarDetection
                ? "Automatically pauses playback when an earbud is removed"
                : "Manual play/pause control",
            symbol: "ear.badge.waveform",
            category: .smartFeatures,
            status: supportsInEarDetection ? controlStatus : .unsupported
        ))

        items.append(FeatureCapabilityItem(
            id: "find_my",
            title: "Locator Tone (Mac Audio)",
            detail: supportsFindMyEarphones
                ? "Plays a stereo L/R chime through Mac's active output while earphones are connected"
                : "Requires active Mac audio routing; not a remote Find My ping",
            symbol: "bell.and.waves.left.and.right",
            category: .smartFeatures,
            status: supportsFindMyEarphones ? .macOSSystem : .unsupported
        ))

        // Connectivity & Durability
        items.append(FeatureCapabilityItem(
            id: "multipoint",
            title: "Dual-Device Multipoint",
            detail: supportsDualDeviceMultipoint
                ? "Stay connected to two devices simultaneously"
                : "Single active host connection",
            symbol: "laptopcomputer.and.iphone",
            category: .connectivity,
            status: supportsDualDeviceMultipoint ? .supportedHardware : .unsupported
        ))

        if let ip = waterResistanceRating {
            items.append(FeatureCapabilityItem(
                id: "water_resistance",
                title: "Dust & Water Resistance",
                detail: "Rated \(ip) for everyday workouts and splashes",
                symbol: "drop",
                category: .connectivity,
                status: .supportedHardware,
                highlightBadge: ip
            ))
        }

        items.append(FeatureCapabilityItem(
            id: "bt_ver",
            title: bluetoothVersion,
            detail: "Driver: \(protocolFamily.rawValue)",
            symbol: "antenna.radiowaves.left.and.right",
            category: .connectivity,
            status: .macOSSystem
        ))

        return items
    }
}

// MARK: - Live Telemetry Models

public struct BatteryLevel: Codable, Hashable, Sendable {
    public var percentage: Int // 0...100
    public var isCharging: Bool

    public init(percentage: Int, isCharging: Bool = false) {
        self.percentage = max(0, min(100, percentage))
        self.isCharging = isCharging
    }
}

public struct EarphoneBatteryState: Codable, Hashable, Sendable {
    public var left: BatteryLevel?
    public var right: BatteryLevel?
    public var chargingCase: BatteryLevel?
    public var combined: BatteryLevel?
    public var source: String

    public init(
        left: BatteryLevel? = nil,
        right: BatteryLevel? = nil,
        chargingCase: BatteryLevel? = nil,
        combined: BatteryLevel? = nil,
        source: String = "Not Reported"
    ) {
        self.left = left
        self.right = right
        self.chargingCase = chargingCase
        self.combined = combined
        self.source = source
    }

    public var hasAnyReading: Bool {
        left != nil || right != nil || chargingCase != nil || combined != nil
    }

    public var summaryPercentage: Int? {
        if let l = left?.percentage, let r = right?.percentage {
            return min(l, r)
        }
        return left?.percentage ?? right?.percentage ?? combined?.percentage
    }
}

public struct CoreAudioTelemetry: Hashable, Sendable {
    public var audioDeviceID: UInt32
    public var name: String
    public var sampleRateHz: Double
    public var outputChannels: Int
    public var inputChannels: Int
    public var volume: Float // 0...1
    public var balance: Float // -1...1 (0 centered)
    public var isMuted: Bool
    public var isDefaultOutput: Bool
    public var transportType: String

    public init(
        audioDeviceID: UInt32 = 0,
        name: String = "",
        sampleRateHz: Double = 48_000,
        outputChannels: Int = 2,
        inputChannels: Int = 1,
        volume: Float = 0.65,
        balance: Float = 0.0,
        isMuted: Bool = false,
        isDefaultOutput: Bool = false,
        transportType: String = "Bluetooth"
    ) {
        self.audioDeviceID = audioDeviceID
        self.name = name
        self.sampleRateHz = sampleRateHz
        self.outputChannels = outputChannels
        self.inputChannels = inputChannels
        self.volume = volume
        self.balance = balance
        self.isMuted = isMuted
        self.isDefaultOutput = isDefaultOutput
        self.transportType = transportType
    }

    public var formattedSampleRate: String {
        if sampleRateHz >= 1000 {
            let khz = sampleRateHz / 1000.0
            if khz.rounded() == khz {
                return "\(Int(khz)) kHz"
            }
            return String(format: "%.1f kHz", khz)
        }
        return "\(Int(sampleRateHz)) Hz"
    }
}

public struct DiscoveredBluetoothService: Identifiable, Hashable, Sendable {
    public let id: String
    public let uuid: String
    public let name: String
    public let transport: String // "Classic SDP" or "BLE GATT"
    public let rfcommChannelID: UInt8?
    public let isVendorControl: Bool

    public init(
        uuid: String,
        name: String,
        transport: String,
        rfcommChannelID: UInt8? = nil,
        isVendorControl: Bool = false
    ) {
        self.id = "\(transport)-\(uuid)-\(rfcommChannelID ?? 0)"
        self.uuid = uuid
        self.name = name
        self.transport = transport
        self.rfcommChannelID = rfcommChannelID
        self.isVendorControl = isVendorControl
    }
}

public struct ProtocolPacketLogEntry: Identifiable, Hashable, Sendable {
    public enum Direction: String, Sendable {
        case tx = "TX"
        case rx = "RX"
        case info = "INFO"
        case error = "ERR"
    }

    public let id: UUID
    public let timestamp: Date
    public let direction: Direction
    public let summary: String
    public let hexPayload: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        direction: Direction,
        summary: String,
        hexPayload: String = ""
    ) {
        self.id = id
        self.timestamp = timestamp
        self.direction = direction
        self.summary = summary
        self.hexPayload = hexPayload
    }
}
