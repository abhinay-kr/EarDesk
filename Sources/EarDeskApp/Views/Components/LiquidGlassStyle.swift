import SwiftUI
import EarDeskCore

// MARK: - Listening Mode Liquid Palette

extension ListeningMode {
    var liquidPrimaryTint: Color {
        switch self {
        case .noiseCancellation:
            return Color(red: 0.08, green: 0.52, blue: 1.0)    // Apple Sapphire Blue
        case .transparency:
            return Color(red: 0.12, green: 0.76, blue: 0.72)   // Apple Aqua / Mint
        case .adaptive:
            return Color(red: 0.48, green: 0.40, blue: 0.98)   // Apple Iris Violet
        case .off:
            return Color(red: 0.56, green: 0.59, blue: 0.66)   // Cool Titanium Neutral
        }
    }

    var liquidSecondaryTint: Color {
        switch self {
        case .noiseCancellation:
            return Color(red: 0.34, green: 0.36, blue: 0.96)   // Deep Indigo
        case .transparency:
            return Color(red: 0.28, green: 0.86, blue: 0.66)   // Luminous Seafoam
        case .adaptive:
            return Color(red: 0.16, green: 0.64, blue: 0.98)   // Sky Cyan
        case .off:
            return Color(red: 0.42, green: 0.46, blue: 0.54)   // Slate Pearl
        }
    }
}

// MARK: - Ambient Liquid Light Canvas (Behind Glass Panels)

/// Subtle, living atmospheric backdrop that gives macOS 26 Liquid Glass rich optical refraction & color lensing.
struct LiquidAmbientBackdrop: View {
    let listeningMode: ListeningMode
    let isConnected: Bool
    var intensity: Double = 1.0

    @Environment(\.colorScheme) private var colorScheme
    @State private var drift = false

    private var primary: Color {
        isConnected ? listeningMode.liquidPrimaryTint : Color(red: 0.42, green: 0.50, blue: 0.65)
    }

    private var secondary: Color {
        isConnected ? listeningMode.liquidSecondaryTint : Color(red: 0.35, green: 0.42, blue: 0.55)
    }

    private var baseOpacity: Double {
        let schemeScale = (colorScheme == .dark) ? 0.24 : 0.15
        return schemeScale * intensity
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Base translucent surface
                Rectangle()
                    .fill(.ultraThinMaterial)

                // Top-left luminous caustic orb
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                primary.opacity(baseOpacity * 1.15),
                                primary.opacity(baseOpacity * 0.35),
                                .clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: max(geo.size.width, geo.size.height) * 0.55
                        )
                    )
                    .frame(width: geo.size.width * 0.9, height: geo.size.width * 0.9)
                    .offset(
                        x: -geo.size.width * (drift ? 0.22 : 0.30),
                        y: -geo.size.height * (drift ? 0.30 : 0.22)
                    )

                // Bottom-right counter-glow orb
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                secondary.opacity(baseOpacity * 0.95),
                                secondary.opacity(baseOpacity * 0.25),
                                .clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: max(geo.size.width, geo.size.height) * 0.52
                        )
                    )
                    .frame(width: geo.size.width * 0.85, height: geo.size.width * 0.85)
                    .offset(
                        x: geo.size.width * (drift ? 0.32 : 0.24),
                        y: geo.size.height * (drift ? 0.26 : 0.34)
                    )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.55), value: listeningMode)
        .animation(.easeInOut(duration: 0.55), value: isConnected)
        .onAppear {
            withAnimation(.easeInOut(duration: 9.0).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

// MARK: - Native macOS 26 Liquid Glass Modifiers (with Graceful Fallbacks)

/// Directional specular glass rim highlight (catches top-leading light like physical curved Apple Liquid Glass).
struct SpecularGlassRim<S: InsettableShape>: View {
    let shape: S
    let tint: Color?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let topAlpha: Double = (colorScheme == .dark) ? 0.30 : 0.65
        let bottomAlpha: Double = (colorScheme == .dark) ? 0.08 : 0.16

        shape
            .strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(topAlpha),
                        (tint ?? Color.white).opacity(topAlpha * 0.35),
                        Color.white.opacity(bottomAlpha)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
            .allowsHitTesting(false)
    }
}

struct LiquidGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    let clearStyle: Bool

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = clearStyle ? .clear : .regular
            let tinted: Glass = tint.map { base.tint($0) } ?? base
            let finalGlass: Glass = interactive ? tinted.interactive() : tinted

            content
                .glassEffect(finalGlass, in: shape)
                .overlay(SpecularGlassRim(shape: shape, tint: tint))
        } else {
            content
                .background {
                    shape
                        .fill(clearStyle ? .ultraThinMaterial : .regularMaterial)
                        .overlay {
                            if let tint {
                                shape.fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.10))
                            }
                        }
                }
                .overlay(SpecularGlassRim(shape: shape, tint: tint))
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08), radius: 14, x: 0, y: 6)
        }
    }
}

/// Wraps grouped glass elements in Apple's native `GlassEffectContainer` on macOS 26+.
struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder var content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 20,
        tint: Color? = nil,
        interactive: Bool = false,
        clear: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tint: tint,
                interactive: interactive,
                clearStyle: clear
            )
        )
    }

    func liquidGlassPill(
        tint: Color? = nil,
        interactive: Bool = true,
        clear: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                shape: Capsule(),
                tint: tint,
                interactive: interactive,
                clearStyle: clear
            )
        )
    }

    func liquidGlassCircle(
        tint: Color? = nil,
        interactive: Bool = false,
        clear: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                shape: Circle(),
                tint: tint,
                interactive: interactive,
                clearStyle: clear
            )
        )
    }

    /// Applies macOS 26 native `.buttonStyle(.glass)` with clean fallback on older macOS.
    @ViewBuilder
    func liquidGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }

    /// Applies macOS 26 Liquid Glass soft scroll edge fade under floating toolbar chrome.
    @ViewBuilder
    func liquidScrollEdgeFade() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }

    /// Applies translucent window background on macOS 15+ so desktop light bleeds cleanly through Liquid Glass.
    @ViewBuilder
    func liquidWindowBackground() -> some View {
        if #available(macOS 15.0, *) {
            self.containerBackground(.ultraThinMaterial, for: .window)
        } else {
            self
        }
    }
}
