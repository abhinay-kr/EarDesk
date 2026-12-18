import SwiftUI
import EarDeskCore

// MARK: - User-Selectable Appearance Style (Liquid Glass vs Classic Native)

enum AppAppearanceStyle: String, CaseIterable, Identifiable {
    case liquidGlass = "liquid_glass"
    case classic = "classic"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .classic: return "Classic Native"
        }
    }

    var subtitle: String {
        switch self {
        case .liquidGlass: return "macOS 26 refractive glass lenses & ambient lighting"
        case .classic: return "Clean, minimal macOS System Settings surfaces"
        }
    }

    var sfSymbol: String {
        switch self {
        case .liquidGlass: return "sparkles.rectangle.stack"
        case .classic: return "macwindow"
        }
    }
}

private struct EarDeskAppearanceStyleKey: EnvironmentKey {
    static let defaultValue: AppAppearanceStyle = .liquidGlass
}

extension EnvironmentValues {
    var earDeskAppearanceStyle: AppAppearanceStyle {
        get { self[EarDeskAppearanceStyleKey.self] }
        set { self[EarDeskAppearanceStyleKey.self] = newValue }
    }
}

// MARK: - Listening Mode Palette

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

// MARK: - High-Performance Backdrop (Zero GeometryReader / Zero Sidebar Resize Lag!)

/// Lightweight GPU-friendly backdrop that switches seamlessly between Liquid Glass atmospheric light
/// and Classic Native macOS System Settings window chrome, with ZERO GeometryReader reflow during sidebar animations.
struct EarDeskBackdrop: View {
    let listeningMode: ListeningMode
    let isConnected: Bool
    var intensity: Double = 1.0

    @Environment(\.earDeskAppearanceStyle) private var appearanceStyle
    @Environment(\.colorScheme) private var colorScheme

    private var primary: Color {
        isConnected ? listeningMode.liquidPrimaryTint : Color(red: 0.42, green: 0.50, blue: 0.65)
    }

    private var secondary: Color {
        isConnected ? listeningMode.liquidSecondaryTint : Color(red: 0.35, green: 0.42, blue: 0.55)
    }

    private var baseOpacity: Double {
        let schemeScale = (colorScheme == .dark) ? 0.24 : 0.14
        return schemeScale * intensity
    }

    var body: some View {
        Group {
            if appearanceStyle == .liquidGlass {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)

                    RadialGradient(
                        colors: [primary.opacity(baseOpacity * 1.15), primary.opacity(baseOpacity * 0.28), .clear],
                        center: UnitPoint(x: 0.18, y: 0.14),
                        startRadius: 10,
                        endRadius: 420
                    )

                    RadialGradient(
                        colors: [secondary.opacity(baseOpacity * 0.90), secondary.opacity(baseOpacity * 0.20), .clear],
                        center: UnitPoint(x: 0.85, y: 0.86),
                        startRadius: 10,
                        endRadius: 420
                    )
                }
                .drawingGroup()
                .animation(.easeInOut(duration: 0.45), value: listeningMode)
                .animation(.easeInOut(duration: 0.45), value: isConnected)
            } else {
                Color(nsColor: .windowBackgroundColor)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Directional Specular Rim

struct SpecularGlassRim<S: InsettableShape>: View {
    let shape: S
    let tint: Color?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let topAlpha: Double = (colorScheme == .dark) ? 0.28 : 0.62
        let bottomAlpha: Double = (colorScheme == .dark) ? 0.07 : 0.15

        shape
            .strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(topAlpha),
                        (tint ?? Color.white).opacity(topAlpha * 0.32),
                        Color.white.opacity(bottomAlpha)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.85
            )
            .allowsHitTesting(false)
    }
}

// MARK: - Adaptive Surface Modifier (Respects Liquid Glass vs Classic Native Setting)

struct AdaptiveSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    let clearStyle: Bool

    @Environment(\.earDeskAppearanceStyle) private var appearanceStyle
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if appearanceStyle == .liquidGlass {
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
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.07), radius: 12, x: 0, y: 5)
            }
        } else {
            // Classic Native macOS System Settings aesthetic
            content
                .background {
                    shape
                        .fill(
                            clearStyle
                                ? Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.04)
                                : Color(nsColor: .controlBackgroundColor).opacity(0.92)
                        )
                        .overlay {
                            if let tint, !clearStyle {
                                shape.fill(tint.opacity(0.05))
                            }
                        }
                }
                .overlay(
                    shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08), lineWidth: 0.75)
                )
        }
    }
}

struct AdaptiveButtonStyleModifier: ViewModifier {
    let prominent: Bool
    @Environment(\.earDeskAppearanceStyle) private var appearanceStyle

    func body(content: Content) -> some View {
        if appearanceStyle == .liquidGlass {
            if #available(macOS 26.0, *) {
                if prominent {
                    content.buttonStyle(.glassProminent)
                } else {
                    content.buttonStyle(.glass)
                }
            } else {
                if prominent {
                    content.buttonStyle(.borderedProminent)
                } else {
                    content.buttonStyle(.bordered)
                }
            }
        } else {
            if prominent {
                content.buttonStyle(.borderedProminent)
            } else {
                content.buttonStyle(.bordered)
            }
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
            AdaptiveSurfaceModifier(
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
            AdaptiveSurfaceModifier(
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
            AdaptiveSurfaceModifier(
                shape: Circle(),
                tint: tint,
                interactive: interactive,
                clearStyle: clear
            )
        )
    }

    func liquidGlassButtonStyle(prominent: Bool = false) -> some View {
        modifier(AdaptiveButtonStyleModifier(prominent: prominent))
    }

    @ViewBuilder
    func liquidScrollEdgeFade() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }

    @ViewBuilder
    func adaptiveWindowBackground(_ style: AppAppearanceStyle) -> some View {
        if style == .liquidGlass, #available(macOS 15.0, *) {
            self.containerBackground(.ultraThinMaterial, for: .window)
        } else {
            self
        }
    }
}
