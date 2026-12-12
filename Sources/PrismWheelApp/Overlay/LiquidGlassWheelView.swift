import AppKit
import Observation
import PrismWheelCore
import SwiftUI

@MainActor
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 160
    }

    func prewarm(for config: WheelConfiguration) {
        for profile in config.profiles {
            for bundleID in profile.targetBundleIDs {
                _ = appIcon(bundleID: bundleID)
            }
            prewarm(items: profile.items)
        }
    }

    private func prewarm(items: [WheelItem]) {
        for item in items {
            switch item.icon {
            case .appBundle(let bundleID):
                _ = appIcon(bundleID: bundleID)
            case .customImage(let path):
                _ = customImage(path: path)
            case .svgCode(let code):
                _ = svgImage(code: code)
            case .sfSymbol, .emoji:
                break
            }
            if case .submenu(let children) = item.action {
                prewarm(items: children)
            }
        }
    }

    func appIcon(bundleID: String) -> NSImage? {
        let key = "app:\(bundleID)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier?.lowercased() == bundleID.lowercased() }),
           let icon = running.icon
        {
            let copy = (icon.copy() as? NSImage) ?? icon
            copy.size = NSSize(width: 64, height: 64)
            cache.setObject(copy, forKey: key)
            return copy
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let img = NSWorkspace.shared.icon(forFile: appURL.path)
        img.size = NSSize(width: 64, height: 64)
        cache.setObject(img, forKey: key)
        return img
    }

    func customImage(path: String) -> NSImage? {
        let key = "img:\(path)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let expanded = (path as NSString).expandingTildeInPath
        guard let img = NSImage(contentsOfFile: expanded) else { return nil }
        img.size = NSSize(width: 48, height: 48)
        cache.setObject(img, forKey: key)
        return img
    }

    func svgImage(code: String) -> NSImage? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let key = "svg:\(trimmed.hashValue)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let normalized = trimmed.contains("xmlns=")
            ? trimmed
            : trimmed.replacingOccurrences(of: "<svg", with: "<svg xmlns=\"http://www.w3.org/2000/svg\"")
        guard let data = normalized.data(using: .utf8),
              let img = NSImage(data: data)
        else { return nil }
        img.size = NSSize(width: 48, height: 48)
        cache.setObject(img, forKey: key)
        return img
    }
}

@MainActor
@Observable
final class WheelOverlayModel {
    var isVisible: Bool = false
    var session: ActiveWheelSession?
    var appearance: AppearanceConfig = .default
}

/// Style A: Continuous Concentric Liquid Glass Wheel
///
/// Architectural Rule (macOS 26/27 Liquid Glass):
/// - Layer 0 (`GlassEffectContainer`): Pure background glass shapes ONLY, using strictly single closed paths
///   (`Circle` for Ring 1 base, `ConcentricArcBandShape` for Ring 2 & Ring 3 crescent wings).
/// - Layer 1 (OUTSIDE & ABOVE `GlassEffectContainer`): All crisp foreground elements (highlight wedges,
///   0.5pt hairline dividers, icons, labels, and the center App Icon hub) so `GlassEffectContainer`
///   can NEVER elevate glass surfaces over foreground content.
struct LiquidGlassWheelView: View {
    let model: WheelOverlayModel

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glassNamespace

    static let canvasSize: CGFloat = 520

