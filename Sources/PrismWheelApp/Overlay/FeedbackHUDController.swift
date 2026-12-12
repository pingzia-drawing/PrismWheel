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

    var body: some View {
        ZStack {
            if model.isVisible {
                ZStack {
                    // Layer 0: Pure Liquid Glass Capsule behind content (macOS 26+ native Liquid Glass, macOS 14-15 frosted material)
                    Group {
                        if #available(macOS 26.0, *) {
                            GlassEffectContainer(spacing: 8) {
                                Capsule()
                                    .fill(Color.clear)
                                    .glassEffect(.regular, in: Capsule())
                                    .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
                            }
                        } else {
                            Capsule()
                                .fill(.ultraThinMaterial)
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.75))
                                .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
                        }
                    }
                    .allowsHitTesting(false)
                    .zIndex(0)

                    // Layer 1: Crisp Foreground Content
                    HStack(spacing: 9) {
                        if let hex = model.swatchHex, let color = Color(hex: hex) {
                            Circle()
                                .fill(color)
                                .frame(width: 16, height: 16)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.2))
                                .shadow(color: color.opacity(0.45), radius: 3)
                        } else {
                            Image(systemName: model.symbolName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(model.isWarning ? Color.orange : Color.accentColor)
                        }

                        Text(model.message)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                    }
                    .zIndex(1)
                }
                .fixedSize()
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.22, dampingFraction: 0.82), value: model.isVisible)
    }
}
