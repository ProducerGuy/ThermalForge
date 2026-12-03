//
//  ThermalForgeApp.swift
//  ThermalForge
//
//  Menu bar app for fan control on Apple Silicon Macs: Mac mini, MacBook, MacBook Pro, Mac Studio, iMac.
//

import SwiftUI
import ThermalForgeCore

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // No Dock icon — menu bar only
        NSApp.setActivationPolicy(.accessory)

        // Prevent duplicate instances
        let bundleID = Bundle.main.bundleIdentifier ?? "com.thermalforge.app"
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if running.count > 1 {
            TFLogger.shared.error("Another instance already running — quitting")
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Reset fans on quit so the daemon doesn't hold stale APP settings — but
        // ONLY if the app owns the hold. A CLI hold (`sudo thermalforge max`) is the
        // user's deliberate, unsupervised choice; quitting the menu bar app must not
        // destroy it — that's the v0.1.7 arbitration feature. Synchronous on purpose:
        // the process is exiting, so an async write would be dropped; both calls are
        // bounded by the sendRaw timeout.
        let client = DaemonClient()
        if let state = try? client.readState(), state.owner == "app" {
            _ = try? client.execute(.resetAuto)
        }
        // owner == "cli" → leave the CLI hold alone; owner == "none" → nothing to reset.
    }
}

@main
struct ThermalForgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            MenuBarLabel(
                state: appState.monitorState,
                maxTemp: appState.maxTemp,
                fahrenheit: appState.useFahrenheit,
                needsDaemonUpdate: appState.daemonVersionMismatch != nil,
                showFanRPM: appState.showFanRPMInMenuBar,
                fans: appState.latestStatus?.fans ?? []
            )
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu Bar Label

struct MenuBarLabel: View {
    let state: MonitorState
    let maxTemp: Float?
    var fahrenheit: Bool = false
    var needsDaemonUpdate: Bool = false
    /// The fans' shared midpoint RPM next to the temperature — `1120 56°` — with no
    /// glyph to spend space on. Off by default: those extra digits cost menu bar
    /// space, and the glyph carries the fan state for users who prefer it.
    var showFanRPM: Bool = false
    var fans: [ThermalStatus.FanStatus] = []

    var body: some View {
        Image(nsImage: MenuBarLabelImage.make(glyph: showFanRPM ? nil : iconName, text: labelText))
            .accessibilityLabel(MenuBarLabelImage.accessibilityLabel(glyph: iconName, text: labelText))
            .overlay(alignment: .topTrailing) {
                // Small dot when the daemon is out of sync — visible without
                // opening the menu, for users who never touch the CLI. An overlay,
                // so it cannot change the item's fixed width.
                if needsDaemonUpdate {
                    Circle()
                        .fill(.orange)
                        .frame(width: 5, height: 5)
                        .offset(x: 3, y: -2)
                } else if showFanRPM && state == .safetyOverride {
                    // The readout mode has no glyph, so without this the 95 °C
                    // override would be invisible until the menu was opened.
                    Circle()
                        .fill(.red)
                        .frame(width: 5, height: 5)
                        .offset(x: 3, y: -2)
                }
            }
    }

    /// `1120 56°` with the readout on, `56°` with it off. The readout is the
    /// tighter of the two: it already says whether the fans are turning, so it
    /// takes no room for an icon and the number sits right against the degrees.
    private var labelText: String {
        let temp = MenuBarFields.tempField(maxTemp, fahrenheit: fahrenheit)
        return showFanRPM ? MenuBarFields.rpmField(fans) + " " + temp : temp
    }

    private var iconName: String {
        switch state {
        case .safetyOverride: return "exclamationmark.triangle.fill"
        case .active: return "fan.fill"
        case .idle: return "fan"
        }
    }
}

