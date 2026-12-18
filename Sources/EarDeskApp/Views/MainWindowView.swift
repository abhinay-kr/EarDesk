import SwiftUI
import EarDeskCore

struct MainWindowView: View {
    @Bindable var coordinator: EarphoneCoordinator
    @AppStorage("earDeskAppearanceStyle") private var appearanceRaw: String = AppAppearanceStyle.liquidGlass.rawValue

    @State private var showingCatalog = false
    @State private var showingMoreInfo = false
    @State private var showingInspector = false
    @State private var showingSettings = false
    @State private var editingCustomProfileFor: DiscoveredEarphone?
    @State private var showingNewCustomProfile = false

    private var appearanceStyle: AppAppearanceStyle {
        AppAppearanceStyle(rawValue: appearanceRaw) ?? .liquidGlass
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(
                coordinator: coordinator,
                onOpenCatalog: { showingCatalog = true },
                onAddCustomProfile: { showingNewCustomProfile = true }
            )
            .navigationSplitViewColumnWidth(min: 215, ideal: 235, max: 270)
        } detail: {
            ZStack(alignment: .bottom) {
                if let device = coordinator.selectedDevice {
                    DeviceDetailView(
                        coordinator: coordinator,
                        device: device,
                        onOpenMoreInfo: { showingMoreInfo = true },
                        onOpenInspector: { showingInspector = true },
                        onEditCustomProfile: { editingCustomProfileFor = device }
                    )
                } else {
                    emptyStateView
                }

                if let message = coordinator.statusBannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.accentColor)
                        Text(message)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .liquidGlassPill(interactive: false)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: coordinator.statusBannerMessage)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbarBackground(appearanceStyle == .liquidGlass ? .hidden : .automatic, for: .windowToolbar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    coordinator.refreshAll()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Scan paired Bluetooth earphones and refresh telemetry")
                .disabled(coordinator.isRefreshing)

                if let device = coordinator.selectedDevice {
                    Menu {
                        Button {
                            showingMoreInfo = true
                        } label: {
                            Label("All Specs, Find My & Touch Controls", systemImage: "info.circle")
                        }

                        Button {
                            showingInspector = true
                        } label: {
                            Label("Bluetooth & Protocol Inspector", systemImage: "cpu")
                        }

                        Button {
                            editingCustomProfileFor = device
                        } label: {
                            Label("Customize Profile…", systemImage: "slider.horizontal.3")
                        }

                        Divider()

                        Menu {
                            ForEach(AppAppearanceStyle.allCases) { style in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        appearanceRaw = style.rawValue
                                    }
                                } label: {
                                    if appearanceStyle == style {
                                        Label(style.displayName, systemImage: "checkmark")
                                    } else {
                                        Label(style.displayName, systemImage: style.sfSymbol)
                                    }
                                }
                            }
                        } label: {
                            Label("Appearance (\(appearanceStyle.displayName))", systemImage: appearanceStyle.sfSymbol)
                        }

                        Button {
                            showingSettings = true
                        } label: {
                            Label("Settings…", systemImage: "gearshape")
                        }

                        Divider()

                        Button {
                            showingCatalog = true
                        } label: {
                            Label("Explore Supported Earphones", systemImage: "square.grid.2x2")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .help("More specs, tools, and diagnostics")
                } else {
                    Button {
                        showingCatalog = true
                    } label: {
                        Label("Supported Devices", systemImage: "square.grid.2x2")
                    }
                }
            }
        }
        .sheet(isPresented: $showingCatalog) {
            DeviceCatalogSheet(coordinator: coordinator)
        }
        .sheet(isPresented: $showingMoreInfo) {
            if let device = coordinator.selectedDevice {
                DeviceSpecsSheet(
                    coordinator: coordinator,
                    device: device,
                    onOpenInspector: { showingInspector = true },
                    onEditCustomProfile: { editingCustomProfileFor = device }
                )
            }
        }
        .sheet(isPresented: $showingInspector) {
            if let device = coordinator.selectedDevice {
                HardwareInspectorSheet(coordinator: coordinator, device: device)
            }
        }
        .sheet(item: $editingCustomProfileFor) { device in
            CustomProfileSheet(coordinator: coordinator, existingDevice: device)
        }
        .sheet(isPresented: $showingNewCustomProfile) {
            CustomProfileSheet(coordinator: coordinator, existingDevice: nil)
        }
        .sheet(isPresented: $showingSettings) {
            EarDeskSettingsView(isPresentedAsSheet: true)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 18) {
            EarphoneArtworkView(
                formFactor: .stemEarbuds,
                listeningMode: .noiseCancellation,
                isConnected: true,
                size: 118
            )

            VStack(spacing: 6) {
                Text("No Earphones Found")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                Text("Connect your Bluetooth earphones to view and control ANC, Transparency, and sound features.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            HStack(spacing: 10) {
                Button("Refresh") {
                    coordinator.refreshAll()
                }
                .buttonStyle(.borderedProminent)

                Button("Explore Catalog") {
                    showingCatalog = true
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EarDeskBackdrop(listeningMode: .noiseCancellation, isConnected: true))
    }
}
