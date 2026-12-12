import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics
import Foundation
import PrismWheelCore

@MainActor
final class ActionExecutor {
    private let clipboard = ClipboardTransaction()
    var onOpenNetworkManager: (() -> Void)?
    var onNetworkRuleUpdated: ((NetworkBlockRule) -> Void)?

    /// Executes a wheel action asynchronously without blocking `CGEventTap` or UI dismissal.
    func execute(
        item: WheelItem,
        triggerModifiersToClear: UInt64
    ) {
        SignpostMetrics.shared.markActionDispatched(label: item.title)

        Task { @MainActor in
            await executePayload(item.action, triggerModifiersToClear: triggerModifiersToClear)
        }
    }

    private func executePayload(
        _ payload: ActionPayload,
        triggerModifiersToClear: UInt64
    ) async {
        switch payload {
        case .hotkey(let keyCode, let modifiers):
            await waitForModifiersToClear(mask: triggerModifiersToClear)
            try? await Task.sleep(for: .milliseconds(20))
            await postSyntheticKeystroke(keyCode: keyCode, flags: CGEventFlags(rawValue: modifiers))

        case .launchOrToggleApp(let bundleID, let appPath):
            await launchOrToggleApp(bundleID: bundleID, appPath: appPath)

        case .openPath(let rawPath, let withAppBundleID):
            openFilePath(rawPath: rawPath, withAppBundleID: withAppBundleID)

        case .openURL(let template):
            await openURLTemplate(template, triggerModifiersToClear: triggerModifiersToClear)

        case .pasteSnippet(let text, let restoreClipboard):
            guard !text.isEmpty else { return }
            await waitForModifiersToClear(mask: triggerModifiersToClear)
            let snapshot = restoreClipboard ? clipboard.captureSnapshot() : nil
            clipboard.writeTemporaryText(text)
            await postSyntheticKeystroke(keyCode: 9, flags: .maskCommand) // Cmd+V
            if let snapshot {
                try? await Task.sleep(for: .milliseconds(150))
                clipboard.restore(snapshot)
            }

        case .transformClipboard(let rule, let autoPaste):
            await waitForModifiersToClear(mask: triggerModifiersToClear)
            let selected = await clipboard.readSelectedText { [weak self] code, flags in
                self?.postSyntheticKeystrokeSync(keyCode: code, flags: flags)
            }
            let sourceText = selected ?? clipboard.currentClipboardString() ?? ""
            guard !sourceText.isEmpty else { return }
            let transformed = TextTransformEngine.transform(sourceText, using: rule)

            if autoPaste {
                let snapshot = clipboard.captureSnapshot()
                clipboard.writeTemporaryText(transformed)
                await postSyntheticKeystroke(keyCode: 9, flags: .maskCommand) // Cmd+V
                try? await Task.sleep(for: .milliseconds(150))
                clipboard.restore(snapshot)
                FeedbackHUDController.shared.show(message: "已清洗并替换粘贴", symbol: "sparkles")
            } else {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(transformed, forType: .string)
                FeedbackHUDController.shared.show(message: "已清洗并写入剪贴板", symbol: "sparkles")
            }

        case .windowAction(let kind):
            if performWindowAction(kind) {
                FeedbackHUDController.shared.show(message: kind.displayName, symbol: "rectangle.split.2x1")
            }

        case .systemAction(let kind):
            performSystemAction(kind)

        case .officeAction(let kind):
            await OfficeWorkflowService.shared.execute(kind)

        case .shiyingAction(let kind):
            await executeShiYingAction(kind, triggerModifiersToClear: triggerModifiersToClear)

        case .networkAction(let kind):
            await executeNetworkAction(kind)

        case .runAppleShortcut(let name, let passSelection):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            var input: String? = nil
            if passSelection {
                await waitForModifiersToClear(mask: triggerModifiersToClear)
                input = await clipboard.readSelectedText { [weak self] code, flags in
                    self?.postSyntheticKeystrokeSync(keyCode: code, flags: flags)
                } ?? clipboard.currentClipboardString()
            }
            runProcessAsync(executable: "/usr/bin/shortcuts", arguments: ["run", trimmed], stdinText: input)

        case .runShellCommand(let command):
            let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            var env = ProcessInfo.processInfo.environment
            if let clip = clipboard.currentClipboardString() {
                env["PRISMWHEEL_CLIPBOARD"] = clip
            }
            runProcessAsync(executable: "/bin/zsh", arguments: ["-lc", trimmed], environment: env)

        case .appMenuCommand(let menuPath):
            performAppMenuCommand(menuPath: menuPath)

        case .macro(let steps):
            await waitForModifiersToClear(mask: triggerModifiersToClear)
            for step in steps {
                if case .macro = step.action { continue }
                await executePayload(step.action, triggerModifiersToClear: 0)
                if step.delayAfterMs > 0 {
                    try? await Task.sleep(for: .milliseconds(step.delayAfterMs))
                }
            }
            FeedbackHUDController.shared.show(message: "工作区连招已完成（\(steps.count) 步）", symbol: "bolt.fill")

        case .submenu, .recentFilesGroup, .clipboardHistoryGroup:
            break
        }
    }

