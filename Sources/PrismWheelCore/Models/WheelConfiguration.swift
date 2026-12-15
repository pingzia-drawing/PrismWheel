import Foundation

public struct NetworkBlockRule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var appName: String
    public var bundleID: String
    public var appPath: String
    public var blockInboundFirewall: Bool
    public var isOfflineActive: Bool

    public init(
        id: UUID = UUID(),
        appName: String,
        bundleID: String,
        appPath: String,
        blockInboundFirewall: Bool = false,
        isOfflineActive: Bool = false
    ) {
        self.id = id
        self.appName = appName
        self.bundleID = bundleID
        self.appPath = appPath
        self.blockInboundFirewall = blockInboundFirewall
        self.isOfflineActive = isOfflineActive
    }
}

public enum NetworkActionKind: String, Codable, CaseIterable, Equatable, Sendable {
    case toggleFrontmostAppOffline
    case relaunchFrontmostOffline
    case relaunchFrontmostOnline
    case openNetworkManager

    public var displayName: String {
        switch self {
        case .toggleFrontmostAppOffline:
            return L10n.t("一键切换当前 App 断网 / 恢复联网", "Toggle Frontmost App Offline / Online")
        case .relaunchFrontmostOffline:
            return L10n.t("以离线断网模式重启当前 App", "Relaunch Frontmost App Offline (Sandbox)")
        case .relaunchFrontmostOnline:
            return L10n.t("恢复正常联网重启当前 App", "Restore Frontmost App Online")
        case .openNetworkManager:
            return L10n.t("打开「应用网络管控」管理面板", "Open App Network Blocker Panel")
        }
    }
}

public struct WheelConfiguration: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int
    public var language: AppLanguage
    public var trigger: TriggerConfig
    public var appearance: AppearanceConfig
    public var profiles: [WheelProfile]
    public var networkBlockRules: [NetworkBlockRule]

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        language: AppLanguage = .system,
        trigger: TriggerConfig = .default,
        appearance: AppearanceConfig = .default,
        profiles: [WheelProfile] = [.starterGlobalProfile()],
        networkBlockRules: [NetworkBlockRule] = []
    ) {
        self.schemaVersion = schemaVersion
        self.language = language
        self.trigger = trigger
        self.appearance = appearance
        self.profiles = profiles
        self.networkBlockRules = networkBlockRules
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, language, trigger, appearance, profiles, networkBlockRules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.trigger = try c.decodeIfPresent(TriggerConfig.self, forKey: .trigger) ?? .default
        self.appearance = try c.decodeIfPresent(AppearanceConfig.self, forKey: .appearance) ?? .default
        self.profiles = try c.decodeIfPresent([WheelProfile].self, forKey: .profiles) ?? [.starterGlobalProfile()]
        self.networkBlockRules = try c.decodeIfPresent([NetworkBlockRule].self, forKey: .networkBlockRules) ?? []
    }

    public static func starterDefault() -> WheelConfiguration {
        WheelConfiguration(
            schemaVersion: currentSchemaVersion,
            language: .system,
            trigger: .default,
            appearance: .default,
            profiles: [
                .starterGlobalProfile(),
                .starterBrowserProfile()
            ],
            networkBlockRules: []
        )
    }
}

public enum TriggerKind: String, Codable, CaseIterable, Equatable, Sendable {
    case longPressModifier
    case doubleTapModifier
    case hotkeyCombo
}

public enum TriggerMode: String, Codable, CaseIterable, Equatable, Sendable {
    case holdAndRelease
    case tapAndClick
}

public enum TrackpadTriggerKind: String, Codable, CaseIterable, Equatable, Sendable {
    case forceTouch
    case modifierClick
    case threeFingerTap

    public var displayName: String {
        switch self {
        case .forceTouch: return L10n.t("Force Touch 用力按压触控板（推荐）", "Force Touch Press (Recommended)")
        case .modifierClick: return L10n.t("修饰键 + 触控板点按（零冲突）", "Modifier + Trackpad Click")
        case .threeFingerTap: return L10n.t("三指轻拍触控板（单手盲操）", "Three-Finger Trackpad Tap")
        }
    }
}

public enum MouseTriggerButton: Int, Codable, CaseIterable, Equatable, Sendable {
    case middle = 2
    case sideBack = 3
    case sideForward = 4

    public var displayName: String {
        switch self {
        case .middle: return L10n.t("鼠标中键（滚轮按下）", "Middle Mouse Button (Wheel Click)")
        case .sideBack: return L10n.t("鼠标侧键 1（后退键）", "Mouse Side Button 1 (Back)")
        case .sideForward: return L10n.t("鼠标侧键 2（前进键）", "Mouse Side Button 2 (Forward)")
        }
    }
}

