import SwiftUI
import EarDeskCore

/// Apple macOS 26 Liquid Glass Noise Control switcher.
/// Combines a recessed clear-glass track with a real refractive Liquid Glass sliding lens
/// using GPU-accelerated geometric offset so shifting ANC / Off / Transparency feels fluid with zero jitter.
struct NoiseControlPicker: View {
    let supportedModes: [ListeningMode]
    let activeMode: ListeningMode
    let ancDepthDB: Int?
    let isInteractive: Bool
    var compact: Bool = false

    let onSelectMode: (ListeningMode) -> Void

    @State private var hoveredMode: ListeningMode?

    private var selectedIndex: Int {
        supportedModes.firstIndex(of: activeMode) ?? 0
    }

    private var trackHeight: CGFloat { compact ? 66 : 86 }
    private var trackCornerRadius: CGFloat { compact ? 16 : 20 }
    private var pillCornerRadius: CGFloat { compact ? 13 : 16 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : 11) {
            if supportedModes.count <= 1 {
                HStack(spacing: 10) {
                    Image(systemName: "ear.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .liquidGlassCircle(clear: true)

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
                .liquidGlassCard(cornerRadius: 14, clear: true)
            } else {
                LiquidGlassGroup(spacing: 4) {
                    GeometryReader { geo in
                        let padding: CGFloat = 5
                        let count = max(1, supportedModes.count)
                        let innerWidth = max(0, geo.size.width - padding * 2)
                        let segmentWidth = innerWidth / CGFloat(count)
                        let pillOffsetX = padding + CGFloat(selectedIndex) * segmentWidth

                        ZStack(alignment: .leading) {
                            // Recessed clear glass outer track
                            RoundedRectangle(cornerRadius: trackCornerRadius, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: trackCornerRadius, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                                )

                            // Liquid Glass sliding selection lens (smooth critically-damped fluid momentum, zero jump)
                            RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                                .fill(Color.clear)
                                .frame(width: max(0, segmentWidth), height: max(0, geo.size.height - padding * 2))
                                .liquidGlassCard(
                                    cornerRadius: pillCornerRadius,
                                    tint: activeMode.liquidPrimaryTint.opacity(0.24),
                                    interactive: true
                                )
                                .overlay(
                                    // Subtle inner specular sheen across top of active lens
                                    RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [
                                                    Color.white.opacity(0.20),
                                                    Color.white.opacity(0.02),
                                                    Color.clear
                                                ],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .allowsHitTesting(false)
                                )
                                .offset(x: pillOffsetX)
                                .animation(.spring(response: 0.34, dampingFraction: 0.86), value: selectedIndex)
                                .animation(.easeInOut(duration: 0.24), value: activeMode)

                            // Interactive mode segments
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
                                                            : AnyShapeStyle(Color.primary.opacity(isHovered ? 0.13 : 0.08))
                                                    )
                                                    .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                                                    .shadow(
                                                        color: isSelected ? mode.liquidPrimaryTint.opacity(0.38) : .clear,
                                                        radius: 8,
                                                        x: 0,
                                                        y: 3
                                                    )

                                                Image(systemName: mode.sfSymbol)
                                                    .font(.system(size: compact ? 13 : 15.5, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(isHovered ? 0.92 : 0.74))
                                                    .symbolEffect(.bounce.up, value: isSelected)
                                            }
                                            .scaleEffect(isSelected ? 1.03 : (isHovered ? 1.02 : 1.0))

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
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            hoveredMode = hovering ? mode : (hoveredMode == mode ? nil : hoveredMode)
                                        }
                                    }
                                    .animation(.spring(response: 0.30, dampingFraction: 0.82), value: isSelected)
                                }
                            }
                            .padding(.horizontal, padding)
                        }
                    }
                    .frame(height: trackHeight)
                }

                // Strictly fixed single-line caption — never shifts layout height
                if !compact {
                    Text(singleLineCaption)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 17)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.22), value: activeMode)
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
