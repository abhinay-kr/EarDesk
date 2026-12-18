import SwiftUI
import EarDeskCore

/// Extended details sheet for power users: Full Capabilities Matrix, Find My Earphones,
/// Stereo Balance, Touch Controls Guide, and Hardware Specs — keeping the main page clean and calm.
struct DeviceSpecsSheet: View {
    @Bindable var coordinator: EarphoneCoordinator
    let device: DiscoveredEarphone
    let onOpenInspector: () -> Void
    let onEditCustomProfile: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(device.deviceName) — Features & Tools")
                        .font(.system(size: 16, weight: .bold))
                    Text("\(device.profile.brand.rawValue) • \(device.profile.capabilityConfidence.rawValue) • \(device.profile.driverSpec)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Full Supported / Unsupported Capabilities Matrix
                    CapabilitiesMatrixCard(
                        profile: device.profile,
                        isProtocolActive: device.connectionState.supportsLiveHardwareCommands
                    )

                    // Find My Earphones & Stereo Balance
                    AppleSectionCard(
                        title: "Audio Tools & Locator Tone",
                        subtitle: "Local Mac stereo locator tone and L/R balance",
                        systemImage: "bell.and.waves.left.and.right",
                        iconColor: .orange
                    ) {
                        VStack(alignment: .leading, spacing: 14) {
                            FindMyEarphoneBar(
                                activeChannel: coordinator.activeFindMyChannel,
                                isConnected: device.connectionState.isConnected,
                                onToggle: { coordinator.toggleFindMySound(channel: $0) },
                                onStop: { coordinator.stopFindMySound() }
                            )

                            if let audio = device.audioTelemetry {
                                Divider().opacity(0.45)

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("Stereo Balance")
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Spacer()
                                        Button("Center") {
                                            coordinator.setBalance(0, for: device.id)
                                        }
                                        .buttonStyle(.borderless)
                                        .font(.system(size: 11, weight: .medium))
                                        .disabled(abs(audio.balance) < 0.02)
                                    }

                                    HStack(spacing: 10) {
                                        Text("L")
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .foregroundStyle(.secondary)
                                        Slider(
                                            value: Binding(
                                                get: { Double(audio.balance) },
                                                set: { coordinator.setBalance(Float($0), for: device.id) }
                                            ),
                                            in: -1...1
                                        )
                                        Text("R")
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    // Touch Controls & Rated Battery Specs
                    if !device.profile.defaultGestures.isEmpty || device.profile.batteryHoursTotal != nil {
                        AppleSectionCard(
                            title: "Touch Controls & Hardware Specs",
                            subtitle: "\(device.profile.bluetoothVersion) • Codecs: \(device.profile.supportedCodecs.joined(separator: ", "))",
                            systemImage: "hand.tap.fill",
                            iconColor: Color(red: 0.13, green: 0.72, blue: 0.65)
                        ) {
                            VStack(alignment: .leading, spacing: 12) {
                                if !device.profile.defaultGestures.isEmpty {
                                    VStack(spacing: 0) {
                                        ForEach(Array(device.profile.defaultGestures.enumerated()), id: \.element.id) { idx, spec in
                                            HStack {
                                                Text(spec.gesture)
                                                    .font(.system(size: 12.5, weight: .semibold))
                                                Spacer()
                                                Text(spec.action)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(.secondary)
                                            }
                                            .padding(.vertical, 7)

                                            if idx < device.profile.defaultGestures.count - 1 {
                                                Divider().opacity(0.45)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }

                                HStack(spacing: 10) {
                                    CompactSpecBox(label: "Buds Runtime", value: device.profile.batteryHoursBuds ?? "—")
                                    CompactSpecBox(label: "With Case", value: device.profile.batteryHoursTotal ?? "—")
                                    CompactSpecBox(label: "Durability", value: device.profile.waterResistanceRating ?? "Standard")
                                }
                            }
                        }
                    }

                    // Advanced Actions Footer
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                onOpenInspector()
                            }
                        } label: {
                            Label("Bluetooth & Protocol Inspector", systemImage: "cpu")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                onEditCustomProfile()
                            }
                        } label: {
                            Label("Customize Profile", systemImage: "slider.horizontal.3")
                        }
                        .buttonStyle(.bordered)

                        Spacer()
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 680, height: 610)
    }
}

private struct CompactSpecBox: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
