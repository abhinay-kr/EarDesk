import SwiftUI
import EarDeskCore

/// Serene, Apple System Settings-inspired main page showing only essential, core earphone features:
/// 1. Clean Hero Header (Artwork, Name, Status, Battery Rings)
/// 2. Noise Control (ANC / Off / Transparency / Adaptive) — silky smooth, fixed layout height
/// 3. Essential Controls (Volume, EQ Preset Picker, Core Toggles)
/// 4. At-a-Glance Supported Features Strip + "All Specs & Tools" sheet for deep info.
struct DeviceDetailView: View {
    @Bindable var coordinator: EarphoneCoordinator
    let device: DiscoveredEarphone

    let onOpenMoreInfo: () -> Void
    let onOpenInspector: () -> Void
    let onEditCustomProfile: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cleanHeroHeader
                noiseControlSection
                coreControlsSection
                supportedFeaturesStrip
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - 1. Clean Airy Hero Header

    private var cleanHeroHeader: some View {
        HStack(alignment: .center, spacing: 20) {
            EarphoneArtworkView(
                formFactor: device.profile.formFactor,
                listeningMode: device.activeListeningMode,
                isConnected: device.connectionState.isConnected,
                size: 102
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(device.deviceName)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(connectionDotColor)
                            .frame(width: 7, height: 7)
                        Text(conciseStatusText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    Text("•")
                        .foregroundStyle(.quaternary)

                    Text(device.profile.brand.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    if device.isPreviewDevice {
                        Button("Close Preview") {
                            coordinator.removePreviewDevice(id: device.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if device.connectionState.isConnected {
                        Button("Disconnect") {
                            coordinator.disconnect(deviceID: device.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if device.connectionState == .connecting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button("Connect") {
                            coordinator.connect(deviceID: device.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    if let audio = device.audioTelemetry, !audio.isDefaultOutput, !device.isPreviewDevice {
                        Button("Use as Audio Output") {
                            coordinator.setAsDefaultAudioOutput(deviceID: device.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 12)

            // Compact Battery Rings (when available or paired TWS)
            BatteryStripView(
                battery: device.battery,
                formFactor: device.profile.formFactor,
                compact: true
            )
        }
        .padding(.vertical, 4)
    }

    // MARK: - 2. Noise Control (Centerpiece — Zero Layout Jump!)

    private var noiseControlSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("Noise Control")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                // Compact ANC Depth Menu tucked into header — keeps card height 100% constant (zero jitter!)
                if device.profile.supportsANCStrength {
                    Menu {
                        ForEach(ANCStrength.allCases) { level in
                            Button {
                                coordinator.setANCStrength(level, for: device.id)
                            } label: {
                                if device.activeANCStrength == level {
                                    Label(level.displayName, systemImage: "checkmark")
                                } else {
                                    Text(level.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Depth: \(device.activeANCStrength.displayName)")
                                .font(.system(size: 11.5, weight: .medium))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .opacity(device.activeListeningMode == .noiseCancellation ? 1.0 : 0.0)
                    .allowsHitTesting(device.activeListeningMode == .noiseCancellation)
                    .animation(.easeInOut(duration: 0.18), value: device.activeListeningMode)
                }
            }

            NoiseControlPicker(
                supportedModes: device.profile.supportedListeningModes,
                activeMode: device.activeListeningMode,
                ancDepthDB: device.profile.ancDepthDB,
                isInteractive: device.connectionState.isConnected || device.isPreviewDevice,
                onSelectMode: { mode in
                    coordinator.setListeningMode(mode, for: device.id)
                }
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    // MARK: - 3. Core Controls (Volume, EQ, Essential Smart Toggles)

    private var supportsDirectGameModeToggle: Bool {
        device.profile.supportsLowLatencyMode &&
            EarphoneDriverRegistry.driver(for: device.profile.protocolFamily).supportsDirectLowLatencyControl
    }

    private var hasAnyCoreControls: Bool {
        device.audioTelemetry != nil
            || !device.profile.eqPresets.isEmpty
            || supportsDirectGameModeToggle
            || device.profile.supportsSpatialAudio
            || device.profile.supportsInEarDetection
    }

    @ViewBuilder
    private var coreControlsSection: some View {
        if hasAnyCoreControls {
            VStack(alignment: .leading, spacing: 0) {
                var needsDivider = false

                // Volume row (live CoreAudio)
                if let audio = device.audioTelemetry {
                    let _ = { needsDivider = true }()
                    HStack(spacing: 12) {
                        Button {
                            coordinator.toggleMute(for: device.id)
                        } label: {
                            Image(systemName: audio.isMuted || audio.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(audio.isMuted ? Color.red : Color.secondary)
                                .frame(width: 24)
                        }
                        .buttonStyle(.plain)

                        Text("Volume")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 72, alignment: .leading)

                        Slider(
                            value: Binding(
                                get: { Double(audio.volume) },
                                set: { coordinator.setVolume(Float($0), for: device.id) }
                            ),
                            in: 0...1
                        )

                        Text("\(Int(round(audio.volume * 100)))%")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }

                // Sound Effect / EQ Preset row (clean macOS Settings Picker)
                if !device.profile.eqPresets.isEmpty {
                    if needsDivider { Divider().padding(.leading, 52).opacity(0.45) }
                    let _ = { needsDivider = true }()
                    HStack(spacing: 12) {
                        Image(systemName: "slider.vertical.3")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.purple)
                            .frame(width: 24)

                        Text("Sound Effect")
                            .font(.system(size: 13, weight: .medium))

                        Spacer()

                        Picker(
                            "",
                            selection: Binding(
                                get: { device.activeEQPresetID ?? device.profile.eqPresets.first?.id ?? "" },
                                set: { newID in
                                    if let preset = device.profile.eqPresets.first(where: { $0.id == newID }) {
                                        coordinator.setEQPreset(preset, for: device.id)
                                    }
                                }
                            )
                        ) {
                            ForEach(device.profile.eqPresets) { preset in
                                Text(preset.name).tag(preset.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 200)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                }

                // Game Mode / Low Latency toggle (shown only when driver exposes a direct Bluetooth command)
                if supportsDirectGameModeToggle {
                    if needsDivider { Divider().padding(.leading, 52).opacity(0.45) }
                    let _ = { needsDivider = true }()
                    CompactToggleRow(
                        symbol: "gamecontroller.fill",
                        tint: .orange,
                        title: device.profile.lowLatencyLabel,
                        badge: device.profile.lowLatencyMS.map { "\($0) ms" },
                        isOn: Binding(
                            get: { device.isLowLatencyEnabled },
                            set: { coordinator.setLowLatency($0, for: device.id) }
                        )
                    )
                }

                // Spatial / 3D Audio toggle
                if device.profile.supportsSpatialAudio {
                    if needsDivider { Divider().padding(.leading, 52).opacity(0.45) }
                    let _ = { needsDivider = true }()
                    CompactToggleRow(
                        symbol: "dot.radiowaves.left.and.right",
                        tint: .indigo,
                        title: device.profile.spatialAudioName ?? "Spatial Audio",
                        badge: nil,
                        isOn: Binding(
                            get: { device.isSpatialAudioEnabled },
                            set: { coordinator.setSpatialAudio($0, for: device.id) }
                        )
                    )
                }

                // In-Ear Wearing Detection toggle
                if device.profile.supportsInEarDetection {
                    if needsDivider { Divider().padding(.leading, 52).opacity(0.45) }
                    CompactToggleRow(
                        symbol: "ear.badge.waveform",
                        tint: .blue,
                        title: "In-Ear Detection",
                        badge: nil,
                        isOn: Binding(
                            get: { device.isInEarDetectionEnabled },
                            set: { coordinator.setInEarDetection($0, for: device.id) }
                        )
                    )
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.88))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
    }

    // MARK: - 4. Concise At-a-Glance Supported Features Strip

    private var supportedFeaturesStrip: some View {
        let supportedChips = buildCoreFeatureChips()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Supported Features")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                Button {
                    onOpenMoreInfo()
                } label: {
                    HStack(spacing: 3) {
                        Text("All Specs & Tools")
                            .font(.system(size: 12, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }

            // Clean 3-column adaptive grid of ONLY the features this earphone actually supports
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165, maximum: 260), spacing: 8)], spacing: 8) {
                ForEach(supportedChips, id: \.title) { chip in
                    HStack(spacing: 8) {
                        Image(systemName: chip.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(chip.tint)
                            .frame(width: 22, height: 22)
                            .background(chip.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(chip.title)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            if let subtitle = chip.subtitle {
                                Text(subtitle)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    // MARK: - Helpers

    private struct FeatureChipInfo {
        let icon: String
        let title: String
        let subtitle: String?
        let tint: Color
    }

    private func buildCoreFeatureChips() -> [FeatureChipInfo] {
        var chips: [FeatureChipInfo] = []
        let p = device.profile

        if p.supportsANC {
            chips.append(FeatureChipInfo(
                icon: "waveform.path.ecg",
                title: "Active Noise Cancellation",
                subtitle: p.ancDepthDB.map { "Up to \($0) dB" } ?? "Supported",
                tint: Color(red: 0.04, green: 0.52, blue: 1.0)
            ))
        }
        if p.supportsTransparency {
            chips.append(FeatureChipInfo(
                icon: "person.wave.2",
                title: "Transparency Mode",
                subtitle: "Ambient pass-through",
                tint: Color(red: 0.13, green: 0.72, blue: 0.65)
            ))
        }
        if p.supportsAdaptive {
            chips.append(FeatureChipInfo(
                icon: "sparkles",
                title: "Adaptive Audio",
                subtitle: "Auto environment blend",
                tint: Color(red: 0.45, green: 0.38, blue: 0.96)
            ))
        }
        if p.supportsLowLatencyMode {
            chips.append(FeatureChipInfo(
                icon: "gamecontroller.fill",
                title: "Low Latency Mode",
                subtitle: p.lowLatencyMS.map { "\($0) ms Gaming" } ?? "Gaming sync",
                tint: .orange
            ))
        }
        if !p.eqPresets.isEmpty {
            chips.append(FeatureChipInfo(
                icon: "slider.vertical.3",
                title: "Equalizer Presets",
                subtitle: "\(p.eqPresets.count) Sound profiles",
                tint: .purple
            ))
        }
        if p.supportsSpatialAudio {
            chips.append(FeatureChipInfo(
                icon: "dot.radiowaves.left.and.right",
                title: p.spatialAudioName ?? "Spatial Audio",
                subtitle: "3D Soundstage",
                tint: .indigo
            ))
        }
        if p.supportsInEarDetection {
            chips.append(FeatureChipInfo(
                icon: "ear.badge.waveform",
                title: "In-Ear Detection",
                subtitle: "Auto play / pause",
                tint: .blue
            ))
        }
        if p.supportsDualDeviceMultipoint {
            chips.append(FeatureChipInfo(
                icon: "laptopcomputer.and.iphone",
                title: "Dual Connection",
                subtitle: "Multipoint switching",
                tint: .teal
            ))
        }
        if let ip = p.waterResistanceRating {
            chips.append(FeatureChipInfo(
                icon: "drop.fill",
                title: "Water Resistance",
                subtitle: "\(ip) Rated",
                tint: .cyan
            ))
        }
        if chips.isEmpty {
            chips.append(FeatureChipInfo(
                icon: "hifispeaker",
                title: "Bluetooth Audio",
                subtitle: p.supportedCodecs.joined(separator: " • "),
                tint: .blue
            ))
        }

        return chips
    }

    private var connectionDotColor: Color {
        switch device.connectionState {
        case .connectedProtocolActive: return Color(red: 0.18, green: 0.80, blue: 0.44)
        case .connectedAudioOnly: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .previewMode: return .orange
        case .connecting: return .yellow
        case .disconnected: return .secondary
        }
    }

    private var conciseStatusText: String {
        switch device.connectionState {
        case .connectedProtocolActive: return "Connected"
        case .connectedAudioOnly: return "Connected"
        case .previewMode: return "Interactive Preview"
        case .connecting: return "Connecting…"
        case .disconnected: return "Not Connected"
        }
    }
}

private struct CompactToggleRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let badge: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 24)

            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
