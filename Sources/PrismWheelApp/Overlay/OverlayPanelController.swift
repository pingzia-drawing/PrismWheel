import AppKit
import PrismWheelCore
import SwiftUI

/// Orchestrates the warm-pooled `NonActivatingPanel`, 3-ring `RadialStateMachine`,
/// dynamic group expansion (Recent Files / Clipboard History), haptics, and action dispatch.
@MainActor
final class OverlayPanelController {
    private let panelSize: CGFloat = LiquidGlassWheelView.canvasSize
    private let panel: NonActivatingPanel
    private let overlayModel = WheelOverlayModel()
    private var stateMachine: RadialStateMachine
    private let actionExecutor: ActionExecutor

    private var config: WheelConfiguration
    private var activeTriggerModifiers: UInt64 = 0

    var onActiveStateChanged: ((Bool) -> Void)?

    init(config: WheelConfiguration, actionExecutor: ActionExecutor) {
        self.config = config
        self.actionExecutor = actionExecutor
        self.stateMachine = RadialStateMachine(config: config.trigger) { payload in
            MainActor.assumeIsolated {
                DynamicGroupProvider.shared.resolveItems(for: payload)
            }
        }

        let rect = NSRect(x: 0, y: 0, width: panelSize, height: panelSize)
        self.panel = NonActivatingPanel(contentRect: rect)

        let rootView = LiquidGlassWheelView(model: overlayModel)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        self.panel.contentView = hostingView

        applyConfiguration(config)
        IconCache.shared.prewarm(for: config)
    }

    func applyConfiguration(_ newConfig: WheelConfiguration) {
        config = newConfig
        stateMachine.config = newConfig.trigger
        overlayModel.appearance = newConfig.appearance
        IconCache.shared.prewarm(for: newConfig)
    }

    /// Presents a live Liquid Glass preview at the center of the current mouse screen.
    func showCenterPreview(profile overrideProfile: WheelProfile? = nil) {
        let mouse = NSEvent.mouseLocation
        let screen = screenContaining(appKitPoint: Point2D(x: mouse.x, y: mouse.y)) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }
        let center = Point2D(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let primaryHeight = primaryScreenHeight()
        let cgCenter = RadialGeometry.appKitToCG(center, primaryScreenHeight: primaryHeight)

        var previewConfig = config.trigger
        previewConfig.mode = .tapAndClick
        stateMachine.config = previewConfig

        if let overrideProfile {
            let appKitLoc = RadialGeometry.cgToAppKit(cgCenter, primaryScreenHeight: primaryHeight)
            activeTriggerModifiers = 0
            let visibleRect = visibleRectForScreen(at: appKitLoc)
            let output = stateMachine.triggerPressed(
                profile: overrideProfile,
                frontmostBundleID: overrideProfile.targetBundleIDs.first,
                cursorAppKit: appKitLoc,
                visibleFrame: visibleRect
            )
            applyTransition(output)
        } else {
            handle(.triggerPressed(cgLocation: cgCenter, source: .keyboard(forceTapClickMode: true)))
        }
        stateMachine.config = config.trigger
    }

