import PrismWheelCore
import SwiftUI

struct OnboardingView: View {
    let permissionManager: PermissionManager
    let onPermissionsReady: () -> Void
    let onPreviewWheel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(nsImage: BrandIcon.appIconImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("PrismWheel 权限引导", "PrismWheel Permissions Guide"))
                        .font(.title2.bold())
                    Text(L10n.t(
                        "独立分发版原生液态玻璃轮盘需要两项系统隐私授权以实现全局低延迟唤起与快捷键注入。",
                        "PrismWheel requires two macOS privacy permissions for zero-latency global activation and shortcut injection."
                    ))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            permissionRow(
                title: L10n.t("输入监控（Input Monitoring）", "Input Monitoring"),
                detail: L10n.t(
                    "用于全局监听按住/松开热键与指针方向划动（全本地离线处理，绝不记录输入内容）。",
                    "Listens for global hold-and-release triggers and directional swipes (100% local & offline; never logs keystrokes)."
                ),
                granted: permissionManager.hasInputMonitoring,
                actionTitle: L10n.t("授权输入监控", "Grant Input Monitoring")
            ) {
                permissionManager.requestInputMonitoringPrompt()
            }

            permissionRow(
                title: L10n.t("辅助功能（Accessibility）", "Accessibility"),
                detail: L10n.t(
                    "用于无焦点向目标 App 注入模拟快捷键，以及读取当前选中文本（{selection}）。",
                    "Injects shortcuts without stealing focus, tiles windows, and reads selected text ({selection})."
                ),
                granted: permissionManager.hasAccessibility,
                actionTitle: L10n.t("授权辅助功能", "Grant Accessibility")
            ) {
                permissionManager.requestAccessibilityPrompt()
            }

            if permissionManager.isSecureInputEnabled {
                Label(
                    L10n.t(
                        "检测到系统当前处于安全输入模式（Secure Input，例如密码框/密码管理器），此期间 macOS 会暂时屏蔽第三方全局键盘监听。",
                        "macOS Secure Input is currently active (e.g. a password field). Global keyboard listening is temporarily paused by macOS."
                    ),
                    systemImage: "lock.shield"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }

            Spacer()

            HStack {
                Button(L10n.t("预览 Liquid Glass 轮盘", "Preview Liquid Glass Wheel")) {
                    onPreviewWheel()
                }
                Spacer()
                Button(L10n.t("刷新权限状态", "Refresh Status")) {
                    permissionManager.refresh()
                    if permissionManager.isFullyAuthorized {
                        onPermissionsReady()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 520, height: 340)
        .onAppear {
            permissionManager.startForegroundPolling {
                onPermissionsReady()
            }
        }
        .onDisappear {
            permissionManager.stopPolling()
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
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(granted ? .green : .orange)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if granted {
                Text(L10n.t("已授权", "Granted"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.green.opacity(0.14)))
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.quaternary.opacity(0.45))
        )
    }
}
