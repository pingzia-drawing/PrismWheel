import AppKit
import Foundation
import PrismWheelCore

/// Manages per-app network isolation on macOS without requiring a paid $99 Apple Developer Network Extension:
/// 1. Offline Sandbox Mode (`sandbox-exec` `(deny network*)`): relaunches a target `.app` with 100% outbound + inbound socket blocking.
/// 2. System Application Firewall (`socketfilterfw`): manages macOS built-in inbound connection blocking with admin consent.
@MainActor
final class AppNetworkBlockerService {
    static let shared = AppNetworkBlockerService()

    /// Bundle IDs currently launched by PrismWheel inside an offline network-denied sandbox.
    private(set) var offlineBundleIDs: Set<String> = []
    private var offlinePIDs: [String: Int32] = [:]

    /// System apps that must never be killed or blocked to keep macOS usable.
    static let protectedBundleIDs: Set<String> = [
        "com.prismwheel.app",
        "com.apple.finder",
        "com.apple.loginwindow",
        "com.apple.systempreferences",
        "com.apple.SystemSettings",
        "com.apple.dock",
        "com.apple.WindowManager",
        "com.apple.ControlCenter"
    ]

    struct ResultMessage {
        let success: Bool
        let message: String
    }

    private init() {}

    func isProtected(bundleID: String) -> Bool {
        if let own = Bundle.main.bundleIdentifier, own.caseInsensitiveCompare(bundleID) == .orderedSame {
            return true
        }
        return Self.protectedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    func isCurrentlyOffline(bundleID: String) -> Bool {
        let key = bundleID.lowercased()
        guard offlineBundleIDs.contains(key) else { return false }
        if let pid = offlinePIDs[key] {
            if kill(pid, 0) != 0 {
                offlineBundleIDs.remove(key)
                offlinePIDs.removeValue(forKey: key)
                return false
            }
        }
        return true
    }

    /// Terminates any running instance of the app and relaunches it inside a macOS `deny network*` sandbox.
    func relaunchOffline(appPath: String, bundleID: String, appName: String) async -> ResultMessage {
        if isProtected(bundleID: bundleID) {
            return ResultMessage(
                success: false,
                message: L10n.t("系统核心应用「\(appName)」受保护，禁止断网", "Protected system app \"\(appName)\" cannot be blocked")
            )
        }

        guard let execPath = resolveExecutablePath(appPath: appPath) else {
            return ResultMessage(
                success: false,
                message: L10n.t("找不到「\(appName)」的可执行文件", "Executable not found for \"\(appName)\"")
            )
        }

        await terminateAppInstances(bundleID: bundleID)

        let profile = "(version 1)(allow default)(deny network*)"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        proc.arguments = ["-p", profile, execPath]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
            let key = bundleID.lowercased()
            offlineBundleIDs.insert(key)
            offlinePIDs[key] = proc.processIdentifier
            return ResultMessage(
                success: true,
                message: L10n.t("已断网重启「\(appName)」（离线沙盒已阻断出入站网络）", "Relaunched \"\(appName)\" offline (network blocked)")
            )
        } catch {
            return ResultMessage(
                success: false,
                message: L10n.t("离线启动失败：\(error.localizedDescription)", "Offline launch failed: \(error.localizedDescription)")
            )
        }
    }

    /// Terminates the offline sandboxed instance and relaunches the app normally with full network access.
    func relaunchOnline(appPath: String, bundleID: String, appName: String) async -> ResultMessage {
        let key = bundleID.lowercased()
        if let pid = offlinePIDs[key] {
            kill(pid, SIGTERM)
        }
        await terminateAppInstances(bundleID: bundleID)
        offlineBundleIDs.remove(key)
        offlinePIDs.removeValue(forKey: key)

        let url = URL(fileURLWithPath: appPath)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true

        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
            return ResultMessage(
                success: true,
                message: L10n.t("已恢复联网并重启「\(appName)」", "Restored online access for \"\(appName)\"")
            )
        } catch {
            return ResultMessage(
                success: false,
                message: L10n.t("恢复启动失败：\(error.localizedDescription)", "Restore failed: \(error.localizedDescription)")
            )
        }
    }

    /// Adds or removes an inbound block rule in macOS built-in Application Firewall (`socketfilterfw`).
    func setInboundFirewallBlocked(appPath: String, blocked: Bool) async -> ResultMessage {
        let escaped = shellSingleQuoted(appPath)
        let fw = "/usr/libexec/ApplicationFirewall/socketfilterfw"
        let shellCmd = blocked
            ? "\(fw) --setglobalstate on && \(fw) --add \(escaped) && \(fw) --blockapp \(escaped)"
            : "\(fw) --unblockapp \(escaped)"

        let appleScript = "do shell script \"\(appleScriptEscaped(shellCmd))\" with administrator privileges"
        let ok = await runOsaScript(appleScript)
        if ok {
            return ResultMessage(
                success: true,
                message: blocked
                    ? L10n.t("已开启系统防火墙入站拦截", "Enabled macOS Firewall inbound block")
                    : L10n.t("已取消系统防火墙入站拦截", "Removed macOS Firewall inbound block")
            )
        }
        return ResultMessage(
            success: false,
            message: L10n.t("管理员授权已取消或防火墙更新失败", "Admin authorization cancelled or firewall update failed")
        )
    }

    /// Inspects the frontmost application and returns (appName, bundleID, appPath).
    func inspectFrontmostApp() -> (appName: String, bundleID: String, appPath: String)? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier,
              let url = app.bundleURL
        else { return nil }
        let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
        return (name, bundleID, url.path)
    }

    private func resolveExecutablePath(appPath: String) -> String? {
        let bundleURL = URL(fileURLWithPath: appPath)
        if let bundle = Bundle(url: bundleURL), let execURL = bundle.executableURL,
           FileManager.default.isExecutableFile(atPath: execURL.path) {
            return execURL.path
        }
        let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        if let dict = NSDictionary(contentsOf: infoURL),
           let execName = dict["CFBundleExecutable"] as? String {
            let candidate = bundleURL.appendingPathComponent("Contents/MacOS/\(execName)").path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private func terminateAppInstances(bundleID: String) async {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        for app in running {
            app.terminate()
        }
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline {
            let stillRunning = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            if stillRunning.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
            app.forceTerminate()
        }
        try? await Task.sleep(for: .milliseconds(150))
    }

    private func runOsaScript(_ script: String) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = ["-e", script]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    private func shellSingleQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptEscaped(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
