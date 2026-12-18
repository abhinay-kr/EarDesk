import SwiftUI
import EarDeskCore

/// Apple Batteries-widget-inspired circular ring gauge for Left, Right, Case, or Combined battery.
struct BatteryGaugeView: View {
    let label: String
    let iconName: String
    let level: BatteryLevel?
    var compact: Bool = false

    private var ringColor: Color {
        guard let level else { return Color.secondary.opacity(0.35) }
        if level.isCharging { return Color(red: 0.18, green: 0.80, blue: 0.44) }
        switch level.percentage {
        case 0...19: return Color(red: 1.0, green: 0.27, blue: 0.23)
        case 20...35: return Color(red: 1.0, green: 0.62, blue: 0.04)
        default: return Color(red: 0.18, green: 0.80, blue: 0.44)
        }
    }

    private var ringSize: CGFloat { compact ? 40 : 54 }
    private var lineWidth: CGFloat { compact ? 3.5 : 4.5 }

    var body: some View {
        VStack(spacing: compact ? 4 : 7) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.09), lineWidth: lineWidth)

                if let level {
                    Circle()
                        .trim(from: 0, to: CGFloat(level.percentage) / 100.0)
                        .stroke(
                            ringColor,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: level.percentage)
                }

                VStack(spacing: 1) {
                    Image(systemName: iconName)
                        .font(.system(size: compact ? 11 : 14, weight: .medium))
                        .foregroundStyle(level != nil ? .primary : .tertiary)

                    if let level, level.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: compact ? 7 : 8, weight: .bold))
                            .foregroundStyle(ringColor)
                    }
                }
            }
            .frame(width: ringSize, height: ringSize)

            VStack(spacing: 1) {
                Text(level.map { "\($0.percentage)%" } ?? "—")
                    .font(.system(size: compact ? 11 : 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(level != nil ? .primary : .secondary)

                Text(label)
                    .font(.system(size: compact ? 10 : 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: compact ? 54 : 72)
    }
}

/// Horizontal battery strip automatically adapting to TWS (L / R / Case) vs Over-Ear/Neckband (Single).
struct BatteryStripView: View {
    let battery: EarphoneBatteryState
    let formFactor: DeviceFormFactor
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 10 : 20) {
            if formFactor.hasSeparateBudsAndCase && (battery.left != nil || battery.right != nil || battery.chargingCase != nil) {
                BatteryGaugeView(label: "Left", iconName: "airpodpro.left", level: battery.left, compact: compact)
                BatteryGaugeView(label: "Right", iconName: "airpodpro.right", level: battery.right, compact: compact)
                if battery.chargingCase != nil {
                    BatteryGaugeView(label: "Case", iconName: "airpodspro.chargingcase.wireless", level: battery.chargingCase, compact: compact)
                }
            } else if let combined = battery.combined {
                BatteryGaugeView(label: "Battery", iconName: formFactor.sfSymbol, level: combined, compact: compact)
            } else {
                // Clean placeholder when buds are disconnected or don't report battery over current channel
                if formFactor.hasSeparateBudsAndCase {
                    BatteryGaugeView(label: "Left", iconName: "airpodpro.left", level: nil, compact: compact)
                    BatteryGaugeView(label: "Right", iconName: "airpodpro.right", level: nil, compact: compact)
                    BatteryGaugeView(label: "Case", iconName: "airpodspro.chargingcase.wireless", level: nil, compact: compact)
                } else {
                    BatteryGaugeView(label: "Battery", iconName: formFactor.sfSymbol, level: nil, compact: compact)
                }
            }
        }
    }
}
