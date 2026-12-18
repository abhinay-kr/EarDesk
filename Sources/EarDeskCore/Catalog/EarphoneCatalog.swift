import Foundation

/// Comprehensive multi-brand earphone capability database + intelligent hardware matcher.
public enum EarphoneCatalog {

    // MARK: - Shared EQ Preset Families

    public static let iqooDeepXEQ: [EQPreset] = [
        EQPreset(id: "standard", name: "Standard", subtitle: "Balanced Golden Ear tuning", protocolCode: 0x00, bands: [0, 0, 0, 0, 0]),
        EQPreset(id: "clear_voice", name: "Clear Voice", subtitle: "Vocal clarity for podcasts & calls", protocolCode: 0x01, bands: [-2, 1, 4, 3, 0]),
        EQPreset(id: "mega_bass", name: "DeepX Mega Bass", subtitle: "Rich punchy low-end boost", protocolCode: 0x02, bands: [5, 3, 0, -1, 0]),
        EQPreset(id: "clear_high", name: "Clear High Pitch", subtitle: "Crisp acoustic sparkle & detail", protocolCode: 0x03, bands: [-1, 0, 1, 3, 5]),
        EQPreset(id: "audiobook", name: "Audiobook", subtitle: "Smooth relaxed mellow listening", protocolCode: 0x05, bands: [-1, 2, 3, 1, -2])
    ]

    public static let onePlusSoundMasterEQ: [EQPreset] = [
        EQPreset(id: "balanced", name: "Balanced", subtitle: "Natural all-round sound signature", protocolCode: 0x00, bands: [0, 0, 0, 0, 0]),
        EQPreset(id: "basswave", name: "BassWave", subtitle: "Dynamic sub-bass enhancement", protocolCode: 0x01, bands: [5, 4, 0, 0, 1]),
        EQPreset(id: "serenade", name: "Serenade", subtitle: "Warm forward vocals & acoustics", protocolCode: 0x02, bands: [-1, 1, 4, 2, 1]),
        EQPreset(id: "bold", name: "Bold", subtitle: "Energetic V-shaped punch", protocolCode: 0x03, bands: [4, 2, -1, 2, 4])
    ]

    public static let nothingEQ: [EQPreset] = [
        EQPreset(id: "balanced", name: "Balanced", subtitle: "Signature neutral response", protocolCode: 0x00, bands: [0, 0, 0, 0, 0]),
        EQPreset(id: "more_bass", name: "More Bass", subtitle: "Elevated sub and mid-bass", protocolCode: 0x01, bands: [5, 3, 0, 0, 0]),
        EQPreset(id: "more_treble", name: "More Treble", subtitle: "Bright airy highs", protocolCode: 0x02, bands: [0, 0, 1, 3, 5]),
        EQPreset(id: "voice", name: "Voice", subtitle: "Midrange vocal focus", protocolCode: 0x03, bands: [-2, 1, 4, 2, -1])
    ]

    public static let sonyEQ: [EQPreset] = [
        EQPreset(id: "off", name: "Off (Flat)", subtitle: "Original studio curve", protocolCode: 0x00, bands: [0, 0, 0, 0, 0]),
        EQPreset(id: "bright", name: "Bright", subtitle: "Crisp treble emphasis", protocolCode: 0x01, bands: [0, 1, 2, 4, 5]),
        EQPreset(id: "excited", name: "Excited", subtitle: "Deep bass and bright sparkle", protocolCode: 0x02, bands: [4, 2, 0, 3, 4]),
        EQPreset(id: "mellow", name: "Mellow", subtitle: "Smooth relaxed listening", protocolCode: 0x03, bands: [2, 2, 0, -2, -3]),
        EQPreset(id: "bass_boost", name: "Clear Bass", subtitle: "Deep clean low-frequency lift", protocolCode: 0x04, bands: [6, 3, 0, 0, 0])
    ]

    public static let samsungEQ: [EQPreset] = [
        EQPreset(id: "normal", name: "Normal", subtitle: "AKG balanced reference", protocolCode: 0x00, bands: [0, 0, 0, 0, 0]),
        EQPreset(id: "bass_boost", name: "Bass Boost", subtitle: "Full-bodied low frequencies", protocolCode: 0x01, bands: [5, 3, 0, 0, 0]),
        EQPreset(id: "soft", name: "Soft", subtitle: "Gentle highs for long sessions", protocolCode: 0x02, bands: [1, 1, 0, -2, -3]),
        EQPreset(id: "dynamic", name: "Dynamic", subtitle: "High contrast punchy lows & highs", protocolCode: 0x03, bands: [4, 1, -1, 2, 4]),
        EQPreset(id: "clear", name: "Clear", subtitle: "Crisp spoken word & treble", protocolCode: 0x04, bands: [-2, 0, 3, 4, 3]),
        EQPreset(id: "treble_boost", name: "Treble Boost", subtitle: "Detailed high-end sparkle", protocolCode: 0x05, bands: [-1, 0, 1, 4, 5])
    ]

