import AppKit
import Observation
import PrismWheelCore
import SwiftUI

/// Borderless key-capable transparent floating window per `liquid-glass.md` §6.1.
final class FloatingPrussianWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
@Observable
final class OnboardingPracticeModel {
    var progress: Double = 0
    var completed: Bool = false
    var isHoldingCommand: Bool = false
    private var holdStartDate: Date?
    private var flagsMonitor: Any?
    private var practiceTimer: Timer?

    func start(onSuccess: @escaping @MainActor () -> Void) {
        stop()
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            Task { @MainActor in
                self?.handleFlags(flags, onSuccess: onSuccess)
            }
            return event
        }
    }

    private func handleFlags(_ flags: NSEvent.ModifierFlags, onSuccess: @escaping @MainActor () -> Void) {
        if flags == .command {
            if !isHoldingCommand {
                isHoldingCommand = true
                holdStartDate = Date()
                completed = false
                practiceTimer?.invalidate()
                practiceTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.isHoldingCommand, let start = self.holdStartDate else { return }
                        let elapsed = Date().timeIntervalSince(start)
                        self.progress = min(1.0, elapsed / 0.5)
                        if elapsed >= 0.5 && !self.completed {
                            self.completed = true
                            self.practiceTimer?.invalidate()
                            self.practiceTimer = nil
                            onSuccess()
                        }
                    }
                }
            }
        } else {
            isHoldingCommand = false
            holdStartDate = nil
            practiceTimer?.invalidate()
            practiceTimer = nil
            if !completed {
                progress = 0
            }
        }
    }

    func stop() {
        if let monitor = flagsMonitor {
            NSEvent.removeMonitor(monitor)
            flagsMonitor = nil
        }
        practiceTimer?.invalidate()
        practiceTimer = nil
    }
}

/// Floating Prussian Blue -> Clear Transparent Liquid Glass Onboarding Card (`components.md` §8).
struct OnboardingView: View {
    let permissionManager: PermissionManager
    let onPermissionsReady: () -> Void
    let onPreviewWheel: () -> Void
    var onClose: () -> Void = {}
    let practice = OnboardingPracticeModel()

