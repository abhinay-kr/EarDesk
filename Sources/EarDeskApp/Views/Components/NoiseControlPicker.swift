import SwiftUI
import EarDeskCore

/// Ultra-smooth Apple Control Center Noise Control picker.
/// Uses a GPU-accelerated geometric sliding indicator with fixed layout height
/// so switching between Noise Cancellation, Off, and Transparency has zero vertical or horizontal jitter.
struct NoiseControlPicker: View {
    let supportedModes: [ListeningMode]
    let activeMode: ListeningMode
    let ancDepthDB: Int?
    let isInteractive: Bool
    var compact: Bool = false

    let onSelectMode: (ListeningMode) -> Void

    private var selectedIndex: Int {
        supportedModes.firstIndex(of: activeMode) ?? 0
    }

    private var trackHeight: CGFloat { compact ? 64 : 82 }
    private var trackCornerRadius: CGFloat { compact ? 13 : 15 }
    private var pillCornerRadius: CGFloat { compact ? 10 : 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : 10) {
            if supportedModes.count <= 1 {
                HStack(spacing: 10) {
                    Image(systemName: "ear.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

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
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                // Fixed-height geometric sliding capsule — ZERO layout reflow on mode switches
                GeometryReader { geo in
                    let padding: CGFloat = 4
                    let count = max(1, supportedModes.count)
                    let innerWidth = max(0, geo.size.width - padding * 2)
                    let segmentWidth = innerWidth / CGFloat(count)
                    let pillOffsetX = padding + CGFloat(selectedIndex) * segmentWidth

                    ZStack(alignment: .leading) {
                        // Track background
                        RoundedRectangle(cornerRadius: trackCornerRadius, style: .continuous)
                            .fill(Color.primary.opacity(0.055))

                        // Sliding selection pill (pure GPU offset animation, zero bounce/jitter)
                        RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                                    .strokeBorder(accentColor(for: activeMode).opacity(0.32), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.09), radius: 5, x: 0, y: 2)
                            .frame(width: max(0, segmentWidth), height: max(0, geo.size.height - padding * 2))
                            .offset(x: pillOffsetX)
                            .animation(.snappy(duration: 0.24, extraBounce: 0.0), value: selectedIndex)
                            .animation(.easeInOut(duration: 0.20), value: activeMode)

                        // Interactive buttons layered cleanly on top
                        HStack(spacing: 0) {
                            ForEach(supportedModes) { mode in
                                let isSelected = (activeMode == mode)
                                Button {
                                    onSelectMode(mode)
                                } label: {
                                    VStack(spacing: compact ? 4 : 6) {
                                        ZStack {
                                            Circle()
                                                .fill(isSelected ? accentColor(for: mode) : Color.primary.opacity(0.08))
                                                .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)

                                            Image(systemName: mode.sfSymbol)
                                                .font(.system(size: compact ? 12.5 : 15, weight: .semibold))
                                                .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.78))
                                        }

                                        // Constant font weight prevents subpixel width jitter during transitions
                                        Text(compact ? mode.shortName : mode.displayName)
                                            .font(.system(size: compact ? 10.5 : 12, weight: .medium))
                                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: segmentWidth, height: geo.size.height)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .animation(.easeInOut(duration: 0.20), value: isSelected)
                            }
                        }
                        .padding(.horizontal, padding)
                    }
                }
                .frame(height: trackHeight)

                // Strictly fixed single-line caption — never changes height
                if !compact {
                    Text(singleLineCaption)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 17)
                        .animation(.easeInOut(duration: 0.18), value: activeMode)
                }
            }
        }
        .opacity(isInteractive ? 1.0 : 0.85)
    }

    private var singleLineCaption: String {
        switch activeMode {
        case .noiseCancellation:
            if let db = ancDepthDB {
                return "Blocks external ambient sound — rated up to \(db) dB."
            }
            return "Blocks surrounding ambient noise for focused listening."
        case .off:
            return "Standard passive seal with active noise processing turned off."
        case .transparency:
            return "Lets outside voices and ambient sound pass through naturally."
        case .adaptive:
            return "Dynamically blends noise cancellation and transparency."
        }
    }

    private func accentColor(for mode: ListeningMode) -> Color {
        switch mode {
        case .noiseCancellation: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .transparency: return Color(red: 0.13, green: 0.72, blue: 0.65)
        case .adaptive: return Color(red: 0.45, green: 0.38, blue: 0.96)
        case .off: return Color(nsColor: .systemGray)
        }
    }
}
