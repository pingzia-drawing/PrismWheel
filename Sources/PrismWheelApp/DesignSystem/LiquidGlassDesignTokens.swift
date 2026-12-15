import AppKit
import SwiftUI

/// Converged Liquid Glass Design Tokens following `Duoasa/Liquid-Glass-Design-Spec` (`tokens.json`)
/// customized with PrismWheel's Deep Prussian Blue -> Clear Transparent Liquid Glass signature palette.
enum LGToken {
    // MARK: - Prussian Blue -> Clear Palette (User Signature Theme)
    static let prussianObsidian = Color(red: 0.015, green: 0.045, blue: 0.115) // #040B1D
    static let prussianDeep     = Color(red: 0.035, green: 0.115, blue: 0.275) // #091D46
    static let prussianCore     = Color(red: 0.065, green: 0.215, blue: 0.490) // #10377D
    static let prussianCobalt   = Color(red: 0.115, green: 0.345, blue: 0.745) // #1D58BE
    static let prussianMist     = Color(red: 0.220, green: 0.480, blue: 0.910) // #387AE8

    // MARK: - Converged Semantic Accents (tokens.json)
    static let accentBlue       = Color(red: 0.36, green: 0.58, blue: 0.98)  // #5C94FA
    static let accentEmerald    = Color(red: 0.30, green: 0.86, blue: 0.56)  // #4CDB90
    static let emeraldGlassTint = Color(red: 0.18, green: 0.86, blue: 0.48).opacity(0.40)
    static let emeraldFallback  = Color(red: 0.16, green: 0.72, blue: 0.42)  // #29B86B
    static let accentAmber      = Color(red: 0.98, green: 0.75, blue: 0.32)  // #FABE52
    static let accentViolet     = Color(red: 0.68, green: 0.56, blue: 1.00)  // #AD8FFF
    static let accentCyan       = Color(red: 0.32, green: 0.82, blue: 0.92)  // #52D1EB
    static let accentCoral      = Color(red: 1.00, green: 0.48, blue: 0.46)  // #FF7A75

    // MARK: - Dark Ink (tokens.json)
    static let inkPrimary       = Color.white.opacity(0.96)
    static let inkSecondary     = Color.white.opacity(0.66)
    static let inkTertiary      = Color.white.opacity(0.46)
    static let onPrimaryGlass   = Color(red: 0.059, green: 0.059, blue: 0.059) // #0F0F0F

    // MARK: - Single-Layer Dark Surfaces (No Glass-on-Glass; protects form contrast over crystal-clear lower glass)
    static func insetCardFill(reduceTransparency: Bool) -> Color {
        reduceTransparency
            ? Color(red: 0.025, green: 0.075, blue: 0.185).opacity(0.84)
            : Color(red: 0.015, green: 0.048, blue: 0.125).opacity(0.58)
    }

    static let inputFieldFill   = Color(red: 0.012, green: 0.038, blue: 0.095).opacity(0.46)
    static let statusPillFill   = Color(red: 0.015, green: 0.055, blue: 0.145).opacity(0.42)
    static let segmentTrackFill = Color(red: 0.015, green: 0.048, blue: 0.125).opacity(0.45)

    // MARK: - Borders & Hairlines (tokens.json)
    static let hairlineDivider  = Color.white.opacity(0.085)
    static let cardBorderSubtle = Color.white.opacity(0.10)
    static let highContrastRim  = Color.white.opacity(0.32)

