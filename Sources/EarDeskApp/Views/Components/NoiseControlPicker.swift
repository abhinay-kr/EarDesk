import SwiftUI
import EarDeskCore

/// Apple Liquid Glass Noise Control switcher.
/// Uses a clean translucent specular glass sliding lens rendered strictly behind the mode buttons
/// (avoiding nested `.glassEffect` z-occlusion on macOS 26) so every icon and label stays 100% crisp
/// while sliding with fluid, zero-jitter GPU momentum.
struct NoiseControlPicker: View {
    let supportedModes: [ListeningMode]
    let activeMode: ListeningMode
    let ancDepthDB: Int?
    let isInteractive: Bool
    var compact: Bool = false

    let onSelectMode: (ListeningMode) -> Void

    @State private var hoveredMode: ListeningMode?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.earDeskAppearanceStyle) private var appearanceStyle

    private var selectedIndex: Int {
        supportedModes.firstIndex(of: activeMode) ?? 0
    }

    private var trackHeight: CGFloat { compact ? 64 : 82 }
    private var trackCornerRadius: CGFloat { compact ? 15 : 18 }
    private var pillCornerRadius: CGFloat { compact ? 12 : 14 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : 10) {
            if supportedModes.count <= 1 {
                HStack(spacing: 10) {
                    Image(systemName: "ear.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Color.primary.opacity(0.08), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Passive Isolation Only")
                            .font(.system(size: 13, weight: .semibold))
                        Text("This earphone does not include Active Noise Cancellation or Transparency mode.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                GeometryReader { geo in
                    let padding: CGFloat = 5
                    let count = max(1, supportedModes.count)
                    let innerWidth = max(0, geo.size.width - padding * 2)
                    let segmentWidth = innerWidth / CGFloat(count)
                    let pillOffsetX = padding + CGFloat(selectedIndex) * segmentWidth
                    let lensShape = RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)

                    ZStack(alignment: .leading) {
                        // Layer 0: Recessed translucent outer glass track
                        RoundedRectangle(cornerRadius: trackCornerRadius, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.055))
                            .overlay(
                                RoundedRectangle(cornerRadius: trackCornerRadius, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [
                                                Color.white.opacity(colorScheme == .dark ? 0.14 : 0.45),
                                                Color.white.opacity(colorScheme == .dark ? 0.05 : 0.14)
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.75
                                    )
                            )
                            .zIndex(0)

                        // Layer 1: Adaptive sliding lens (Liquid Glass specular lens vs Classic elevated capsule)
                        Group {
                            if appearanceStyle == .liquidGlass {
                                lensShape
                                    .fill(.ultraThinMaterial)
                                    .overlay(
                                        lensShape.fill(
                                            LinearGradient(
                                                colors: [
                                                    activeMode.liquidPrimaryTint.opacity(colorScheme == .dark ? 0.34 : 0.22),
                                                    activeMode.liquidSecondaryTint.opacity(colorScheme == .dark ? 0.18 : 0.10)
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                    )
                                    .overlay(
                                        lensShape.fill(
                                            LinearGradient(
                                                colors: [
                                                    Color.white.opacity(colorScheme == .dark ? 0.22 : 0.55),
                                                    Color.white.opacity(0.03),
                                                    Color.clear
                                                ],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                    )
                                    .overlay(
                                        SpecularGlassRim(shape: lensShape, tint: activeMode.liquidPrimaryTint)
                                    )
                                    .shadow(
                                        color: activeMode.liquidPrimaryTint.opacity(colorScheme == .dark ? 0.28 : 0.18),
                                        radius: 10,
                                        x: 0,
                                        y: 3
                                    )
                            } else {
                                lensShape
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .overlay(
                                        lensShape.strokeBorder(activeMode.liquidPrimaryTint.opacity(0.32), lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(0.10), radius: 5, x: 0, y: 2)
                            }
                        }
                        .frame(width: max(0, segmentWidth), height: max(0, geo.size.height - padding * 2))
                        .offset(x: pillOffsetX)
                        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: selectedIndex)
                        .animation(.easeInOut(duration: 0.20), value: activeMode)
                        .allowsHitTesting(false)
                        .zIndex(1)

                        // Layer 2: Crisp mode icons & labels always on top
                        HStack(spacing: 0) {
                            ForEach(supportedModes) { mode in
                                let isSelected = (activeMode == mode)
                                let isHovered = (hoveredMode == mode) && !isSelected

                                Button {
                                    onSelectMode(mode)
                                } label: {
                                    VStack(spacing: compact ? 4 : 6) {
                                        ZStack {
                                            Circle()
                                                .fill(
                                                    isSelected
                                                        ? AnyShapeStyle(
                                                            LinearGradient(
                                                                colors: [mode.liquidPrimaryTint, mode.liquidSecondaryTint],
                                                                startPoint: .topLeading,
                                                                endPoint: .bottomTrailing
                                                            )
                                                        )
                                                        : AnyShapeStyle(Color.primary.opacity(isHovered ? 0.14 : 0.08))
                                                )
                                                .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
                                                .shadow(
                                                    color: isSelected ? mode.liquidPrimaryTint.opacity(0.45) : .clear,
                                                    radius: 6,
                                                    x: 0,
                                                    y: 2
                                                )

                                            Image(systemName: mode.sfSymbol)
                                                .font(.system(size: compact ? 12.5 : 15, weight: .semibold))
                                                .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(isHovered ? 0.94 : 0.76))
                                                .symbolEffect(.bounce.up, value: isSelected)
                                        }
                                        .scaleEffect(isSelected ? 1.04 : (isHovered ? 1.02 : 1.0))

                                        Text(compact ? mode.shortName : mode.displayName)
                                            .font(.system(size: compact ? 10.5 : 12, weight: .medium))
                                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: segmentWidth, height: geo.size.height)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .onHover { hovering in
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        hoveredMode = hovering ? mode : (hoveredMode == mode ? nil : hoveredMode)
                                    }
                                }
                                .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isSelected)
                            }
                        }
                        .padding(.horizontal, padding)
                        .zIndex(2)
                    }
                }
                .frame(height: trackHeight)

                // Strictly fixed single-line caption — never shifts layout height
                if !compact {
                    Text(singleLineCaption)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 17)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.20), value: activeMode)
                }
            }
        }
        .opacity(isInteractive ? 1.0 : 0.85)
    }

    private var singleLineCaption: String {
        switch activeMode {
        case .noiseCancellation:
            if let db = ancDepthDB {
                return "Actively cancels external ambient noise — rated up to \(db) dB."
            }
            return "Actively cancels surrounding ambient noise for focused listening."
        case .off:
            return "Standard passive acoustic seal with active noise processing off."
        case .transparency:
            return "Lets outside voices and ambient sound pass through naturally."
        case .adaptive:
            return "Dynamically blends noise cancellation and transparency."
        }
    }
}
