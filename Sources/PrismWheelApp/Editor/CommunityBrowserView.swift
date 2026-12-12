import AppKit
import Observation
import PrismWheelCore
import SwiftUI

@MainActor
@Observable
final class CommunityBrowserModel {
    private static let feedURLDefaultsKey = "PrismWheel.CommunityFeedURL"

    var selectedCategory: CommunityCategory = .all
    var searchText: String = ""
    var feedURLString: String
    var templates: [CommunityTemplate] = CommunityTemplateIndex.builtInShowcase().templates
    var isLoading: Bool = false
    var statusText: String = "当前展示内置精选社区模板（离线可用 · 零后台耗电）"
    var pendingSecurityReview: (template: CommunityTemplate, report: CommunitySecurityReport)?

    init() {
        self.feedURLString = UserDefaults.standard.string(forKey: Self.feedURLDefaultsKey) ?? ""
    }

    var filteredTemplates: [CommunityTemplate] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return templates.filter { tpl in
            let catOK = (selectedCategory == .all) || (tpl.category == selectedCategory)
            guard catOK else { return false }
            if query.isEmpty { return true }
            return tpl.name.lowercased().contains(query)
                || tpl.summary.lowercased().contains(query)
                || tpl.author.lowercased().contains(query)
                || tpl.tags.contains { $0.lowercased().contains(query) }
        }
    }

    func saveFeedURL() {
        let trimmed = feedURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmed, forKey: Self.feedURLDefaultsKey)
    }

    /// Lazy on-demand fetch of a static JSON community feed (GitHub Raw / Cloudflare Pages / Gitee).
    func fetchRemoteFeed() {
        saveFeedURL()
        let trimmed = feedURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            templates = CommunityTemplateIndex.builtInShowcase().templates
            statusText = "已恢复内置精选社区模板"
            return
        }
        guard let url = URL(string: trimmed), url.scheme == "https" || url.scheme == "http" else {
            statusText = "请输入有效的 https:// 静态 JSON 地址"
            return
        }

        isLoading = true
        statusText = "正在拉取在线社区索引..."
        Task { @MainActor in
            defer { self.isLoading = false }
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
                request.setValue("PrismWheel/1.0", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    self.statusText = "拉取失败（HTTP \(http.statusCode)），已保留本地模板"
                    return
                }
                let decoded = try JSONDecoder().decode(CommunityTemplateIndex.self, from: data)
                guard !decoded.templates.isEmpty else {
                    self.statusText = "远程索引为空，已保留本地模板"
                    return
                }
                self.templates = decoded.templates
                self.statusText = "已同步在线社区源（共 \(decoded.templates.count) 套模板 · 更新于 \(decoded.updatedAt)）"
            } catch {
                self.statusText = "在线拉取失败：\(error.localizedDescription)（已保留本地精选）"
            }
        }
    }

    func localInstalledStatus(for bundleIDs: [String]) -> (installed: Int, total: Int, missing: [String]) {
        guard !bundleIDs.isEmpty else { return (0, 0, []) }
        var installed = 0
        var missing: [String] = []
        for id in bundleIDs {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil {
                installed += 1
            } else {
                missing.append(id)
            }
        }
        return (installed, bundleIDs.count, missing)
    }
}

struct CommunityBrowserView: View {
    @Bindable var model: CommunityBrowserModel
    let onImportProfile: (WheelProfile, String) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "globe.asia.australia.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("PrismWheel 社区模板库")
                        .font(.headline)
                    Text(model.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("关闭", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            // Search + Categories + Optional Remote Static JSON Source
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("搜索模板名称、工具或标签（如 小红书 / Antigravity / Affinity）", text: $model.searchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12), lineWidth: 0.75))

