import AppKit
import Carbon
import CoreGraphics
import Foundation
import PrismWheelCore

enum InputHookBackend: String, Sendable {
    case cgEventTap = "CGEventTap 全局引擎运行中"
    case nsEventFallback = "NSEvent 兼容监听运行中"
    case stopped = "未启动（请检查系统权限）"
}

enum InputTriggerSource: Sendable {
    case keyboard(forceTapClickMode: Bool)
    case trackpad(forceTapClickMode: Bool)
    case mouseButton
}

enum InputHookEvent: Sendable {
    case triggerPressed(cgLocation: Point2D, source: InputTriggerSource)
    case triggerReleased
    case pointerMoved(cgLocation: Point2D)
    case primaryClicked(cgLocation: Point2D)
    case cancelRequested
    case navigateBackRequested
}

/// Unified, non-conflicting global input engine supporting three independent device channels:
/// 1. Keyboard: Long-press modifier (default ⌘ 0.5s) / Double-tap modifier / Hotkey combo.
/// 2. Trackpad: Force Touch Stage-2 deep press / Modifier + Trackpad click / Three-finger tap.
/// 3. Mouse: Middle or Side button zero-delay hold-and-release.
@MainActor
final class InputHookService {
    var triggerConfig: TriggerConfig {
        didSet {
            cancelPendingLongPress()
            resetTriggerStates()
            syncAuxiliaryMonitors()
        }
    }
    var isPaused: Bool = false {
        didSet {
            if isPaused {
                cancelPendingLongPress()
                resetTriggerStates()
            }
        }
    }
    var isWheelActive: Bool = false
    var onEvent: ((InputHookEvent) -> Void)?
    var onBackendChanged: ((InputHookBackend) -> Void)?

    private(set) var activeBackend: InputHookBackend = .stopped {
        didSet {
            if oldValue != activeBackend {
                onBackendChanged?(activeBackend)
            }
        }
    }

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalMonitor: Any?
    private var localMonitor: Any?

    // Dedicated Trackpad listeners (Force Touch pressure & Multitouch 3-finger tap)
    private var pressureGlobalMonitor: Any?
    private var pressureLocalMonitor: Any?
    private var lastPressureStage: Int = 0
    private let multitouchService = MultitouchTapService()

    // Active hold states
    private var isKeyboardTriggerHeld: Bool = false
    private var isMouseButtonTriggerHeld: Bool = false
    private var isTrackpadModifierClickHeld: Bool = false
    private var isForceTouchHeld: Bool = false

    // Keyboard timers / double-tap tracking
    private var longPressTask: Task<Void, Never>?
    private var doubleTapArmedModifierDown: Bool = false
    private var doubleTapDirty: Bool = false
    private var lastCleanModifierTapTime: TimeInterval = 0

    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?

    init(triggerConfig: TriggerConfig) {
        self.triggerConfig = triggerConfig
        registerLifecycleObservers()
    }

    isolated deinit {
        stop()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    @discardableResult
    func start() -> Bool {
        stop()

        let started: Bool
        if startCGEventTap() {
            activeBackend = .cgEventTap
            started = true
        } else if startNSEventFallback() {
            activeBackend = .nsEventFallback
            started = true
        } else {
            activeBackend = .stopped
            started = false
        }

        syncAuxiliaryMonitors()
        return started
    }

    func stop() {
        cancelPendingLongPress()
        stopAuxiliaryMonitors()

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil

        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }

        resetTriggerStates()
        activeBackend = .stopped
    }

