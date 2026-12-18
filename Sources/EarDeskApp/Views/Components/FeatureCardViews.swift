import SwiftUI
import EarDeskCore

// MARK: - Reusable Apple Settings Section Card

struct AppleSectionCard<HeaderTrailing: View, Content: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let iconColor: Color
    @ViewBuilder var headerTrailing: () -> HeaderTrailing
    @ViewBuilder var content: () -> Content

    init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        iconColor: Color = .accentColor,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.iconColor = iconColor
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(iconColor.gradient)
                        .frame(width: 26, height: 26)
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
                headerTrailing()
            }

            content()
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 18)
    }
}

// MARK: - Supported Features Capabilities Matrix

struct CapabilitiesMatrixCard: View {
    let profile: EarphoneProfile
    let isProtocolActive: Bool

    @State private var filter: CapabilityFilter = .all

    enum CapabilityFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case supported = "Supported"
        case unsupported = "Unsupported"
        var id: String { rawValue }
    }

    private var allItems: [FeatureCapabilityItem] {
        profile.featureCapabilities(isProtocolActive: isProtocolActive)
    }

    private var supportedCount: Int {
        allItems.filter { $0.status.isAvailable }.count
    }

    private var filteredItems: [FeatureCapabilityItem] {
        switch filter {
        case .all: return allItems
        case .supported: return allItems.filter { $0.status.isAvailable }
        case .unsupported: return allItems.filter { !$0.status.isAvailable }
        }
    }

    var body: some View {
        AppleSectionCard(
            title: "Supported Features",
            subtitle: "\(supportedCount) of \(allItems.count) capabilities • \(profile.capabilityConfidence.rawValue)",
            systemImage: "checkmark.seal.fill",
            iconColor: Color(red: 0.18, green: 0.78, blue: 0.44),
            headerTrailing: {
                Picker("", selection: $filter) {
                    ForEach(CapabilityFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 215)
            }
        ) {
            if profile.capabilityConfidence == .inferred || profile.capabilityConfidence == .unknown {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                    Text(profile.capabilityConfidence.explanation)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Quick visual summary pills for headline specs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if profile.supportsANC {
                        SummaryChip(
                            icon: "waveform.path.ecg",
                            text: profile.ancDepthDB.map { "ANC • \($0) dB" } ?? "ANC",
                            tint: Color(red: 0.04, green: 0.52, blue: 1.0)
                        )
                    }
                    if profile.supportsTransparency {
                        SummaryChip(icon: "person.wave.2", text: "Transparency", tint: Color(red: 0.13, green: 0.72, blue: 0.65))
                    }
                    if profile.supportsAdaptive {
                        SummaryChip(icon: "sparkles", text: "Adaptive", tint: Color(red: 0.45, green: 0.38, blue: 0.96))
                    }
                    if profile.supportsLowLatencyMode {
                        SummaryChip(
                            icon: "gamecontroller.fill",
                            text: profile.lowLatencyMS.map { "\($0) ms Low Latency" } ?? "Game Mode",
                            tint: .orange
                        )
                    }
                    if profile.supportsSpatialAudio {
                        SummaryChip(icon: "dot.radiowaves.left.and.right", text: profile.spatialAudioName ?? "Spatial Audio", tint: .purple)
                    }
                    if let ip = profile.waterResistanceRating {
                        SummaryChip(icon: "drop.fill", text: ip, tint: .cyan)
                    }
                    if profile.supportsDualDeviceMultipoint {
                        SummaryChip(icon: "laptopcomputer.and.iphone", text: "Dual Connection", tint: .indigo)
                    }
                }
                .padding(.vertical, 1)
            }

            Divider().opacity(0.5)

            // Grouped macOS System Settings style list
            VStack(spacing: 0) {
                ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                    CapabilityRow(item: item)
                    if index < filteredItems.count - 1 {
                        Divider()
                            .padding(.leading, 44)
                            .opacity(0.45)
                    }
                }
            }
        }
    }
}