    static let windowTopLitGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.28),
            Color(red: 0.45, green: 0.68, blue: 1.0).opacity(0.14),
            Color.white.opacity(0.05)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: - Converged Radii (style: .continuous)
    static let radiusXS: CGFloat  = 8
    static let radiusSM: CGFloat  = 10
    static let radiusMD: CGFloat  = 12
    static let radiusLG: CGFloat  = 14
    static let radiusXL: CGFloat  = 16
    static let radius2XL: CGFloat = 22
    static let radius3XL: CGFloat = 24
    static let radius4XL: CGFloat = 26

    // MARK: - Control Heights (tokens.json)
    static let controlXS: CGFloat = 20
    static let controlSM: CGFloat = 28
    static let controlMD: CGFloat = 36
    static let controlLG: CGFloat = 44

    // MARK: - Curated Liquid Glass Gradient Presets & Hex Utilities

    struct GradientThemePreset: Identifiable, Equatable {
        let id: String
        let zhName: String
        let enName: String
        let topHex: String
        let bottomHex: String

        var displayName: String {
            Locale.current.language.languageCode?.identifier.hasPrefix("en") == true ? enName : zhName
        }
    }

    static let gradientPresets: [GradientThemePreset] = [
        GradientThemePreset(id: "prussian", zhName: "深海普蓝", enName: "Prussian Blue", topHex: "#040B1D", bottomHex: "#1D58BE"),
        GradientThemePreset(id: "obsidian", zhName: "暗夜黑曜", enName: "Obsidian Ink",  topHex: "#050608", bottomHex: "#263248"),
        GradientThemePreset(id: "aurora",   zhName: "极光星紫", enName: "Aurora Violet", topHex: "#0E0624", bottomHex: "#6A3DE8"),
        GradientThemePreset(id: "emerald",  zhName: "森系翡翠", enName: "Deep Emerald",  topHex: "#041A14", bottomHex: "#169873"),
        GradientThemePreset(id: "sunset",   zhName: "落日赤金", enName: "Ember Gold",    topHex: "#1E0A08", bottomHex: "#C85A32"),
        GradientThemePreset(id: "twilight", zhName: "玫瑰暮光", enName: "Rose Twilight", topHex: "#1C0716", bottomHex: "#BE3B8B")
    ]

    static func rgbComponents(
        fromHex hex: String,
        fallback: (r: Double, g: Double, b: Double)
    ) -> (r: Double, g: Double, b: Double) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return fallback
        }
        return (
            r: Double((val >> 16) & 0xFF) / 255.0,
            g: Double((val >> 8) & 0xFF) / 255.0,
            b: Double(val & 0xFF) / 255.0
        )
    }

    static func color(fromHex hex: String, fallback: Color) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return fallback
        }
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }

    /// Derives a vivid, legible UI accent color from any user-picked gradient bottom hex.
    /// Automatically lifts ultra-dark hues (such as Obsidian Ink `#263248`) so buttons and tabs always stay crisp.
    static func vividAccent(fromHex hex: String) -> Color {
        let rgb = rgbComponents(fromHex: hex, fallback: (0.115, 0.345, 0.745))
        let ns = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let boostedBrightness = max(0.68, min(0.92, b * 1.18))
        let boostedSaturation = s < 0.16 ? s : max(0.56, min(0.88, s * 1.05))
        return Color(hue: Double(h), saturation: Double(boostedSaturation), brightness: Double(boostedBrightness))
    }

    static func vividAccentHighlight(fromHex hex: String) -> Color {
        let rgb = rgbComponents(fromHex: hex, fallback: (0.220, 0.480, 0.910))
        let ns = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let boostedBrightness = max(0.78, min(0.98, b * 1.32))
        let boostedSaturation = s < 0.16 ? s : max(0.48, min(0.84, s * 0.96))
        return Color(hue: Double(h), saturation: Double(boostedSaturation), brightness: Double(boostedBrightness))
    }

    static func hexString(from color: Color) -> String {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else {
            return "#040B1D"
        }
        let r = max(0, min(255, Int(round(srgb.redComponent * 255))))
        let g = max(0, min(255, Int(round(srgb.greenComponent * 255))))
        let b = max(0, min(255, Int(round(srgb.blueComponent * 255))))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    // MARK: - Parameterized Custom / Deep Prussian Blue -> Clear Feathered Gradient (liquid-glass.md §2.4)
    /// Generates smoothstep power-curve gradient stops from `topHex` at top to translucent `bottomHex` glass at bottom.
    static func prussianFeatherStops(
        topHex: String = "#040B1D",
        bottomHex: String = "#1D58BE",
        startOpacity: Double = 0.96,
        floorOpacity: Double = 0.18,
        anchorFraction: Double = 0.30,
        featherFraction: Double = 0.56,
        steepness: Double = 1.65,
        samples: Int = 16
    ) -> [Gradient.Stop] {
        var stops: [Gradient.Stop] = []
        let clampedAnchor = max(0.0, min(0.85, anchorFraction))
        let clampedFeather = max(0.05, min(1.0 - clampedAnchor, featherFraction))

        let topRGB = rgbComponents(fromHex: topHex, fallback: (0.015, 0.045, 0.115))
        let botRGB = rgbComponents(fromHex: bottomHex, fallback: (0.115, 0.345, 0.745))
        // Subtle mid-anchor blend (18% toward bottom hue) so top-to-anchor never looks flat or muddy
        let midRGB = (
            r: topRGB.r + (botRGB.r - topRGB.r) * 0.18,
            g: topRGB.g + (botRGB.g - topRGB.g) * 0.18,
            b: topRGB.b + (botRGB.b - topRGB.b) * 0.18
        )

        stops.append(.init(color: Color(red: topRGB.r, green: topRGB.g, blue: topRGB.b).opacity(startOpacity), location: 0.0))
        if clampedAnchor > 0.01 {
            stops.append(.init(color: Color(red: midRGB.r, green: midRGB.g, blue: midRGB.b).opacity(startOpacity * 0.96), location: clampedAnchor))
        }

        // Smoothstep Hermite + power-law feather transition from top anchor into translucent bottom tint
        for i in 1...samples {
            let t = Double(i) / Double(samples)
            let smooth = t * t * (3.0 - 2.0 * t)
            let decay = pow(1.0 - smooth, steepness)
            let alpha = floorOpacity + (startOpacity * 0.95 - floorOpacity) * decay

            let r = midRGB.r + (botRGB.r - midRGB.r) * smooth
            let g = midRGB.g + (botRGB.g - midRGB.g) * smooth
            let b = midRGB.b + (botRGB.b - midRGB.b) * smooth
            let loc = min(1.0, clampedAnchor + clampedFeather * t)
            stops.append(.init(color: Color(red: r, green: g, blue: b).opacity(alpha), location: loc))
        }

        if clampedAnchor + clampedFeather < 0.99 {
            stops.append(.init(color: Color(red: botRGB.r, green: botRGB.g, blue: botRGB.b).opacity(floorOpacity), location: 1.0))
        }
        return stops
    }
}

