import SwiftUI
import AppKit
import EarDeskCore

final class EarDeskAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }
}

@main
struct EarDeskApp: App {
    @NSApplicationDelegateAdaptor(EarDeskAppDelegate.self) private var appDelegate
    @State private var coordinator = EarphoneCoordinator()
    @AppStorage("earDeskAppearanceStyle") private var appearanceRaw: String = AppAppearanceStyle.liquidGlass.rawValue

    private var appearanceStyle: AppAppearanceStyle {
        AppAppearanceStyle(rawValue: appearanceRaw) ?? .liquidGlass
    }

    var body: some Scene {
        Window("EarDesk", id: "main") {
            MainWindowView(coordinator: coordinator)
                .environment(\.earDeskAppearanceStyle, appearanceStyle)
                .frame(minWidth: 760, minHeight: 620)
                .adaptiveWindowBackground(appearanceStyle)
                .onAppear {
                    coordinator.start()
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 920, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Earphones") {
                Button("Scan & Refresh Devices") {
                    coordinator.refreshAll()
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                if let device = coordinator.selectedDevice {
                    ForEach(device.profile.supportedListeningModes) { mode in
                        Button("Switch to \(mode.displayName)") {
                            coordinator.setListeningMode(mode, for: device.id)
                        }
                    }
                }
            }

            CommandGroup(after: .sidebar) {
                Menu("Appearance Style") {
                    ForEach(AppAppearanceStyle.allCases) { style in
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                appearanceRaw = style.rawValue
                            }
                        } label: {
                            if appearanceStyle == style {
                                Label(style.displayName, systemImage: "checkmark")
                            } else {
                                Text(style.displayName)
                            }
                        }
                    }
                }
            }
        }

        // Native macOS Settings Window (⌘,)
        Settings {
            EarDeskSettingsView(isPresentedAsSheet: false)
                .environment(\.earDeskAppearanceStyle, appearanceStyle)
        }

        // Control Center Menu Bar Companion
        MenuBarExtra {
            MenuBarPopoverView(coordinator: coordinator)
                .environment(\.earDeskAppearanceStyle, appearanceStyle)
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)
    }

    @ViewBuilder
    private var menuBarLabel: some View {
        let icon = coordinator.primaryActiveDevice?.profile.formFactor.sfSymbol ?? "airpodspro"
        if let pct = coordinator.connectedDevices.first?.battery.summaryPercentage {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
            }
        } else {
            Image(systemName: icon)
        }
    }
}
