import SwiftUI
import EarDeskCore

/// macOS Control Center-inspired Menu Bar popover for one-click Noise Control, Battery, and Volume.
struct MenuBarPopoverView: View {
    @Bindable var coordinator: EarphoneCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let device = coordinator.primaryActiveDevice {
                // Header
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: device.profile.formFactor.sfSymbol)
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.deviceName)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            Circle()
                                .fill(device.connectionState.isConnected ? Color.green : Color.secondary)
                                .frame(width: 6, height: 6)
                            Text(device.connectionState.rawValue)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if !device.connectionState.isConnected && !device.isPreviewDevice {
                        Button("Connect") {
                            coordinator.connect(deviceID: device.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                // Battery strip
                HStack {
                    Spacer()
                    BatteryStripView(
                        battery: device.battery,
                        formFactor: device.profile.formFactor,
                        compact: true
                    )
                    Spacer()
                }
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                // Compact Apple Control Center Noise Control Picker
                VStack(alignment: .leading, spacing: 6) {
                    Text("NOISE CONTROL")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .tracking(0.5)

                    NoiseControlPicker(
                        supportedModes: device.profile.supportedListeningModes,
                        activeMode: device.activeListeningMode,
                        ancDepthDB: device.profile.ancDepthDB,
                        isInteractive: device.connectionState.isConnected || device.isPreviewDevice,
                        compact: true,
                        onSelectMode: { mode in
                            coordinator.setListeningMode(mode, for: device.id)
                        }
                    )
                }

                // Live Volume Slider (if audio telemetry is available)
                if let audio = device.audioTelemetry {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("VOLUME")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .tracking(0.5)
                            Spacer()
                            Text("\(Int(round(audio.volume * 100)))%")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 8) {
                            Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)

                            Slider(
                                value: Binding(
                                    get: { Double(audio.volume) },
                                    set: { coordinator.setVolume(Float($0), for: device.id) }
                                ),
                                in: 0...1
                            )
                            .controlSize(.small)
                        }
                    }
                }

                // Quick Smart Toggles
                let canToggleGameMode = device.profile.supportsLowLatencyMode &&
                    EarphoneDriverRegistry.driver(for: device.profile.protocolFamily).supportsDirectLowLatencyControl
                if canToggleGameMode || device.profile.supportsSpatialAudio {
                    HStack(spacing: 8) {
                        if canToggleGameMode {
                            QuickPillToggle(
                                icon: "gamecontroller.fill",
                                title: "Game Mode",
                                isOn: device.isLowLatencyEnabled
                            ) {
                                coordinator.setLowLatency(!device.isLowLatencyEnabled, for: device.id)
                            }
                        }

                        if device.profile.supportsSpatialAudio {
                            QuickPillToggle(
                                icon: "dot.radiowaves.left.and.right",
                                title: "3D Audio",
                                isOn: device.isSpatialAudioEnabled
                            ) {
                                coordinator.setSpatialAudio(!device.isSpatialAudioEnabled, for: device.id)
                            }
                        }
                    }
                }

                // Device Switcher when multiple earphones are paired
                if coordinator.devices.count > 1 {
                    Divider().opacity(0.45)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("SWITCH EARPHONES")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .tracking(0.5)

                        ForEach(coordinator.devices.prefix(4)) { other in
                            Button {
                                coordinator.selectedDeviceID = other.id
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: other.profile.formFactor.sfSymbol)
                                        .font(.system(size: 12))
                                        .foregroundStyle(other.id == device.id ? Color.accentColor : .secondary)
                                        .frame(width: 18)

                                    Text(other.deviceName)
                                        .font(.system(size: 12, weight: other.id == device.id ? .semibold : .regular))
                                        .lineLimit(1)

                                    Spacer()

                                    if other.id == device.id {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.accentColor)
                                    } else if other.connectionState.isConnected {
                                        Circle()
                                            .fill(Color.green)
                                            .frame(width: 6, height: 6)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(other.id == device.id ? Color.accentColor.opacity(0.10) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "airpodspro")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("No Earphones Detected")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Connect any Bluetooth earphones or open EarDesk to explore supported devices.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            Divider().opacity(0.45)

            // Footer Actions
            HStack {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                } label: {
                    Label("Open EarDesk", systemImage: "macwindow")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderless)

                Spacer()

                Button {
                    coordinator.refreshAll()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .help("Refresh Bluetooth devices")

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("Quit")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .padding(.leading, 8)
            }
        }
        .padding(16)
        .frame(width: 324)
    }
}

private struct QuickPillToggle: View {
    let icon: String
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .foregroundStyle(isOn ? .white : .primary)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isOn ? Color.accentColor : Color.primary.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }
}