// MARK: - AppKit Behind-Window Visual Effect (liquid-glass.md §6.1)

struct BehindWindowGlassBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

// MARK: - Custom / Prussian Blue -> Transparent Liquid Glass Shell (4-State Fallback Matrix)

/// Implements `liquid-glass.md` §3 & §6.2:
/// Layer 0: Native `.glassEffect(.clear, in: RoundedRectangle)` (macOS 26+) / `.ultraThinMaterial` (14-15) / solid top color (reduceTransparency)
/// Layer 1: Parameterized Top -> Bottom feathered gradient + subtle top-center ambient aurora matching the bottom tint
/// Layer 2: 0.75pt top-lit glass rim stroke
struct PrussianLiquidGlassBackground: View {
    var cornerRadius: CGFloat = LGToken.radius2XL
    var topHex: String = "#040B1D"
    var bottomHex: String = "#1D58BE"
    var startOpacity: Double = 0.96
    var floorOpacity: Double = 0.18
    var anchorFraction: Double = 0.30
    var featherFraction: Double = 0.56
    var steepness: Double = 1.65
    var includeBehindWindowBlur: Bool = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let topSolid = LGToken.color(fromHex: topHex, fallback: LGToken.prussianObsidian)
        let bottomAccent = LGToken.color(fromHex: bottomHex, fallback: LGToken.prussianCobalt)

        ZStack {
            if includeBehindWindowBlur && !reduceTransparency {
                BehindWindowGlassBackdrop(material: .hudWindow, blendingMode: .behindWindow)
                    .clipShape(shape)
            }

            // State 1-3: Native Clear Glass (macOS 26+) / Material (14-15) / Solid Fill (Reduce Transparency)
            if reduceTransparency {
                shape.fill(topSolid.opacity(0.97))
            } else if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(.clear, in: shape)
            } else {
                shape.fill(.ultraThinMaterial)
            }

