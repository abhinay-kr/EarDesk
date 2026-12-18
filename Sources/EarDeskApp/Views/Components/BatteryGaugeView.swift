import SwiftUI
import EarDeskCore

/// Liquid Glass circular battery ring gauge with luminous gradient arc & smooth numeric morphing.
struct BatteryGaugeView: View {
    let label: String
    let iconName: String
    let level: BatteryLevel?
    var compact: Bool = false

    private var ringColors: [Color] {
        guard let level else { return [Color.secondary.opacity(0.3), Color.secondary.opacity(0.2)] }
        if level.isCharging {
            return [Color(red: 0.22, green: 0.88, blue: 0.50), Color(red: 0.10, green: 0.72, blue: 0.44)]
        }
        switch level.percentage {
        case 0...19:
            return [Color(red: 1.0, green: 0.34, blue: 0.28), Color(red: 0.90, green: 0.16, blue: 0.18)]
        case 20...35:
            return [Color(red: 1.0, green: 0.72, blue: 0.14), Color(red: 0.98, green: 0.52, blue: 0.04)]
        default:
            return [Color(red: 0.20, green: 0.86, blue: 0.50), Color(red: 0.12, green: 0.74, blue: 0.62)]
        }
    }

    private var ringSize: CGFloat { compact ? 42 : 54 }
    private var lineWidth: CGFloat { compact ? 3.5 : 4.5 }

    var body: some View {
        VStack(spacing: compact ? 4 : 7) {
            ZStack {
                Circle()
                    .fill(Color.clear)
                    .frame(width: ringSize, height: ringSize)
                    .liquidGlassCircle(clear: true)

                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
                    .frame(width: ringSize - 3, height: ringSize - 3)

                if let level {
                    Circle()
                        .trim(from: 0, to: CGFloat(level.percentage) / 100.0)
                        .stroke(
                            LinearGradient(
                                colors: ringColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                        )
                        .frame(width: ringSize - 3, height: ringSize - 3)
                        .rotationEffect(.degrees(-90))
                        .shadow(color: ringColors[0].opacity(0.32), radius: 4, x: 0, y: 1)
                        .animation(.spring(response: 0.55, dampingFraction: 0.82), value: level.percentage)
                }

                VStack(spacing: 1) {
                    Image(systemName: iconName)
                        .font(.system(size: compact ? 11.5 : 14, weight: .medium))
                        .foregroundStyle(level != nil ? Color.primary : Color.secondary.opacity(0.55))

                    if let level, level.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: compact ? 7 : 8, weight: .bold))
                            .foregroundStyle(ringColors[0])
                    }
                }
            }
            .frame(width: ringSize, height: ringSize)

            VStack(spacing: 1) {
                Text(level.map { "\($0.percentage)%" } ?? "—")
                    .font(.system(size: compact ? 11 : 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(level != nil ? .primary : .secondary)

                Text(label)
                    .font(.system(size: compact ? 10 : 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: compact ? 54 : 70)
    }
}

/// Horizontal Liquid Glass battery strip automatically adapting to TWS (L / R / Case) vs Over-Ear/Neckband.
struct BatteryStripView: View {
    let battery: EarphoneBatteryState
    let formFactor: DeviceFormFactor
    var compact: Bool = false

    var body: some View {
        LiquidGlassGroup(spacing: compact ? 8 : 14) {
            HStack(spacing: compact ? 10 : 18) {
                if formFactor.hasSeparateBudsAndCase && (battery.left != nil || battery.right != nil || battery.chargingCase != nil) {
                    BatteryGaugeView(label: "Left", iconName: "airpodpro.left", level: battery.left, compact: compact)
                    BatteryGaugeView(label: "Right", iconName: "airpodpro.right", level: battery.right, compact: compact)
                    if battery.chargingCase != nil {
                        BatteryGaugeView(label: "Case", iconName: "airpodspro.chargingcase.wireless", level: battery.chargingCase, compact: compact)
                    }
                } else if let combined = battery.combined {
                    BatteryGaugeView(label: "Battery", iconName: formFactor.sfSymbol, level: combined, compact: compact)
                } else {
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
}
