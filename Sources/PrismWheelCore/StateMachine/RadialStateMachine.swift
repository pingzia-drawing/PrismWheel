import Foundation

public enum WheelState: Equatable, Sendable {
    case idle
    case active(ActiveWheelSession)
}

public struct ActiveWheelSession: Equatable, Sendable {
    public let profile: WheelProfile
    public let frontmostBundleID: String?
    public let anchor: WheelAnchor
    public let mode: TriggerMode
    public let metrics: ConcentricRingMetrics

    /// Ring 1 (full 360° root ring) active slice index.
    public var ring1Index: Int?
    /// Ring 2 concentric arc band (shown whenever Ring 1 points to a submenu/dynamic group).
    public var ring2Band: ConcentricArcBand?
    public var ring2Index: Int?
    /// Ring 3 concentric arc band (shown whenever Ring 2 points to a submenu/dynamic group).
    public var ring3Band: ConcentricArcBand?
    public var ring3Index: Int?

    public var pointerAngleDegrees: Double?
    public var pointerDistance: Double

    /// Convenience: deepest currently highlighted item across Rings 3 -> 2 -> 1.
    public var highlightedItem: WheelItem? {
        if let idx3 = ring3Index, let b3 = ring3Band, idx3 < b3.items.count {
            return b3.items[idx3]
        }
        if let idx2 = ring2Index, let b2 = ring2Band, idx2 < b2.items.count {
            return b2.items[idx2]
        }
        if let idx1 = ring1Index, idx1 < profile.items.count {
            return profile.items[idx1]
        }
        return nil
    }

    /// Which ring level (0 = dead zone, 1, 2, 3) is currently active.
    public var activeRingLevel: Int {
        if ring3Index != nil { return 3 }
        if ring2Index != nil { return 2 }
        if ring1Index != nil { return 1 }
        return 0
    }

    public var activeLogicalOrigin: Point2D {
        mode == .tapAndClick ? anchor.visualCenter : anchor.logicalOrigin
    }

    public var selectionSignature: String {
        "\(ring1Index ?? -1):\(ring2Index ?? -1):\(ring3Index ?? -1)"
    }
}

public enum StateTransitionOutput: Equatable, Sendable {
    case none
    case showWheel(ActiveWheelSession)
    case updateWheel(ActiveWheelSession, sliceChanged: Bool, ringLevelChanged: Bool)
    case executeAction(WheelItem)
    case cancel
}

/// Pure, deterministic 3-Ring Concentric Arc State Machine with Safe Steering Corridor
/// and Outermost-Ring Infinite Wedge (100% unit-testable without UI).
public struct RadialStateMachine: Sendable {
    public private(set) var state: WheelState = .idle
    public var config: TriggerConfig

    /// Optional resolver supplied by the App layer to expand dynamic groups
    /// (`.recentFilesGroup`, `.clipboardHistoryGroup`) into concrete child `WheelItem`s.
    private var dynamicItemsResolver: (@Sendable (ActionPayload) -> [WheelItem])?

    public init(
        config: TriggerConfig = .default,
        dynamicItemsResolver: (@Sendable (ActionPayload) -> [WheelItem])? = nil
    ) {
        self.config = config
        self.dynamicItemsResolver = dynamicItemsResolver
    }

    public mutating func setDynamicItemsResolver(_ resolver: (@Sendable (ActionPayload) -> [WheelItem])?) {
        self.dynamicItemsResolver = resolver
    }

    public mutating func triggerPressed(
        profile: WheelProfile,
        frontmostBundleID: String? = nil,
        cursorAppKit: Point2D,
        visibleFrame: Rect2D,
        wheelOuterRadius: Double? = nil
    ) -> StateTransitionOutput {
        guard !profile.items.isEmpty else { return .none }

        if case .active(let existing) = state, existing.mode == .tapAndClick {
            state = .idle
            return .cancel
        }

        let metrics = ConcentricRingMetrics(
            deadZoneRadius: config.deadZoneRadius,
            ring1Outer: config.ringRadius
        )
        let clampRadius = wheelOuterRadius ?? requiredOuterRadius(for: profile, metrics: metrics)

        let anchor = RadialGeometry.makeAnchor(
            cursorAppKit: cursorAppKit,
            visibleFrame: visibleFrame,
            wheelOuterRadius: clampRadius
        )
        let session = ActiveWheelSession(
            profile: profile,
            frontmostBundleID: frontmostBundleID,
            anchor: anchor,
            mode: config.mode,
            metrics: metrics,
            ring1Index: nil,
            ring2Band: nil,
            ring2Index: nil,
            ring3Band: nil,
            ring3Index: nil,
            pointerAngleDegrees: nil,
            pointerDistance: 0
        )
        state = .active(session)
        return .showWheel(session)
    }

