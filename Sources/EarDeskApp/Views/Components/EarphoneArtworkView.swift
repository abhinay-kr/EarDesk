import SwiftUI
import EarDeskCore

/// Bespoke Apple-inspired vector artwork for different earphone form factors.
/// Ambient rings remain mounted at all times and crossfade cleanly to prevent animation pops.
struct EarphoneArtworkView: View {
    let formFactor: DeviceFormFactor
    let listeningMode: ListeningMode
    let isConnected: Bool
    var size: CGFloat = 104

    private var modeTint: Color {
        guard isConnected else { return .secondary }
        switch listeningMode {
        case .noiseCancellation: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .transparency: return Color(red: 0.13, green: 0.72, blue: 0.65)
        case .adaptive: return Color(red: 0.45, green: 0.38, blue: 0.96)
        case .off: return Color.secondary
        }
    }

    private var showActiveAura: Bool {
        isConnected && listeningMode != .off
    }

    var body: some View {
        ZStack {
            // Smooth ambient radial halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            modeTint.opacity(isConnected ? 0.22 : 0.07),
                            modeTint.opacity(0.0)
                        ],
                        center: .center,
                        startRadius: size * 0.12,
                        endRadius: size * 0.56
                    )
                )
                .frame(width: size * 1.12, height: size * 1.12)

            // Permanent calm concentric acoustic rings (smooth opacity crossfade, zero snap/jitter)
            Circle()
                .strokeBorder(modeTint.opacity(0.24), lineWidth: 1.0)
                .frame(width: size * 0.92, height: size * 0.92)
                .opacity(showActiveAura ? 1.0 : 0.0)

            Circle()
                .strokeBorder(modeTint.opacity(0.12), lineWidth: 1.0)
                .frame(width: size * 1.04, height: size * 1.04)
                .opacity(showActiveAura ? 1.0 : 0.0)

            // Frosted circular stage
            Circle()
                .fill(.ultraThinMaterial)
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.07), radius: 8, x: 0, y: 3)
                .frame(width: size * 0.80, height: size * 0.80)

            // Form-factor vector illustration
            artworkLayer
                .frame(width: size * 0.52, height: size * 0.52)
                .opacity(isConnected ? 1.0 : 0.65)
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.26), value: listeningMode)
        .animation(.easeInOut(duration: 0.26), value: isConnected)
    }

    @ViewBuilder
    private var artworkLayer: some View {
        switch formFactor {
        case .stemEarbuds:
            HStack(spacing: size * 0.08) {
                SingleStemBudShape(isLeft: true)
                SingleStemBudShape(isLeft: false)
            }
        case .stemlessEarbuds:
            HStack(spacing: size * 0.09) {
                CompactBudShape(isLeft: true)
                CompactBudShape(isLeft: false)
            }
        case .overEar:
            Image(systemName: "headphones")
                .font(.system(size: size * 0.35, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.92), Color.primary.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        case .neckband:
            Image(systemName: "beats.earphones")
                .font(.system(size: size * 0.34, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.92), Color.primary.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
    }
}

private struct SingleStemBudShape: View {
    let isLeft: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.primary.opacity(0.75),
                                Color.primary.opacity(0.45)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * 0.28, height: h * 0.58)
                    .offset(x: isLeft ? -w * 0.08 : w * 0.08, y: h * 0.18)

                RoundedRectangle(cornerRadius: w * 0.32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.primary.opacity(0.92),
                                Color.primary.opacity(0.62)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.72, height: h * 0.44)
                    .offset(x: isLeft ? w * 0.06 : -w * 0.06, y: -h * 0.16)

                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.28))
                    .frame(width: w * 0.24, height: h * 0.26)
                    .offset(x: isLeft ? w * 0.38 : -w * 0.38, y: -h * 0.17)

                Circle()
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.7))
                    .frame(width: w * 0.14, height: w * 0.14)
                    .offset(x: isLeft ? -w * 0.06 : w * 0.06, y: -h * 0.16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct CompactBudShape: View {
    let isLeft: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.42, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.primary.opacity(0.90), Color.primary.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.80, height: h * 0.54)
                    .rotationEffect(.degrees(isLeft ? -14 : 14))

                Circle()
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.65))
                    .frame(width: w * 0.20, height: w * 0.20)
                    .offset(x: isLeft ? -w * 0.10 : w * 0.10, y: -h * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
