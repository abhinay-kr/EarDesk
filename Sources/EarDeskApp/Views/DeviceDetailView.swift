import SwiftUI
import EarDeskCore

/// Apple macOS 26 Liquid Glass main page showing only essential, core earphone features
/// floating over a subtle reactive optical light backdrop.
struct DeviceDetailView: View {
    @Bindable var coordinator: EarphoneCoordinator
    let device: DiscoveredEarphone

    let onOpenMoreInfo: () -> Void
    let onOpenInspector: () -> Void
    let onEditCustomProfile: () -> Void

    var body: some View {
        ZStack {
            // Zero-GeometryReader adaptive backdrop (zero lag during sidebar toggle!)
            EarDeskBackdrop(
                listeningMode: device.activeListeningMode,
                isConnected: device.connectionState.isConnected
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    liquidHeroHeader
                    noiseControlSection
                    coreControlsSection
                    supportedFeaturesSection
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 16)
                .frame(maxWidth: 740)
                .frame(maxWidth: .infinity)
            }
            .liquidScrollEdgeFade()
        }
    }

    // MARK: - 1. Liquid Glass Hero Header

    private var liquidHeroHeader: some View {
        HStack(alignment: .center, spacing: 20) {
            EarphoneArtworkView(
                formFactor: device.profile.formFactor,
                listeningMode: device.activeListeningMode,
                isConnected: device.connectionState.isConnected,
                size: 108
            )

            VStack(alignment: .leading, spacing: 7) {
                Text(device.deviceName)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(connectionDotColor)
                            .frame(width: 7, height: 7)
                            .shadow(color: connectionDotColor.opacity(0.6), radius: 3)
                        Text(conciseStatusText)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.85))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .liquidGlassPill(tint: connectionDotColor.opacity(0.16), interactive: false, clear: true)

                    Text(device.profile.brand.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    if device.profile.capabilityConfidence == .inferred || device.profile.capabilityConfidence == .unknown {
                        Button(device.profile.capabilityConfidence.shortLabel) {
                            onEditCustomProfile()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                        .help(device.profile.capabilityConfidence.explanation)
                    }
                }

                HStack(spacing: 8) {
                    if device.isPreviewDevice {
                        Button("Close Preview") {
                            coordinator.removePreviewDevice(id: device.id)
                        }
                        .liquidGlassButtonStyle()
                        .controlSize(.small)
                    } else if device.connectionState.isConnected {
                        Button("Disconnect") {
                            coordinator.disconnect(deviceID: device.id)
                        }
                        .liquidGlassButtonStyle()
                        .controlSize(.small)
                    } else if device.connectionState == .connecting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button("Connect") {
                            coordinator.connect(deviceID: device.id)
                        }
                        .liquidGlassButtonStyle(prominent: true)
                        .controlSize(.small)
                    }

                    if let audio = device.audioTelemetry, !audio.isDefaultOutput, !device.isPreviewDevice {
                        Button("Use as Mac Output") {
                            coordinator.setAsDefaultAudioOutput(deviceID: device.id)
                        }
                        .liquidGlassButtonStyle()
                        .controlSize(.small)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 12)

            BatteryStripView(
                battery: device.battery,
                formFactor: device.profile.formFactor,
                compact: true
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .liquidGlassCard(cornerRadius: 18, clear: true)
        }
        .padding(.vertical, 2)
    }

    // MARK: - 2. Noise Control Liquid Glass Lens Card

    private var noiseControlSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("Noise Control")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .opacity(device.activeListeningMode == .noiseCancellation ? 1.0 : 0.0)
                    .allowsHitTesting(device.activeListeningMode == .noiseCancellation)
                    .animation(.easeInOut(duration: 0.20), value: device.activeListeningMode)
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
        .liquidGlassCard(
            cornerRadius: 22,
            tint: device.connectionState.isConnected ? device.activeListeningMode.liquidPrimaryTint.opacity(0.06) : nil
        )
    }

    // MARK: - 3. Core Controls Liquid Glass Card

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
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(audio.isMuted ? Color.red : Color.secondary)
                                .frame(width: 26, height: 26)
                                .background(Color.primary.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Text("Volume")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 68, alignment: .leading)

                        Slider(
                            value: Binding(
                                get: { Double(audio.volume) },
                                set: { coordinator.setVolume(Float($0), for: device.id) }
                            ),
                            in: 0...1
                        )
                        .tint(device.activeListeningMode.liquidPrimaryTint)

                        Text("\(Int(round(audio.volume * 100)))%")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }

                // Sound Effect / EQ Preset row
                if !device.profile.eqPresets.isEmpty {
                    if needsDivider { Divider().padding(.leading, 54).opacity(0.32) }
                    let _ = { needsDivider = true }()
                    HStack(spacing: 12) {
                        Image(systemName: "slider.vertical.3")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.purple)
                            .frame(width: 26, height: 26)
                            .background(Color.purple.opacity(0.16), in: Circle())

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
                        .frame(maxWidth: 195)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                }

                // Game Mode toggle (only when driver exposes a direct Bluetooth toggle)
                if supportsDirectGameModeToggle {
                    if needsDivider { Divider().padding(.leading, 54).opacity(0.32) }
                    let _ = { needsDivider = true }()
                    LiquidToggleRow(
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

                // 3D Panoramic / Spatial Audio toggle
                if device.profile.supportsSpatialAudio {
                    if needsDivider { Divider().padding(.leading, 54).opacity(0.32) }
                    let _ = { needsDivider = true }()
                    LiquidToggleRow(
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
                    if needsDivider { Divider().padding(.leading, 54).opacity(0.32) }
                    LiquidToggleRow(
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
            .liquidGlassCard(cornerRadius: 22)
        }
    }

    // MARK: - 4. Liquid Glass Supported Features Grid

    private var supportedFeaturesSection: some View {
        let supportedChips = buildCoreFeatureChips()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Supported Features")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                Button {
                    onOpenMoreInfo()
                } label: {
                    HStack(spacing: 4) {
                        Text("All Specs & Tools")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }

            // Fixed 3-column grid prevents column-count snapping/jitter when the sidebar opens or closes!
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 3), spacing: 9) {
                ForEach(supportedChips, id: \.title) { chip in
                    LiquidFeatureTile(
                        icon: chip.icon,
                        title: chip.title,
                        subtitle: chip.subtitle,
                        tint: chip.tint
                    )
                }
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 22)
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
                tint: Color(red: 0.08, green: 0.52, blue: 1.0)
            ))
        }
        if p.supportsTransparency {
            chips.append(FeatureChipInfo(
                icon: "person.wave.2",
                title: "Transparency Mode",
                subtitle: "Ambient pass-through",
                tint: Color(red: 0.12, green: 0.76, blue: 0.72)
            ))
        }
        if p.supportsAdaptive {
            chips.append(FeatureChipInfo(
                icon: "sparkles",
                title: "Adaptive Audio",
                subtitle: "Auto environment blend",
                tint: Color(red: 0.48, green: 0.40, blue: 0.98)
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
        case .connectedProtocolActive: return Color(red: 0.18, green: 0.84, blue: 0.46)
        case .connectedAudioOnly: return Color(red: 0.08, green: 0.52, blue: 1.0)
        case .previewMode: return .orange
        case .connecting: return .yellow
        case .disconnected: return .secondary
        }
    }

    private var conciseStatusText: String {
        switch device.connectionState {
        case .connectedProtocolActive, .connectedAudioOnly: return "Connected"
        case .previewMode: return "Preview"
        case .connecting: return "Connecting…"
        case .disconnected: return "Not Connected"
        }
    }
}

private struct LiquidToggleRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let badge: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.16), in: Circle())

            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.07), in: Capsule())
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

private struct LiquidFeatureTile: View {
    let icon: String
    let title: String
    let subtitle: String?
    let tint: Color

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(isHovered ? 0.065 : 0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.10), lineWidth: 0.75)
        )
        .scaleEffect(isHovered ? 1.015 : 1.0)
        .onHover { hovering in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                isHovered = hovering
            }
        }
    }
}