public struct TriggerConfig: Codable, Equatable, Sendable {
    /// Whether keyboard activation is enabled.
    public var enableKeyboardTrigger: Bool
    /// Whether activation uses a single modifier long-press, double-tap modifier, or a key combination.
    public var kind: TriggerKind
    /// Carbon/macOS virtual key code (used when `kind == .hotkeyCombo`, e.g. 49 = Space).
    public var keyCode: UInt16
    /// Raw CGEventFlags mask (default: Command ⌘ = 0x100000).
    public var modifiers: UInt64
    /// Long-press threshold in milliseconds when `kind == .longPressModifier` (default: 500ms = 0.5s).
    public var holdDurationMs: Int

    /// Dedicated Trackpad trigger configuration (independent from Keyboard & Mouse).
    public var enableTrackpadTrigger: Bool
    public var trackpadTriggerKind: TrackpadTriggerKind
    /// Modifier mask when `trackpadTriggerKind == .modifierClick` (default: Option ⌥).
    public var trackpadClickModifiers: UInt64
    /// Optional fixed profile UUID for Trackpad trigger (`nil` = follow frontmost App).
    public var trackpadTriggerProfileID: UUID?

    /// Optional simultaneous zero-delay mouse trigger (middle or side button) alongside keyboard/trackpad trigger.
    public var enableMouseButtonTrigger: Bool
    public var mouseButton: MouseTriggerButton
    /// Optional fixed profile UUID for the mouse trigger (`nil` = follow frontmost App automatically).
    public var mouseTriggerProfileID: UUID?

    public var mode: TriggerMode
    /// Center cancel dead-zone radius (also center App icon hub radius).
    public var deadZoneRadius: Double
    /// Ring 1 outer radius (Ring 1 spans deadZoneRadius+6 ... ring1OuterRadius).
    public var ringRadius: Double
    public var submenuTriggerRadius: Double
    public var hysteresisDegrees: Double
    public var submenuHoverDelayMs: Int
    public var enableHaptics: Bool

    public init(
        enableKeyboardTrigger: Bool = true,
        kind: TriggerKind = .longPressModifier,
        keyCode: UInt16 = 49,
        modifiers: UInt64 = ModifierMask.command,
        holdDurationMs: Int = 500,
        enableTrackpadTrigger: Bool = false,
        trackpadTriggerKind: TrackpadTriggerKind = .forceTouch,
        trackpadClickModifiers: UInt64 = ModifierMask.option,
        trackpadTriggerProfileID: UUID? = nil,
        enableMouseButtonTrigger: Bool = false,
        mouseButton: MouseTriggerButton = .middle,
        mouseTriggerProfileID: UUID? = nil,
        mode: TriggerMode = .holdAndRelease,
        deadZoneRadius: Double = 34.0,
        ringRadius: Double = 110.0,
        submenuTriggerRadius: Double = 116.0,
        hysteresisDegrees: Double = 4.0,
        submenuHoverDelayMs: Int = 120,
        enableHaptics: Bool = true
    ) {
        self.enableKeyboardTrigger = enableKeyboardTrigger
        self.kind = kind
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.holdDurationMs = holdDurationMs
        self.enableTrackpadTrigger = enableTrackpadTrigger
        self.trackpadTriggerKind = trackpadTriggerKind
        self.trackpadClickModifiers = trackpadClickModifiers
        self.trackpadTriggerProfileID = trackpadTriggerProfileID
        self.enableMouseButtonTrigger = enableMouseButtonTrigger
        self.mouseButton = mouseButton
        self.mouseTriggerProfileID = mouseTriggerProfileID
        self.mode = mode
        self.deadZoneRadius = deadZoneRadius
        self.ringRadius = ringRadius
        self.submenuTriggerRadius = submenuTriggerRadius
        self.hysteresisDegrees = hysteresisDegrees
        self.submenuHoverDelayMs = submenuHoverDelayMs
        self.enableHaptics = enableHaptics
    }

    public static let `default` = TriggerConfig()

    public var keyboardSummary: String {
        guard enableKeyboardTrigger else { return "未开启" }
        switch kind {
        case .longPressModifier:
            let mod = ModifierMask.displayString(for: modifiers)
            let secs = String(format: "%.1fs", Double(holdDurationMs) / 1000.0)
            return "长按 \(mod.isEmpty ? "⌘" : mod) \(secs)"
        case .doubleTapModifier:
            let mod = ModifierMask.displayString(for: modifiers)
            return "双击 \(mod.isEmpty ? "⌥" : mod)"
        case .hotkeyCombo:
            return KeyCodeMapper.shortcutDisplay(keyCode: keyCode, modifiers: modifiers)
        }
    }

    public var trackpadSummary: String {
        guard enableTrackpadTrigger else { return "未开启" }
        switch trackpadTriggerKind {
        case .forceTouch:
            return "Force Touch 重压"
        case .modifierClick:
            let mod = ModifierMask.displayString(for: trackpadClickModifiers)
            return "\(mod.isEmpty ? "⌥" : mod) + 点按"
        case .threeFingerTap:
            return "三指轻拍"
        }
    }