                    HStack(spacing: 6) {
                        TextField("可选：自定义静态 JSON 社区源 URL", text: $model.feedURLString)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .frame(width: 240)
                        Button {
                            model.fetchRemoteFeed()
                        } label: {
                            if model.isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("同步源")
                            }
                        }
                        .controlSize(.small)
                        .disabled(model.isLoading)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(CommunityCategory.allCases) { cat in
                            let active = model.selectedCategory == cat
                            Button(cat.rawValue) {
                                model.selectedCategory = cat
                            }
                            .font(.caption.weight(active ? .semibold : .regular))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(active ? Color.accentColor : Color.primary.opacity(0.07)))
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))

            Divider()

            // Template Cards Grid or Security Review Banner
            if let review = model.pendingSecurityReview {
                securityReviewPanel(template: review.template, report: review.report)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach(model.filteredTemplates) { template in
                            templateCard(template)
                        }
                    }
                    .padding(18)
                }
            }
        }
        .frame(width: 780, height: 560)
    }

    private func templateCard(_ template: CommunityTemplate) -> some View {
        let report = CommunitySecurityScanner.scan(profile: template.profile)
        let appStatus = model.localInstalledStatus(for: report.referencedBundleIDs)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(template.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(template.category.rawValue)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                            .foregroundStyle(Color.accentColor)
                    }
                    Text("作者：\(template.author) · \(template.profile.items.count) 个主扇区")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("一键导入") {
                    requestImport(template: template, report: report)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Text(template.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            // Slice preview chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(template.profile.items) { item in
                        Text(item.isSubmenu ? "\(item.title) ▸" : item.title)
                            .font(.caption2)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                    }
                }
            }

            // Security & Local App Availability Footer
            HStack(spacing: 8) {
                if report.hasShellCommands {
                    Label("含 \(report.shellCommands.count) 条 Shell 脚本（导入前审查）", systemImage: "exclamationmark.shield.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    Label("安全模板（无 Shell 脚本）", systemImage: "checkmark.shield.fill")
                        .font(.caption2)
                        .foregroundStyle(.green)
                }

                Spacer()

                if appStatus.total > 0 {
                    Text("本机已装 App：\(appStatus.installed)/\(appStatus.total)")
                        .font(.caption2)
                        .foregroundStyle(appStatus.installed == appStatus.total ? Color.secondary : Color.orange)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
        )
    }

    private func securityReviewPanel(template: CommunityTemplate, report: CommunitySecurityReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("安全审查：模板「\(template.name)」包含 Shell 命令")
                        .font(.title3.bold())
                    Text("第三方 Shell 命令拥有本机终端执行权限，请逐条核对后再决定是否保留，或直接剥离脚本后安全导入。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(report.shellCommands.enumerated()), id: \.offset) { idx, cmd in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("命令 #\(idx + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                            Text(cmd)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.red.opacity(0.08)))
                        }
                    }
                }
            }
            .frame(maxHeight: 260)

            Spacer()

            HStack {
                Button("取消") {
                    model.pendingSecurityReview = nil
                }
                Spacer()
                Button("剥离所有脚本后安全导入（推荐）") {
                    let safeProfile = CommunitySecurityScanner.stripShellCommands(from: template.profile)
                    model.pendingSecurityReview = nil
                    onImportProfile(safeProfile, "已安全导入「\(template.name)」（已剥离 Shell 脚本）")
                }
                .buttonStyle(.borderedProminent)

                Button("我已审查，完整导入", role: .destructive) {
                    var fresh = template.profile
                    fresh.id = UUID()
                    fresh.isGlobalDefault = false
                    model.pendingSecurityReview = nil
                    onImportProfile(fresh, "已导入「\(template.name)」")
                }
            }
        }
        .padding(24)
    }

    private func requestImport(template: CommunityTemplate, report: CommunitySecurityReport) {
        if report.hasShellCommands {
            model.pendingSecurityReview = (template, report)
            return
        }
        var fresh = template.profile
        fresh.id = UUID()
        fresh.isGlobalDefault = false
        onImportProfile(fresh, "已安全导入「\(template.name)」")
    }
}
