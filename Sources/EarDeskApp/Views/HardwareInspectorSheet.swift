import SwiftUI
import AppKit
import EarDeskCore

/// Live Bluetooth SDP/GATT service inspector and TX/RX protocol packet console.
struct HardwareInspectorSheet: View {
    @Bindable var coordinator: EarphoneCoordinator
    let device: DiscoveredEarphone
    @Environment(\.dismiss) private var dismiss
    @State private var copiedReport = false

    var body: some View {
        VStack(spacing: 0) {
            // Sheet Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hardware & Bluetooth Inspector")
                        .font(.system(size: 16, weight: .bold))
                    Text("\(device.deviceName) • \(device.bluetoothAddress)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    let report = coordinator.buildDiagnosticReport(for: device.id)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report, forType: .string)
                    copiedReport = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        copiedReport = false
                    }
                } label: {
                    Label(copiedReport ? "Copied Report" : "Copy Diagnostic Report", systemImage: copiedReport ? "checkmark" : "doc.on.doc")
                }
                .controlSize(.small)
                .buttonStyle(.bordered)

                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Telemetry Summary Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        InspectorMetric(label: "Active Driver", value: device.activeDriverName)
                        InspectorMetric(label: "Profile Confidence", value: device.profile.capabilityConfidence.rawValue)
                        InspectorMetric(label: "Transport", value: device.profile.protocolFamily.transportSummary)
                        InspectorMetric(label: "Signal (RSSI)", value: device.signalQualityLabel)
                        InspectorMetric(label: "CoreAudio Rate", value: device.audioTelemetry?.formattedSampleRate ?? "Not Active")
                        InspectorMetric(label: "Battery Source", value: device.battery.source)
                    }

                    // Discovered Bluetooth SDP & BLE GATT Services
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("DISCOVERED BLUETOOTH SERVICES (\(device.discoveredServices.count))")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Re-Scan") {
                                coordinator.refreshAll()
                            }
                            .controlSize(.small)
                            .buttonStyle(.bordered)
                        }

                        if device.discoveredServices.isEmpty {
                            Text("No SDP or BLE GATT service records cached yet. Connect your earphones to inspect advertised profiles and vendor control UUIDs.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(device.discoveredServices.enumerated()), id: \.element.id) { idx, svc in
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(svc.isVendorControl ? Color.green : Color.secondary.opacity(0.4))
                                            .frame(width: 7, height: 7)

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(svc.name)
                                                    .font(.system(size: 12, weight: .semibold))
                                                if svc.isVendorControl {
                                                    Text("Vendor Control")
                                                        .font(.system(size: 9.5, weight: .bold))
                                                        .foregroundStyle(.green)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1.5)
                                                        .background(Color.green.opacity(0.14), in: Capsule())
                                                }
                                            }
                                            Text(svc.uuid)
                                                .font(.system(size: 10.5, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .textSelection(.enabled)
                                        }

                                        Spacer()

                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text(svc.transport)
                                                .font(.system(size: 10.5, weight: .medium))
                                                .foregroundStyle(.secondary)
                                            if let ch = svc.rfcommChannelID {
                                                Text("RFCOMM #\(ch)")
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)

                                    if idx < device.discoveredServices.count - 1 {
                                        Divider().opacity(0.4)
                                    }
                                }
                            }
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }

                    // Live Protocol Packet Log
                    VStack(alignment: .leading, spacing: 8) {
                        let logs = coordinator.packetLogs(for: device.id)
                        HStack {
                            Text("PROTOCOL PACKET LOG (\(logs.count))")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if !logs.isEmpty {
                                Button("Clear") {
                                    coordinator.clearPacketLogs(for: device.id)
                                }
                                .controlSize(.small)
                                .buttonStyle(.borderless)
                            }
                        }

                        if logs.isEmpty {
                            Text("Protocol events and RFCOMM / BLE hex frames will appear here when you connect or send ANC, EQ, or Game Mode commands.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(logs.reversed()) { entry in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(entry.direction.rawValue)
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .foregroundStyle(directionColor(entry.direction))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(directionColor(entry.direction).opacity(0.14), in: RoundedRectangle(cornerRadius: 4))

                                            Text(entry.summary)
                                                .font(.system(size: 11.5, weight: .medium))

                                            Spacer()

                                            Text(entry.timestamp, style: .time)
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(.tertiary)
                                        }

                                        if !entry.hexPayload.isEmpty {
                                            Text(entry.hexPayload)
                                                .font(.system(size: 10.5, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .textSelection(.enabled)
                                        }
                                    }
                                    .padding(8)
                                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
        }
        .frame(width: 680, height: 560)
    }

    private func directionColor(_ dir: ProtocolPacketLogEntry.Direction) -> Color {
        switch dir {
        case .tx: return .blue
        case .rx: return .green
        case .info: return .secondary
        case .error: return .red
        }
    }
}

private struct InspectorMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
