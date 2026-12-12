import Foundation

public struct Point2D: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Point2D(x: 0, y: 0)
}

public struct Rect2D: Codable, Equatable, Sendable {
    public var minX: Double
    public var minY: Double
    public var width: Double
    public var height: Double

    public init(minX: Double, minY: Double, width: Double, height: Double) {
        self.minX = minX
        self.minY = minY
        self.width = width
        self.height = height
    }

    public var maxX: Double { minX + width }
    public var maxY: Double { minY + height }

    public func contains(_ point: Point2D) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }
}

/// Separation between the logical anchor (exact cursor point at invocation) and
/// the visual center (clamped inside the active screen's safe visible frame).
public struct WheelAnchor: Equatable, Sendable {
    public let logicalOrigin: Point2D
    public let visualCenter: Point2D

    public init(logicalOrigin: Point2D, visualCenter: Point2D) {
        self.logicalOrigin = logicalOrigin
        self.visualCenter = visualCenter
    }

    public var isClamped: Bool {
        abs(logicalOrigin.x - visualCenter.x) > 0.5 || abs(logicalOrigin.y - visualCenter.y) > 0.5
    }
}

/// Geometric layout parameters for the 3-level Style A Concentric Liquid Glass Wheel.
public struct ConcentricRingMetrics: Equatable, Sendable {
    public let centerRadius: Double
    public let ringGap: Double
    public let ring1Inner: Double
    public let ring1Outer: Double
    public let ring2Inner: Double
    public let ring2Outer: Double
    public let ring3Inner: Double
    public let ring3Outer: Double

    public init(
        deadZoneRadius: Double = 34.0,
        ring1Outer: Double = 110.0,
        ringGap: Double = 6.0,
        ring2Thickness: Double = 58.0,
        ring3Thickness: Double = 52.0
    ) {
        let safeDead = max(24.0, deadZoneRadius)
        let safeR1Outer = max(safeDead + ringGap + 48.0, ring1Outer)
        self.centerRadius = safeDead
        self.ringGap = ringGap
        self.ring1Inner = safeDead + ringGap
        self.ring1Outer = safeR1Outer
        self.ring2Inner = safeR1Outer + ringGap
        self.ring2Outer = safeR1Outer + ringGap + ring2Thickness
        self.ring3Inner = self.ring2Outer + ringGap
        self.ring3Outer = self.ring3Inner + ring3Thickness
    }

    public var ring1To2Boundary: Double { ring1Outer + ringGap / 2.0 }
    public var ring2To3Boundary: Double { ring2Outer + ringGap / 2.0 }
    public var ring1MidRadius: Double { (ring1Inner + ring1Outer) / 2.0 }
    public var ring2MidRadius: Double { (ring2Inner + ring2Outer) / 2.0 }
    public var ring3MidRadius: Double { (ring3Inner + ring3Outer) / 2.0 }
}

/// Angular specification for a Level-2 or Level-3 concentric curved arc band.
public struct ConcentricArcBand: Equatable, Sendable {
    public let level: Int // 2 or 3
    public let parentSliceIndex: Int
    public let title: String
    public let centerAngleDegrees: Double // clockwise from 12 o'clock [0, 360)
    public let totalSpanDegrees: Double
    public let items: [WheelItem]

    public init(
        level: Int,
        parentSliceIndex: Int,
        title: String,
        centerAngleDegrees: Double,
        totalSpanDegrees: Double,
        items: [WheelItem]
    ) {
        self.level = level
        self.parentSliceIndex = parentSliceIndex
        self.title = title
        self.centerAngleDegrees = RadialGeometry.normalizeDegrees(centerAngleDegrees)
        self.totalSpanDegrees = totalSpanDegrees
        self.items = items
    }

    public var startAngleDegrees: Double {
        centerAngleDegrees - totalSpanDegrees / 2.0
    }

    public var endAngleDegrees: Double {
        centerAngleDegrees + totalSpanDegrees / 2.0
    }

    public var stepDegrees: Double {
        guard !items.isEmpty else { return 0 }
        return totalSpanDegrees / Double(items.count)
    }