    private func executeNetworkAction(_ kind: NetworkActionKind) async {
        let blocker = AppNetworkBlockerService.shared
        switch kind {
        case .openNetworkManager:
            onOpenNetworkManager?()
            return

        case .toggleFrontmostAppOffline, .relaunchFrontmostOffline, .relaunchFrontmostOnline:
            guard let front = blocker.inspectFrontmostApp() else {
                FeedbackHUDController.shared.show(
                    message: L10n.t("未检测到前台应用", "No frontmost app detected"),
                    symbol: "wifi.exclamationmark"
                )
                return
            }

            let currentlyOffline = blocker.isCurrentlyOffline(bundleID: front.bundleID)
            let wantOffline: Bool
            switch kind {
            case .toggleFrontmostAppOffline: wantOffline = !currentlyOffline
            case .relaunchFrontmostOffline: wantOffline = true
            case .relaunchFrontmostOnline: wantOffline = false
            case .openNetworkManager: return
            }

            let res: AppNetworkBlockerService.ResultMessage
            if wantOffline {
                res = await blocker.relaunchOffline(appPath: front.appPath, bundleID: front.bundleID, appName: front.appName)
            } else {
                res = await blocker.relaunchOnline(appPath: front.appPath, bundleID: front.bundleID, appName: front.appName)
            }
            FeedbackHUDController.shared.show(
                message: res.message,
                symbol: wantOffline ? "wifi.slash" : "wifi"
            )
            if res.success {
                onNetworkRuleUpdated?(
                    NetworkBlockRule(
                        appName: front.appName,
                        bundleID: front.bundleID,
                        appPath: front.appPath,
                        blockInboundFirewall: false,
                        isOfflineActive: wantOffline
                    )
                )
            }
        }
    }

    // MARK: - Frontmost App Menu Bar Direct Trigger (AXMenuBar)

    /// Triggers any top menu bar item of the frontmost app by path (e.g. "图层 > 栅格化" or "File > Export...").
    private func performAppMenuCommand(menuPath: String) {
        guard AXIsProcessTrusted(),
              let frontApp = NSWorkspace.shared.frontmostApplication
        else { return }

        let components = menuPath
            .replacingOccurrences(of: "→", with: ">")
            .replacingOccurrences(of: "/", with: ">")
            .split(separator: ">")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !components.isEmpty else { return }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var menuBarObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXMenuBarAttribute as CFString, &menuBarObj) == .success,
              let menuBarRef = menuBarObj
        else { return }

