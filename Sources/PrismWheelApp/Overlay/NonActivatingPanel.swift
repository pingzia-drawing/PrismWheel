import AppKit

/// Borderless, transparent, non-activating floating panel engineered per Task Book 3.1 & 4.2:
/// - Never steals key/main window focus from the frontmost application.
/// - Floats cleanly above full-screen Spaces and Stage Manager.
/// - Reused from a warm pool so hot invocation renders inside 16ms.
final class NonActivatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        // Click events are intercepted cleanly via CGEventTap so the panel never disrupts focus.
        ignoresMouseEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