    public var mouseSummary: String {
        guard enableMouseButtonTrigger else { return "未开启" }
        return mouseButton.displayName
    }

    public var summaryDescription: String {
        var parts: [String] = []
        if enableKeyboardTrigger { parts.append(keyboardSummary) }
        if enableTrackpadTrigger { parts.append(trackpadSummary) }
        if enableMouseButtonTrigger { parts.append(mouseSummary) }
        return parts.isEmpty ? "未配置呼出方式" : parts.joined(separator: " / ")
    }

    enum CodingKeys: String, CodingKey {
        case enableKeyboardTrigger, kind, keyCode, modifiers, holdDurationMs
        case enableTrackpadTrigger, trackpadTriggerKind, trackpadClickModifiers, trackpadTriggerProfileID
        case enableMouseButtonTrigger, mouseButton, mouseTriggerProfileID, mode
        case deadZoneRadius, ringRadius, submenuTriggerRadius
        case hysteresisDegrees, submenuHoverDelayMs, enableHaptics
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enableKeyboardTrigger = try c.decodeIfPresent(Bool.self, forKey: .enableKeyboardTrigger) ?? true
        self.kind = try c.decodeIfPresent(TriggerKind.self, forKey: .kind) ?? .longPressModifier
        self.keyCode = try c.decodeIfPresent(UInt16.self, forKey: .keyCode) ?? 49
        self.modifiers = try c.decodeIfPresent(UInt64.self, forKey: .modifiers) ?? ModifierMask.command
        self.holdDurationMs = try c.decodeIfPresent(Int.self, forKey: .holdDurationMs) ?? 500
        self.enableTrackpadTrigger = try c.decodeIfPresent(Bool.self, forKey: .enableTrackpadTrigger) ?? false
        self.trackpadTriggerKind = try c.decodeIfPresent(TrackpadTriggerKind.self, forKey: .trackpadTriggerKind) ?? .forceTouch
        self.trackpadClickModifiers = try c.decodeIfPresent(UInt64.self, forKey: .trackpadClickModifiers) ?? ModifierMask.option
        self.trackpadTriggerProfileID = try c.decodeIfPresent(UUID.self, forKey: .trackpadTriggerProfileID)
        self.enableMouseButtonTrigger = try c.decodeIfPresent(Bool.self, forKey: .enableMouseButtonTrigger) ?? false
        self.mouseButton = try c.decodeIfPresent(MouseTriggerButton.self, forKey: .mouseButton) ?? .middle
        self.mouseTriggerProfileID = try c.decodeIfPresent(UUID.self, forKey: .mouseTriggerProfileID)
        self.mode = try c.decodeIfPresent(TriggerMode.self, forKey: .mode) ?? .holdAndRelease
        self.deadZoneRadius = try c.decodeIfPresent(Double.self, forKey: .deadZoneRadius) ?? 34.0
        self.ringRadius = try c.decodeIfPresent(Double.self, forKey: .ringRadius) ?? 110.0
        self.submenuTriggerRadius = try c.decodeIfPresent(Double.self, forKey: .submenuTriggerRadius) ?? 116.0
        self.hysteresisDegrees = try c.decodeIfPresent(Double.self, forKey: .hysteresisDegrees) ?? 4.0
        self.submenuHoverDelayMs = try c.decodeIfPresent(Int.self, forKey: .submenuHoverDelayMs) ?? 120
        self.enableHaptics = try c.decodeIfPresent(Bool.self, forKey: .enableHaptics) ?? true
    }
}

/// Platform-independent modifier bitmask aligned with CGEventFlags raw values.
public enum ModifierMask {
    public static let shift: UInt64   = 0x0002_0000
    public static let control: UInt64 = 0x0004_0000
    public static let option: UInt64  = 0x0008_0000
    public static let command: UInt64 = 0x0010_0000
    public static let allRelevant: UInt64 = shift | control | option | command

    public static func displayString(for mask: UInt64) -> String {
        var result = ""
        if mask & control != 0 { result += "⌃" }
        if mask & option != 0 { result += "⌥" }
        if mask & shift != 0 { result += "⇧" }
        if mask & command != 0 { result += "⌘" }
        return result
    }
}

public enum GlassStyleOption: String, Codable, CaseIterable, Equatable, Sendable {
    case regular
    case clear
}

/// Three-tier bottom clarity presets balancing crystal-clear Liquid Glass refraction with text legibility.
public enum GlassClarityPreset: String, Codable, CaseIterable, Equatable, Sendable {
    case ultraClear
    case balanced
    case focused

    public var displayName: String {
        switch self {
        case .ultraClear: return L10n.t("极致清透", "Ultra Clear")
        case .balanced:   return L10n.t("平衡推荐", "Balanced")
        case .focused:    return L10n.t("专注深色", "Focused")
        }
    }

