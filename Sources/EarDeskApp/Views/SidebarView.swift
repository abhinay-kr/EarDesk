import SwiftUI
import EarDeskCore

/// Translucent macOS native sidebar showing Connected earphones, Paired earphones,
/// Interactive Previews, Bluetooth permission banner, and Catalog shortcut.
struct SidebarView: View {
    @Bindable var coordinator: EarphoneCoordinator
    let onOpenCatalog: () -> Void
    let onAddCustomProfile: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if coordinator.bluetoothStatus == .unauthorized || coordinator.bluetoothStatus == .poweredOff {
                bluetoothAlertCard
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
            }

            List(selection: $coordinator.selectedDeviceID) {
                if !coordinator.connectedDevices.isEmpty {
                    Section("Connected") {
                        ForEach(coordinator.connectedDevices) { device in
                            SidebarDeviceRow(device: device)
                                .tag(device.id)
                        }
                    }
                }

                if !coordinator.pairedDisconnectedDevices.isEmpty {
                    Section("Paired on This Mac") {
                        ForEach(coordinator.pairedDisconnectedDevices) { device in
                            SidebarDeviceRow(device: device)
                                .tag(device.id)
                        }
                    }
                }

                if !coordinator.activePreviewDevices.isEmpty {
                    Section("Catalog Previews") {
                        ForEach(coordinator.activePreviewDevices) { device in
                            SidebarDeviceRow(device: device)
                                .tag(device.id)
                                .contextMenu {
                                    Button("Remove Preview", role: .destructive) {
                                        coordinator.removePreviewDevice(id: device.id)
                                    }
                                }
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider().opacity(0.5)

            // Lightweight sidebar footer (avoids Metal glass re-compositing during sidebar slide!)
            VStack(spacing: 6) {
                Button(action: onOpenCatalog) {
                    HStack {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 12, weight: .medium))
                        Text("Explore Earphones")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text("\(EarphoneCatalog.builtInProfiles.count)+")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.065), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
                }
                .buttonStyle(.plain)

                Button(action: onAddCustomProfile) {
                    HStack {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 12, weight: .medium))
                        Text("Add Custom Earphone")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
        }
    }

    private var bluetoothAlertCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: coordinator.bluetoothStatus == .poweredOff ? "antenna.radiowaves.left.and.right.slash" : "lock.shield.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 13))
                Text(coordinator.bluetoothStatus.rawValue)
                    .font(.system(size: 12, weight: .semibold))
            }

            Text(coordinator.bluetoothStatus == .poweredOff
                 ? "Turn on Bluetooth in Control Center to connect and control earphones."
                 : "Grant Bluetooth access in System Settings > Privacy & Security > Bluetooth.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)

            Button("Open System Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 0.75)
        )
    }
}

private struct SidebarDeviceRow: View {
    let device: DiscoveredEarphone

    private var statusColor: Color {
        switch device.connectionState {
        case .connectedProtocolActive: return Color(red: 0.18, green: 0.80, blue: 0.44)
        case .connectedAudioOnly: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .previewMode: return .orange
        case .connecting: return .yellow
        case .disconnected: return .secondary.opacity(0.5)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(device.connectionState.isConnected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: device.profile.formFactor.sfSymbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(device.connectionState.isConnected ? Color.accentColor : .secondary)
                    )

                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                    .offset(x: 2, y: 2)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(device.deviceName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(device.isPreviewDevice ? "Preview" : (device.connectionState.isConnected ? device.activeListeningMode.shortName : device.profile.brand.rawValue))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    if device.profile.supportsANC {
                        Text("• ANC")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer(minLength: 4)

            if let pct = device.battery.summaryPercentage {
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
