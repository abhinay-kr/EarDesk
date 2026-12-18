import SwiftUI
import EarDeskCore

/// Circular earphone artwork stage adapting smoothly between Liquid Glass and Classic Native styles.
/// Zero continuous background animations so sidebar toggles stay silky-smooth at 120fps.
struct EarphoneArtworkView: View {
    let formFactor: DeviceFormFactor
    let listeningMode: ListeningMode
    let isConnected: Bool
    var size: CGFloat = 100

    @Environment(\.earDeskAppearanceStyle) private var appearanceStyle
    @State private var isHovered = false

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
            // Soft ambient halo behind orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            primaryTint.opacity(isConnected ? (appearanceStyle == .liquidGlass ? 0.30 : 0.18) : 0.06),
                            secondaryTint.opacity(isConnected ? 0.08 : 0.0),
                            .clear
                        ],
                        center: .center,
                        startRadius: size * 0.12,
                        endRadius: size * 0.58
                    )
                )
                .frame(width: size * 1.15, height: size * 1.15)

            // Calm concentric acoustic rings (only animate when listening mode changes — zero continuous GPU overhead!)
            Circle()
                .strokeBorder(primaryTint.opacity(0.32), lineWidth: 1.0)
                .frame(width: size * 0.93, height: size * 0.93)
                .opacity(showActiveAura ? 0.85 : 0.0)

            Circle()
                .strokeBorder(primaryTint.opacity(0.14), lineWidth: 0.9)
                .frame(width: size * 1.04, height: size * 1.04)
                .opacity(showActiveAura ? 0.60 : 0.0)

            // Earphone sculpture directly inside adaptive circular surface
            ZStack {
                artworkLayer
                    .frame(width: size * 0.50, height: size * 0.50)
                    .opacity(isConnected ? 1.0 : 0.68)
            }
            .frame(width: size * 0.80, height: size * 0.80)
            .liquidGlassCircle(
                tint: isConnected ? primaryTint.opacity(0.20) : nil,
                interactive: appearanceStyle == .liquidGlass
            )
        }
        .frame(width: size, height: size)
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.18)) {
                isHovered = hovering
            }
        }
        .animation(.easeInOut(duration: 0.28), value: listeningMode)
        .animation(.easeInOut(duration: 0.28), value: isConnected)
    }

    @ViewBuilder
    private var artworkLayer: some View {
        switch formFactor {
        case .stemEarbuds:
            HStack(spacing: size * 0.08) {
                SingleStemBudShape(isLeft: true)
                SingleStemBudShape(isLeft: false)
            }
            .shadow(color: Color.black.opacity(0.22), radius: 3, x: 0, y: 2)
        case .stemlessEarbuds:
            HStack(spacing: size * 0.09) {
                CompactBudShape(isLeft: true)
                CompactBudShape(isLeft: false)
            }
            .shadow(color: Color.black.opacity(0.22), radius: 3, x: 0, y: 2)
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

                Capsule(style: .continuous)
                    .fill(topTone.opacity(0.45))
                    .frame(width: w * 0.24, height: h * 0.27)
                    .offset(x: isLeft ? w * 0.39 : -w * 0.39, y: -h * 0.17)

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