    func handle(_ event: InputHookEvent) {
        switch event {
        case .triggerPressed(let cgLocation, let source):
            let appKitLoc = RadialGeometry.cgToAppKit(cgLocation, primaryScreenHeight: primaryScreenHeight())
            let frontContext = FinderContextInspector.inspectFrontmostContext()
            let frontBundleID = frontContext.bundleID

            var forceTapClick = false
            let resolvedProfile: WheelProfile?
            switch source {
            case .keyboard(let tapClick):
                forceTapClick = tapClick
                activeTriggerModifiers = tapClick ? 0 : config.trigger.modifiers
                resolvedProfile = ContextRouter.resolveProfile(for: frontContext, in: config.profiles)

            case .trackpad(let tapClick):
                forceTapClick = tapClick
                activeTriggerModifiers = (config.trigger.trackpadTriggerKind == .modifierClick)
                    ? config.trigger.trackpadClickModifiers
                    : 0
                if let fixedID = config.trigger.trackpadTriggerProfileID,
                   let pinned = config.profiles.first(where: { $0.id == fixedID })
                {
                    resolvedProfile = pinned
                } else {
                    resolvedProfile = ContextRouter.resolveProfile(for: frontContext, in: config.profiles)
                }

            case .mouseButton:
                activeTriggerModifiers = 0
                if let fixedID = config.trigger.mouseTriggerProfileID,
                   let pinned = config.profiles.first(where: { $0.id == fixedID })
                {
                    resolvedProfile = pinned
                } else {
                    resolvedProfile = ContextRouter.resolveProfile(for: frontContext, in: config.profiles)
                }
            }

            guard let profile = resolvedProfile else {
                return
            }

            let savedMode = stateMachine.config.mode
            if forceTapClick {
                stateMachine.config.mode = .tapAndClick
            }
            let visibleRect = visibleRectForScreen(at: appKitLoc)
            let output = stateMachine.triggerPressed(
                profile: profile,
                frontmostBundleID: frontBundleID,
                cursorAppKit: appKitLoc,
                visibleFrame: visibleRect
            )
            stateMachine.config.mode = savedMode
            applyTransition(output)

        case .pointerMoved(let cgLocation):
            let appKitLoc = RadialGeometry.cgToAppKit(cgLocation, primaryScreenHeight: primaryScreenHeight())
            let output = stateMachine.pointerMoved(to: appKitLoc)
            applyTransition(output)

        case .triggerReleased:
            let output = stateMachine.triggerReleased()
            applyTransition(output)

        case .primaryClicked(let cgLocation):
            let appKitLoc = RadialGeometry.cgToAppKit(cgLocation, primaryScreenHeight: primaryScreenHeight())
            let output = stateMachine.primaryClicked(at: appKitLoc)
            applyTransition(output)

        case .cancelRequested:
            let output = stateMachine.cancel()
            applyTransition(output)

        case .navigateBackRequested:
            let output = stateMachine.navigateBackToRoot()
            applyTransition(output)
        }
    }

    private func applyTransition(_ output: StateTransitionOutput) {
        switch output {
        case .none:
            break

        case .showWheel(let session):
            positionPanel(centeredAt: session.anchor.visualCenter)
            overlayModel.session = session
            overlayModel.isVisible = true
            panel.orderFrontRegardless()
            SignpostMetrics.shared.markPanelOrderedFront()
            if config.trigger.enableHaptics {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            onActiveStateChanged?(true)

        case .updateWheel(let session, let sliceChanged, let ringLevelChanged):
            overlayModel.session = session
            if (sliceChanged || ringLevelChanged) && config.trigger.enableHaptics {
                let pattern: NSHapticFeedbackManager.FeedbackPattern = ringLevelChanged ? .levelChange : .alignment
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }

        case .executeAction(let item):
            dismissPanel()
            if config.trigger.enableHaptics {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            actionExecutor.execute(item: item, triggerModifiersToClear: activeTriggerModifiers)

        case .cancel:
            dismissPanel()
        }
    }

    private func dismissPanel() {
        overlayModel.isVisible = false
        onActiveStateChanged?(false)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard let self, !self.overlayModel.isVisible else { return }
            self.panel.orderOut(nil)
            self.overlayModel.session = nil
        }
    }

    private func positionPanel(centeredAt visualCenter: Point2D) {
        let origin = NSPoint(
            x: visualCenter.x - panelSize / 2.0,
            y: visualCenter.y - panelSize / 2.0
        )
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: panelSize, height: panelSize)), display: false)
    }

    private func primaryScreenHeight() -> Double {
        Double(NSScreen.screens.first?.frame.height ?? 900.0)
    }

    private func screenContaining(appKitPoint: Point2D) -> NSScreen? {
        let nsPoint = NSPoint(x: appKitPoint.x, y: appKitPoint.y)
        return NSScreen.screens.first { $0.frame.contains(nsPoint) }
    }

    private func visibleRectForScreen(at appKitPoint: Point2D) -> Rect2D {
        let screen = screenContaining(appKitPoint: appKitPoint) ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return Rect2D(
            minX: Double(vf.minX),
            minY: Double(vf.minY),
            width: Double(vf.width),
            height: Double(vf.height)
        )
    }
}
