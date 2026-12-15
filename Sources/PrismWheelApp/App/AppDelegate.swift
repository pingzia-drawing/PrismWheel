import AppKit
import PrismWheelCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ProfileStore()
    private var configuration: WheelConfiguration = .starterDefault()
    private let permissionManager = PermissionManager()
    private let actionExecutor = ActionExecutor()

    private var overlayController: OverlayPanelController?
    private var inputHookService: InputHookService?
    private var statusItem: NSStatusItem?
    private var statusInfoMenuItem: NSMenuItem?
    private var pauseMenuItem: NSMenuItem?

    private var editorWindow: NSWindow?
    private var editorViewModel: EditorViewModel?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.applicationIconImage = BrandIcon.appIconImage
        configuration = store.loadOrCreateDefault()
        L10n.current = configuration.language
        setupMainMenu()
        // Persist any v1/v2 -> v3 trigger migration immediately.
        try? store.save(configuration)
        DynamicGroupProvider.shared.startMonitoringClipboard()
        permissionManager.refresh()

        let overlay = OverlayPanelController(config: configuration, actionExecutor: actionExecutor)
        let hook = InputHookService(triggerConfig: configuration.trigger)

        hook.onEvent = { [weak overlay] event in
            overlay?.handle(event)
        }
        hook.onBackendChanged = { [weak self] _ in
            self?.updateStatusInfoMenuItem()
        }
        overlay.onActiveStateChanged = { [weak hook] isActive in
            hook?.isWheelActive = isActive
        }

        self.overlayController = overlay
        self.inputHookService = hook

        actionExecutor.onOpenNetworkManager = { [weak self] in
            self?.openEditor(initialTab: .network)
        }
        actionExecutor.onNetworkRuleUpdated = { [weak self] rule in
            self?.upsertNetworkRule(rule)
        }

        setupStatusItem()

        // Always attempt starting the input engine (with automatic NSEvent fallback),
        // even if TCC preflight status lags behind.
        _ = hook.start()
        updateStatusInfoMenuItem()

        if !permissionManager.isFullyAuthorized {
            showOnboardingWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        inputHookService?.stop()
        permissionManager.stopPolling()
        DynamicGroupProvider.shared.stopMonitoringClipboard()
    }

    /// Installs a standard macOS Edit & Window main menu so Cmd+C / Cmd+V / Cmd+X / Cmd+A / Cmd+Z / Shift+Cmd+Z / Cmd+W
    /// work natively inside TextField, TextEditor, and the Wheel Editor even though PrismWheel is an LSUIElement menu bar app.
    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.t("隐藏 PrismWheel", "Hide PrismWheel"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.t("退出 PrismWheel", "Quit PrismWheel"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (enables Cmd+Z/Shift+Cmd+Z undo/redo & Cmd+C/V/X/A in every TextField/TextEditor!)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: L10n.t("编辑", "Edit"))

        let undoItem = NSMenuItem(title: L10n.t("撤销", "Undo"), action: #selector(performSmartUndo), keyEquivalent: "z")
        undoItem.target = self
        editMenu.addItem(undoItem)

        let redoItem = NSMenuItem(title: L10n.t("重做", "Redo"), action: #selector(performSmartRedo), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        redoItem.target = self
        editMenu.addItem(redoItem)

        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.t("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L10n.t("拷贝", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L10n.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")

        let pastePlainItem = NSMenuItem(
            title: L10n.t("粘贴并匹配样式", "Paste and Match Style"),
            action: #selector(NSTextView.pasteAsPlainText(_:)),
            keyEquivalent: "V"
        )
        pastePlainItem.keyEquivalentModifierMask = [.command, .option, .shift]
        editMenu.addItem(pastePlainItem)

        editMenu.addItem(withTitle: L10n.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.t("窗口", "Window"))
        windowMenu.addItem(withTitle: L10n.t("关闭窗口", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func performSmartUndo() {
        // If actively editing text inside an NSTextView that has text undo history, undo text first.
        if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
           let textUndo = textView.undoManager,
           textUndo.canUndo
        {
            textUndo.undo()
            return
        }
        // Otherwise undo the last wheel editor action (slice delete / reorder / group edit / profile delete).
        if editorWindow?.isKeyWindow == true, let vm = editorViewModel, vm.undo() {
            applyAndSave(vm.configuration)
        } else {
            NSSound.beep()
        }
    }

    @objc private func performSmartRedo() {
        if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
           let textUndo = textView.undoManager,
           textUndo.canRedo
        {
            textUndo.redo()
            return
        }
        if editorWindow?.isKeyWindow == true, let vm = editorViewModel, vm.redo() {
            applyAndSave(vm.configuration)
        } else {
            NSSound.beep()
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = BrandIcon.menuBarTemplateImage
            button.image?.isTemplate = true
        }
        self.statusItem = item
        rebuildStatusMenu()
    }

    private func rebuildStatusMenu() {
        guard let item = statusItem else { return }
        let menu = NSMenu()

        let infoItem = NSMenuItem(title: L10n.t("状态：初始化中...", "Status: Initializing..."), action: #selector(handleStatusInfoClick), keyEquivalent: "")
        infoItem.target = self
        self.statusInfoMenuItem = infoItem
        menu.addItem(infoItem)
        menu.addItem(.separator())

        let previewItem = NSMenuItem(title: L10n.t("预览 Liquid Glass 轮盘", "Preview Liquid Glass Wheel"), action: #selector(previewWheel), keyEquivalent: "p")
        previewItem.target = self
        menu.addItem(previewItem)

        let editorItem = NSMenuItem(title: L10n.t("轮盘编排器与设置...", "Wheel Editor & Settings..."), action: #selector(openEditorFromMenu), keyEquivalent: ",")
        editorItem.target = self
        menu.addItem(editorItem)

        let networkItem = NSMenuItem(title: L10n.t("应用网络管控（禁止联网）...", "App Network Blocker..."), action: #selector(openNetworkBlockerFromMenu), keyEquivalent: "")
        networkItem.target = self
        menu.addItem(networkItem)

        let isPaused = inputHookService?.isPaused ?? false
        let pauseTitle = isPaused
            ? L10n.t("恢复全局热键监听", "Resume Global Hotkey Listener")
            : L10n.t("暂停全局热键监听", "Pause Global Hotkey Listener")
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        self.pauseMenuItem = pauseItem
        menu.addItem(pauseItem)

        // Language quick switcher submenu in menu bar
        let langParent = NSMenuItem(title: L10n.t("界面语言 (Language)", "Language (语言)"), action: nil, keyEquivalent: "")
        let langMenu = NSMenu()
        for lang in AppLanguage.allCases {
            let langItem = NSMenuItem(title: lang.displayName, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            langItem.target = self
            langItem.representedObject = lang.rawValue
            langItem.state = (configuration.language == lang) ? .on : .off
            langMenu.addItem(langItem)
        }
        langParent.submenu = langMenu
        menu.addItem(langParent)

        menu.addItem(.separator())

        let permItem = NSMenuItem(title: L10n.t("权限状态与引导...", "Permissions & Onboarding..."), action: #selector(openOnboarding), keyEquivalent: "")
        permItem.target = self
        menu.addItem(permItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.t("退出 PrismWheel", "Quit PrismWheel"), action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        updateStatusInfoMenuItem()
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let lang = AppLanguage(rawValue: raw) else { return }
        var updated = configuration
        updated.language = lang
        editorViewModel?.configuration.language = lang
        applyAndSave(updated)
    }

    @objc private func previewWheel() {
        overlayController?.showCenterPreview()
    }

    @objc private func openEditorFromMenu() {
        openEditor(initialTab: .wheels)
    }

    @objc private func openNetworkBlockerFromMenu() {
        openEditor(initialTab: .network)
    }

    private func openEditor(initialTab: EditorViewModel.EditorTab = .wheels) {
        if let existing = editorWindow {
            editorViewModel?.selectedTab = initialTab
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let vm = EditorViewModel(configuration: configuration)
        vm.selectedTab = initialTab
        self.editorViewModel = vm
        let view = EditorWindowView(
            vm: vm,
            permissionManager: permissionManager,
            onSave: { [weak self] newConfig in
                self?.applyAndSave(newConfig)
            },
            onPreviewWheel: { [weak self] profile in
                self?.overlayController?.showCenterPreview(profile: profile)
            },
            onTestAction: { [weak self] item in
                self?.actionExecutor.execute(item: item, triggerModifiersToClear: 0)
            },
            onOpenOnboarding: { [weak self] in
                self?.showOnboardingWindow()
            }
        )

        let controller = NSHostingController(rootView: view.environment(\.colorScheme, .dark))
        controller.view.wantsLayer = true
        controller.view.layer?.backgroundColor = NSColor.clear.cgColor

        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.title = L10n.t("PrismWheel · 轮盘编排器与设置", "PrismWheel · Wheel Editor & Settings")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.isMovableByWindowBackground = false
        window.setContentSize(NSSize(width: 1080, height: 700))
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.editorWindow = window
    }

    @objc private func openOnboarding() {
        showOnboardingWindow()
    }

    private func showOnboardingWindow() {
        if let existing = onboardingWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = OnboardingView(
            permissionManager: permissionManager,
            onPermissionsReady: { [weak self] in
                guard let self else { return }
                _ = self.inputHookService?.start()
                self.onboardingWindow?.close()
            },
            onPreviewWheel: { [weak self] in
                self?.overlayController?.showCenterPreview()
            },
            onClose: { [weak self] in
                self?.onboardingWindow?.close()
            }
        )

        let window = FloatingPrussianWindow(
            contentRect: NSRect(x: 0, y: 0, width: 486, height: 492),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.t("PrismWheel · 权限引导", "PrismWheel · Permissions Guide")
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.center()
        let hosting = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.onboardingWindow = window
    }

    @objc private func togglePause() {
        guard let hook = inputHookService else { return }
        hook.isPaused.toggle()
        pauseMenuItem?.title = hook.isPaused
            ? L10n.t("恢复全局热键监听", "Resume Global Hotkey Listener")
            : L10n.t("暂停全局热键监听", "Pause Global Hotkey Listener")
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func upsertNetworkRule(_ rule: NetworkBlockRule) {
        var updated = configuration
        if let idx = updated.networkBlockRules.firstIndex(where: { $0.bundleID.caseInsensitiveCompare(rule.bundleID) == .orderedSame }) {
            updated.networkBlockRules[idx].isOfflineActive = rule.isOfflineActive
            updated.networkBlockRules[idx].appPath = rule.appPath
            updated.networkBlockRules[idx].appName = rule.appName
        } else {
            updated.networkBlockRules.insert(rule, at: 0)
        }
        editorViewModel?.configuration.networkBlockRules = updated.networkBlockRules
        applyAndSave(updated)
    }

    private func applyAndSave(_ newConfig: WheelConfiguration) {
        let languageChanged = (configuration.language != newConfig.language)
        configuration = newConfig
        L10n.current = newConfig.language
        try? store.save(newConfig)
        overlayController?.applyConfiguration(newConfig)
        inputHookService?.triggerConfig = newConfig.trigger
        inputHookService?.ensureHealthy()
        if languageChanged {
            setupMainMenu()
            rebuildStatusMenu()
            editorWindow?.title = L10n.t("PrismWheel · 轮盘编排器与设置", "PrismWheel · Wheel Editor & Settings")
            onboardingWindow?.title = L10n.t("PrismWheel · 权限引导", "PrismWheel · Permissions Guide")
        } else {
            updateStatusInfoMenuItem()
        }
    }

    @objc private func handleStatusInfoClick() {
        permissionManager.refresh()
        if !permissionManager.hasAccessibility {
            permissionManager.openAccessibilitySettings()
        } else {
            showOnboardingWindow()
        }
    }

    private func updateStatusInfoMenuItem() {
        permissionManager.refresh()
        if !permissionManager.hasAccessibility {
            statusInfoMenuItem?.title = L10n.t(
                "⚠️ 辅助功能未生效（点此修复快捷键与分屏）",
                "⚠️ Accessibility Needed (Click to Fix Shortcuts & Tiling)"
            )
            statusInfoMenuItem?.isEnabled = true
            return
        }
        let backend = inputHookService?.activeBackend.rawValue ?? InputHookBackend.stopped.rawValue
        let triggerText = configuration.trigger.summaryDescription
        statusInfoMenuItem?.title = L10n.t("呼出：\(triggerText) · \(backend)", "Trigger: \(triggerText) · \(backend)")
        statusInfoMenuItem?.isEnabled = false
    }
}