    var body: some View {
        ZStack {
            if let session = model.session, model.isVisible {
                wheelContent(session: session)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.88).combined(with: .opacity)
                    )
                    .onAppear {
                        SignpostMetrics.shared.markFirstFramePresented()
                    }
            }
        }
        .frame(width: Self.canvasSize, height: Self.canvasSize)
        .animation(
            reduceMotion ? .easeOut(duration: 0.10) : .spring(response: 0.19, dampingFraction: 0.80),
            value: model.isVisible
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.08) : .spring(response: 0.16, dampingFraction: 0.84),
            value: model.session?.selectionSignature
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.10) : .spring(response: 0.21, dampingFraction: 0.80),
            value: model.session?.ring2Band?.title
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.10) : .spring(response: 0.21, dampingFraction: 0.80),
            value: model.session?.ring3Band?.title
        )
    }

    @ViewBuilder
    private func wheelContent(session: ActiveWheelSession) -> some View {
        let m = session.metrics

        ZStack {
            // =====================================================================
            // LAYER 0: PURE BACKGROUND LIQUID GLASS SURFACES (single closed paths)
            // =====================================================================
            Group {
                if #available(macOS 26.0, *) {
                    GlassEffectContainer(spacing: 14) {
                        glassBackgroundStack(session: session, metrics: m)
                    }
                } else {
                    glassBackgroundStack(session: session, metrics: m)
                }
            }
            .allowsHitTesting(false)
            .zIndex(0)

            // =====================================================================
            // LAYER 1: CRISP FOREGROUND (HIGHLIGHTS, DIVIDERS, ICONS, LABELS, HUB)
            // Strictly OUTSIDE GlassEffectContainer so glass can NEVER cover content!
            // =====================================================================
            ZStack {
                if let band3 = session.ring3Band {
                    arcForegroundLayer(
                        band: band3,
                        innerRadius: CGFloat(m.ring3Inner),
                        outerRadius: CGFloat(m.ring3Outer),
                        highlightedIndex: session.ring3Index,
                        isDimmedByOuterRing: false
                    )
                }

                if let band2 = session.ring2Band {
                    arcForegroundLayer(
                        band: band2,
                        innerRadius: CGFloat(m.ring2Inner),
                        outerRadius: CGFloat(m.ring2Outer),
                        highlightedIndex: session.ring2Index,
                        isDimmedByOuterRing: session.ring3Index != nil
                    )
                }

                ring1ForegroundLayer(session: session)
                centerHubForeground(session: session)
            }
            .zIndex(1)
        }
    }

    @ViewBuilder
    private func glassBackgroundStack(session: ActiveWheelSession, metrics m: ConcentricRingMetrics) -> some View {
        ZStack {
            if let band3 = session.ring3Band {
                let shape3 = ConcentricArcBandShape(
                    innerRadius: CGFloat(m.ring3Inner),
                    outerRadius: CGFloat(m.ring3Outer),
                    startDegrees: band3.startAngleDegrees,
                    endDegrees: band3.endAngleDegrees,
                    cornerRadius: 12
                )
                glassSurface(shape: shape3, id: "prismwheel.glass.r3.\(band3.parentSliceIndex)")
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
            }

            if let band2 = session.ring2Band {
                let shape2 = ConcentricArcBandShape(
                    innerRadius: CGFloat(m.ring2Inner),
                    outerRadius: CGFloat(m.ring2Outer),
                    startDegrees: band2.startAngleDegrees,
                    endDegrees: band2.endAngleDegrees,
                    cornerRadius: 12
                )
                glassSurface(shape: shape2, id: "prismwheel.glass.r2.\(band2.parentSliceIndex)")
                    .shadow(color: .black.opacity(0.13), radius: 12, y: 4)
            }

            // Ring 1 base: clean single-path Circle (never a compound hole path)
            Color.clear
                .frame(width: CGFloat(m.ring1Outer * 2), height: CGFloat(m.ring1Outer * 2))
                .modifier(
                    LiquidGlassShapeModifier(
                        shape: Circle(),
                        style: model.appearance.glassStyle,
                        tint: nil,
                        isInteractive: true,
                        reduceTransparency: reduceTransparency
                    )
                )
                .modifier(OptionalGlassIDModifier(id: "prismwheel.glass.r1", namespace: glassNamespace))
                .shadow(color: .black.opacity(0.15), radius: 14, y: 5)
        }
    }

    @ViewBuilder
    private func glassSurface<S: Shape>(shape: S, id: String) -> some View {
        shape
            .fill(Color.clear)
            .frame(width: Self.canvasSize, height: Self.canvasSize)
            .modifier(
                LiquidGlassShapeModifier(
                    shape: shape,
                    style: model.appearance.glassStyle,
                    tint: nil,
                    isInteractive: true,
                    reduceTransparency: reduceTransparency
                )
            )
            .modifier(OptionalGlassIDModifier(id: id, namespace: glassNamespace))
    }

    // MARK: - Ring 1 Foreground

    @ViewBuilder
    private func ring1ForegroundLayer(session: ActiveWheelSession) -> some View {
        let items = session.profile.items
        let count = max(1, items.count)
        let step = 360.0 / Double(count)
        let rIn = CGFloat(session.metrics.ring1Inner)
        let rOut = CGFloat(session.metrics.ring1Outer)
        let rMid = Double(rIn + rOut) / 2.0
        let hasOuterHighlight = session.ring2Index != nil || session.ring3Index != nil

        ZStack {
            // Subtle specular rim borders
            Circle()
                .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                .frame(width: rOut * 2, height: rOut * 2)
            Circle()
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                .frame(width: rIn * 2, height: rIn * 2)

            // Active Ring 1 highlight wedge
            if let idx = session.ring1Index, idx < items.count {
                let startDeg = Double(idx) * step - step / 2.0
                let endDeg = startDeg + step
                let tint = resolvedTint(for: items[idx])
                let wedge = ConcentricArcBandShape(
                    innerRadius: rIn + 1.5,
                    outerRadius: rOut - 1.5,
                    startDegrees: startDeg + 0.8,
                    endDegrees: endDeg - 0.8,
                    cornerRadius: 7
                )
                wedge.fill(tint.opacity(hasOuterHighlight ? 0.16 : 0.28))
                wedge.stroke(tint.opacity(hasOuterHighlight ? 0.40 : 0.78), lineWidth: hasOuterHighlight ? 0.9 : 1.35)
            }

            // Ultra-fine 0.5pt radial hairline dividers
            RadialDividersShape(
                innerRadius: rIn + 3,
                outerRadius: rOut - 4,
                anglesDegrees: (0..<count).map { Double($0) * step - step / 2.0 }
            )
            .stroke(Color.primary.opacity(0.13), lineWidth: 0.5)

            // Crisp slice icons & titles
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                let angleDeg = RadialGeometry.sliceCenterDegrees(index: idx, sliceCount: count)
                let pt = RadialGeometry.swiftUIPoint(angleDegrees: angleDeg, radius: rMid)
                let isSelected = session.ring1Index == idx
                let tint = resolvedTint(for: item)

                VStack(spacing: 3) {
                    sliceIconView(for: item, size: isSelected ? 21 : 19, isHighlighted: isSelected && !hasOuterHighlight, tint: tint)
                    if model.appearance.showSliceLabels {
                        Text(item.title)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                            .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.86))
                            .lineLimit(1)
                            .frame(maxWidth: 66)
                    }
                }
                .scaleEffect(isSelected && !hasOuterHighlight ? 1.07 : 1.0)
                .offset(x: pt.x, y: pt.y)

                if item.isSubmenu {
                    let dotPt = RadialGeometry.swiftUIPoint(angleDegrees: angleDeg, radius: Double(rOut) - 6.5)
                    Circle()
                        .fill(isSelected ? tint : Color.primary.opacity(0.42))
                        .frame(width: isSelected ? 5 : 4, height: isSelected ? 5 : 4)
                        .offset(x: dotPt.x, y: dotPt.y)
                }
            }
        }
    }

    // MARK: - Ring 2 & Ring 3 Crescent Foreground

    @ViewBuilder
    private func arcForegroundLayer(
        band: ConcentricArcBand,
        innerRadius: CGFloat,
        outerRadius: CGFloat,
        highlightedIndex: Int?,
        isDimmedByOuterRing: Bool
    ) -> some View {
        let items = band.items
        let count = items.count
        let rMid = Double(innerRadius + outerRadius) / 2.0
        let bandShape = ConcentricArcBandShape(
            innerRadius: innerRadius,
            outerRadius: outerRadius,
            startDegrees: band.startAngleDegrees,
            endDegrees: band.endAngleDegrees,
            cornerRadius: 12
        )

        ZStack {
            // Outer sculpted rim
            bandShape.stroke(Color.white.opacity(0.35), lineWidth: 0.75)

            // Active crescent slice highlight wedge
            if let idx = highlightedIndex, idx < count {
                let item = items[idx]
                let tint = resolvedTint(for: item)
                let wedge = ConcentricArcBandShape(
                    innerRadius: innerRadius + 2,
                    outerRadius: outerRadius - 2,
                    startDegrees: band.itemStartDegrees(at: idx) + 0.6,
                    endDegrees: band.itemEndDegrees(at: idx) - 0.6,
                    cornerRadius: 8
                )
                wedge.fill(tint.opacity(isDimmedByOuterRing ? 0.15 : 0.28))
                wedge.stroke(tint.opacity(isDimmedByOuterRing ? 0.40 : 0.80), lineWidth: isDimmedByOuterRing ? 0.9 : 1.35)
            }

            // Internal 0.5pt hairline dividers
            if count > 1 {
                let dividerAngles = (1..<count).map { band.itemStartDegrees(at: $0) }
                RadialDividersShape(
                    innerRadius: innerRadius + 5,
                    outerRadius: outerRadius - 5,
                    anglesDegrees: dividerAngles
                )
                .stroke(Color.primary.opacity(0.14), lineWidth: 0.5)
            }

            // Crisp icons & titles
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                let angleDeg = band.itemCenterDegrees(at: idx)
                let pt = RadialGeometry.swiftUIPoint(angleDegrees: angleDeg, radius: rMid)
                let isSelected = highlightedIndex == idx
                let tint = resolvedTint(for: item)

                VStack(spacing: 2) {
                    sliceIconView(
                        for: item,
                        size: band.level == 2 ? (isSelected ? 21 : 19) : (isSelected ? 18 : 16),
                        isHighlighted: isSelected && !isDimmedByOuterRing,
                        tint: tint
                    )
                    if model.appearance.showSliceLabels {
                        Text(item.title)
                            .font(.system(size: band.level == 2 ? 9.5 : 9.0, weight: isSelected ? .semibold : .medium, design: .rounded))
                            .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.88))
                            .lineLimit(1)
                            .frame(maxWidth: band.level == 2 ? 58 : 50)
                    }
                }
                .scaleEffect(isSelected && !isDimmedByOuterRing ? 1.07 : 1.0)
                .offset(x: pt.x, y: pt.y)

                if item.isSubmenu && band.level == 2 {
                    let dotPt = RadialGeometry.swiftUIPoint(angleDegrees: angleDeg, radius: Double(outerRadius) - 5.5)
                    Circle()
                        .fill(isSelected ? tint : Color.primary.opacity(0.42))
                        .frame(width: 4.5, height: 4.5)
                        .offset(x: dotPt.x, y: dotPt.y)
                }
            }
        }
    }

    // MARK: - Center App Icon Hub Foreground

    @ViewBuilder
    private func centerHubForeground(session: ActiveWheelSession) -> some View {
        let hubDiameter = CGFloat(session.metrics.centerRadius * 2.0)
        let activeItem = session.highlightedItem
        let centerAppIcon = resolvedCenterAppIcon(for: session)

        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .overlay {
                    Circle()
                        .fill(
                            activeItem.map { resolvedTint(for: $0).opacity(0.14) }
                                ?? Color.primary.opacity(0.04)
                        )
                }

            if let centerAppIcon {
                Image(nsImage: centerAppIcon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 38, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 3, y: 1)
                    .scaleEffect(activeItem != nil ? 0.94 : 1.0)
            } else {
                Image(nsImage: BrandIcon.appIconImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .scaleEffect(activeItem != nil ? 0.94 : 1.0)
            }
        }
        .frame(width: hubDiameter, height: hubDiameter)
        .overlay {
            Circle()
                .strokeBorder(
                    activeItem.map { resolvedTint(for: $0).opacity(0.55) } ?? Color.white.opacity(0.40),
                    lineWidth: activeItem != nil ? 1.3 : 0.85
                )
        }
        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
    }

    // MARK: - Icon Rendering Helpers

    @ViewBuilder
    private func sliceIconView(for item: WheelItem, size: CGFloat, isHighlighted: Bool, tint: Color) -> some View {
        switch item.icon {
        case .sfSymbol(let symbolName):
            let usesDirectColorSwatch = (symbolName == "circle.fill" && item.tintHex != nil)
            Image(systemName: symbolName)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle((isHighlighted || usesDirectColorSwatch) ? tint : Color.primary)
                .symbolRenderingMode(.hierarchical)

        case .emoji(let emoji):
            Text(emoji)
                .font(.system(size: size + 2))

        case .svgCode(let code):
            if let nsImg = IconCache.shared.svgImage(code: code) {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size + 4, height: size + 4)
            } else {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: size, weight: .medium))
            }

        case .appBundle(let bundleID):
            if let nsImg = IconCache.shared.appIcon(bundleID: bundleID) {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size + 6, height: size + 6)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: size, weight: .medium))
            }

        case .customImage(let path):
            if let nsImg = IconCache.shared.customImage(path: path) {
                Image(nsImage: nsImg)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size + 5, height: size + 5)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: size, weight: .medium))
            }
        }
    }

    private func resolvedCenterAppIcon(for session: ActiveWheelSession) -> NSImage? {
        if let frontID = session.frontmostBundleID,
           frontID != Bundle.main.bundleIdentifier,
           let img = IconCache.shared.appIcon(bundleID: frontID)
        {
            return img
        }
        for bundleID in session.profile.targetBundleIDs {
            if let img = IconCache.shared.appIcon(bundleID: bundleID) {
                return img
            }
        }
        return nil
    }

    private func resolvedTint(for item: WheelItem) -> Color {
        if let hex = item.tintHex ?? model.appearance.accentTintHex, let color = Color(hex: hex) {
            return color
        }
        return Color.accentColor
    }
}