        var currentContainer = menuBarRef as! AXUIElement
        for (idx, targetName) in components.enumerated() {
            guard let matchedItem = findMenuChild(in: currentContainer, matching: targetName) else {
                return
            }
            if idx == components.count - 1 {
                AXUIElementPerformAction(matchedItem, kAXPressAction as CFString)
                return
            }
            // Descend into submenu container
            var subChildrenObj: CFTypeRef?
            guard AXUIElementCopyAttributeValue(matchedItem, kAXChildrenAttribute as CFString, &subChildrenObj) == .success,
                  let subChildren = subChildrenObj as? [AXUIElement],
                  let submenu = subChildren.first
            else {
                return
            }
            currentContainer = submenu
        }
    }

    private func findMenuChild(in container: AXUIElement, matching name: String) -> AXUIElement? {
        var childrenObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(container, kAXChildrenAttribute as CFString, &childrenObj) == .success,
              let children = childrenObj as? [AXUIElement]
        else { return nil }

        let lowered = name.lowercased()
        // Pass 1: exact case-insensitive match
        for child in children {
            if let title = axTitle(of: child)?.lowercased(), title == lowered {
                return child
            }
        }
        // Pass 2: prefix / contains match (handy for trailing "..." like "Export...")
        for child in children {
            if let title = axTitle(of: child)?.lowercased(), title.hasPrefix(lowered) || title.contains(lowered) {
                return child
            }
        }
        return nil
    }

    private func axTitle(of element: AXUIElement) -> String? {
        var titleObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleObj) == .success else {
            return nil
        }
        return titleObj as? String
    }

    // MARK: - Native AXUIElement Window Tiling (3-Step Size -> Position -> Size + Chromium AXEnhancedUI Fix)

    @discardableResult
    private func performWindowAction(_ kind: WindowActionKind) -> Bool {
        guard AXIsProcessTrusted() else {
            NSSound.beep()
            FeedbackHUDController.shared.show(
                message: "窗口分屏需要辅助功能权限：请在系统设置重新勾选 PrismWheel",
                symbol: "exclamationmark.triangle.fill",
                isWarning: true,
                durationMs: 2400
            )
            return false
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            return false
        }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        guard let window = resolveTargetWindow(for: appElement) else {
            FeedbackHUDController.shared.show(
                message: "当前应用没有可调整大小的窗口",
                symbol: "macwindow.badge.exclamationmark",
                isWarning: true,
                durationMs: 1600
            )
            return false
        }

        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return false }

        let currentScreen = screenForWindow(window, primaryHeight: primaryHeight) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen = currentScreen else { return false }

        let targetScreen: NSScreen
        if kind == .nextDisplay, NSScreen.screens.count > 1,
           let idx = NSScreen.screens.firstIndex(of: screen)
        {
            targetScreen = NSScreen.screens[(idx + 1) % NSScreen.screens.count]
        } else {
            targetScreen = screen
        }

        let vf = targetScreen.visibleFrame
        // Convert AppKit bottom-left visibleFrame to AX top-left rect
        let axMinX = vf.minX
        let axMinY = primaryHeight - vf.maxY
        let w = vf.width
        let h = vf.height

        let targetRect: CGRect
        switch kind {
        case .leftHalf:
            targetRect = CGRect(x: axMinX, y: axMinY, width: floor(w / 2.0), height: h)
        case .rightHalf:
            targetRect = CGRect(x: axMinX + floor(w / 2.0), y: axMinY, width: ceil(w / 2.0), height: h)
        case .maximize:
            targetRect = CGRect(x: axMinX, y: axMinY, width: w, height: h)
        case .center80:
            let cw = floor(w * 0.80)
            let ch = floor(h * 0.80)
            targetRect = CGRect(x: axMinX + floor((w - cw) / 2.0), y: axMinY + floor((h - ch) / 2.0), width: cw, height: ch)
        case .nextDisplay:
            let cw = floor(w * 0.82)
            let ch = floor(h * 0.82)
            targetRect = CGRect(x: axMinX + floor((w - cw) / 2.0), y: axMinY + floor((h - ch) / 2.0), width: cw, height: ch)
        }

        // Workaround for Chromium / Electron (Chrome, Antigravity, ChatGPT, VS Code):
        // Temporarily disable AXEnhancedUserInterface while resizing/moving so animations don't reject AXSize.
        let enhancedAttr = "AXEnhancedUserInterface" as CFString
        var wasEnhanced = false
        var enhancedVal: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, enhancedAttr, &enhancedVal) == .success,
           let boolNum = enhancedVal as? Bool, boolNum
        {
            wasEnhanced = true
            AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanFalse)
        }
        defer {
            if wasEnhanced {
                AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanTrue)
            }
        }

        // Industry-standard 3-step sequence: Size -> Position -> Size
        // Prevents WindowServer from clamping an oversized window back inside the screen when moving to Right Half or another monitor.
        var origin = CGPoint(x: targetRect.origin.x, y: targetRect.origin.y)
        var size = CGSize(width: targetRect.size.width, height: targetRect.size.height)

        var ok = false
        if let sizeVal = AXValueCreate(.cgSize, &size) {
            if AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal) == .success {
                ok = true
            }
        }
        if let posVal = AXValueCreate(.cgPoint, &origin) {
            if AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal) == .success {
                ok = true
            }
        }
        if let sizeVal2 = AXValueCreate(.cgSize, &size) {
            if AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal2) == .success {
                ok = true
            }
        }

        if !ok {
            FeedbackHUDController.shared.show(
                message: "该窗口不支持自动分屏（可能处于全屏或受系统保护）",
                symbol: "exclamationmark.triangle.fill",
                isWarning: true,
                durationMs: 1800
            )
        }
        return ok
    }

    private func resolveTargetWindow(for appElement: AXUIElement) -> AXUIElement? {
        var focusedObj: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedObj) == .success,
           let ref = focusedObj
        {
            return (ref as! AXUIElement)
        }
        var mainObj: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &mainObj) == .success,
           let ref = mainObj
        {
            return (ref as! AXUIElement)
        }
        var windowsObj: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsObj) == .success,
           let windows = windowsObj as? [AXUIElement]
        {
            for win in windows {
                var subroleObj: CFTypeRef?
                if AXUIElementCopyAttributeValue(win, kAXSubroleAttribute as CFString, &subroleObj) == .success,
                   let subrole = subroleObj as? String,
                   subrole == (kAXStandardWindowSubrole as String)
                {
                    return win
                }
            }
            return windows.first
        }
        return nil
    }

    private func screenForWindow(_ window: AXUIElement, primaryHeight: CGFloat) -> NSScreen? {
        var posObj: CFTypeRef?
        var sizeObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posObj) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeObj) == .success,
              let posRef = posObj,
              let sizeRef = sizeObj
        else { return nil }

        var pt = CGPoint.zero
        var sz = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &pt)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &sz)

        let centerAppKit = NSPoint(
            x: pt.x + sz.width / 2.0,
            y: primaryHeight - (pt.y + sz.height / 2.0)
        )
        return NSScreen.screens.first { $0.frame.contains(centerAppKit) }
    }

    // MARK: - Native System Accelerators (Color Sampler, Screenshots, Appearance, Mute)

    private func performSystemAction(_ kind: SystemActionKind) {
        switch kind {
        case .colorSamplerHex:
            let sampler = NSColorSampler()
            sampler.show { selectedColor in
                guard let srgb = selectedColor?.usingColorSpace(.sRGB) else { return }
                let r = Int(round(srgb.redComponent * 255))
                let g = Int(round(srgb.greenComponent * 255))
                let b = Int(round(srgb.blueComponent * 255))
                let hex = String(format: "#%02X%02X%02X", r, g, b)
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(hex, forType: .string)
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                Task { @MainActor in
                    FeedbackHUDController.shared.show(message: "已复制色值 \(hex)", swatchHex: hex)
                }
            }

        case .screenshotToClipboard:
            runProcessAsync(executable: "/usr/sbin/screencapture", arguments: ["-i", "-c"])

        case .screenshotToDesktop:
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let filename = "PrismWheel_\(formatter.string(from: Date())).png"
            let path = (NSHomeDirectory() as NSString).appendingPathComponent("Desktop/\(filename)")
            runProcessAsync(executable: "/usr/sbin/screencapture", arguments: ["-i", path])

        case .toggleAppearance:
            runProcessAsync(
                executable: "/usr/bin/osascript",
                arguments: ["-e", "tell app \"System Events\" to tell appearance preferences to set dark mode to not dark mode"]
            )

        case .toggleMute:
            runProcessAsync(
                executable: "/usr/bin/osascript",
                arguments: ["-e", "set volume output muted (not (output muted of (get volume settings)))"]
            )
        }
    }

    private func runProcessAsync(
        executable: String,
        arguments: [String],
        stdinText: String? = nil,
        environment: [String: String]? = nil
    ) {
        Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            if let environment {
                process.environment = environment
            }
            if let stdinText, let data = stdinText.data(using: .utf8) {
                let pipe = Pipe()
                process.standardInput = pipe
                try? process.run()
                pipe.fileHandleForWriting.write(data)
                try? pipe.fileHandleForWriting.close()
            } else {
                try? process.run()
            }
        }
    }

    // MARK: - ShiYing (拾影 v1.7.4+) Chrome Extension Bridge

    /// Triggers any ShiYing Chrome extension command seamlessly via the single `⌃⇧Y` (`MacCtrl+Shift+Y`)
    /// offscreen clipboard command bus, then restores the user's original clipboard automatically.
    private func executeShiYingAction(_ kind: ShiYingActionKind, triggerModifiersToClear: UInt64) async {
        await waitForModifiersToClear(mask: triggerModifiersToClear)
        let snapshot = clipboard.captureSnapshot()
        clipboard.writeTemporaryText("__PRISMWHEEL_SHIYING__:\(kind.rawValue)")

        // Give pasteboard a brief tick to sync, then inject Ctrl+Shift+Y (kVK_ANSI_Y = 16)
        try? await Task.sleep(for: .milliseconds(25))
        await postSyntheticKeystroke(keyCode: 16, flags: [.maskControl, .maskShift])

        FeedbackHUDController.shared.show(
            message: "拾影 · \(kind.shortBadge)",
            symbol: kind.symbolName,
            durationMs: 1400
        )

        // Restore the user's previous clipboard after Chrome's offscreen bridge has consumed the command
        try? await Task.sleep(for: .milliseconds(340))
        clipboard.restore(snapshot)
    }

    // MARK: - Synthetic Keystroke Injection (Task Book 3.5)

    private func waitForModifiersToClear(mask: UInt64) async {
        let relevant = mask & ModifierMask.allRelevant
        guard relevant != 0 else { return }
        let deadline = DispatchTime.now().uptimeNanoseconds + 120_000_000
        while DispatchTime.now().uptimeNanoseconds < deadline {
            let current = CGEventSource.flagsState(.hidSystemState).rawValue & relevant
            if current == 0 {
                return
            }
            try? await Task.sleep(for: .milliseconds(8))
        }
    }

    /// Posts a reliable synthetic shortcut compatible with Safari, Chrome/Chromium, Affinity, and Electron apps.
    /// Uses `.cgAnnotatedSessionEventTap` + clean 18ms keyDown/keyUp separation and Accessibility verification.
    private func postSyntheticKeystroke(keyCode: UInt16, flags: CGEventFlags) async {
        guard AXIsProcessTrusted() else {
            NSSound.beep()
            FeedbackHUDController.shared.show(
                message: "请在「系统设置 → 辅助功能」重新勾选 PrismWheel",
                symbol: "exclamationmark.triangle.fill",
                isWarning: true,
                durationMs: 2400
            )
            return
        }
        guard let source = CGEventSource(stateID: .combinedSessionState) ?? CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false)
        else {
            return
        }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.setIntegerValueField(.eventSourceUserData, value: SyntheticEventTag.value)
        keyUp.setIntegerValueField(.eventSourceUserData, value: SyntheticEventTag.value)

        keyDown.post(tap: .cgAnnotatedSessionEventTap)
        try? await Task.sleep(for: .milliseconds(18))
        keyUp.post(tap: .cgAnnotatedSessionEventTap)
    }

    private func postSyntheticKeystrokeSync(keyCode: UInt16, flags: CGEventFlags) {
        guard AXIsProcessTrusted(),
              let source = CGEventSource(stateID: .combinedSessionState) ?? CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false)
        else {
            return
        }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.setIntegerValueField(.eventSourceUserData, value: SyntheticEventTag.value)
        keyUp.setIntegerValueField(.eventSourceUserData, value: SyntheticEventTag.value)

        keyDown.post(tap: .cgAnnotatedSessionEventTap)
        keyUp.post(tap: .cgAnnotatedSessionEventTap)
    }

    // MARK: - App / File / URL Actions

    private func launchOrToggleApp(bundleID: String, appPath: String?) async {
        let workspace = NSWorkspace.shared
        let running = workspace.runningApplications.first(where: {
            $0.bundleIdentifier?.lowercased() == bundleID.lowercased()
        })

        // Resolve the app bundle URL (prefer running bundleURL, then explicit appPath, then LaunchServices lookup)
        var targetURL: URL? = running?.bundleURL
        if targetURL == nil, let path = appPath, !path.isEmpty {
            let expanded = (path as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath: expanded) {
                targetURL = URL(fileURLWithPath: expanded)
            }
        }
        if targetURL == nil, !bundleID.isEmpty {
            targetURL = workspace.urlForApplication(withBundleIdentifier: bundleID)
        }

        if let running {
            if running.isHidden {
                running.unhide()
            }
            // If all windows of this running app are minimized to the Dock, unminimize the primary one via AX
            unminimizeWindowIfNeeded(pid: running.processIdentifier)
        }

        // Always go through NSWorkspace.openApplication(at:configuration:) even when already running!
        // Unlike bare `running.activate(options: [])` (which macOS 14+ silently ignores from LSUIElement apps
        // and never reopens red-button-closed windows like WeChat / Douyin / Safari / Finder),
        // `openApplication` sends LaunchServices' Dock-click `kAEReopenApplication` + forced Space switch.
        if let url = targetURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            let launched = try? await workspace.openApplication(at: url, configuration: config)
            let target = launched ?? running
            target?.unhide()
            target?.activate(options: [.activateAllWindows])
            if let pid = target?.processIdentifier {
                raiseFrontWindowIfNeeded(pid: pid)
            }
        } else if let running {
            running.activate(options: [.activateAllWindows])
            raiseFrontWindowIfNeeded(pid: running.processIdentifier)
        }
    }

    /// Unminimizes a running app's window if all of its windows are currently minimized in the Dock.
    private func unminimizeWindowIfNeeded(pid: pid_t) {
        guard AXIsProcessTrusted() else { return }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.08)

        var windowsObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsObj) == .success,
              let windows = windowsObj as? [AXUIElement],
              !windows.isEmpty
        else { return }

        var hasVisibleWindow = false
        var firstMinimized: AXUIElement?
        for win in windows {
            var minObj: CFTypeRef?
            let isMin = (AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minObj) == .success)
                && ((minObj as? Bool) == true)
            if isMin {
                if firstMinimized == nil { firstMinimized = win }
            } else {
                hasVisibleWindow = true
            }
        }

        if !hasVisibleWindow, let minimizedWin = firstMinimized {
            AXUIElementSetAttributeValue(minimizedWin, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            AXUIElementPerformAction(minimizedWin, kAXRaiseAction as CFString)
        }
    }

    private func raiseFrontWindowIfNeeded(pid: pid_t) {
        guard AXIsProcessTrusted() else { return }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.08)
        if let win = resolveTargetWindow(for: appElement) {
            var minObj: CFTypeRef?
            if AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minObj) == .success,
               (minObj as? Bool) == true
            {
                AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            AXUIElementPerformAction(win, kAXRaiseAction as CFString)
        }
    }

    private func openFilePath(rawPath: String, withAppBundleID: String?) {
        let expanded = (rawPath as NSString).expandingTildeInPath
        let fileURL = URL(fileURLWithPath: expanded)
        let workspace = NSWorkspace.shared

        if let appID = withAppBundleID,
           !appID.isEmpty,
           let appURL = workspace.urlForApplication(withBundleIdentifier: appID)
        {
            workspace.open([fileURL], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(fileURL)
        }
    }

    private func openURLTemplate(_ template: String, triggerModifiersToClear: UInt64) async {
        var selection: String?
        if template.contains("{selection}") {
            await waitForModifiersToClear(mask: triggerModifiersToClear)
            selection = await clipboard.readSelectedText { [weak self] code, flags in
                self?.postSyntheticKeystrokeSync(keyCode: code, flags: flags)
            }
            if selection == nil || selection?.isEmpty == true {
                selection = clipboard.currentClipboardString()
            }
        }
        let clip = template.contains("{clipboard}") ? clipboard.currentClipboardString() : nil
        let rendered = TextTransformEngine.renderURLTemplate(template, selection: selection, clipboard: clip)
        if let url = URL(string: rendered) {
            NSWorkspace.shared.open(url)
        }
    }
}
