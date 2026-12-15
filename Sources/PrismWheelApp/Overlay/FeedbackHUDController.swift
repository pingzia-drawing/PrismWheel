import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class FeedbackHUDModel {
    var isVisible: Bool = false
    var message: String = ""
    var symbolName: String = "checkmark.circle.fill"
    var swatchHex: String? = nil
    var isWarning: Bool = false
}

/// Minimalist, non-activating Liquid Glass toast pill (CleanShot X / macOS HUD style).
/// Strictly follows ARCHITECTURE_RULES.md: Layer 0 GlassEffectContainer behind Layer 1 crisp content.
@MainActor
final class FeedbackHUDController {
    static let shared = FeedbackHUDController()

    private let hudWidth: CGFloat = 320
    private let hudHeight: CGFloat = 52
    private let panel: NonActivatingPanel
    private let model = FeedbackHUDModel()
    private var dismissTask: Task<Void, Never>?

    private init() {
        self.panel = NonActivatingPanel(contentRect: NSRect(x: 0, y: 0, width: hudWidth, height: hudHeight))
        self.panel.level = .statusBar
        let hosting = NSHostingView(rootView: FeedbackHUDView(model: model))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        self.panel.contentView = hosting
    }

    func show(
        message: String,
        symbol: String = "checkmark.circle.fill",
        swatchHex: String? = nil,
        isWarning: Bool = false,
        durationMs: Int = 1250
    ) {
        dismissTask?.cancel()
        model.message = message
        model.symbolName = symbol
        model.swatchHex = swatchHex
        model.isWarning = isWarning

        positionOnActiveScreen()
        model.isVisible = true
        panel.orderFrontRegardless()

        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(durationMs))
            guard !Task.isCancelled, let self else { return }
            self.model.isVisible = false
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, !self.model.isVisible else { return }
            self.panel.orderOut(nil)
        }
    }

    private func positionOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return }
        let x = vf.midX - hudWidth / 2.0
        let y = vf.minY + 84.0
        panel.setFrame(NSRect(x: x, y: y, width: hudWidth, height: hudHeight), display: false)
    }
}

private struct FeedbackHUDView: View {
    let model: FeedbackHUDModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let capsule = Capsule(style: .continuous)

        ZStack {
            if model.isVisible {
                ZStack {
                    // Layer 0: Native Clear Liquid Glass Capsule + Deep Prussian Blue -> Clear Feathered Gradient
                    Group {
                        if reduceTransparency {
                            capsule
                                .fill(LGToken.prussianObsidian.opacity(0.96))
                                .overlay(capsule.strokeBorder(LGToken.highContrastRim, lineWidth: 0.75))
                        } else if #available(macOS 26.0, *) {
                            GlassEffectContainer(spacing: 8) {
                                ZStack {
                                    Color.clear
                                        .glassEffect(.clear, in: capsule)
                                    capsule
                                        .fill(
                                            LinearGradient(
                                                stops: LGToken.prussianFeatherStops(
                                                    startOpacity: 0.86,
                                                    floorOpacity: 0.16,
                                                    anchorFraction: 0.20,
                                                    featherFraction: 0.68,
                                                    steepness: 1.60
                                                ),
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                }
                                .shadow(color: LGToken.prussianObsidian.opacity(0.35), radius: 14, y: 5)
                            }
                        } else {
                            ZStack {
                                capsule.fill(.ultraThinMaterial)
                                capsule.fill(
                                    LinearGradient(
                                        stops: LGToken.prussianFeatherStops(
                                            startOpacity: 0.84,
                                            floorOpacity: 0.18,
                                            anchorFraction: 0.20,
                                            featherFraction: 0.68,
                                            steepness: 1.60
                                        ),
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            }
                            .shadow(color: LGToken.prussianObsidian.opacity(0.32), radius: 14, y: 5)
                        }
                    }
                    .allowsHitTesting(false)
                    .zIndex(0)

                    // Layer 1: Crisp Foreground Content (components.md §2 Status Pill styling)
                    HStack(spacing: 9) {
                        if let hex = model.swatchHex, let color = Color(hex: hex) {
                            Circle()
                                .fill(color)
                                .frame(width: 16, height: 16)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.80), lineWidth: 1.0))
                                .shadow(color: color.opacity(0.55), radius: 3)
                        } else {
                            let dotColor = model.isWarning ? LGToken.accentAmber : LGToken.accentBlue
                            Image(systemName: model.symbolName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(dotColor)
                                .shadow(color: dotColor.opacity(0.55), radius: 3)
                        }

                        Text(model.message)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(LGToken.inkPrimary)
                            .lineLimit(1)
                            .lgGlassTextShadow()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .overlay {
                        capsule.strokeBorder(LGToken.windowTopLitGradient, lineWidth: 0.75)
                    }
                    .zIndex(1)
                }
                .fixedSize()
                .transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.82), value: model.isVisible)
    }
}
