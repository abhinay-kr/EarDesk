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

    var body: some Scene {
        Window("EarDesk", id: "main") {
            MainWindowView(coordinator: coordinator)
                .frame(minWidth: 760, minHeight: 540)
                .liquidWindowBackground()
                .onAppear {
                    coordinator.start()
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 920, height: 640)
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
        }

        // Apple Control Center-inspired Menu Bar Companion
        MenuBarExtra {
            MenuBarPopoverView(coordinator: coordinator)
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
