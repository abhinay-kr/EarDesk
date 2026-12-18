import SwiftUI
import EarDeskCore

/// macOS 26 Control Center Liquid Glass Menu Bar popover for one-click Noise Control, Battery, and Volume.
struct MenuBarPopoverView: View {
    @Bindable var coordinator: EarphoneCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ZStack {
            LiquidAmbientBackdrop(
                listeningMode: coordinator.primaryActiveDevice?.activeListeningMode ?? .off,
                isConnected: coordinator.primaryActiveDevice?.connectionState.isConnected ?? false,
                intensity: 0.9
            )

            LiquidGlassGroup(spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    if let device = coordinator.primaryActiveDevice {
                        // Header
                        HStack(spacing: 12) {
                            Image(systemName: device.profile.formFactor.sfSymbol)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(device.activeListeningMode.liquidPrimaryTint)
                                .frame(width: 40, height: 40)
                                .liquidGlassCircle(
                                    tint: device.activeListeningMode.liquidPrimaryTint.opacity(0.16),
                                    clear: true
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.deviceName)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .lineLimit(1)

                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(device.connectionState.isConnected ? Color.green : Color.secondary)
                                        .frame(width: 6, height: 6)
                                    Text(device.connectionState.isConnected ? "Connected" : device.connectionState.rawValue)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            if !device.connectionState.isConnected && !device.isPreviewDevice {
                                Button("Connect") {
                                    coordinator.connect(deviceID: device.id)
                                }
                                .liquidGlassButtonStyle(prominent: true)
                                .controlSize(.small)
                            }
                        }

                        // Liquid Glass Battery Strip
                        HStack {
                            Spacer()
                            BatteryStripView(
                                battery: device.battery,
                                formFactor: device.profile.formFactor,
                                compact: true
                            )
                            Spacer()
                        }
                        .padding(.vertical, 9)
                        .liquidGlassCard(cornerRadius: 16, clear: true)

                        // Compact Liquid Glass Noise Control Picker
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

                        // Live Volume Slider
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
                                        .contentTransition(.numericText())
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
                                    .tint(device.activeListeningMode.liquidPrimaryTint)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .liquidGlassCard(cornerRadius: 14, clear: true)
                        }

                        // Quick Smart Toggles
                        let canToggleGameMode = device.profile.supportsLowLatencyMode &&
                            EarphoneDriverRegistry.driver(for: device.profile.protocolFamily).supportsDirectLowLatencyControl
                        if canToggleGameMode || device.profile.supportsSpatialAudio {
                            HStack(spacing: 8) {
                                if canToggleGameMode {
                                    QuickLiquidPillToggle(
                                        icon: "gamecontroller.fill",
                                        title: "Game Mode",
                                        tint: .orange,
                                        isOn: device.isLowLatencyEnabled
                                    ) {
                                        coordinator.setLowLatency(!device.isLowLatencyEnabled, for: device.id)
                                    }
                                }

                                if device.profile.supportsSpatialAudio {
                                    QuickLiquidPillToggle(
                                        icon: "dot.radiowaves.left.and.right",
                                        title: "3D Audio",
                                        tint: .indigo,
                                        isOn: device.isSpatialAudioEnabled
                                    ) {
                                        coordinator.setSpatialAudio(!device.isSpatialAudioEnabled, for: device.id)
                                    }
                                }
                            }
                        }

                        // Device Switcher
                        if coordinator.devices.count > 1 {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("EARPHONES")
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
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(other.id == device.id ? Color.primary.opacity(0.08) : Color.clear)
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

                    Divider().opacity(0.35)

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
            }
            .padding(16)
        }
        .frame(width: 332)
    }
}

private struct QuickLiquidPillToggle: View {
    let icon: String
    let title: String
    let tint: Color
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
            .padding(.vertical, 8)
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .liquidGlassPill(
                tint: isOn ? tint.opacity(0.75) : nil,
                interactive: true,
                clear: !isOn
            )
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: isOn)
    }
}
