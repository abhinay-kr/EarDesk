import SwiftUI
import EarDeskCore

/// Allows customizing capabilities for any paired earphone or defining a brand-new custom earphone profile.
struct CustomProfileSheet: View {
    @Bindable var coordinator: EarphoneCoordinator
    let existingDevice: DiscoveredEarphone?
    @Environment(\.dismiss) private var dismiss

    @State private var modelName: String = ""
    @State private var matchKeyword: String = ""
    @State private var brand: EarphoneBrand = .generic
    @State private var formFactor: DeviceFormFactor = .stemEarbuds
    @State private var protocolFamily: ProtocolFamily = .genericBluetooth
    @State private var driverSpec: String = "Dynamic Acoustic Driver"

    @State private var supportsANC: Bool = true
    @State private var supportsTransparency: Bool = true
    @State private var supportsAdaptive: Bool = false
    @State private var supportsANCStrength: Bool = false
    @State private var ancDepthDB: Int = 30
    @State private var supportsLowLatency: Bool = true
    @State private var lowLatencyMS: Int = 80
    @State private var supportsSpatial: Bool = false
    @State private var supportsInEar: Bool = true
    @State private var supportsMultipoint: Bool = true
    @State private var waterRating: String = "IP54"

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(existingDevice == nil ? "Add Custom Earphone Profile" : "Customize Earphone Capabilities")
                        .font(.system(size: 16, weight: .bold))
                    Text("Tailor supported features & Bluetooth protocol driver for any earphone model.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            Divider()

            Form {
                Section("Identity & Hardware") {
                    TextField("Model Name (e.g. iQOO TWS Air 3)", text: $modelName)
                    TextField("Bluetooth Name Match Keyword", text: $matchKeyword)
                    Picker("Brand", selection: $brand) {
                        ForEach(EarphoneBrand.allCases) { b in
                            Text(b.rawValue).tag(b)
                        }
                    }
                    Picker("Form Factor", selection: $formFactor) {
                        ForEach(DeviceFormFactor.allCases, id: \.self) { f in
                            Text(f.displayName).tag(f)
                        }
                    }
                    Picker("Protocol Driver", selection: $protocolFamily) {
                        ForEach(ProtocolFamily.allCases, id: \.self) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    TextField("Acoustic Driver Spec", text: $driverSpec)
                }

                Section("Noise Control Capabilities") {
                    Toggle("Active Noise Cancellation (ANC)", isOn: $supportsANC)
                    if supportsANC {
                        Stepper("ANC Depth Rating: \(ancDepthDB) dB", value: $ancDepthDB, in: 15...60, step: 5)
                        Toggle("Adjustable ANC Strength Levels", isOn: $supportsANCStrength)
                    }
                    Toggle("Transparency / Ambient Mode", isOn: $supportsTransparency)
                    Toggle("Adaptive Noise Control", isOn: $supportsAdaptive)
                }

                Section("Smart & Audio Features") {
                    Toggle("Low Latency / Game Mode", isOn: $supportsLowLatency)
                    if supportsLowLatency {
                        Stepper("Rated Latency: \(lowLatencyMS) ms", value: $lowLatencyMS, in: 30...150, step: 5)
                    }
                    Toggle("Spatial / 3D Audio", isOn: $supportsSpatial)
                    Toggle("In-Ear Wearing Detection", isOn: $supportsInEar)
                    Toggle("Dual-Device Multipoint", isOn: $supportsMultipoint)
                    TextField("Water Resistance Rating (e.g. IP54, IPX5)", text: $waterRating)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let existing = existingDevice, existing.profile.isCustomProfile {
                    Button("Reset to Built-In", role: .destructive) {
                        coordinator.deleteCustomProfile(id: existing.profile.id)
                        dismiss()
                    }
                }
                Spacer()
                Button("Save Profile") {
                    saveProfile()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 520, height: 590)
        .onAppear {
            if let dev = existingDevice {
                let p = dev.profile
                modelName = dev.deviceName
                matchKeyword = dev.deviceName
                brand = p.brand
                formFactor = p.formFactor
                protocolFamily = p.protocolFamily
                driverSpec = p.driverSpec
                supportsANC = p.supportsANC
                supportsTransparency = p.supportsTransparency
                supportsAdaptive = p.supportsAdaptive
                supportsANCStrength = p.supportsANCStrength
                ancDepthDB = p.ancDepthDB ?? 30
                supportsLowLatency = p.supportsLowLatencyMode
                lowLatencyMS = p.lowLatencyMS ?? 80
                supportsSpatial = p.supportsSpatialAudio
                supportsInEar = p.supportsInEarDetection
                supportsMultipoint = p.supportsDualDeviceMultipoint
                waterRating = p.waterResistanceRating ?? ""
            }
        }
    }

    private func saveProfile() {
        let trimmedName = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword = matchKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmedName : matchKeyword

        var modes: [ListeningMode] = []
        if supportsANC { modes.append(.noiseCancellation) }
        modes.append(.off)
        if supportsTransparency { modes.append(.transparency) }
        if supportsAdaptive { modes.append(.adaptive) }

        let eqPresets: [EQPreset]
        switch protocolFamily {
        case .vivoGAIA: eqPresets = EarphoneCatalog.iqooDeepXEQ
        case .opoHeyMelody: eqPresets = EarphoneCatalog.onePlusSoundMasterEQ
        case .nothingRFCOMM: eqPresets = EarphoneCatalog.nothingEQ
        case .sonyMDR: eqPresets = EarphoneCatalog.sonyEQ
        case .samsungBuds: eqPresets = EarphoneCatalog.samsungEQ
        case .soundcore: eqPresets = EarphoneCatalog.soundcoreEQ
        case .appleAACP, .genericBluetooth: eqPresets = []
        }

        let profileID = existingDevice?.profile.isCustomProfile == true
            ? existingDevice!.profile.id
            : "custom-\(trimmedName.lowercased().replacingOccurrences(of: " ", with: "-"))"

        let newProfile = EarphoneProfile(
            id: profileID,
            brand: brand,
            modelName: trimmedName,
            matchKeywords: [keyword.lowercased(), trimmedName.lowercased()],
            formFactor: formFactor,
            protocolFamily: protocolFamily,
            supportedListeningModes: modes,
            supportsANCStrength: supportsANC && supportsANCStrength,
            ancDepthDB: supportsANC ? ancDepthDB : nil,
            hasCallNoiseReduction: true,
            driverSpec: driverSpec,
            supportedCodecs: ["SBC", "AAC"],
            eqPresets: eqPresets,
            supportsSpatialAudio: supportsSpatial,
            spatialAudioName: supportsSpatial ? "3D Spatial Audio" : nil,
            supportsLowLatencyMode: supportsLowLatency,
            lowLatencyMS: supportsLowLatency ? lowLatencyMS : nil,
            lowLatencyLabel: brand == .iqoo ? "Monster Sound Game Mode" : "Low Latency Game Mode",
            supportsInEarDetection: supportsInEar,
            supportsDualDeviceMultipoint: supportsMultipoint,
            supportsFindMyEarphones: true,
            waterResistanceRating: waterRating.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : waterRating,
            isCustomProfile: true
        )

        coordinator.saveCustomProfile(newProfile)
        if existingDevice == nil {
            coordinator.launchPreview(for: newProfile)
        }
    }
}