    var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: LGToken.radius2XL, style: .continuous)

        ZStack {
            // Layer 0-2: Pure Native Clear Glass + Deep Prussian Blue -> Translucent Feathered Gradient + Top-Lit Rim
            PrussianLiquidGlassBackground(
                cornerRadius: LGToken.radius2XL,
                startOpacity: 0.96,
                floorOpacity: 0.18,
                anchorFraction: 0.30,
                featherFraction: 0.56,
                steepness: 1.65,
                includeBehindWindowBlur: false
            )

            // Layer 3: Crisp Content
            VStack(alignment: .leading, spacing: 14) {
                // Unified Top Bar (components.md §8): Brand icon + wordmark | Status Pill + Circular Close Glass Button
                HStack(spacing: 10) {
                    Image(nsImage: BrandIcon.appIconImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Text("PrismWheel")
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(LGToken.inkPrimary)

                    Spacer()

                    HStack(spacing: 10) {
                        LGStatusPill(
                            text: permissionManager.isFullyAuthorized
                                ? L10n.t("已就绪", "Ready")
                                : L10n.t("待授权", "Setup"),
                            dotColor: permissionManager.isFullyAuthorized ? LGToken.accentEmerald : LGToken.accentAmber
                        )

                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(LGGlassButtonStyle(variant: .iconCircle))
                        .keyboardShortcut(.escape, modifiers: [])
                    }
                }

                // Hero Headline
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("系统权限与呼出手感引导", "Permissions & Hold Practice"))
                        .font(.system(size: 21, weight: .semibold))
                        .tracking(-0.35)
                        .foregroundStyle(LGToken.inkPrimary)
                        .lgGlassTextShadow()

                    Text(L10n.t(
                        "开启以下两项 macOS 隐私授权，即可零延迟呼出三层液态玻璃轮盘并无焦点注入快捷键。",
                        "Enable these two macOS privacy permissions for zero-latency Liquid Glass wheel activation and focus-safe shortcuts."
                    ))
                    .font(.system(size: 12, weight: .regular))
                    .lineSpacing(2.5)
                    .foregroundStyle(LGToken.inkSecondary)
                }

                // Single-Layer Dark Inset Card with 0.5pt Hairline Divider (No Glass-on-Glass)
                LGInsetCard(cornerRadius: LGToken.radiusLG, padding: 14) {
                    VStack(spacing: 12) {
                        permissionRow(
                            title: L10n.t("输入监控（Input Monitoring）", "Input Monitoring"),
                            detail: L10n.t(
                                "全局监听按住/松开热键与划动方向（全本地离线，绝不记录输入）。",
                                "Listens for hold-and-release triggers and swipe direction (100% offline)."
                            ),
                            granted: permissionManager.hasInputMonitoring,
                            actionTitle: L10n.t("去授权", "Grant")
                        ) {
                            permissionManager.requestInputMonitoringPrompt()
                        }

                        LGHairlineDivider(horizontalInset: 0)

                        permissionRow(
                            title: L10n.t("辅助功能（Accessibility）", "Accessibility"),
                            detail: L10n.t(
                                "无焦点注入模拟快捷键、窗口分屏与读取选中文本（{selection}）。",
                                "Injects shortcuts without stealing focus, tiles windows, and reads {selection}."
                            ),
                            granted: permissionManager.hasAccessibility,
                            actionTitle: L10n.t("去授权", "Grant")
                        ) {
                            permissionManager.requestAccessibilityPrompt()
                        }
                    }
                }

                // Interactive 10-Second Hold-Practice Card
                LGInsetCard(cornerRadius: LGToken.radiusLG, padding: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 3)
                                .frame(width: 34, height: 34)
                            Circle()
                                .trim(from: 0, to: practice.completed ? 1.0 : practice.progress)
                                .stroke(
                                    practice.completed ? LGToken.accentEmerald : LGToken.accentBlue,
                                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 34, height: 34)
                                .animation(.linear(duration: 0.04), value: practice.progress)

                            if practice.completed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(LGToken.accentEmerald)
                            } else {
                                Text("⌘")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(practice.isHoldingCommand ? LGToken.accentBlue : LGToken.inkPrimary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                practice.completed
                                    ? L10n.t("手感掌握！已感受到 0.5 秒呼出节奏", "Nailed it! You've mastered the 0.5s hold rhythm")
                                    : (practice.isHoldingCommand
                                        ? L10n.t("继续按住 ⌘，马上呼出轮盘...", "Keep holding ⌘...")
                                        : L10n.t("10 秒手感练习：现在按住 ⌘ 键 0.5 秒试试", "Quick Practice: Hold ⌘ for 0.5 seconds right now"))
                            )
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(practice.completed ? LGToken.accentEmerald : LGToken.inkPrimary)

                            Text(L10n.t(
                                "单独长按 0.5 秒自动出盘，日常按 ⌘C / ⌘V 绝不误触。",
                                "Hold alone for 0.5s to open; normal ⌘C / ⌘V shortcuts are never interrupted."
                            ))
                            .font(.system(size: 10.5))
                            .foregroundStyle(LGToken.inkSecondary)
                        }

                        Spacer(minLength: 0)
                    }
                }

                if permissionManager.isSecureInputEnabled {
                    Label(
                        L10n.t(
                            "检测到系统安全输入模式（例如密码框），此期间 macOS 会暂时屏蔽第三方键盘监听。",
                            "macOS Secure Input is active (e.g. a password field). Global keyboard listening is paused."
                        ),
                        systemImage: "lock.shield"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(LGToken.accentAmber)
                }

                Spacer(minLength: 2)

                // Bottom Crisp Prussian Controls (outside GlassEffectContainer so labels stay retina-sharp)
                HStack(spacing: 10) {
                    Button(L10n.t("预览玻璃轮盘", "Preview Wheel")) {
                        onPreviewWheel()
                    }
                    .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: false))
                    .frame(maxWidth: .infinity)

                    Button(L10n.t("刷新权限状态", "Refresh Status")) {
                        permissionManager.refresh()
                        if permissionManager.isFullyAuthorized {
                            onPermissionsReady()
                        }
                    }
                    .buttonStyle(LGGlassButtonStyle(variant: .primary, compact: false))
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(22)
        }
        .frame(width: 486, height: 492)
        .clipShape(shellShape)
        .onAppear {
            permissionManager.startForegroundPolling {
                onPermissionsReady()
            }
            practice.start {
                onPreviewWheel()
            }
        }
        .onDisappear {
            permissionManager.stopPolling()
            practice.stop()
        }
    }

    @ViewBuilder
    private func permissionRow(
        title: String,
        detail: String,
        granted: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill((granted ? LGToken.accentEmerald : LGToken.accentAmber).opacity(0.16))
                    .frame(width: 28, height: 28)
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(granted ? LGToken.accentEmerald : LGToken.accentAmber)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(LGToken.inkPrimary)
                Text(detail)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(LGToken.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if granted {
                Text(L10n.t("已授权", "Granted"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(LGToken.inkPrimary)
                    .padding(.horizontal, 9)
                    .frame(height: LGToken.controlXS)
                    .background(Capsule().fill(LGToken.emeraldGlassTint))
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true))
            }
        }
    }
}
