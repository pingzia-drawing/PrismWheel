import AppKit
@preconcurrency import ApplicationServices
import Carbon
import Foundation
import Observation

@MainActor
@Observable
final class PermissionManager {
    var hasAccessibility: Bool = false
    var hasInputMonitoring: Bool = false
    var isSecureInputEnabled: Bool = false

    private var refreshTimer: Timer?

    var isFullyAuthorized: Bool {
        hasAccessibility && hasInputMonitoring
    }

    func refresh() {
        hasAccessibility = AXIsProcessTrusted()
        hasInputMonitoring = CGPreflightListenEventAccess()
        isSecureInputEnabled = IsSecureEventInputEnabled()
    }

    func requestAccessibilityPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openAccessibilitySettings()
        refresh()
    }

    func requestInputMonitoringPrompt() {
        _ = CGRequestListenEventAccess()
        openInputMonitoringSettings()
        refresh()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Runs lightweight 1s polling ONLY while Onboarding/Permission UI is visible (zero idle CPU).
    func startForegroundPolling(onAuthorized: @escaping @MainActor () -> Void) {
        stopPolling()
        refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let wasAuthorized = self.isFullyAuthorized
                self.refresh()
                if !wasAuthorized && self.isFullyAuthorized {
                    onAuthorized()
                }
            }
        }
    }

    func stopPolling() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }
}