    public var subtitle: String {
        switch self {
        case .ultraClear: return L10n.t("底部 6% 通透折射，搭配暗色/风景壁纸效果最惊艳", "6% crystal-clear bottom refraction (best on dark/scenic wallpapers)")
        case .balanced:   return L10n.t("底部 18% 底染（默认），兼顾白底网页可读性与通透玻璃感", "18% bottom tint (default) — crisp over light apps while staying airy")
        case .focused:    return L10n.t("底部 46% 沉稳衬底，长时间高强度编辑更低干扰", "46% deep tint for distraction-free long editing sessions")
        }
    }

    public var windowFloorOpacity: Double {
        switch self {
        case .ultraClear: return 0.06
        case .balanced:   return 0.18
        case .focused:    return 0.46
        }
    }

    public var wheelFloorOpacity: Double {
        switch self {
        case .ultraClear: return 0.14
        case .balanced:   return 0.24
        case .focused:    return 0.44
        }
    }

    public var anchorFraction: Double {
        switch self {
        case .ultraClear: return 0.24
        case .balanced:   return 0.30
        case .focused:    return 0.36
        }
    }

    public var featherFraction: Double {
        switch self {
        case .ultraClear: return 0.58
        case .balanced:   return 0.56
        case .focused:    return 0.54
        }
    }

    public var steepness: Double {
        switch self {
        case .ultraClear: return 1.80
        case .balanced:   return 1.65
        case .focused:    return 1.40
        }
    }
}

public struct AppearanceConfig: Codable, Equatable, Sendable {
    public static let defaultGradientTopHex = "#040B1D"
    public static let defaultGradientBottomHex = "#1D58BE"

    public var glassStyle: GlassStyleOption
    public var glassClarity: GlassClarityPreset
    public var gradientTopHex: String
    public var gradientBottomHex: String
    public var accentTintHex: String?
    public var showDirectionalBeam: Bool
    public var showSliceLabels: Bool

    public init(
        glassStyle: GlassStyleOption = .regular,
        glassClarity: GlassClarityPreset = .balanced,
        gradientTopHex: String = AppearanceConfig.defaultGradientTopHex,
        gradientBottomHex: String = AppearanceConfig.defaultGradientBottomHex,
        accentTintHex: String? = nil,
        showDirectionalBeam: Bool = true,
        showSliceLabels: Bool = true
    ) {
        self.glassStyle = glassStyle
        self.glassClarity = glassClarity
        self.gradientTopHex = gradientTopHex
        self.gradientBottomHex = gradientBottomHex
        self.accentTintHex = accentTintHex
        self.showDirectionalBeam = showDirectionalBeam
        self.showSliceLabels = showSliceLabels
    }

    enum CodingKeys: String, CodingKey {
        case glassStyle, glassClarity, gradientTopHex, gradientBottomHex
        case accentTintHex, showDirectionalBeam, showSliceLabels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.glassStyle = try c.decodeIfPresent(GlassStyleOption.self, forKey: .glassStyle) ?? .regular
        self.glassClarity = try c.decodeIfPresent(GlassClarityPreset.self, forKey: .glassClarity) ?? .balanced
        self.gradientTopHex = try c.decodeIfPresent(String.self, forKey: .gradientTopHex) ?? Self.defaultGradientTopHex
        self.gradientBottomHex = try c.decodeIfPresent(String.self, forKey: .gradientBottomHex) ?? Self.defaultGradientBottomHex
        self.accentTintHex = try c.decodeIfPresent(String.self, forKey: .accentTintHex)
        self.showDirectionalBeam = try c.decodeIfPresent(Bool.self, forKey: .showDirectionalBeam) ?? true
        self.showSliceLabels = try c.decodeIfPresent(Bool.self, forKey: .showSliceLabels) ?? true
    }

    public static let `default` = AppearanceConfig()
}

