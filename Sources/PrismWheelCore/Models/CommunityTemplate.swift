import Foundation

public enum CommunityCategory: String, Codable, CaseIterable, Equatable, Sendable, Identifiable {
    case all = "全部"
    case design = "设计"
    case ai = "AI 协作"
    case video = "剪辑"
    case developer = "开发"
    case inspiration = "灵感网址"
    case productivity = "效率办公"

    public var id: String { rawValue }
}

public struct CommunityTemplate: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var author: String
    public var category: CommunityCategory
    public var summary: String
    public var tags: [String]
    public var profile: WheelProfile

    public init(
        id: String = UUID().uuidString,
        name: String,
        author: String,
        category: CommunityCategory,
        summary: String,
        tags: [String] = [],
        profile: WheelProfile
    ) {
        self.id = id
        self.name = name
        self.author = author
        self.category = category
        self.summary = summary
        self.tags = tags
        self.profile = profile
    }
}

public struct CommunityTemplateIndex: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var updatedAt: String
    public var templates: [CommunityTemplate]

    public init(
        schemaVersion: Int = WheelConfiguration.currentSchemaVersion,
        updatedAt: String = "2026-12-10",
        templates: [CommunityTemplate]
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.templates = templates
    }

    /// Built-in offline showcase feed so users can browse and import curated community templates even without network.
    public static func builtInShowcase() -> CommunityTemplateIndex {
        CommunityTemplateIndex(
            schemaVersion: WheelConfiguration.currentSchemaVersion,
            updatedAt: "2026-12-10",
            templates: [
                CommunityTemplate(
                    id: "comm-office-academic",
                    name: "办公与文档效率盘",
                    author: "PrismWheel 官方精选",
                    category: .productivity,
                    summary: "图片批量转换、批量解压归档、Word 导 PDF、学校规范一键自动排版、PDF 合订压缩与离线截图 OCR。",
                    tags: ["Word排版", "PDF", "OCR", "转图", "解压"],
                    profile: PresetCatalog.officeAndAcademicPreset()
                ),
                CommunityTemplate(
                    id: "comm-designer-web",
                    name: "设计师灵感网址盘",
                    author: "PrismWheel 官方精选",
                    category: .inspiration,
                    summary: "一键直达小红书、站酷、Behance、Dribbble、Pinterest，二级弧带含花瓣、优设与选中词直搜。",
                    tags: ["小红书", "站酷", "Behance", "找图"],
                    profile: PresetCatalog.designerWebInspirationPreset()
                ),
                CommunityTemplate(
                    id: "comm-antigravity-pro",
                    name: "Antigravity Agent 效率盘",
                    author: "PrismWheel 官方精选",
                    category: .ai,
                    summary: "内置 /plan、/grill-me、/boost、/compact 斜杠指令弧带、高频提词套路、截屏发图与左右对照分屏。",
                    tags: ["Antigravity", "AI", "Prompt", "斜杠命令"],
                    profile: PresetCatalog.antigravityPreset()
                ),
                CommunityTemplate(
                    id: "comm-chatgpt-pro",
                    name: "ChatGPT 桌面效率盘",
                    author: "PrismWheel 官方精选",
                    category: .ai,
                    summary: "随行浮窗 ⌥Space、新建/搜对话、翻译/润色/提炼要点加工弧带、截屏提问与文本净清洗。",
                    tags: ["ChatGPT", "翻译", "润色", "AI"],
                    profile: PresetCatalog.chatGPTPreset()
                ),
                CommunityTemplate(
                    id: "comm-designer-affinity",
                    name: "Affinity / Figma 设计师盘",
                    author: "PrismWheel 官方精选",
                    category: .design,
                    summary: "形状与绘图工具二级弧带、屏幕放大镜取色 #HEX、编组栅格化、导出与最近复制色值。",
                    tags: ["Affinity", "Figma", "取色", "设计"],
                    profile: PresetCatalog.designerProPreset()
                ),
                CommunityTemplate(
                    id: "comm-video-editor",
                    name: "剪辑师全流程盘",
                    author: "PrismWheel 官方精选",
                    category: .video,
                    summary: "适配 Final Cut Pro / 达芬奇 / PR / 剪映：刀片切割、JKL 回放缩放、打标记、截参考帧与导出。",
                    tags: ["Final Cut", "达芬奇", "剪映", "剪辑"],
                    profile: PresetCatalog.videoEditorPreset()
                ),
                CommunityTemplate(
                    id: "comm-dev-workspace",
                    name: "开发者全栈效率盘",
                    author: "PrismWheel 官方精选",
                    category: .developer,
                    summary: "命令面板、全局搜索、窗口四向分屏弧带、终端快切与最近复制代码片段。",
                    tags: ["VS Code", "Cursor", "Xcode", "分屏"],
                    profile: PresetCatalog.developerPreset()
                ),
                CommunityTemplate(
                    id: "comm-browser-research",
                    name: "浏览器调研高效盘",
                    author: "PrismWheel 官方精选",
                    category: .productivity,
                    summary: "适配 Safari / Chrome / Arc：标签新建、关闭、恢复、地址栏、刷新与选中词搜索。",
                    tags: ["Chrome", "Safari", "浏览"],
                    profile: WheelProfile.starterBrowserProfile()
                )
            ]
        )
    }
}