// MARK: - Sculpted Single-Path Crescent Liquid Glass Shapes

/// Sculpted rounded annular sector (crescent arc band) using 12-o'clock clockwise degree angles.
/// Strictly a single simple closed subpath so macOS 26/27 `.glassEffect(in:)` renders cleanly with zero fill artifacts.
struct ConcentricArcBandShape: Shape {
    let innerRadius: CGFloat
    let outerRadius: CGFloat
    let startDegrees: Double
    let endDegrees: Double
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let spanDeg = endDegrees - startDegrees
        guard spanDeg > 0.5, outerRadius > innerRadius + 2 else { return Path() }

        let startRad = (startDegrees - 90.0) * .pi / 180.0
        let endRad = (endDegrees - 90.0) * .pi / 180.0
        let spanRad = endRad - startRad

        let cr = min(cornerRadius, (outerRadius - innerRadius) * 0.34)
        let dOut = min(spanRad * 0.28, asin(min(0.45, Double(cr) / max(Double(outerRadius - cr), 1.0))))
        let dIn = min(spanRad * 0.28, asin(min(0.45, Double(cr) / max(Double(innerRadius + cr), 1.0))))

        func pt(_ r: CGFloat, _ rad: Double) -> CGPoint {
            CGPoint(x: center.x + r * CGFloat(cos(rad)), y: center.y + r * CGFloat(sin(rad)))
        }