            // Custom / Prussian Blue -> Translucent Feathered Gradient on top of clear glass
            LinearGradient(
                stops: LGToken.prussianFeatherStops(
                    topHex: topHex,
                    bottomHex: bottomHex,
                    startOpacity: reduceTransparency ? 0.98 : startOpacity,
                    floorOpacity: reduceTransparency ? 0.88 : floorOpacity,
                    anchorFraction: anchorFraction,
                    featherFraction: featherFraction,
                    steepness: steepness
                ),
                startPoint: .top,
                endPoint: .bottom
            )
            .clipShape(shape)

            // Subtle top-center ambient micro-aurora matching the user's chosen gradient bottom hue
            if !reduceTransparency {
                RadialGradient(
                    colors: [
                        bottomAccent.opacity(0.22),
                        bottomAccent.opacity(0.08),
                        .clear
                    ],
                    center: UnitPoint(x: 0.5, y: 0.08),
                    startRadius: 12,
                    endRadius: 340
                )
                .clipShape(shape)
            }

            // Top-lit glass rim border (0.75pt default, high-contrast fallback)
            if contrast == .increased || reduceTransparency {
                shape.strokeBorder(LGToken.highContrastRim, lineWidth: 0.75)
            } else {
                shape.strokeBorder(LGToken.windowTopLitGradient, lineWidth: 0.75)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Reusable Spec Components (components.md)

/// 0.5pt hairline divider (never thick system Divider)
struct LGHairlineDivider: View {
    var horizontalInset: CGFloat = 10

    var body: some View {
        Rectangle()
            .fill(LGToken.hairlineDivider)
            .frame(height: 0.5)
            .padding(.horizontal, horizontalInset)
    }
}

/// Single-layer dark inset card for reading/form areas inside Liquid Glass shells (No Glass-on-Glass)
struct LGInsetCard<Content: View>: View {
    var cornerRadius: CGFloat = LGToken.radiusLG
    var padding: CGFloat = 14
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .padding(padding)
            .background(
                shape.fill(LGToken.insetCardFill(reduceTransparency: reduceTransparency))
            )
            .overlay(
                shape.strokeBorder(
                    (contrast == .increased || reduceTransparency) ? LGToken.highContrastRim : LGToken.cardBorderSubtle,
                    lineWidth: 0.5
                )
            )
    }
}

/// Top-bar Status / Version Pill (components.md §2: 28pt height, 10pt radius, 6x6 semantic glowing dot)
struct LGStatusPill: View {
    let text: String
    var dotColor: Color = LGToken.accentEmerald

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
                .shadow(color: dotColor.opacity(0.65), radius: 3)
            Text(text)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(LGToken.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: LGToken.controlSM)
        .background(
            RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                .fill(LGToken.statusPillFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
        )
    }
}

/// Optical Glass Group wrapper (`GlassEffectContainer` on macOS 26+, passthrough on 14-15)
struct LGGlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

/// Spec-compliant Primary & Secondary Clear Liquid Glass Button Styles (components.md §1)
struct LGGlassButtonStyle: ButtonStyle {
    enum Variant {
        case primary
        case secondary
        case prussianAccent
        case danger
        case iconCircle
    }

    let variant: Variant
    var compact: Bool = true
    var accentHex: String? = nil

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let height: CGFloat = variant == .iconCircle ? LGToken.controlSM : (compact ? LGToken.controlSM : LGToken.controlLG)
        let corner: CGFloat = variant == .iconCircle ? 14 : (compact ? LGToken.radiusSM : LGToken.radiusLG)
        let scale: CGFloat = reduceMotion ? 1.0 : (pressed ? (variant == .iconCircle ? 0.96 : 0.985) : 1.0)

