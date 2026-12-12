import AppKit
import SwiftUI

/// Centralized brand icon assets derived from PrismWheel's Liquid Glass 6-slice prism logo.
@MainActor
enum BrandIcon {
    /// Full-color bundled macOS AppIcon (1024px multi-resolution `.icns`), with safe fallback.
    static let appIconImage: NSImage = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return NSApp.applicationIconImage
    }()

    /// Hierarchical solid-filled 18x18pt monochrome template icon for the macOS menu bar (`NSStatusItem`).
    /// Directly translates the Liquid Glass AppIcon into native macOS template alpha hierarchy:
    /// top 12 o'clock slice at 100% solid (slightly elevated), remaining 5 slices as solid 45% fills,
    /// and a crisp 92% solid center hub orb.
    static let menuBarTemplateImage: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let cx = rect.midX
            let cy = rect.midY
            let gapAngle: CGFloat = 0.165
            let baseHalfSpan: CGFloat = (.pi / 6.0) - (gapAngle * 0.5)

            func roundedWedgePath(
                centerX: CGFloat,
                centerY: CGFloat,
                rIn: CGFloat,
                rOut: CGFloat,
                centerAngle: CGFloat,
                halfSpan: CGFloat,
                cornerR: CGFloat = 0.8
            ) -> CGPath {
                let a0 = centerAngle - halfSpan
                let a1 = centerAngle + halfSpan
                let outerInset = min(halfSpan * 0.35, cornerR / max(rOut, 1))
                let innerInset = min(halfSpan * 0.35, cornerR / max(rIn, 1))
                let cr = min(cornerR, (rOut - rIn) * 0.35)

                let pOuterStart = CGPoint(x: centerX + cos(a0 + outerInset) * rOut, y: centerY + sin(a0 + outerInset) * rOut)
                let pSide1Out   = CGPoint(x: centerX + cos(a1) * (rOut - cr), y: centerY + sin(a1) * (rOut - cr))
                let pSide1In    = CGPoint(x: centerX + cos(a1) * (rIn + cr),  y: centerY + sin(a1) * (rIn + cr))
                let pInnerEnd   = CGPoint(x: centerX + cos(a1 - innerInset) * rIn, y: centerY + sin(a1 - innerInset) * rIn)
                let pSide0In    = CGPoint(x: centerX + cos(a0) * (rIn + cr),  y: centerY + sin(a0) * (rIn + cr))
                let pSide0Out   = CGPoint(x: centerX + cos(a0) * (rOut - cr), y: centerY + sin(a0) * (rOut - cr))

                let cOuter1 = CGPoint(x: centerX + cos(a1) * rOut, y: centerY + sin(a1) * rOut)
                let cInner1 = CGPoint(x: centerX + cos(a1) * rIn,  y: centerY + sin(a1) * rIn)
                let cInner0 = CGPoint(x: centerX + cos(a0) * rIn,  y: centerY + sin(a0) * rIn)
                let cOuter0 = CGPoint(x: centerX + cos(a0) * rOut, y: centerY + sin(a0) * rOut)

                let p = CGMutablePath()
                p.move(to: pOuterStart)
                p.addArc(center: CGPoint(x: centerX, y: centerY), radius: rOut, startAngle: a0 + outerInset, endAngle: a1 - outerInset, clockwise: false)
                p.addQuadCurve(to: pSide1Out, control: cOuter1)
                p.addLine(to: pSide1In)
                p.addQuadCurve(to: pInnerEnd, control: cInner1)
                p.addArc(center: CGPoint(x: centerX, y: centerY), radius: rIn, startAngle: a1 - innerInset, endAngle: a0 + innerInset, clockwise: true)
                p.addQuadCurve(to: pSide0In, control: cInner0)
                p.addLine(to: pSide0Out)
                p.addQuadCurve(to: pOuterStart, control: cOuter0)
                p.closeSubpath()
                return p
            }

            // 6 solid rounded slices: index 0 at 12 o'clock (+pi/2), stepping clockwise by 60 deg
            for idx in 0..<6 {
                let angle = (.pi / 2.0) - CGFloat(idx) * (.pi / 3.0)
                let isHero = (idx == 0)
                let path = roundedWedgePath(
                    centerX: cx,
                    centerY: cy + (isHero ? 0.30 : 0.0),
                    rIn: 3.65,
                    rOut: isHero ? 8.35 : 8.05,
                    centerAngle: angle,
                    halfSpan: isHero ? baseHalfSpan + 0.02 : baseHalfSpan
                )
                let alpha: CGFloat = isHero ? 1.0 : 0.45
                ctx.setFillColor(NSColor.black.withAlphaComponent(alpha).cgColor)
                ctx.addPath(path)
                ctx.fillPath()
            }

            // Solid luminous center hub orb
            let hubR: CGFloat = 2.15
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.92).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - hubR, y: cy - hubR, width: hubR * 2, height: hubR * 2))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PrismWheel"
        return image
    }()
}