    public static let soundcoreEQ: [EQPreset] = [
        EQPreset(id: "signature", name: "Soundcore Signature", subtitle: "Signature punchy tuning", protocolCode: 0x00, bands: [2, 1, 0, 1, 2]),
        EQPreset(id: "acoustic", name: "Acoustic", subtitle: "Natural strings & voices", protocolCode: 0x01, bands: [1, 2, 3, 2, 1]),
        EQPreset(id: "bass_booster", name: "BassUp", subtitle: "Real-time bass intensification", protocolCode: 0x02, bands: [6, 4, 0, 0, 0]),
        EQPreset(id: "podcast", name: "Podcast", subtitle: "Clear speech intelligibility", protocolCode: 0x03, bands: [-3, 1, 5, 3, -1]),
        EQPreset(id: "flat", name: "Flat", subtitle: "Neutral uncolored output", protocolCode: 0x04, bands: [0, 0, 0, 0, 0])
    ]

    // MARK: - Built-In Multi-Brand Catalog

    public static let builtInProfiles: [EarphoneProfile] = [
        // ============================================================
        // iQOO & vivo (GAIA / RFCOMM 00000837-d102-11e1-9b23-00025b00a5a5)
        // ============================================================
        EarphoneProfile(
            id: "iqoo-tws-1e",
            brand: .iqoo,
            modelName: "iQOO TWS 1e",
            matchKeywords: ["iqoo tws 1e", "tws 1e", "iqoo 1e"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 30,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Dynamic Driver • Golden Ear Acoustics",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Panoramic Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 88,
            lowLatencyLabel: "Monster Sound Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: false,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "9 hrs (ANC) / 11 hrs (Off)",
            batteryHoursTotal: "36 hrs (ANC) / 42 hrs (Off)",
            defaultGestures: [
                TouchGestureSpec(id: "iq1e-1", gesture: "Double Tap (L/R)", action: "Play / Pause or Answer Call"),
                TouchGestureSpec(id: "iq1e-2", gesture: "Triple Tap (L/R)", action: "Next / Previous Track"),
                TouchGestureSpec(id: "iq1e-3", gesture: "Press & Hold (1.5s)", action: "Cycle ANC / Transparency / Off")
            ]
        ),
        EarphoneProfile(
            id: "iqoo-tws-2",
            brand: .iqoo,
            modelName: "iQOO TWS 2",
            matchKeywords: ["iqoo tws 2", "iqoo tws2"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 55,
            hasCallNoiseReduction: true,
            driverSpec: "12.2mm Ceramic Tungsten Acoustic Diaphragm",
            supportedCodecs: ["SBC", "AAC", "aptX Adaptive", "aptX Lossless", "LDAC"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Spatial Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 44,
            lowLatencyLabel: "Monster Sound Ultra-Low Latency",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.4",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "11 hrs",
            batteryHoursTotal: "45 hrs",
            defaultGestures: [
                TouchGestureSpec(id: "iq2-1", gesture: "Pinch Once", action: "Play / Pause"),
                TouchGestureSpec(id: "iq2-2", gesture: "Slide Stem", action: "Adjust Volume"),
                TouchGestureSpec(id: "iq2-3", gesture: "Pinch & Hold", action: "Switch Noise Control Mode")
            ]
        ),
        EarphoneProfile(
            id: "iqoo-tws-1",
            brand: .iqoo,
            modelName: "iQOO TWS 1",
            matchKeywords: ["iqoo tws 1", "iqoo tws1"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 49,
            hasCallNoiseReduction: true,
            driverSpec: "12.2mm Ultra-Wideband Dynamic Driver",
            supportedCodecs: ["SBC", "AAC", "aptX Lossless", "aptX Adaptive"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Panoramic Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 54,
            lowLatencyLabel: "Monster Sound Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "10.5 hrs",
            batteryHoursTotal: "42 hrs"
        ),
        EarphoneProfile(
            id: "iqoo-tws-air-pro",
            brand: .iqoo,
            modelName: "iQOO TWS Air Pro",
            matchKeywords: ["iqoo tws air pro", "iqoo air pro"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: false,
            ancDepthDB: 25,
            hasCallNoiseReduction: true,
            driverSpec: "14.2mm Bio-Fiber Composite Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "DeepX 2.0 3D Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 88,
            lowLatencyLabel: "Game Mode",
            supportsInEarDetection: false,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "6 hrs",
            batteryHoursTotal: "30 hrs"
        ),
        EarphoneProfile(
            id: "iqoo-tws-air",
            brand: .iqoo,
            modelName: "iQOO TWS Air / Air 2",
            matchKeywords: ["iqoo tws air", "iqoo air"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.off],
            supportsANCStrength: false,
            ancDepthDB: nil,
            hasCallNoiseReduction: true,
            driverSpec: "14.2mm Dynamic Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Panoramic Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 55,
            lowLatencyLabel: "Monster Sound Game Mode",
            supportsInEarDetection: false,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "6 hrs",
            batteryHoursTotal: "30 hrs"
        ),
        EarphoneProfile(
            id: "vivo-tws-3e",
            brand: .vivo,
            modelName: "vivo TWS 3e",
            matchKeywords: ["vivo tws 3e", "tws 3e"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 30,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Dynamic Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Panoramic Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 88,
            lowLatencyLabel: "Low Latency Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "9 hrs (ANC) / 11 hrs (Off)",
            batteryHoursTotal: "36 hrs (ANC) / 42 hrs (Off)"
        ),
        EarphoneProfile(
            id: "vivo-tws-4",
            brand: .vivo,
            modelName: "vivo TWS 4 / 4 Hi-Fi",
            matchKeywords: ["vivo tws 4", "tws 4"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 55,
            hasCallNoiseReduction: true,
            driverSpec: "12.2mm Ceramic Tungsten Acoustic Diaphragm",
            supportedCodecs: ["SBC", "AAC", "LDAC", "aptX Adaptive", "aptX Lossless"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Spatial Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 44,
            lowLatencyLabel: "Low Latency Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.4",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "11 hrs",
            batteryHoursTotal: "45 hrs"
        ),
        EarphoneProfile(
            id: "vivo-tws-3-pro",
            brand: .vivo,
            modelName: "vivo TWS 3 / 3 Pro",
            matchKeywords: ["vivo tws 3", "vivo tws"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 49,
            hasCallNoiseReduction: true,
            driverSpec: "12.2mm Ultra-Wideband Driver",
            supportedCodecs: ["SBC", "AAC", "aptX Lossless", "LC3"],
            eqPresets: iqooDeepXEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "360° Spatial Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 55,
            lowLatencyLabel: "Low Latency Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "10 hrs",
            batteryHoursTotal: "40 hrs"
        ),

        // ============================================================
        // OnePlus / OPPO / realme (OPOv1 / HeyMelody)
        // ============================================================
        EarphoneProfile(
            id: "oneplus-nord-buds-2",
            brand: .onePlus,
            modelName: "OnePlus Nord Buds 2",
            matchKeywords: ["oneplus nord buds 2", "nord buds 2"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: false,
            ancDepthDB: 25,
            hasCallNoiseReduction: true,
            driverSpec: "12.4mm Extra Large Titanium-Coated Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "Dolby Atmos / Dirac Audio Tuner",
            supportsLowLatencyMode: true,
            lowLatencyMS: 94,
            lowLatencyLabel: "Game Mode",
            supportsInEarDetection: false,
            supportsDualDeviceMultipoint: false,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "5 hrs (ANC) / 7 hrs (Off)",
            batteryHoursTotal: "27 hrs (ANC) / 36 hrs (Off)",
            defaultGestures: [
                TouchGestureSpec(id: "opn2-1", gesture: "Single Tap", action: "Play / Pause"),
                TouchGestureSpec(id: "opn2-2", gesture: "Double Tap", action: "Next Track"),
                TouchGestureSpec(id: "opn2-3", gesture: "Press & Hold (1s)", action: "Toggle ANC / Transparency")
            ]
        ),
        EarphoneProfile(
            id: "oneplus-nord-buds-3-pro",
            brand: .onePlus,
            modelName: "OnePlus Nord Buds 3 Pro",
            matchKeywords: ["nord buds 3 pro", "oneplus nord buds 3"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 49,
            hasCallNoiseReduction: true,
            driverSpec: "12.4mm Titanized Diaphragm Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: false,
            supportsLowLatencyMode: true,
            lowLatencyMS: 94,
            lowLatencyLabel: "Low Latency Mode",
            supportsInEarDetection: false,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.4",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "5.5 hrs (ANC) / 12 hrs (Off)",
            batteryHoursTotal: "44 hrs"
        ),
        EarphoneProfile(
            id: "oneplus-buds-3",
            brand: .onePlus,
            modelName: "OnePlus Buds 3",
            matchKeywords: ["oneplus buds 3"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 49,
            hasCallNoiseReduction: true,
            driverSpec: "10.4mm Woofer + 6mm Tweeter Dual Driver",
            supportedCodecs: ["SBC", "AAC", "LHDC 5.0"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "OnePlus 3D Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 94,
            lowLatencyLabel: "Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "6.5 hrs (ANC) / 10 hrs (Off)",
            batteryHoursTotal: "44 hrs"
        ),
        EarphoneProfile(
            id: "oneplus-buds-pro-3",
            brand: .onePlus,
            modelName: "OnePlus Buds Pro 2 / Pro 3",
            matchKeywords: ["oneplus buds pro 3", "oneplus buds pro 2", "oneplus buds pro"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 50,
            hasCallNoiseReduction: true,
            driverSpec: "Dynaudio Co-Created Dual Drivers (11mm + 6mm)",
            supportedCodecs: ["SBC", "AAC", "LHDC 5.0"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "Spatial Audio with Head Tracking",
            supportsLowLatencyMode: true,
            lowLatencyMS: 54,
            lowLatencyLabel: "Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.4",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "6 hrs (ANC) / 10 hrs (Off)",
            batteryHoursTotal: "43 hrs"
        ),
        EarphoneProfile(
            id: "oppo-enco-air",
            brand: .oppo,
            modelName: "OPPO Enco Air / X Series",
            matchKeywords: ["oppo enco", "enco air", "enco buds", "enco x"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 49,
            hasCallNoiseReduction: true,
            driverSpec: "12.4mm Bamboo / Coaxial Dual Driver",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "OPPO Alive Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 47,
            lowLatencyLabel: "Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "7 hrs",
            batteryHoursTotal: "36 hrs"
        ),
        EarphoneProfile(
            id: "realme-buds-air",
            brand: .realme,
            modelName: "realme Buds Air 5 / 6 Pro",
            matchKeywords: ["realme buds air", "realme buds t", "realme buds"],
            formFactor: .stemEarbuds,
            protocolFamily: .opoHeyMelody,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 50,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Bass Driver + 6mm Micro-Planar Tweeter",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "360° Spatial Audio Effect",
            supportsLowLatencyMode: true,
            lowLatencyMS: 55,
            lowLatencyLabel: "Super Low Latency Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "7.5 hrs",
            batteryHoursTotal: "40 hrs"
        ),

        // ============================================================
        // Apple AirPods & Beats
        // ============================================================
        EarphoneProfile(
            id: "apple-airpods-pro-2",
            brand: .apple,
            modelName: "AirPods Pro (2nd Gen)",
            matchKeywords: ["airpods pro"],
            bluetoothVendorIDs: [0x004C],
            formFactor: .stemEarbuds,
            protocolFamily: .appleAACP,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: false,
            ancDepthDB: 48,
            hasCallNoiseReduction: true,
            driverSpec: "Apple Custom High-Excursion Driver • H2 Chip",
            supportedCodecs: ["AAC"],
            eqPresets: [],
            supportsSpatialAudio: true,
            spatialAudioName: "Personalized Spatial Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "6 hrs (ANC)",
            batteryHoursTotal: "30 hrs",
            defaultGestures: [
                TouchGestureSpec(id: "app2-1", gesture: "Press Stem Once", action: "Play / Pause or Mute Call"),
                TouchGestureSpec(id: "app2-2", gesture: "Swipe Up / Down", action: "Adjust Volume"),
                TouchGestureSpec(id: "app2-3", gesture: "Press & Hold", action: "Switch Listening Mode")
            ]
        ),
        EarphoneProfile(
            id: "apple-airpods-4-anc",
            brand: .apple,
            modelName: "AirPods 4 with ANC",
            matchKeywords: ["airpods 4"],
            bluetoothVendorIDs: [0x004C],
            formFactor: .stemEarbuds,
            protocolFamily: .appleAACP,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: false,
            hasCallNoiseReduction: true,
            driverSpec: "Apple Custom High-Excursion Driver • H2 Chip",
            supportedCodecs: ["AAC"],
            eqPresets: [],
            supportsSpatialAudio: true,
            spatialAudioName: "Personalized Spatial Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "4 hrs (ANC) / 5 hrs (Off)",
            batteryHoursTotal: "30 hrs"
        ),
        EarphoneProfile(
            id: "apple-airpods-max",
            brand: .apple,
            modelName: "AirPods Max",
            matchKeywords: ["airpods max"],
            bluetoothVendorIDs: [0x004C],
            formFactor: .overEar,
            protocolFamily: .appleAACP,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: false,
            ancDepthDB: 45,
            hasCallNoiseReduction: true,
            driverSpec: "40mm Apple-Designed Dynamic Driver • Dual H1",
            supportedCodecs: ["AAC"],
            eqPresets: [],
            supportsSpatialAudio: true,
            spatialAudioName: "Spatial Audio with Dynamic Head Tracking",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.0",
            batteryHoursBuds: "20 hrs (ANC)",
            batteryHoursTotal: "20 hrs"
        ),
        EarphoneProfile(
            id: "beats-studio-pro",
            brand: .beats,
            modelName: "Beats Studio Pro / Fit Pro",
            matchKeywords: ["beats studio pro", "beats fit pro", "beats studio buds", "powerbeats pro"],
            bluetoothVendorIDs: [0x004C],
            formFactor: .overEar,
            protocolFamily: .appleAACP,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: false,
            hasCallNoiseReduction: true,
            driverSpec: "40mm Custom Acoustic Platform",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: [],
            supportsSpatialAudio: true,
            spatialAudioName: "Personalized Spatial Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            batteryHoursBuds: "24 hrs (ANC) / 40 hrs (Off)",
            batteryHoursTotal: "40 hrs"
        ),

        // ============================================================
        // Nothing & CMF (RFCOMM aeac4a03-dff5-498f-843a-34487cf133eb)
        // ============================================================
        EarphoneProfile(
            id: "nothing-ear",
            brand: .nothing,
            modelName: "Nothing Ear / Ear (a)",
            matchKeywords: ["nothing ear", "ear (2)", "ear (1)", "ear (a)"],
            formFactor: .stemEarbuds,
            protocolFamily: .nothingRFCOMM,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 45,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Ceramic Dynamic Driver",
            supportedCodecs: ["SBC", "AAC", "LDAC", "LHDC 5.0"],
            eqPresets: nothingEQ,
            supportsSpatialAudio: false,
            supportsLowLatencyMode: true,
            lowLatencyMS: 120,
            lowLatencyLabel: "Low Lag Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "5.2 hrs (ANC) / 8.5 hrs (Off)",
            batteryHoursTotal: "40.5 hrs"
        ),
        EarphoneProfile(
            id: "cmf-buds-pro-2",
            brand: .cmf,
            modelName: "CMF Buds / Buds Pro 2",
            matchKeywords: ["cmf buds", "buds pro 2"],
            formFactor: .stemEarbuds,
            protocolFamily: .nothingRFCOMM,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 50,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Bass Driver + 6mm Tweeter • Dirac Opteo",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: nothingEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "Spatial Audio Effect",
            supportsLowLatencyMode: true,
            lowLatencyMS: 120,
            lowLatencyLabel: "Low Lag Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP55",
            batteryHoursBuds: "6.5 hrs (ANC) / 11 hrs (Off)",
            batteryHoursTotal: "43 hrs"
        ),

        // ============================================================
        // Sony WH / WF Series (RFCOMM MDR 96cc203e-5068-46ad-b32d-e316f5e069ba)
        // ============================================================
        EarphoneProfile(
            id: "sony-wh-1000xm5",
            brand: .sony,
            modelName: "Sony WH-1000XM5 / XM4",
            matchKeywords: ["wh-1000xm5", "wh-1000xm4", "wh-1000xm3", "ult wear"],
            bluetoothVendorIDs: [0x012D],
            formFactor: .overEar,
            protocolFamily: .sonyMDR,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 48,
            hasCallNoiseReduction: true,
            driverSpec: "30mm Carbon Fiber Composite Driver • V1 + QN1",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: sonyEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "360 Reality Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.2",
            batteryHoursBuds: "30 hrs (ANC) / 40 hrs (Off)",
            batteryHoursTotal: "40 hrs"
        ),
        EarphoneProfile(
            id: "sony-wf-1000xm5",
            brand: .sony,
            modelName: "Sony WF-1000XM5 / XM4 / LinkBuds",
            matchKeywords: ["wf-1000xm5", "wf-1000xm4", "linkbuds", "wf-c700n"],
            bluetoothVendorIDs: [0x012D],
            formFactor: .stemlessEarbuds,
            protocolFamily: .sonyMDR,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 46,
            hasCallNoiseReduction: true,
            driverSpec: "8.4mm Dynamic Driver X • Integrated Processor V2",
            supportedCodecs: ["SBC", "AAC", "LDAC", "LC3"],
            eqPresets: sonyEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "360 Reality Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IPX4",
            batteryHoursBuds: "8 hrs (ANC) / 12 hrs (Off)",
            batteryHoursTotal: "24 hrs (ANC)"
        ),

        // ============================================================
        // Samsung Galaxy Buds (RFCOMM 2e73a4ad-332d-41fc-90e2-16bef06523f2)
        // ============================================================
        EarphoneProfile(
            id: "samsung-galaxy-buds-2-pro",
            brand: .samsung,
            modelName: "Samsung Galaxy Buds2 / Buds3 Pro",
            matchKeywords: ["galaxy buds", "buds2 pro", "buds3 pro", "buds fe", "buds live"],
            bluetoothVendorIDs: [0x0075],
            formFactor: .stemlessEarbuds,
            protocolFamily: .samsungBuds,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 42,
            hasCallNoiseReduction: true,
            driverSpec: "Coaxial 2-Way Dynamic + Planar Driver",
            supportedCodecs: ["SBC", "AAC", "SSC HiFi"],
            eqPresets: samsungEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "360 Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 80,
            lowLatencyLabel: "Gaming Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.4",
            waterResistanceRating: "IPX7 / IP57",
            batteryHoursBuds: "6 hrs (ANC)",
            batteryHoursTotal: "26 hrs"
        ),

        // ============================================================
        // Anker Soundcore
        // ============================================================
        EarphoneProfile(
            id: "soundcore-liberty-4-nc",
            brand: .soundcore,
            modelName: "Soundcore Liberty 4 / 4 NC",
            matchKeywords: ["liberty 4", "soundcore liberty", "soundcore a40", "space a40"],
            formFactor: .stemEarbuds,
            protocolFamily: .soundcore,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 50,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Custom-Tuned Dynamic Driver",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: soundcoreEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "3D Spatial Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 90,
            lowLatencyLabel: "Gaming Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IPX4",
            batteryHoursBuds: "8 hrs (ANC) / 10 hrs (Off)",
            batteryHoursTotal: "50 hrs"
        ),
        EarphoneProfile(
            id: "soundcore-space-q45",
            brand: .soundcore,
            modelName: "Soundcore Space Q45 / Life Q30",
            matchKeywords: ["soundcore life q", "soundcore space", "space one", "life q30", "life q35", "q45"],
            formFactor: .overEar,
            protocolFamily: .soundcore,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            supportsANCStrength: true,
            ancDepthDB: 45,
            hasCallNoiseReduction: true,
            driverSpec: "40mm Double-Layer Silk & Ceramic Driver",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: soundcoreEQ,
            supportsSpatialAudio: false,
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            batteryHoursBuds: "50 hrs (ANC) / 65 hrs (Off)",
            batteryHoursTotal: "65 hrs"
        ),

        // ============================================================
        // Bose, Sennheiser, JBL, Huawei, Xiaomi
        // ============================================================
        EarphoneProfile(
            id: "bose-qc-ultra",
            brand: .bose,
            modelName: "Bose QuietComfort / QC Ultra",
            matchKeywords: ["bose qc", "quietcomfort", "bose nc 700", "bose ultra"],
            bluetoothVendorIDs: [0x009E],
            formFactor: .overEar,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 48,
            hasCallNoiseReduction: true,
            driverSpec: "CustomTune Acoustic Calibration",
            supportedCodecs: ["SBC", "AAC", "aptX Adaptive"],
            eqPresets: soundcoreEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "Bose Immersive Audio",
            supportsLowLatencyMode: false,
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            batteryHoursBuds: "24 hrs (ANC)",
            batteryHoursTotal: "24 hrs"
        ),
        EarphoneProfile(
            id: "sennheiser-momentum-4",
            brand: .sennheiser,
            modelName: "Sennheiser MOMENTUM 4 / True Wireless",
            matchKeywords: ["momentum", "sennheiser", "accentum"],
            formFactor: .overEar,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 44,
            hasCallNoiseReduction: true,
            driverSpec: "42mm Audiophile Transducer System",
            supportedCodecs: ["SBC", "AAC", "aptX Adaptive"],
            eqPresets: sonyEQ,
            supportsSpatialAudio: false,
            supportsLowLatencyMode: true,
            lowLatencyMS: 75,
            lowLatencyLabel: "Low Latency Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.2",
            batteryHoursBuds: "60 hrs (ANC)",
            batteryHoursTotal: "60 hrs"
        ),
        EarphoneProfile(
            id: "jbl-tour-pro-2",
            brand: .jbl,
            modelName: "JBL Tour / Live / Tune ANC Series",
            matchKeywords: ["jbl tour", "jbl live", "jbl tune", "jbl wave"],
            formFactor: .stemEarbuds,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 40,
            hasCallNoiseReduction: true,
            driverSpec: "10mm JBL Pro Sound Dynamic Driver",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: soundcoreEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "JBL Spatial Sound",
            supportsLowLatencyMode: true,
            lowLatencyMS: 80,
            lowLatencyLabel: "Video / Game Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IPX5",
            batteryHoursBuds: "8 hrs (ANC)",
            batteryHoursTotal: "40 hrs"
        ),
        EarphoneProfile(
            id: "huawei-freebuds-pro-3",
            brand: .huawei,
            modelName: "HUAWEI FreeBuds Pro 3 / 5i",
            matchKeywords: ["freebuds", "huawei"],
            formFactor: .stemEarbuds,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 48,
            hasCallNoiseReduction: true,
            driverSpec: "Ultra-Hearing Dual Driver (11mm + Planar)",
            supportedCodecs: ["SBC", "AAC", "LDAC", "L2HC 2.0"],
            eqPresets: sonyEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "HUAWEI Spatial Audio",
            supportsLowLatencyMode: true,
            lowLatencyMS: 90,
            lowLatencyLabel: "Low Audio Latency",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.2",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "6.5 hrs",
            batteryHoursTotal: "31 hrs"
        ),
        EarphoneProfile(
            id: "xiaomi-buds-5",
            brand: .xiaomi,
            modelName: "Xiaomi / Redmi Buds 5 Pro",
            matchKeywords: ["redmi buds", "xiaomi buds", "mi buds", "poco pods"],
            formFactor: .stemEarbuds,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: [.noiseCancellation, .off, .transparency, .adaptive],
            supportsANCStrength: true,
            ancDepthDB: 52,
            hasCallNoiseReduction: true,
            driverSpec: "11mm Titanium Woofer + 10mm Piezoelectric Tweeter",
            supportedCodecs: ["SBC", "AAC", "LDAC"],
            eqPresets: onePlusSoundMasterEQ,
            supportsSpatialAudio: true,
            spatialAudioName: "Immersive Sound",
            supportsLowLatencyMode: true,
            lowLatencyMS: 49,
            lowLatencyLabel: "Low Latency Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            supportsWindNoiseReduction: true,
            bluetoothVersion: "Bluetooth 5.3",
            waterResistanceRating: "IP54",
            batteryHoursBuds: "10 hrs",
            batteryHoursTotal: "38 hrs"
        )
    ]

    // MARK: - Intelligent Matcher

    /// Matches a real Bluetooth device name, vendor ID, and discovered SDP/GATT UUIDs against custom + built-in profiles.
    public static func matchProfile(
        deviceName: String,
        vendorID: UInt16? = nil,
        serviceUUIDs: [String] = [],
        customProfiles: [EarphoneProfile] = []
    ) -> EarphoneProfile {
        let normalizedName = deviceName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUUIDs = Set(serviceUUIDs.map { $0.lowercased() })

        // 1. Check user-defined custom profiles first (exact/keyword match)
        for profile in customProfiles {
            if profile.matchKeywords.contains(where: { !$0.isEmpty && normalizedName.contains($0.lowercased()) }) ||
                normalizedName == profile.modelName.lowercased() {
                return profile
            }
        }

        // 2. Keyword match against built-in catalog (longest keyword wins so "iQOO TWS 1e" beats "iQOO TWS 1")
        var bestMatch: (profile: EarphoneProfile, score: Int)?
        for profile in builtInProfiles {
            for keyword in profile.matchKeywords {
                let lower = keyword.lowercased()
                if normalizedName.contains(lower) {
                    let score = lower.count * 10 + (normalizedName == lower ? 100 : 0)
                    if bestMatch == nil || score > bestMatch!.score {
                        bestMatch = (profile, score)
                    }
                }
            }
        }
        if let bestMatch {
            return bestMatch.profile
        }

        // 3. Brand-family & SDP/GATT protocol UUID detection for unknown models from known brands
        if normalizedUUIDs.contains("00000837-d102-11e1-9b23-00025b00a5a5") ||
            normalizedName.contains("iqoo") || normalizedName.contains("vivo") {
            let brand: EarphoneBrand = normalizedName.contains("iqoo") ? .iqoo : .vivo
            return dynamicGenericProfile(
                name: deviceName,
                brand: brand,
                protocolFamily: .vivoGAIA,
                eqPresets: iqooDeepXEQ,
                likelyHasANC: true
            )
        }

        if normalizedUUIDs.contains("0000079a-d102-11e1-9b23-00025b00a5a5") ||
            normalizedName.contains("oneplus") || normalizedName.contains("oppo") || normalizedName.contains("realme") {
            let brand: EarphoneBrand = normalizedName.contains("oneplus") ? .onePlus : (normalizedName.contains("realme") ? .realme : .oppo)
            return dynamicGenericProfile(
                name: deviceName,
                brand: brand,
                protocolFamily: .opoHeyMelody,
                eqPresets: onePlusSoundMasterEQ,
                likelyHasANC: true
            )
        }

        if normalizedUUIDs.contains("aeac4a03-dff5-498f-843a-34487cf133eb") ||
            normalizedName.contains("nothing") || normalizedName.contains("cmf") {
            let brand: EarphoneBrand = normalizedName.contains("cmf") ? .cmf : .nothing
            return dynamicGenericProfile(
                name: deviceName,
                brand: brand,
                protocolFamily: .nothingRFCOMM,
                eqPresets: nothingEQ,
                likelyHasANC: true
            )
        }

        if normalizedUUIDs.contains("96cc203e-5068-46ad-b32d-e316f5e069ba") ||
            vendorID == 0x012D || normalizedName.contains("sony") {
            return dynamicGenericProfile(
                name: deviceName,
                brand: .sony,
                protocolFamily: .sonyMDR,
                eqPresets: sonyEQ,
                likelyHasANC: true
            )
        }

        if normalizedUUIDs.contains("2e73a4ad-332d-41fc-90e2-16bef06523f2") ||
            vendorID == 0x0075 || normalizedName.contains("galaxy") || normalizedName.contains("samsung") {
            return dynamicGenericProfile(
                name: deviceName,
                brand: .samsung,
                protocolFamily: .samsungBuds,
                eqPresets: samsungEQ,
                likelyHasANC: true
            )
        }

        if normalizedName.contains("airpods") || normalizedName.contains("beats") || vendorID == 0x004C {
            let brand: EarphoneBrand = normalizedName.contains("beats") ? .beats : .apple
            return dynamicGenericProfile(
                name: deviceName,
                brand: brand,
                protocolFamily: .appleAACP,
                eqPresets: [],
                likelyHasANC: normalizedName.contains("pro") || normalizedName.contains("max") || normalizedName.contains("anc")
            )
        }

        if normalizedName.contains("soundcore") || normalizedName.contains("anker") {
            return dynamicGenericProfile(
                name: deviceName,
                brand: .soundcore,
                protocolFamily: .soundcore,
                eqPresets: soundcoreEQ,
                likelyHasANC: true
            )
        }

        // 4. Universal Bluetooth Audio fallback (works with ANY earphone on Earth!)
        let inferredFormFactor: DeviceFormFactor
        if normalizedName.contains("headphone") || normalizedName.contains("studio") || normalizedName.contains("wh-") || normalizedName.contains("qc") {
            inferredFormFactor = .overEar
        } else if normalizedName.contains("neckband") || normalizedName.contains("bullets") || normalizedName.contains("wireless active") {
            inferredFormFactor = .neckband
        } else {
            inferredFormFactor = .stemEarbuds
        }

        let nameHintsANC = normalizedName.contains("anc") || normalizedName.contains("pro") || normalizedName.contains("nc")

        return EarphoneProfile(
            id: "generic-\(normalizedName.replacingOccurrences(of: " ", with: "-"))",
            brand: .generic,
            modelName: deviceName,
            matchKeywords: [normalizedName],
            bluetoothVendorIDs: vendorID.map { [$0] } ?? [],
            formFactor: inferredFormFactor,
            protocolFamily: .genericBluetooth,
            supportedListeningModes: nameHintsANC ? [.noiseCancellation, .off, .transparency] : [.off],
            supportsANCStrength: false,
            hasCallNoiseReduction: true,
            driverSpec: "Standard Bluetooth Audio Device",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: [],
            supportsSpatialAudio: false,
            supportsLowLatencyMode: false,
            supportsInEarDetection: false,
            supportsDualDeviceMultipoint: false,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth Audio"
        )
    }

    private static func dynamicGenericProfile(
        name: String,
        brand: EarphoneBrand,
        protocolFamily: ProtocolFamily,
        eqPresets: [EQPreset],
        likelyHasANC: Bool
    ) -> EarphoneProfile {
        EarphoneProfile(
            id: "detected-\(brand.rawValue.lowercased())-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))",
            brand: brand,
            modelName: name,
            matchKeywords: [name.lowercased()],
            formFactor: name.lowercased().contains("wh-") || name.lowercased().contains("headphone") ? .overEar : .stemEarbuds,
            protocolFamily: protocolFamily,
            supportedListeningModes: likelyHasANC ? [.noiseCancellation, .off, .transparency] : [.off],
            supportsANCStrength: likelyHasANC,
            hasCallNoiseReduction: true,
            driverSpec: "\(brand.rawValue) Acoustic Hardware",
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: eqPresets,
            supportsSpatialAudio: false,
            supportsLowLatencyMode: brand == .iqoo || brand == .vivo || brand == .onePlus || brand == .nothing,
            lowLatencyLabel: brand == .iqoo ? "Monster Sound Game Mode" : "Low Latency Mode",
            supportsInEarDetection: true,
            supportsDualDeviceMultipoint: true,
            supportsFindMyEarphones: true,
            bluetoothVersion: "Bluetooth 5.3"
        )
    }
}
