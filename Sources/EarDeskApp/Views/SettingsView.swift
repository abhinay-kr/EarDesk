import SwiftUI
import EarDeskCore

/// Native macOS Settings view (accessible via ⌘, or Toolbar ••• -> Settings)
/// allowing instant switching between Liquid Glass and Classic Native themes.
struct EarDeskSettingsView: View {
    @AppStorage("earDeskAppearanceStyle") private var appearanceRaw: String = AppAppearanceStyle.liquidGlass.rawValue
    var isPresentedAsSheet: Bool = false
    @Environment(\.dismiss) private var dismiss

    private var selectedStyle: AppAppearanceStyle {
        AppAppearanceStyle(rawValue: appearanceRaw) ?? .liquidGlass
    }

    var body: some View {
        VStack(spacing: 0) {
            if isPresentedAsSheet {
                HStack {
                    Text("Settings")
                        .font(.system(size: 16, weight: .bold))
                    Spacer()
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                Divider()
            }

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Appearance Style")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Choose between Apple's translucent macOS 26 Liquid Glass look or the clean Classic Native System Settings look.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 14) {
                    ForEach(AppAppearanceStyle.allCases) { style in
                        AppearancePreviewCard(
                            style: style,
                            isSelected: selectedStyle == style
                        ) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                appearanceRaw = style.rawValue
                            }
                        }
                    }
                }

                Divider().opacity(0.45)

                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text("You can also switch Appearance anytime from the toolbar ••• menu or press ⌘, to open Settings.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(22)
        }
        .frame(width: 480)
    }
}

private struct AppearancePreviewCard: View {
    let style: AppAppearanceStyle
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                // Miniature visual preview of the theme
                ZStack {
                    if style == .liquidGlass {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.08, green: 0.28, blue: 0.56),
                                        Color(red: 0.14, green: 0.17, blue: 0.32),
                                        Color(red: 0.08, green: 0.36, blue: 0.42)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )

                        VStack(spacing: 6) {
                            HStack(spacing: 5) {
                                Capsule()
                                    .fill(Color.white.opacity(0.28))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
                                    .frame(height: 18)
                                Capsule()
                                    .fill(Color.white.opacity(0.12))
                                    .frame(height: 18)
                                Capsule()
                                    .fill(Color.white.opacity(0.12))
                                    .frame(height: 18)
                            }
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.15))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.30), lineWidth: 0.6)
                                )
                                .frame(height: 22)
                        }
                        .padding(10)
                    } else {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color(nsColor: .windowBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                            )

                        VStack(spacing: 6) {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.85))
                                    .frame(height: 18)
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.08))
                                    .frame(height: 18)
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.08))
                                    .frame(height: 18)
                            }
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.6)
                                )
                                .frame(height: 22)
                        }
                        .padding(10)
                    }
                }
                .frame(height: 76)

                HStack(spacing: 6) {
                    Image(systemName: style.sfSymbol)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)

                    Text(style.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                }

                Text(style.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.10),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