public struct WheelProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var isGlobalDefault: Bool
    public var targetBundleIDs: [String]
    public var items: [WheelItem]

    public init(
        id: UUID = UUID(),
        name: String,
        isGlobalDefault: Bool = false,
        targetBundleIDs: [String] = [],
        items: [WheelItem]
    ) {
        self.id = id
        self.name = name
        self.isGlobalDefault = isGlobalDefault
        self.targetBundleIDs = targetBundleIDs
        self.items = items
    }

    public static func starterGlobalProfile() -> WheelProfile {
        WheelProfile(
            name: "全局轮盘",
            isGlobalDefault: true,
            targetBundleIDs: [],
            items: [
                WheelItem(
                    title: "设计工具",
                    icon: .sfSymbol("paintbrush.fill"),
                    tintHex: "#38BDF8",
                    action: .submenu(items: [
                        WheelItem(
                            title: "取色 #HEX",
                            icon: .sfSymbol("eyedropper"),
                            action: .systemAction(.colorSamplerHex)
                        ),
                        WheelItem(
                            title: "区域截图",
                            icon: .sfSymbol("camera.viewfinder"),
                            action: .systemAction(.screenshotToClipboard)
                        ),
                        WheelItem(
                            title: "窗口分屏",
                            icon: .sfSymbol("rectangle.split.2x1"),
                            action: .submenu(items: [
                                WheelItem(title: "左半屏", icon: .sfSymbol("rectangle.lefthalf.filled"), action: .windowAction(.leftHalf)),
                                WheelItem(title: "右半屏", icon: .sfSymbol("rectangle.righthalf.filled"), action: .windowAction(.rightHalf)),
                                WheelItem(title: "铺满", icon: .sfSymbol("arrow.up.left.and.arrow.down.right"), action: .windowAction(.maximize))
                            ])
                        ),
                        WheelItem(
                            title: "深浅切换",
                            icon: .sfSymbol("circle.lefthalf.filled"),
                            action: .systemAction(.toggleAppearance)
                        )
                    ])
                ),
                WheelItem(
                    title: "最近复制",
                    icon: .sfSymbol("doc.on.clipboard"),
                    tintHex: "#60A5FA",
                    action: .clipboardHistoryGroup(limit: 6)
                ),
                WheelItem(
                    title: "最近下载",
                    icon: .sfSymbol("folder.fill"),
                    tintHex: "#34D399",
                    action: .recentFilesGroup(folderPath: "~/Downloads", limit: 6)
                ),
                WheelItem(
                    title: "文本工具",
                    icon: .sfSymbol("text.alignleft"),
                    tintHex: "#A78BFA",
                    action: .submenu(items: [
                        WheelItem(
                            title: "PDF 清洗",
                            icon: .sfSymbol("sparkles"),
                            action: .transformClipboard(rule: .cleanPDFLineBreaks, autoPaste: true)
                        ),
                        WheelItem(
                            title: "折叠空格",
                            icon: .sfSymbol("arrow.left.and.right.text.vertical"),
                            action: .transformClipboard(rule: .collapseWhitespace, autoPaste: true)
                        ),
                        WheelItem(
                            title: "规范标点",
                            icon: .sfSymbol("character.book.closed"),
                            action: .transformClipboard(rule: .normalizePunctuation, autoPaste: true)
                        ),
                        WheelItem(
                            title: "引用格式",
                            icon: .sfSymbol("quote.opening"),
                            action: .transformClipboard(rule: .markdownQuote, autoPaste: true)
                        )
                    ])
                ),
                WheelItem(
                    title: "搜索选中",
                    icon: .sfSymbol("magnifyingglass"),
                    tintHex: "#F59E0B",
                    action: .openURL(template: "https://www.google.com/search?q={selection}")
                ),
                WheelItem(
                    title: "终端",
                    icon: .appBundle("com.apple.Terminal"),
                    tintHex: "#FB7185",
                    action: .launchOrToggleApp(bundleID: "com.apple.Terminal", appPath: "/System/Applications/Utilities/Terminal.app")
                )
            ]
        )
    }

    public static func starterBrowserProfile() -> WheelProfile {
        WheelProfile(
            name: "浏览器专属",
            isGlobalDefault: false,
            targetBundleIDs: ["com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser"],
            items: [
                WheelItem(
                    title: "新建标签",
                    icon: .sfSymbol("plus.square"),
                    action: .hotkey(keyCode: 17, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "关闭标签",
                    icon: .sfSymbol("xmark.square"),
                    action: .hotkey(keyCode: 13, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "恢复关闭",
                    icon: .sfSymbol("arrow.uturn.backward"),
                    action: .hotkey(keyCode: 17, modifiers: ModifierMask.command | ModifierMask.shift)
                ),
                WheelItem(
                    title: "地址栏",
                    icon: .sfSymbol("link"),
                    action: .hotkey(keyCode: 37, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "搜索选中",
                    icon: .sfSymbol("magnifyingglass"),
                    action: .openURL(template: "https://www.google.com/search?q={selection}")
                ),
                WheelItem(
                    title: "刷新页面",
                    icon: .sfSymbol("arrow.clockwise"),
                    action: .hotkey(keyCode: 15, modifiers: ModifierMask.command)
                )
            ]
        )
    }
}

public struct WheelItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var icon: IconSource
    public var tintHex: String?
    public var action: ActionPayload

    public init(
        id: UUID = UUID(),
        title: String,
        icon: IconSource = .sfSymbol("sparkle"),
        tintHex: String? = nil,
        action: ActionPayload
    ) {
        self.id = id
        self.title = title
        self.icon = icon
        self.tintHex = tintHex
        self.action = action
    }

    public var isSubmenu: Bool {
        switch action {
        case .submenu, .recentFilesGroup, .clipboardHistoryGroup:
            return true
        default:
            return false
        }
    }

    public var isStaticSubmenu: Bool {
        if case .submenu = action { return true }
        return false
    }
}

public enum IconSource: Codable, Equatable, Sendable {
    case sfSymbol(String)
    case emoji(String)
    case svgCode(String)
    case appBundle(String)
    case customImage(String)
}

public enum TextTransformRule: String, Codable, CaseIterable, Equatable, Sendable {
    case cleanPDFLineBreaks
    case collapseWhitespace
    case normalizePunctuation
    case plainTextTrim
    case markdownQuote

    public var displayName: String {
        switch self {
        case .cleanPDFLineBreaks: return L10n.t("清理 PDF 多余换行与空格", "Clean PDF Line Breaks & Spaces")
        case .collapseWhitespace: return L10n.t("折叠多余空白", "Collapse Extra Whitespace")
        case .normalizePunctuation: return L10n.t("规范中英文标点与间距", "Normalize CJK/Latin Spacing & Punctuation")
        case .plainTextTrim: return L10n.t("去除首尾空白转纯文本", "Trim Whitespace as Plain Text")
        case .markdownQuote: return L10n.t("格式化为 Markdown 引用", "Format as Markdown Blockquote")
        }
    }
}

public enum WindowActionKind: String, Codable, CaseIterable, Equatable, Sendable {
    case leftHalf
    case rightHalf
    case maximize
    case center80
    case nextDisplay

    public var displayName: String {
        switch self {
        case .leftHalf: return L10n.t("窗口靠左半屏", "Snap Window Left Half")
        case .rightHalf: return L10n.t("窗口靠右半屏", "Snap Window Right Half")
        case .maximize: return L10n.t("窗口铺满当前屏幕", "Maximize Window")
        case .center80: return L10n.t("窗口居中 (80%)", "Center Window (80%)")
        case .nextDisplay: return L10n.t("移动到下一显示器", "Move to Next Display")
        }
    }
}

public enum SystemActionKind: String, Codable, CaseIterable, Equatable, Sendable {
    case colorSamplerHex
    case screenshotToClipboard
    case screenshotToDesktop
    case toggleAppearance
    case toggleMute

    public var displayName: String {
        switch self {
        case .colorSamplerHex: return L10n.t("屏幕放大镜取色 (复制 #HEX)", "Screen Color Sampler (Copy #HEX)")
        case .screenshotToClipboard: return L10n.t("区域截图到剪贴板", "Area Screenshot to Clipboard")
        case .screenshotToDesktop: return L10n.t("区域截图保存到桌面", "Area Screenshot to Desktop")
        case .toggleAppearance: return L10n.t("切换系统深色/浅色外观", "Toggle Dark / Light Mode")
        case .toggleMute: return L10n.t("一键静音 / 取消静音", "Toggle System Mute")
        }
    }
}

public struct MacroStep: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var delayAfterMs: Int
    public var action: ActionPayload

    public init(
        id: UUID = UUID(),
        title: String,
        delayAfterMs: Int = 120,
        action: ActionPayload
    ) {
        self.id = id
        self.title = title
        self.delayAfterMs = delayAfterMs
        self.action = action
    }
}

