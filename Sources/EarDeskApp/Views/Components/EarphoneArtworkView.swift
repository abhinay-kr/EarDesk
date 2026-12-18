import SwiftUI
import EarDeskCore

/// Liquid Glass circular optical stage displaying vector earphone artwork with gentle acoustic ripples.
struct EarphoneArtworkView: View {
    let formFactor: DeviceFormFactor
    let listeningMode: ListeningMode
    let isConnected: Bool
    var size: CGFloat = 108

    @State private var isHovered = false
    @State private var breathe = false

    private var primaryTint: Color {
        isConnected ? listeningMode.liquidPrimaryTint : .secondary
    }

    private var secondaryTint: Color {
        isConnected ? listeningMode.liquidSecondaryTint : .secondary
    }

    private var showActiveAura: Bool {
        isConnected && listeningMode != .off
    }

    var body: some View {
        ZStack {
            // Soft luminous ambient halo behind glass orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            primaryTint.opacity(isConnected ? 0.30 : 0.08),
                            secondaryTint.opacity(isConnected ? 0.10 : 0.0),
                            .clear
                        ],
                        center: .center,
                        startRadius: size * 0.12,
                        endRadius: size * 0.60
                    )
                )
                .frame(width: size * 1.18, height: size * 1.18)

            // Permanent gentle concentric acoustic rings (smoothly crossfaded, zero insert/remove pop)
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [primaryTint.opacity(0.32), secondaryTint.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .frame(width: size * 0.94, height: size * 0.94)
                .scaleEffect(breathe ? 1.04 : 0.98)
                .opacity(showActiveAura ? 0.85 : 0.0)

            Circle()
                .strokeBorder(primaryTint.opacity(0.16), lineWidth: 0.9)
                .frame(width: size * 1.06, height: size * 1.06)
                .scaleEffect(breathe ? 1.07 : 0.99)
                .opacity(showActiveAura ? 0.65 : 0.0)

            // Real macOS 26 Liquid Glass circular crystal stage
            Circle()
                .fill(Color.clear)
                .frame(width: size * 0.82, height: size * 0.82)
                .liquidGlassCircle(
                    tint: isConnected ? primaryTint.opacity(0.14) : nil,
                    interactive: true
                )
                .overlay(
                    // Subtle optical curved-glass sheen
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.24), Color.clear, Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: size * 0.82, height: size * 0.82)
                        .allowsHitTesting(false)
                )

            // Vector earphone sculpture
            artworkLayer
                .frame(width: size * 0.50, height: size * 0.50)
                .opacity(isConnected ? 1.0 : 0.65)
                .scaleEffect(isHovered ? 1.05 : 1.0)
        }
        .frame(width: size, height: size)
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .onHover { hovering in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                isHovered = hovering
            }
        }
        .animation(.easeInOut(duration: 0.35), value: listeningMode)
        .animation(.easeInOut(duration: 0.35), value: isConnected)
        .onAppear {
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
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
                .font(.system(size: size * 0.34, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.95), Color.primary.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        case .neckband:
            Image(systemName: "beats.earphones")
                .font(.system(size: size * 0.33, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.95), Color.primary.opacity(0.55)],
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
                                Color.primary.opacity(0.78),
                                Color.primary.opacity(0.42)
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
                                Color.primary.opacity(0.95),
                                Color.primary.opacity(0.60)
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
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.75))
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
                            colors: [Color.primary.opacity(0.92), Color.primary.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.80, height: h * 0.54)
                    .rotationEffect(.degrees(isLeft ? -14 : 14))

                Circle()
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.7))
                    .frame(width: w * 0.20, height: w * 0.20)
                    .offset(x: isLeft ? -w * 0.10 : w * 0.10, y: -h * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