        var path = Path()
        path.move(to: pt(outerRadius, startRad + dOut))
        path.addArc(
            center: center,
            radius: outerRadius,
            startAngle: .radians(startRad + dOut),
            endAngle: .radians(endRad - dOut),
            clockwise: false
        )
        path.addQuadCurve(to: pt(outerRadius - cr, endRad), control: pt(outerRadius, endRad))
        path.addLine(to: pt(innerRadius + cr, endRad))
        path.addQuadCurve(to: pt(innerRadius, endRad - dIn), control: pt(innerRadius, endRad))
        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: .radians(endRad - dIn),
            endAngle: .radians(startRad + dIn),
            clockwise: true
        )
        path.addQuadCurve(to: pt(innerRadius + cr, startRad), control: pt(innerRadius, startRad))
        path.addLine(to: pt(outerRadius - cr, startRad))
        path.addQuadCurve(to: pt(outerRadius, startRad + dOut), control: pt(outerRadius, startRad))
        path.closeSubpath()
        return path
    }
}

/// Hairline radial dividers drawn inside a ring or crescent band.
struct RadialDividersShape: Shape {
    let innerRadius: CGFloat
    let outerRadius: CGFloat
    let anglesDegrees: [Double]

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for deg in anglesDegrees {
            let rad = (deg - 90.0) * .pi / 180.0
            let c = CGFloat(cos(rad))
            let s = CGFloat(sin(rad))
            path.move(to: CGPoint(x: center.x + innerRadius * c, y: center.y + innerRadius * s))
            path.addLine(to: CGPoint(x: center.x + outerRadius * c, y: center.y + outerRadius * s))
        }
        return path
    }
}

private struct OptionalGlassIDModifier: ViewModifier {
    let id: String
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffectID(id, in: namespace)
        } else {
            content
        }
    }
}

private struct LiquidGlassShapeModifier<S: Shape>: ViewModifier {
    let shape: S
    let style: GlassStyleOption
    let tint: Color?
    let isInteractive: Bool
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(
                    shape.fill(Color(nsColor: .windowBackgroundColor).opacity(0.95))
                )
        } else if #available(macOS 26.0, *) {
            let base: Glass = (style == .clear) ? .clear : .regular
            let tinted: Glass = tint.map { base.tint($0) } ?? base
            let configured: Glass = isInteractive ? tinted.interactive() : tinted
            content.glassEffect(configured, in: shape)
        } else {
            content
                .background(
                    shape
                        .fill(style == .clear ? .ultraThinMaterial : .regularMaterial)
                        .overlay(shape.stroke(Color.white.opacity(0.45), lineWidth: 0.75))
                )
        }
    }
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let intVal = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((intVal >> 16) & 0xFF) / 255.0
        let g = Double((intVal >> 8) & 0xFF) / 255.0
        let b = Double(intVal & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