public struct CommunitySecurityReport: Equatable, Sendable {
    public let shellCommands: [String]
    public let appleShortcuts: [String]
    public let referencedBundleIDs: [String]

    public var hasShellCommands: Bool { !shellCommands.isEmpty }
    public var hasExternalAutomation: Bool { !shellCommands.isEmpty || !appleShortcuts.isEmpty }
}

/// Recursively audits community-shared profiles for Shell commands, Apple Shortcuts, and referenced App Bundle IDs.
public enum CommunitySecurityScanner {
    public static func scan(profile: WheelProfile) -> CommunitySecurityReport {
        var shells: [String] = []
        var shortcuts: [String] = []
        var bundleSet: Set<String> = Set(profile.targetBundleIDs)
        var orderedBundles: [String] = profile.targetBundleIDs

        func recordBundle(_ id: String) {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !bundleSet.contains(trimmed) else { return }
            bundleSet.insert(trimmed)
            orderedBundles.append(trimmed)
        }

        func inspectAction(_ action: ActionPayload) {
            switch action {
            case .runShellCommand(let cmd):
                let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { shells.append(trimmed) }
            case .runAppleShortcut(let name, _):
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { shortcuts.append(trimmed) }
            case .launchOrToggleApp(let bundleID, _):
                recordBundle(bundleID)
            case .openPath(_, let withApp):
                if let withApp { recordBundle(withApp) }
            case .macro(let steps):
                for step in steps {
                    inspectAction(step.action)
                }
            case .submenu(let children):
                for child in children {
                    inspectItem(child)
                }
            default:
                break
            }
        }

        func inspectItem(_ item: WheelItem) {
            if case .appBundle(let id) = item.icon {
                recordBundle(id)
            }
            inspectAction(item.action)
        }

        for item in profile.items {
            inspectItem(item)
        }

        return CommunitySecurityReport(
            shellCommands: shells,
            appleShortcuts: shortcuts,
            referencedBundleIDs: orderedBundles
        )
    }

    /// Returns a sanitized copy of the profile with all `.runShellCommand` actions stripped (including inside submenus & macros).
    public static func stripShellCommands(from profile: WheelProfile) -> WheelProfile {
        func sanitizeItems(_ items: [WheelItem]) -> [WheelItem] {
            items.compactMap { item -> WheelItem? in
                var copy = item
                switch item.action {
                case .runShellCommand:
                    return nil
                case .submenu(let children):
                    let safeChildren = sanitizeItems(children)
                    guard !safeChildren.isEmpty else { return nil }
                    copy.action = .submenu(items: safeChildren)
                    return copy
                case .macro(let steps):
                    let safeSteps = steps.filter {
                        if case .runShellCommand = $0.action { return false }
                        return true
                    }
                    guard !safeSteps.isEmpty else { return nil }
                    copy.action = .macro(steps: safeSteps)
                    return copy
                default:
                    return copy
                }
            }
        }

        var sanitized = profile
        sanitized.id = UUID()
        sanitized.isGlobalDefault = false
        sanitized.items = sanitizeItems(profile.items)
        return sanitized
    }
}