private struct SummaryChip: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.5))
    }
}

private struct CapabilityRow: View {
    let item: FeatureCapabilityItem

    private var iconTint: Color {
        guard item.status.isAvailable else { return .secondary }
        switch item.category {
        case .noiseControl: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .audioSound: return Color(red: 0.69, green: 0.32, blue: 0.87)
        case .smartFeatures: return Color(red: 1.0, green: 0.58, blue: 0.0)
        case .connectivity: return Color(red: 0.13, green: 0.72, blue: 0.65)
        }
    }

    private var badgeColor: Color {
        switch item.status {
        case .liveControllable: return Color(red: 0.18, green: 0.78, blue: 0.44)
        case .supportedHardware: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .macOSSystem: return Color(red: 0.13, green: 0.72, blue: 0.65)
        case .unsupported: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(iconTint.opacity(item.status.isAvailable ? 0.14 : 0.06))
                    .frame(width: 32, height: 32)
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(iconTint.opacity(item.status.isAvailable ? 1.0 : 0.55))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(item.status.isAvailable ? .primary : .secondary)

                    if let metric = item.highlightBadge, item.status.isAvailable {
                        Text(metric)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }

                Text(item.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 10)

            HStack(spacing: 4) {
                Image(systemName: item.status.isAvailable ? "checkmark.circle.fill" : "minus.circle")
                    .font(.system(size: 11, weight: .semibold))
                Text(item.status.rawValue)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(badgeColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(badgeColor.opacity(item.status.isAvailable ? 0.12 : 0.07), in: Capsule())
        }
        .padding(.vertical, 9)
    }
}

// MARK: - Equalizer & Sound Presets Card

struct EqualizerPresetGrid: View {
    let presets: [EQPreset]
    let selectedPresetID: String?
    let onSelect: (EQPreset) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 155, maximum: 240), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(presets) { preset in
                let isSelected = preset.id == selectedPresetID
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        onSelect(preset)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(preset.name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.85))
                                .lineLimit(1)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }

                        // Mini 5-band acoustic curve bars
                        HStack(alignment: .bottom, spacing: 4) {
                            ForEach(Array(preset.bands.enumerated()), id: \.offset) { _, val in
                                let normalized = max(0.18, min(1.0, (val + 6.0) / 12.0))
                                Capsule(style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.24))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: CGFloat(normalized) * 20)
                            }
                        }
                        .frame(height: 22, alignment: .bottom)

                        Text(preset.subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.06),
                                lineWidth: isSelected ? 1.25 : 0.75
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Find My Earphones Directional Sound Card

struct FindMyEarphoneBar: View {
    let activeChannel: FindMyEarphonePlayer.Channel?
    let isConnected: Bool
    let onToggle: (FindMyEarphonePlayer.Channel) -> Void
    let onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Play Locator Tone (Mac Audio)")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Plays a stereo Left/Right chime through your Mac's active audio output while earphones are connected.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if activeChannel != nil {
                    Button("Stop", role: .destructive, action: onStop)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }

            HStack(spacing: 8) {
                ForEach(FindMyEarphonePlayer.Channel.allCases) { channel in
                    let isPlaying = activeChannel == channel
                    Button {
                        onToggle(channel)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isPlaying ? "speaker.wave.3.fill" : icon(for: channel))
                                .font(.system(size: 12, weight: .semibold))
                                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                            Text(isPlaying ? "Playing \(channel.rawValue)" : "Tone \(channel.rawValue)")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(isPlaying ? .white : .primary)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isPlaying ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(isConnected
                 ? "Note: Routes locally over macOS stereo output (does not trigger an offline Find My network ping)."
                 : "Connect your earphones and set them as your Mac's audio output to hear the directional tone.")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
        }
    }

    private func icon(for channel: FindMyEarphonePlayer.Channel) -> String {
        switch channel {
        case .left: return "airpodpro.left"
        case .both: return "bell.and.waves.left.and.right"
        case .right: return "airpodpro.right"
        }
    }
}