    public mutating func pointerMoved(to cursorAppKit: Point2D) -> StateTransitionOutput {
        guard case .active(var session) = state else { return .none }

        let oldSig = session.selectionSignature
        let oldLevel = session.activeRingLevel
        let prevDist = session.pointerDistance

        let origin = session.activeLogicalOrigin
        let dist = RadialGeometry.distance(from: origin, to: cursorAppKit)
        let isMovingOutward = dist > prevDist + 0.4
        let angle: Double? = dist >= 4.0
            ? RadialGeometry.clockwiseDegreesFromNorth(from: origin, to: cursorAppKit)
            : nil

        session.pointerDistance = dist
        session.pointerAngleDegrees = angle

        let metrics = session.metrics

        // 1. Inside center dead zone -> clear all highlights & collapse outer rings cleanly.
        if dist < metrics.centerRadius {
            session.ring1Index = nil
            session.ring2Band = nil
            session.ring2Index = nil
            session.ring3Band = nil
            session.ring3Index = nil
            state = .active(session)
            let changed = oldSig != session.selectionSignature
            return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != 0)
        }

        guard let angle else {
            state = .active(session)
            return .updateWheel(session, sliceChanged: false, ringLevelChanged: false)
        }

        // 2. Ring 3 zone (d >= ring2To3Boundary AND Ring 3 is open)
        if dist >= metrics.ring2To3Boundary, let b3 = session.ring3Band {
            if let idx3 = RadialGeometry.resolveArcBandIndex(
                angleDegrees: angle,
                band: b3,
                previousIndex: session.ring3Index,
                hysteresisDegrees: config.hysteresisDegrees,
                edgeToleranceDegrees: 18.0
            ) {
                session.ring3Index = idx3
                state = .active(session)
                let changed = oldSig != session.selectionSignature
                return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != session.activeRingLevel)
            }
        }

        // 3. Ring 2 zone (d >= ring1To2Boundary AND Ring 2 is open)
        if dist >= metrics.ring1To2Boundary, let b2 = session.ring2Band {
            let insideRing2Arc = RadialGeometry.resolveArcBandIndex(
                angleDegrees: angle,
                band: b2,
                previousIndex: session.ring2Index,
                hysteresisDegrees: config.hysteresisDegrees,
                edgeToleranceDegrees: 16.0
            )

            // Safe Steering Corridor for Ring 2 -> Ring 3:
            // If Ring 3 is open and user is steering outward inside Ring 3's angular corridor, lock Ring 2 parent.
            if let b3 = session.ring3Band,
               isMovingOutward,
               dist >= metrics.ring2Inner + 14.0,
               abs(RadialGeometry.shortestAngularDelta(from: b3.centerAngleDegrees, to: angle)) <= b3.totalSpanDegrees / 2.0 + 5.0
            {
                session.ring3Index = nil
                state = .active(session)
                let changed = oldSig != session.selectionSignature
                return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != session.activeRingLevel)
            }

            if let idx2 = insideRing2Arc {
                session.ring2Index = idx2
                session.ring3Index = nil
                let item2 = b2.items[idx2]
                let sub3Items = resolveChildItems(for: item2)
                if !sub3Items.isEmpty {
                    let parentAngle2 = b2.itemCenterDegrees(at: idx2)
                    session.ring3Band = RadialGeometry.makeArcBand(
                        level: 3,
                        parentSliceIndex: idx2,
                        title: item2.title,
                        parentAngleDegrees: parentAngle2,
                        items: sub3Items
                    )
                } else {
                    session.ring3Band = nil
                }
                state = .active(session)
                let changed = oldSig != session.selectionSignature
                return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != session.activeRingLevel)
            }
            // If user swept far outside Ring 2's angular span, fall through to Ring 1 resolution!
        }

        // 4. Ring 1 zone (or outermost infinite wedge when Ring 1 item has no children)
        // Safe Steering Corridor for Ring 1 -> Ring 2:
        // If Ring 2 is open and cursor is moving outward within Ring 2's angular corridor, keep Ring 1 locked!
        if let b2 = session.ring2Band,
           let lockedIdx1 = session.ring1Index,
           isMovingOutward,
           dist >= metrics.centerRadius + 12.0,
           dist < metrics.ring1To2Boundary,
           abs(RadialGeometry.shortestAngularDelta(from: b2.centerAngleDegrees, to: angle)) <= b2.totalSpanDegrees / 2.0 + 5.0
        {
            session.ring2Index = nil
            session.ring3Index = nil
            session.ring3Band = nil
            // Keep lockedIdx1 and its ring2Band intact!
            _ = lockedIdx1
            state = .active(session)
            let changed = oldSig != session.selectionSignature
            return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != session.activeRingLevel)
        }

        let resolved1 = RadialGeometry.resolveSliceIndex(
            origin: origin,
            cursor: cursorAppKit,
            sliceCount: session.profile.items.count,
            deadZoneRadius: metrics.centerRadius,
            previousIndex: session.ring1Index,
            hysteresisDegrees: config.hysteresisDegrees
        )

        session.ring1Index = resolved1
        session.ring2Index = nil
        session.ring3Index = nil
        session.ring3Band = nil

        if let idx1 = resolved1 {
            let item1 = session.profile.items[idx1]
            let sub2Items = resolveChildItems(for: item1)
            if !sub2Items.isEmpty {
                let parentAngle1 = RadialGeometry.sliceCenterDegrees(index: idx1, sliceCount: session.profile.items.count)
                session.ring2Band = RadialGeometry.makeArcBand(
                    level: 2,
                    parentSliceIndex: idx1,
                    title: item1.title,
                    parentAngleDegrees: parentAngle1,
                    items: sub2Items
                )
            } else {
                session.ring2Band = nil
            }
        } else {
            session.ring2Band = nil
        }

        state = .active(session)
        let changed = oldSig != session.selectionSignature
        return .updateWheel(session, sliceChanged: changed, ringLevelChanged: oldLevel != session.activeRingLevel)
    }

    public mutating func navigateBackToRoot() -> StateTransitionOutput {
        guard case .active(var session) = state else { return .none }
        if session.ring3Band != nil {
            session.ring3Band = nil
            session.ring3Index = nil
            state = .active(session)
            return .updateWheel(session, sliceChanged: true, ringLevelChanged: true)
        }
        if session.ring2Band != nil {
            session.ring2Band = nil
            session.ring2Index = nil
            state = .active(session)
            return .updateWheel(session, sliceChanged: true, ringLevelChanged: true)
        }
        return .none
    }

    public mutating func triggerReleased() -> StateTransitionOutput {
        guard case .active(let session) = state else { return .none }
        guard session.mode == .holdAndRelease else { return .none }
        return commitOrCancel(session: session)
    }

    public mutating func primaryClicked(at cursorAppKit: Point2D) -> StateTransitionOutput {
        guard case .active = state else { return .none }
        // Refresh highlight for exact click coordinates first
        _ = pointerMoved(to: cursorAppKit)
        guard case .active(let session) = state else { return .cancel }

        if session.pointerDistance < session.metrics.centerRadius {
            state = .idle
            return .cancel
        }
        // In tap-and-click mode, clicking a group item keeps its outer arc open for choosing a child.
        if let selected = session.highlightedItem, selected.isSubmenu {
            return .updateWheel(session, sliceChanged: false, ringLevelChanged: false)
        }
        return commitOrCancel(session: session)
    }

    public mutating func cancel() -> StateTransitionOutput {
        guard case .active = state else { return .none }
        state = .idle
        return .cancel
    }

    // MARK: - Helpers

    private mutating func commitOrCancel(session: ActiveWheelSession) -> StateTransitionOutput {
        state = .idle
        guard let selected = session.highlightedItem else {
            return .cancel
        }
        if selected.isSubmenu {
            return .cancel
        }
        return .executeAction(selected)
    }

    private func resolveChildItems(for item: WheelItem) -> [WheelItem] {
        switch item.action {
        case .submenu(let children):
            return children
        case .recentFilesGroup, .clipboardHistoryGroup:
            return dynamicItemsResolver?(item.action) ?? []
        default:
            return []
        }
    }

    private func requiredOuterRadius(for profile: WheelProfile, metrics: ConcentricRingMetrics) -> Double {
        var maxDepth = 1
        for item in profile.items {
            if item.isSubmenu {
                maxDepth = max(maxDepth, 2)
                if case .submenu(let sub2) = item.action {
                    if sub2.contains(where: { $0.isSubmenu }) {
                        maxDepth = 3
                    }
                }
            }
        }
        switch maxDepth {
        case 3: return metrics.ring3Outer + 14.0
        case 2: return metrics.ring2Outer + 14.0
        default: return metrics.ring1Outer + 18.0
        }
    }
}
