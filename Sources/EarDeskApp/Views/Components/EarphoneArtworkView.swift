import SwiftUI
import EarDeskCore

/// Liquid Glass circular optical stage displaying sculpted vector earphone artwork.
/// Applies `.liquidGlassCircle` directly to the artwork container so macOS 26 renders
/// the earbuds crisply ON TOP of the refractive glass rather than behind a sibling glass layer.
struct EarphoneArtworkView: View {
    let formFactor: DeviceFormFactor
    let listeningMode: ListeningMode
    let isConnected: Bool
    var size: CGFloat = 104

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
                            primaryTint.opacity(isConnected ? 0.34 : 0.08),
                            secondaryTint.opacity(isConnected ? 0.12 : 0.0),
                            .clear
                        ],
                        center: .center,
                        startRadius: size * 0.12,
                        endRadius: size * 0.60
                    )
                )
                .frame(width: size * 1.18, height: size * 1.18)

            // Permanent gentle concentric acoustic rings (crossfaded cleanly, zero pop)
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [primaryTint.opacity(0.38), secondaryTint.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .frame(width: size * 0.94, height: size * 0.94)
                .scaleEffect(breathe ? 1.04 : 0.98)
                .opacity(showActiveAura ? 0.90 : 0.0)

            Circle()
                .strokeBorder(primaryTint.opacity(0.18), lineWidth: 0.9)
                .frame(width: size * 1.06, height: size * 1.06)
                .scaleEffect(breathe ? 1.07 : 0.99)
                .opacity(showActiveAura ? 0.65 : 0.0)

            // Earphone sculpture INSIDE the real macOS 26 Liquid Glass circle (applied directly to container!)
            ZStack {
                artworkLayer
                    .frame(width: size * 0.50, height: size * 0.50)
                    .opacity(isConnected ? 1.0 : 0.68)
                    .scaleEffect(isHovered ? 1.06 : 1.0)
            }
            .frame(width: size * 0.80, height: size * 0.80)
            .liquidGlassCircle(
                tint: isConnected ? primaryTint.opacity(0.22) : nil,
                interactive: true
            )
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
            .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
        case .stemlessEarbuds:
            HStack(spacing: size * 0.09) {
                CompactBudShape(isLeft: true)
                CompactBudShape(isLeft: false)
            }
            .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
        case .overEar:
            Image(systemName: "headphones")
                .font(.system(size: size * 0.34, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary, Color.primary.opacity(0.65)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        case .neckband:
            Image(systemName: "beats.earphones")
                .font(.system(size: size * 0.33, weight: .light))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.primary, Color.primary.opacity(0.65)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
    }
}

private struct SingleStemBudShape: View {
    let isLeft: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let topTone: Color = (colorScheme == .dark) ? Color.white : Color(white: 0.22)
        let midTone: Color = (colorScheme == .dark) ? Color(white: 0.82) : Color(white: 0.42)
        let ventTone: Color = (colorScheme == .dark) ? Color(white: 0.16) : Color(white: 0.85)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Stem
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topTone.opacity(0.92), midTone.opacity(0.75)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * 0.28, height: h * 0.58)
                    .offset(x: isLeft ? -w * 0.08 : w * 0.08, y: h * 0.18)

                // Acoustic head housing
                RoundedRectangle(cornerRadius: w * 0.34, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topTone, midTone],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.74, height: h * 0.45)
                    .offset(x: isLeft ? w * 0.06 : -w * 0.06, y: -h * 0.16)

                // Silicone ear tip
                Capsule(style: .continuous)
                    .fill(topTone.opacity(0.45))
                    .frame(width: w * 0.24, height: h * 0.27)
                    .offset(x: isLeft ? w * 0.39 : -w * 0.39, y: -h * 0.17)

                // Acoustic mesh vent
                Capsule(style: .continuous)
                    .fill(ventTone.opacity(0.85))
                    .frame(width: w * 0.13, height: h * 0.16)
                    .offset(x: isLeft ? -w * 0.06 : w * 0.06, y: -h * 0.16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct CompactBudShape: View {
    let isLeft: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let topTone: Color = (colorScheme == .dark) ? Color.white : Color(white: 0.22)
        let midTone: Color = (colorScheme == .dark) ? Color(white: 0.78) : Color(white: 0.42)
        let ventTone: Color = (colorScheme == .dark) ? Color(white: 0.16) : Color(white: 0.85)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.42, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topTone, midTone],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.80, height: h * 0.54)
                    .rotationEffect(.degrees(isLeft ? -14 : 14))

                Circle()
                    .fill(ventTone.opacity(0.8))
                    .frame(width: w * 0.20, height: w * 0.20)
                    .offset(x: isLeft ? -w * 0.10 : w * 0.10, y: -h * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