    public func itemCenterDegrees(at index: Int) -> Double {
        RadialGeometry.normalizeDegrees(startAngleDegrees + (Double(index) + 0.5) * stepDegrees)
    }

    public func itemStartDegrees(at index: Int) -> Double {
        startAngleDegrees + Double(index) * stepDegrees
    }

    public func itemEndDegrees(at index: Int) -> Double {
        startAngleDegrees + Double(index + 1) * stepDegrees
    }
}

public enum RadialGeometry {
    public static func normalizeDegrees(_ degrees: Double) -> Double {
        var d = degrees.truncatingRemainder(dividingBy: 360.0)
        if d < 0 { d += 360.0 }
        if d >= 360.0 { d = 0.0 }
        return d
    }

    /// Converts CoreGraphics top-left coordinates to AppKit bottom-left coordinates
    /// using the PRIMARY screen's height (never `NSScreen.main`, which fails on secondary monitors).
    public static func cgToAppKit(_ cgPoint: Point2D, primaryScreenHeight: Double) -> Point2D {
        Point2D(x: cgPoint.x, y: primaryScreenHeight - cgPoint.y)
    }

    /// Converts AppKit bottom-left coordinates to CoreGraphics top-left coordinates.
    public static func appKitToCG(_ appKitPoint: Point2D, primaryScreenHeight: Double) -> Point2D {
        Point2D(x: appKitPoint.x, y: primaryScreenHeight - appKitPoint.y)
    }

    /// Computes a screen-safe visual center while preserving the exact cursor point as `logicalOrigin`
    /// so invoking near screen edges NEVER triggers a frame-0 accidental selection.
    public static func makeAnchor(
        cursorAppKit: Point2D,
        visibleFrame: Rect2D,
        wheelOuterRadius: Double
    ) -> WheelAnchor {
        let clampedX: Double
        if visibleFrame.width <= wheelOuterRadius * 2 {
            clampedX = visibleFrame.minX + visibleFrame.width / 2.0
        } else {
            clampedX = min(max(cursorAppKit.x, visibleFrame.minX + wheelOuterRadius), visibleFrame.maxX - wheelOuterRadius)
        }

        let clampedY: Double
        if visibleFrame.height <= wheelOuterRadius * 2 {
            clampedY = visibleFrame.minY + visibleFrame.height / 2.0
        } else {
            clampedY = min(max(cursorAppKit.y, visibleFrame.minY + wheelOuterRadius), visibleFrame.maxY - wheelOuterRadius)
        }

        return WheelAnchor(
            logicalOrigin: cursorAppKit,
            visualCenter: Point2D(x: clampedX, y: clampedY)
        )
    }

    /// Euclidean distance between two points.
    public static func distance(from a: Point2D, to b: Point2D) -> Double {
        hypot(b.x - a.x, b.y - a.y)
    }

    /// Clockwise angle in degrees `[0, 360)` from 12 o'clock (+Y in AppKit coordinates).
    public static func clockwiseDegreesFromNorth(from origin: Point2D, to point: Point2D) -> Double {
        let dx = point.x - origin.x
        let dy = point.y - origin.y
        let radians = atan2(dx, dy)
        return normalizeDegrees(radians * 180.0 / .pi)
    }

    /// Shortest signed angular delta in degrees in `[-180, 180]` from angle `a` to angle `b`.
    public static func shortestAngularDelta(from a: Double, to b: Double) -> Double {
        var delta = (b - a).truncatingRemainder(dividingBy: 360.0)
        if delta > 180.0 { delta -= 360.0 }
        if delta < -180.0 { delta += 360.0 }
        return delta
    }

    /// Center angle in degrees `[0, 360)` clockwise from 12 o'clock for a Ring-1 slice index.
    public static func sliceCenterDegrees(index: Int, sliceCount: Int) -> Double {
        guard sliceCount > 0 else { return 0 }
        let step = 360.0 / Double(sliceCount)
        return normalizeDegrees(Double(index) * step)
    }