public enum ImageOutputFormat: String, Codable, CaseIterable, Equatable, Sendable {
    case jpeg = "jpg"
    case png = "png"
    case webp = "webp"
    case heic = "heic"

    public var displayName: String {
        switch self {
        case .jpeg: return L10n.t("JPG（体积小通用）", "JPG (Compact & Universal)")
        case .png: return L10n.t("PNG（无损透明）", "PNG (Lossless Alpha)")
        case .webp: return L10n.t("WebP（网页高压缩）", "WebP (Web Optimized)")
        case .heic: return L10n.t("HEIC（苹果高效率）", "HEIC (High Efficiency)")
        }
    }
}

/// Customizable Chinese university / official document Word (.docx) formatting specification.
public struct DocxFormatSpec: Codable, Equatable, Sendable {
    public var presetName: String
    public var titleFont: String
    public var titleSizePt: Double
    public var heading1Font: String
    public var heading1SizePt: Double
    public var heading2Font: String
    public var heading2SizePt: Double
    public var bodyFont: String
    public var bodySizePt: Double
    public var lineSpacingPt: Double
    public var firstLineIndentChars: Int
    public var marginTopCm: Double
    public var marginBottomCm: Double
    public var marginLeftCm: Double
    public var marginRightCm: Double
    public var removeBlankLines: Bool

    public init(
        presetName: String = "高校公文/申报书标准（三号仿宋·28磅）",
        titleFont: String = "黑体",
        titleSizePt: Double = 22.0,
        heading1Font: String = "黑体",
        heading1SizePt: Double = 16.0,
        heading2Font: String = "楷体",
        heading2SizePt: Double = 16.0,
        bodyFont: String = "仿宋",
        bodySizePt: Double = 16.0,
        lineSpacingPt: Double = 28.0,
        firstLineIndentChars: Int = 2,
        marginTopCm: Double = 3.7,
        marginBottomCm: Double = 3.5,
        marginLeftCm: Double = 2.8,
        marginRightCm: Double = 2.6,
        removeBlankLines: Bool = true
    ) {
        self.presetName = presetName
        self.titleFont = titleFont
        self.titleSizePt = titleSizePt
        self.heading1Font = heading1Font
        self.heading1SizePt = heading1SizePt
        self.heading2Font = heading2Font
        self.heading2SizePt = heading2SizePt
        self.bodyFont = bodyFont
        self.bodySizePt = bodySizePt
        self.lineSpacingPt = lineSpacingPt
        self.firstLineIndentChars = firstLineIndentChars
        self.marginTopCm = marginTopCm
        self.marginBottomCm = marginBottomCm
        self.marginLeftCm = marginLeftCm
        self.marginRightCm = marginRightCm
        self.removeBlankLines = removeBlankLines
    }