    func ensureHealthy() {
        if activeBackend == .cgEventTap, let tap = eventTap {
            if !CGEvent.tapIsEnabled(tap: tap) {
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) {
                    _ = start()
                }
            }
            syncAuxiliaryMonitors()
            return
        }
        _ = start()
    }

    private func resetTriggerStates() {
        isKeyboardTriggerHeld = false
        isMouseButtonTriggerHeld = false
        isTrackpadModifierClickHeld = false
        isForceTouchHeld = false
        doubleTapArmedModifierDown = false
        doubleTapDirty = false
        lastPressureStage = 0
    }

    // MARK: - Auxiliary Trackpad Monitors (Force Touch & 3-Finger Tap)

    private func syncAuxiliaryMonitors() {
        stopAuxiliaryMonitors()
        guard triggerConfig.enableTrackpadTrigger else { return }

        switch triggerConfig.trackpadTriggerKind {
        case .forceTouch:
            pressureGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .pressure) { [weak self] event in
                Task { @MainActor in
                    self?.handlePressureEvent(stage: event.stage)
                }
            }
            pressureLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .pressure) { [weak self] event in
                self?.handlePressureEvent(stage: event.stage)
                return event
            }

        case .threeFingerTap:
            _ = multitouchService.start { [weak self] in
                Task { @MainActor in
                    self?.handleThreeFingerTap()
                }
            }

        case .modifierClick:
            // Handled directly inside CGEventTap / NSEvent mouse monitors.
            break
        }
    }

    private func stopAuxiliaryMonitors() {
        if let m = pressureGlobalMonitor {
            NSEvent.removeMonitor(m)
            pressureGlobalMonitor = nil
        }
        if let m = pressureLocalMonitor {
            NSEvent.removeMonitor(m)
            pressureLocalMonitor = nil
        }
        multitouchService.stop()
        lastPressureStage = 0
    }

    private func handlePressureEvent(stage: Int) {
        guard !isPaused,
              triggerConfig.enableTrackpadTrigger,
              triggerConfig.trackpadTriggerKind == .forceTouch
        else { return }

        // Transition into Force Touch Stage 2 (deep click) -> pop wheel open!
        if stage >= 2 && lastPressureStage < 2 && !isForceTouchHeld {
            isForceTouchHeld = true
            SignpostMetrics.shared.markTriggerKeyDown()
            onEvent?(.triggerPressed(cgLocation: currentCursorCGLocation(), source: .trackpad(forceTapClickMode: false)))
        } else if stage == 0 && isForceTouchHeld {
            isForceTouchHeld = false
            onEvent?(.triggerReleased)
        }
        lastPressureStage = stage
    }

    private func handleThreeFingerTap() {
        guard !isPaused,
              triggerConfig.enableTrackpadTrigger,
              triggerConfig.trackpadTriggerKind == .threeFingerTap
        else { return }

        SignpostMetrics.shared.markTriggerKeyDown()
        onEvent?(.triggerPressed(cgLocation: currentCursorCGLocation(), source: .trackpad(forceTapClickMode: true)))
    }

    // MARK: - Engine 1: Primary CGEventTap

    private func startCGEventTap() -> Bool {
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.mouseMoved.rawValue)
            | (1 << CGEventType.leftMouseDragged.rawValue)
            | (1 << CGEventType.rightMouseDragged.rawValue)
            | (1 << CGEventType.otherMouseDragged.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.otherMouseDown.rawValue)
            | (1 << CGEventType.otherMouseUp.rawValue)
            | (1 << CGEventType.scrollWheel.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<InputHookService>.fromOpaque(refcon).takeUnretainedValue()
                let eventPtr = Unmanaged.passUnretained(event).toOpaque()
                let shouldSwallow: Bool = MainActor.assumeIsolated {
                    let rawEvent = Unmanaged<CGEvent>.fromOpaque(eventPtr).takeUnretainedValue()
                    return service.handleRawCGEvent(proxy: proxy, type: type, event: rawEvent)
                }
                return shouldSwallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    private func handleRawCGEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return false
        }

        if event.getIntegerValueField(.eventSourceUserData) == SyntheticEventTag.value {
            return false
        }

        if isPaused {
            return false
        }

        switch type {
        case .keyDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags.rawValue & ModifierMask.allRelevant
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return processKeyDown(keyCode: keyCode, flags: flags, isRepeat: isRepeat, cgLocation: Point2D(x: event.location.x, y: event.location.y))

        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            return processKeyUp(keyCode: keyCode)

        case .flagsChanged:
            let flags = event.flags.rawValue & ModifierMask.allRelevant
            processFlagsChanged(flags: flags)
            return false

        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if isWheelActive {
                onEvent?(.pointerMoved(cgLocation: Point2D(x: event.location.x, y: event.location.y)))
            }
            return false

        case .leftMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            let flags = event.flags.rawValue & ModifierMask.allRelevant
            let loc = Point2D(x: event.location.x, y: event.location.y)

            // Trackpad Modifier + Click trigger (e.g. Option + Trackpad Click)
            if !isWheelActive,
               triggerConfig.enableTrackpadTrigger,
               triggerConfig.trackpadTriggerKind == .modifierClick
            {
                let targetMods = effectiveTrackpadClickModifiers()
                if flags == targetMods && targetMods != 0 {
                    isTrackpadModifierClickHeld = true
                    SignpostMetrics.shared.markTriggerKeyDown()
                    onEvent?(.triggerPressed(cgLocation: loc, source: .trackpad(forceTapClickMode: false)))
                    return true
                }
            }

            if isWheelActive {
                resetTriggerStates()
                onEvent?(.primaryClicked(cgLocation: loc))
                return true
            }
            return false

        case .leftMouseUp:
            if isTrackpadModifierClickHeld {
                isTrackpadModifierClickHeld = false
                onEvent?(.triggerReleased)
                return true
            }
            return false

        case .rightMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            if isWheelActive {
                resetTriggerStates()
                onEvent?(.cancelRequested)
                return true
            }
            return false

        case .otherMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            let btnNum = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            if triggerConfig.enableMouseButtonTrigger && btnNum == triggerConfig.mouseButton.rawValue {
                isMouseButtonTriggerHeld = true
                SignpostMetrics.shared.markTriggerKeyDown()
                onEvent?(.triggerPressed(cgLocation: Point2D(x: event.location.x, y: event.location.y), source: .mouseButton))
                return true
            }
            return false

        case .otherMouseUp:
            let btnNum = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            if isMouseButtonTriggerHeld && btnNum == triggerConfig.mouseButton.rawValue {
                isMouseButtonTriggerHeld = false
                onEvent?(.triggerReleased)
                return true
            }
            return false

        case .scrollWheel:
            cancelPendingLongPress()
            doubleTapDirty = true
            return false

        default:
            return false
        }
    }

    // MARK: - Engine 2: Fallback NSEvent Monitors

    private func startNSEventFallback() -> Bool {
        let mask: NSEvent.EventTypeMask = [
            .flagsChanged,
            .keyDown,
            .keyUp,
            .mouseMoved,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged,
            .leftMouseDown,
            .leftMouseUp,
            .rightMouseDown,
            .otherMouseDown,
            .otherMouseUp,
            .scrollWheel
        ]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            Task { @MainActor in
                self?.handleFallbackNSEvent(event)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleFallbackNSEvent(event)
            return event
        }

        return globalMonitor != nil || localMonitor != nil
    }

    private func handleFallbackNSEvent(_ event: NSEvent) {
        guard !isPaused else { return }
        let mods = modifierMask(from: event.modifierFlags)
        let cgLoc = currentCursorCGLocation()

        switch event.type {
        case .flagsChanged:
            processFlagsChanged(flags: mods)
        case .keyDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            _ = processKeyDown(keyCode: event.keyCode, flags: mods, isRepeat: event.isARepeat, cgLocation: cgLoc)
        case .keyUp:
            _ = processKeyUp(keyCode: event.keyCode)
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if isWheelActive {
                onEvent?(.pointerMoved(cgLocation: cgLoc))
            }
        case .leftMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            if !isWheelActive,
               triggerConfig.enableTrackpadTrigger,
               triggerConfig.trackpadTriggerKind == .modifierClick
            {
                let targetMods = effectiveTrackpadClickModifiers()
                if mods == targetMods && targetMods != 0 {
                    isTrackpadModifierClickHeld = true
                    SignpostMetrics.shared.markTriggerKeyDown()
                    onEvent?(.triggerPressed(cgLocation: cgLoc, source: .trackpad(forceTapClickMode: false)))
                    return
                }
            }
            if isWheelActive {
                resetTriggerStates()
                onEvent?(.primaryClicked(cgLocation: cgLoc))
            }
        case .leftMouseUp:
            if isTrackpadModifierClickHeld {
                isTrackpadModifierClickHeld = false
                onEvent?(.triggerReleased)
            }
        case .rightMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            if isWheelActive {
                resetTriggerStates()
                onEvent?(.cancelRequested)
            }
        case .otherMouseDown:
            cancelPendingLongPress()
            doubleTapDirty = true
            if triggerConfig.enableMouseButtonTrigger && event.buttonNumber == triggerConfig.mouseButton.rawValue {
                isMouseButtonTriggerHeld = true
                SignpostMetrics.shared.markTriggerKeyDown()
                onEvent?(.triggerPressed(cgLocation: cgLoc, source: .mouseButton))
            }
        case .otherMouseUp:
            if isMouseButtonTriggerHeld && event.buttonNumber == triggerConfig.mouseButton.rawValue {
                isMouseButtonTriggerHeld = false
                onEvent?(.triggerReleased)
            }
        case .scrollWheel:
            cancelPendingLongPress()
            doubleTapDirty = true
        default:
            break
        }
    }

    // MARK: - Shared Keyboard Trigger Logic (Long-Press / Double-Tap / Hotkey Combo)

    private func processFlagsChanged(flags: UInt64) {
        guard triggerConfig.enableKeyboardTrigger else { return }
        let targetMods = effectiveKeyboardTargetModifiers()

        switch triggerConfig.kind {
        case .longPressModifier:
            if isKeyboardTriggerHeld {
                if (flags & targetMods) != targetMods {
                    isKeyboardTriggerHeld = false
                    if triggerConfig.mode == .holdAndRelease {
                        onEvent?(.triggerReleased)
                    }
                }
                return
            }

            if flags == targetMods && targetMods != 0 {
                if longPressTask == nil {
                    startLongPressCountdown(expectedMods: targetMods)
                }
            } else {
                cancelPendingLongPress()
            }

        case .doubleTapModifier:
            if flags == targetMods && targetMods != 0 {
                doubleTapArmedModifierDown = true
                doubleTapDirty = false
            } else if flags == 0 && doubleTapArmedModifierDown {
                doubleTapArmedModifierDown = false
                if !doubleTapDirty {
                    let now = ProcessInfo.processInfo.systemUptime
                    if now - lastCleanModifierTapTime <= 0.36 {
                        lastCleanModifierTapTime = 0
                        SignpostMetrics.shared.markTriggerKeyDown()
                        onEvent?(.triggerPressed(cgLocation: currentCursorCGLocation(), source: .keyboard(forceTapClickMode: true)))
                    } else {
                        lastCleanModifierTapTime = now
                    }
                }
            } else if flags != 0 {
                // Another modifier pressed -> not a clean single-modifier tap
                doubleTapDirty = true
                doubleTapArmedModifierDown = false
            }

        case .hotkeyCombo:
            if isKeyboardTriggerHeld && triggerConfig.mode == .holdAndRelease {
                if targetMods != 0 && (flags & targetMods) != targetMods {
                    isKeyboardTriggerHeld = false
                    onEvent?(.triggerReleased)
                }
            }
        }
    }

    private func processKeyDown(keyCode: UInt16, flags: UInt64, isRepeat: Bool, cgLocation: Point2D) -> Bool {
        if isWheelActive && keyCode == 53 { // Esc
            resetTriggerStates()
            onEvent?(.cancelRequested)
            return true
        }
        if isWheelActive && keyCode == 51 { // Backspace
            onEvent?(.navigateBackRequested)
            return true
        }

        guard triggerConfig.enableKeyboardTrigger, triggerConfig.kind == .hotkeyCombo else { return false }

        let targetMods = triggerConfig.modifiers & ModifierMask.allRelevant
        if keyCode == triggerConfig.keyCode && flags == targetMods {
            if !isRepeat && !isKeyboardTriggerHeld {
                isKeyboardTriggerHeld = true
                SignpostMetrics.shared.markTriggerKeyDown()
                onEvent?(.triggerPressed(cgLocation: cgLocation, source: .keyboard(forceTapClickMode: false)))
            }
            return true
        }
        return false
    }

    private func processKeyUp(keyCode: UInt16) -> Bool {
        guard triggerConfig.enableKeyboardTrigger, triggerConfig.kind == .hotkeyCombo else { return false }
        if isKeyboardTriggerHeld && keyCode == triggerConfig.keyCode {
            isKeyboardTriggerHeld = false
            onEvent?(.triggerReleased)
            return true
        }
        return false
    }

    private func startLongPressCountdown(expectedMods: UInt64) {
        cancelPendingLongPress()
        let durationMs = max(150, triggerConfig.holdDurationMs)

        longPressTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(durationMs))
            guard !Task.isCancelled, let self, !self.isPaused, self.triggerConfig.enableKeyboardTrigger else { return }

            let liveFlags = CGEventSource.flagsState(.hidSystemState).rawValue & ModifierMask.allRelevant
            guard liveFlags == expectedMods else {
                self.longPressTask = nil
                return
            }

            self.longPressTask = nil
            self.isKeyboardTriggerHeld = true
            SignpostMetrics.shared.markTriggerKeyDown()
            self.onEvent?(.triggerPressed(cgLocation: self.currentCursorCGLocation(), source: .keyboard(forceTapClickMode: false)))
        }
    }

    private func cancelPendingLongPress() {
        longPressTask?.cancel()
        longPressTask = nil
    }

    private func effectiveKeyboardTargetModifiers() -> UInt64 {
        let masked = triggerConfig.modifiers & ModifierMask.allRelevant
        return masked == 0 ? ModifierMask.command : masked
    }

    private func effectiveTrackpadClickModifiers() -> UInt64 {
        let masked = triggerConfig.trackpadClickModifiers & ModifierMask.allRelevant
        return masked == 0 ? ModifierMask.option : masked
    }

    private func currentCursorCGLocation() -> Point2D {
        if let loc = CGEvent(source: nil)?.location {
            return Point2D(x: loc.x, y: loc.y)
        }
        let mouse = NSEvent.mouseLocation
        let primaryHeight = Double(NSScreen.screens.first?.frame.height ?? 900.0)
        return RadialGeometry.appKitToCG(Point2D(x: mouse.x, y: mouse.y), primaryScreenHeight: primaryHeight)
    }

    private func modifierMask(from flags: NSEvent.ModifierFlags) -> UInt64 {
        var mask: UInt64 = 0
        if flags.contains(.shift) { mask |= ModifierMask.shift }
        if flags.contains(.control) { mask |= ModifierMask.control }
        if flags.contains(.option) { mask |= ModifierMask.option }
        if flags.contains(.command) { mask |= ModifierMask.command }
        return mask
    }

    private func registerLifecycleObservers() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.ensureHealthy()
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.ensureHealthy()
            }
        }
    }
}