        configuration.label
            .font(variant == .primary ? .system(size: compact ? 12 : 14, weight: .semibold) : .system(size: compact ? 12 : 13, weight: .medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, variant == .iconCircle ? 0 : (compact ? 12 : 18))
            .frame(minWidth: variant == .iconCircle ? LGToken.controlSM : nil, minHeight: height)
            .background {
                buttonSurface(pressed: pressed, corner: corner)
            }
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: pressed)
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary, .prussianAccent:
            return isEnabled ? .white : .white.opacity(0.50)
        case .danger:
            return isEnabled ? Color(red: 1.0, green: 0.56, blue: 0.54) : Color(red: 1.0, green: 0.56, blue: 0.54).opacity(0.45)
        case .secondary, .iconCircle:
            return isEnabled ? Color.white.opacity(0.94) : Color.white.opacity(0.48)
        }
    }

    @ViewBuilder
    private func buttonSurface(pressed: Bool, corner: CGFloat) -> some View {
        // NOTE: Keep small interactive buttons free of `.glassEffect()` so macOS 26/27 optical refraction
        // never blurs or double-images crisp 11-14pt button labels; native Liquid Glass stays on Layer-0 window/wheel shells.
        if variant == .iconCircle {
            let circle = Circle()
            let fill = LGToken.prussianObsidian.opacity(pressed ? 0.86 : 0.68)
            ZStack {
                if !reduceTransparency {
                    circle.fill(.ultraThinMaterial)
                }
                circle.fill(reduceTransparency ? Color(red: 0.08, green: 0.16, blue: 0.34).opacity(pressed ? 0.95 : 0.85) : fill)
                circle.strokeBorder(
                    reduceTransparency ? LGToken.highContrastRim : Color.white.opacity(isEnabled ? 0.28 : 0.14),
                    lineWidth: 0.75
                )
            }
        } else {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            let resolvedTop = accentHex.map { LGToken.vividAccentHighlight(fromHex: $0) } ?? LGToken.prussianMist
            let resolvedBottom = accentHex.map { LGToken.vividAccent(fromHex: $0) } ?? LGToken.prussianCobalt
            let accentGradient = LinearGradient(
                colors: [
                    resolvedTop.opacity(!isEnabled ? 0.35 : (pressed ? 0.84 : 0.96)),
                    resolvedBottom.opacity(!isEnabled ? 0.35 : (pressed ? 0.90 : 1.00))
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            if reduceTransparency {
                shape.fill(solidFallbackFill(pressed: pressed))
                    .overlay(shape.strokeBorder(LGToken.highContrastRim, lineWidth: 0.75))
            } else {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    switch variant {
                    case .primary, .prussianAccent:
                        shape.fill(accentGradient)
                        shape.strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                    case .danger:
                        shape.fill(LGToken.prussianObsidian.opacity(0.72))
                        shape.fill(LGToken.accentCoral.opacity(pressed ? 0.34 : 0.24))
                        shape.strokeBorder(LGToken.accentCoral.opacity(0.48), lineWidth: 0.75)
                    case .secondary, .iconCircle:
                        shape.fill(LGToken.prussianObsidian.opacity(pressed ? 0.84 : 0.68))
                        shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    }
                }
                .shadow(
                    color: (variant == .primary || variant == .prussianAccent)
                        ? resolvedBottom.opacity(0.36)
                        : Color.black.opacity(0.20),
                    radius: (variant == .primary || variant == .prussianAccent) ? 8 : 5,
                    y: 2
                )
            }
        }
    }

    private func solidFallbackFill(pressed: Bool) -> Color {
        let baseAccent = accentHex.map { LGToken.vividAccent(fromHex: $0) } ?? LGToken.prussianCobalt
        switch variant {
        case .primary, .prussianAccent: return baseAccent.opacity(pressed ? 0.85 : 1.0)
        case .danger: return Color(red: 0.38, green: 0.10, blue: 0.12)
        case .secondary, .iconCircle: return Color(red: 0.08, green: 0.16, blue: 0.32)
        }
    }
}

/// Dual-layer crisp readability shadow over crystal-clear glass (liquid-glass.md §2.5)
/// Keeps white ink legible even when the crystal-clear lower window refracts bright/light wallpapers.
struct LGGlassTextShadowModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .shadow(
                color: reduceTransparency ? .clear : Color.black.opacity(0.52),
                radius: 1.5,
                y: 0.5
            )
            .shadow(
                color: reduceTransparency ? .clear : LGToken.prussianObsidian.opacity(0.45),
                radius: 4,
                y: 1
            )
    }
}

extension View {
    func lgGlassTextShadow() -> some View {
        modifier(LGGlassTextShadowModifier())
    }
}