    /// GB/T 9704 Official Document / University Grant Application Standard.
    public static let universityOfficialDoc = DocxFormatSpec()

    /// University Thesis / Academic Report Standard (Songti 12pt Xiaosi, 22pt line spacing, standard 2.54cm margins).
    public static let universityAcademicPaper = DocxFormatSpec(
        presetName: "高校论文/报告标准（小四宋体·22磅）",
        titleFont: "黑体",
        titleSizePt: 18.0,
        heading1Font: "黑体",
        heading1SizePt: 15.0,
        heading2Font: "黑体",
        heading2SizePt: 14.0,
        bodyFont: "宋体",
        bodySizePt: 12.0,
        lineSpacingPt: 22.0,
        firstLineIndentChars: 2,
        marginTopCm: 2.54,
        marginBottomCm: 2.54,
        marginLeftCm: 3.17,
        marginRightCm: 3.17,
        removeBlankLines: true
    )
}

public enum OfficeActionKind: Codable, Equatable, Sendable {
    case convertImages(format: ImageOutputFormat, maxWidth: Int?)
    case batchUnzip
    case compressToZip
    case wordToPDF
    case formatDocx(DocxFormatSpec)
    case mergePDFsAndImages
    case compressPDF(quality: Double)
    case screenshotOCR(cleanLineBreaks: Bool)
    case batchPrefixDate
    case archiveToDatedFolder
    case copySelectedPaths

    public var displayName: String {
        switch self {
        case .convertImages(let fmt, let maxW):
            if let maxW { return L10n.t("图片转 \(fmt.rawValue.uppercased()) (宽≤\(maxW))", "Convert Images to \(fmt.rawValue.uppercased()) (w≤\(maxW))") }
            return L10n.t("图片批量转 \(fmt.rawValue.uppercased())", "Batch Convert Images to \(fmt.rawValue.uppercased())")
        case .batchUnzip: return L10n.t("批量解压到独立目录", "Batch Unzip into Subfolders")
        case .compressToZip: return L10n.t("打包选中文件为 ZIP", "Compress Selection to ZIP")
        case .wordToPDF: return L10n.t("Word 文档导出 PDF", "Export Word to PDF")
        case .formatDocx(let spec): return L10n.t("Word 自动排版（\(spec.bodyFont)）", "Auto-Format Word (\(spec.bodyFont))")
        case .mergePDFsAndImages: return L10n.t("多图 / PDF 一键合订", "Merge Images / PDFs")
        case .compressPDF: return L10n.t("PDF 轻量瘦身压缩", "Compress PDF Size")
        case .screenshotOCR: return L10n.t("离线截图 OCR 识字", "Offline Screenshot OCR")
        case .batchPrefixDate: return L10n.t("批量添加日期前缀", "Batch Prefix Date to Filenames")
        case .archiveToDatedFolder: return L10n.t("一键归档到今日文件夹", "Archive into Today's Folder")
        case .copySelectedPaths: return L10n.t("复制选中文件路径清单", "Copy Selected File Paths")
        }
    }
}

/// Built-in PrismWheel plugin commands bridged to the ShiYing (拾影 v1.7.4+) Chrome extension
/// via the single `⌃⇧Y` (`MacCtrl+Shift+Y`) offscreen command bus.
public enum ShiYingActionKind: String, Codable, Equatable, Sendable, CaseIterable {
    case saveToSheying = "SAVE_TO_SHEYING"
    case saveArticleWithImages = "SAVE_ARTICLE_WITH_IMAGES"
    case collectImages = "COLLECT_IMAGES"
    case capturePagePDF = "CAPTURE_PDF"
    case captureArea = "CAPTURE_AREA"
    case captureVisible = "CAPTURE_VISIBLE"
    case captureFullPage = "CAPTURE_FULL"
    case saveBookmark = "BOOKMARK"
    case openExtensionPopup = "OPEN_POPUP"