    /// Builds a comfortable concentric arc band for Level 2 or Level 3 items centered on the parent angle.
    public static func makeArcBand(
        level: Int,
        parentSliceIndex: Int,
        title: String,
        parentAngleDegrees: Double,
        items: [WheelItem]
    ) -> ConcentricArcBand {
        let count = max(1, items.count)
        let totalSpan: Double
        if level == 2 {
            let perItem = min(36.0, max(24.0, 160.0 / Double(count)))
            totalSpan = min(220.0, perItem * Double(count))
        } else {
            let perItem = min(30.0, max(20.0, 120.0 / Double(count)))
            totalSpan = min(156.0, perItem * Double(count))
        }
        return ConcentricArcBand(
            level: level,
            parentSliceIndex: parentSliceIndex,
            title: title,
            centerAngleDegrees: parentAngleDegrees,
            totalSpanDegrees: totalSpan,
            items: items
        )
    }

    /// Resolves a Ring-1 (full 360°) slice index with dead-zone and anti-flicker angular hysteresis.
    public static func resolveSliceIndex(
        origin: Point2D,
        cursor: Point2D,
        sliceCount: Int,
        deadZoneRadius: Double,
        previousIndex: Int?,
        hysteresisDegrees: Double = 4.0
    ) -> Int? {
        guard sliceCount > 0 else { return nil }
        let dist = distance(from: origin, to: cursor)
        guard dist >= deadZoneRadius else { return nil }
        if sliceCount == 1 { return 0 }

        let angle = clockwiseDegreesFromNorth(from: origin, to: cursor)
        let step = 360.0 / Double(sliceCount)
        let halfStep = step / 2.0

        if let prev = previousIndex, prev >= 0, prev < sliceCount {
            let prevCenter = sliceCenterDegrees(index: prev, sliceCount: sliceCount)
            let delta = abs(shortestAngularDelta(from: angle, to: prevCenter))
            if delta <= halfStep + max(0.0, hysteresisDegrees) {
                return prev
            }
        }

        let shifted = normalizeDegrees(angle + halfStep)
        let rawIndex = Int(floor(shifted / step))
        return ((rawIndex % sliceCount) + sliceCount) % sliceCount
    }

    /// Resolves the active index along a bounded concentric arc band (Ring 2 or Ring 3)
    /// with forgiving end-caps (`edgeToleranceDegrees`) and internal hysteresis.
    public static func resolveArcBandIndex(
        angleDegrees: Double,
        band: ConcentricArcBand,
        previousIndex: Int?,
        hysteresisDegrees: Double = 3.5,
        edgeToleranceDegrees: Double = 14.0
    ) -> Int? {
        let count = band.items.count
        guard count > 0 else { return nil }
        let delta = shortestAngularDelta(from: band.centerAngleDegrees, to: angleDegrees)
        let halfSpan = band.totalSpanDegrees / 2.0

        guard abs(delta) <= halfSpan + edgeToleranceDegrees else {
            return nil
        }

        let clampedDelta = min(max(delta, -halfSpan + 0.0001), halfSpan - 0.0001)
        let offsetFromStart = clampedDelta + halfSpan
        let step = band.stepDegrees

        if let prev = previousIndex, prev >= 0, prev < count {
            let prevCenter = band.itemCenterDegrees(at: prev)
            let prevDelta = abs(shortestAngularDelta(from: angleDegrees, to: prevCenter))
            if prevDelta <= step / 2.0 + max(0.0, hysteresisDegrees) {
                return prev
            }
        }

        let idx = Int(floor(offsetFromStart / step))
        return min(max(idx, 0), count - 1)
    }

    /// Point in SwiftUI view coordinates (+X right, +Y down) for a clockwise angle from 12 o'clock and radius.
    public static func swiftUIPoint(angleDegrees: Double, radius: Double) -> Point2D {
        let radians = angleDegrees * .pi / 180.0
        return Point2D(x: sin(radians) * radius, y: -cos(radians) * radius)
    }

    /// Unit vector in SwiftUI view coordinates (+X right, +Y down) for a Ring-1 slice center.
    public static func swiftUIOffset(index: Int, sliceCount: Int, radius: Double) -> Point2D {
        swiftUIPoint(angleDegrees: sliceCenterDegrees(index: index, sliceCount: sliceCount), radius: radius)
    }
}
