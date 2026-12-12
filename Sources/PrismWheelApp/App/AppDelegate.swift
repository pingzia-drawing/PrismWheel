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
        setupMainMenu()

        configuration = store.loadOrCreateDefault()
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
        appMenu.addItem(withTitle: "隐藏 PrismWheel", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 PrismWheel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (enables Cmd+Z/Shift+Cmd+Z undo/redo & Cmd+C/V/X/A in every TextField/TextEditor!)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")

        let undoItem = NSMenuItem(title: "撤销", action: #selector(performSmartUndo), keyEquivalent: "z")
        undoItem.target = self
        editMenu.addItem(undoItem)

        let redoItem = NSMenuItem(title: "重做", action: #selector(performSmartRedo), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        redoItem.target = self
        editMenu.addItem(redoItem)

        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")

        let pastePlainItem = NSMenuItem(
            title: "粘贴并匹配样式",
            action: #selector(NSTextView.pasteAsPlainText(_:)),
            keyEquivalent: "V"
        )
        pastePlainItem.keyEquivalentModifierMask = [.command, .option, .shift]
        editMenu.addItem(pastePlainItem)

        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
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

        let menu = NSMenu()

        let infoItem = NSMenuItem(title: "状态：初始化中...", action: #selector(handleStatusInfoClick), keyEquivalent: "")
        infoItem.target = self
        self.statusInfoMenuItem = infoItem
        menu.addItem(infoItem)
        menu.addItem(.separator())

        let previewItem = NSMenuItem(title: "预览 Liquid Glass 轮盘", action: #selector(previewWheel), keyEquivalent: "p")
        previewItem.target = self
        menu.addItem(previewItem)

        let editorItem = NSMenuItem(title: "轮盘编排器与设置...", action: #selector(openEditor), keyEquivalent: ",")
        editorItem.target = self
        menu.addItem(editorItem)

        let pauseItem = NSMenuItem(title: "暂停全局热键监听", action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        self.pauseMenuItem = pauseItem
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        let permItem = NSMenuItem(title: "权限状态与引导...", action: #selector(openOnboarding), keyEquivalent: "")
        permItem.target = self
        menu.addItem(permItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 PrismWheel", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    @objc private func previewWheel() {
        overlayController?.showCenterPreview()
    }

    @objc private func openEditor() {
        if let existing = editorWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let vm = EditorViewModel(configuration: configuration)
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

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 650),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "PrismWheel · 轮盘编排器与设置"
        window.center()
        window.contentView = NSHostingView(rootView: view)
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
            }
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "PrismWheel · 权限引导"
        window.center()
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.onboardingWindow = window
    }

    @objc private func togglePause() {
        guard let hook = inputHookService else { return }
        hook.isPaused.toggle()
        pauseMenuItem?.title = hook.isPaused ? "恢复全局热键监听" : "暂停全局热键监听"
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func applyAndSave(_ newConfig: WheelConfiguration) {
        configuration = newConfig
        try? store.save(newConfig)
        overlayController?.applyConfiguration(newConfig)
        inputHookService?.triggerConfig = newConfig.trigger
        inputHookService?.ensureHealthy()
        updateStatusInfoMenuItem()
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
            statusInfoMenuItem?.title = "⚠️ 辅助功能未生效（点此修复快捷键与分屏）"
            statusInfoMenuItem?.isEnabled = true
            return
        }
        let backend = inputHookService?.activeBackend.rawValue ?? InputHookBackend.stopped.rawValue
        let triggerText = configuration.trigger.summaryDescription
        statusInfoMenuItem?.title = "呼出：\(triggerText) · \(backend)"
        statusInfoMenuItem?.isEnabled = false
    }
}