    public var displayName: String {
        switch self {
        case .saveToSheying: return L10n.t("保存到捨影（公众号 / 飞书卡片）", "Save to Sheying (Article / Feishu Card)")
        case .saveArticleWithImages: return L10n.t("一键收藏当前图文（公众号 / 小红书 → Eagle）", "Save Article & Images (→ Eagle)")
        case .collectImages: return L10n.t("批量保存图片（预览与筛选）", "Batch Collect Images")
        case .capturePagePDF: return L10n.t("整页图文 PDF（文字可选 → Eagle）", "Full-Page Selectable PDF (→ Eagle)")
        case .captureArea: return L10n.t("区域截图（→ Eagle）", "Area Screenshot (→ Eagle)")
        case .captureVisible: return L10n.t("可视区域截图（→ Eagle）", "Visible Area Capture (→ Eagle)")
        case .captureFullPage: return L10n.t("整页长截图（→ Eagle）", "Full-Page Screenshot (→ Eagle)")
        case .saveBookmark: return L10n.t("保存网页链接（网址与预览 → Eagle）", "Save Web Bookmark (→ Eagle)")
        case .openExtensionPopup: return L10n.t("打开拾影面板（视频识别与队列）", "Open ShiYing Panel (Video & Queue)")
        }
    }

    public var shortBadge: String {
        switch self {
        case .saveToSheying: return L10n.t("存捨影", "Sheying")
        case .saveArticleWithImages: return L10n.t("收图文", "Article")
        case .collectImages: return L10n.t("批量图", "Images")
        case .capturePagePDF: return L10n.t("图文PDF", "PDF")
        case .captureArea: return L10n.t("区域图", "Area")
        case .captureVisible: return L10n.t("可视屏", "Visible")
        case .captureFullPage: return L10n.t("整页图", "Full")
        case .saveBookmark: return L10n.t("存链接", "Link")
        case .openExtensionPopup: return L10n.t("拾影面板", "Panel")
        }
    }

    public var symbolName: String {
        switch self {
        case .saveToSheying: return "doc.richtext.fill"
        case .saveArticleWithImages: return "photo.stack.fill"
        case .collectImages: return "square.grid.2x2.fill"
        case .capturePagePDF: return "doc.text.viewfinder"
        case .captureArea: return "viewfinder"
        case .captureVisible: return "macwindow"
        case .captureFullPage: return "scroll.fill"
        case .saveBookmark: return "link.circle.fill"
        case .openExtensionPopup: return "play.rectangle.fill"
        }
    }
}

public enum ActionPayload: Codable, Equatable, Sendable {
    case hotkey(keyCode: UInt16, modifiers: UInt64)
    case launchOrToggleApp(bundleID: String, appPath: String?)
    case openPath(path: String, withAppBundleID: String?)
    case openURL(template: String)
    case pasteSnippet(text: String, restoreClipboard: Bool)
    case transformClipboard(rule: TextTransformRule, autoPaste: Bool)
    case windowAction(WindowActionKind)
    case systemAction(SystemActionKind)
    case officeAction(OfficeActionKind)
    case shiyingAction(ShiYingActionKind)
    case networkAction(NetworkActionKind)
    case runAppleShortcut(name: String, passSelection: Bool)
    case runShellCommand(command: String)
    case appMenuCommand(menuPath: String)
    case macro(steps: [MacroStep])
    case recentFilesGroup(folderPath: String, limit: Int)
    case clipboardHistoryGroup(limit: Int)
    case submenu(items: [WheelItem])

    public var kindLabel: String {
        switch self {
        case .hotkey: return L10n.t("模拟快捷键", "Keyboard Shortcut")
        case .launchOrToggleApp: return L10n.t("启动/切换应用", "Launch / Switch App")
        case .openPath: return L10n.t("打开文件/文件夹", "Open File / Folder")
        case .openURL: return L10n.t("打开网址", "Open URL")
        case .pasteSnippet: return L10n.t("插入文本片段", "Paste Text Snippet")
        case .transformClipboard: return L10n.t("剪贴板文本清洗", "Clean Clipboard Text")
        case .windowAction: return L10n.t("窗口快速分屏", "Window Tiling")
        case .systemAction: return L10n.t("系统效率工具", "System Utility")
        case .officeAction: return L10n.t("办公文档自动化", "Office & Document Automation")
        case .shiyingAction: return L10n.t("拾影 · 网页采集插件", "ShiYing Web Collector Plugin")
        case .networkAction: return L10n.t("应用断网管控", "App Network Blocker")
        case .runAppleShortcut: return L10n.t("运行 Apple 快捷指令", "Run Apple Shortcut")
        case .runShellCommand: return L10n.t("运行 Shell 命令", "Run Shell Command")
        case .appMenuCommand: return L10n.t("直达 App 菜单命令", "App Menu Command")
        case .macro: return L10n.t("多步工作区连招 (Macro)", "Multi-Step Macro")
        case .recentFilesGroup: return L10n.t("动态分组：最近文件", "Dynamic Group: Recent Files")
        case .clipboardHistoryGroup: return L10n.t("动态分组：最近复制", "Dynamic Group: Clipboard History")
        case .submenu: return L10n.t("多级分组弧带", "Nested Submenu Arc")
        }
    }
}
