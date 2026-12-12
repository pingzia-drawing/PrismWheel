import Foundation

public struct WheelConfiguration: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int
    public var trigger: TriggerConfig
    public var appearance: AppearanceConfig
    public var profiles: [WheelProfile]

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        trigger: TriggerConfig = .default,
        appearance: AppearanceConfig = .default,
        profiles: [WheelProfile] = [.starterGlobalProfile()]
    ) {
        self.schemaVersion = schemaVersion
        self.trigger = trigger
        self.appearance = appearance
        self.profiles = profiles
    }

    public static func starterDefault() -> WheelConfiguration {
        WheelConfiguration(
            schemaVersion: currentSchemaVersion,
            trigger: .default,
            appearance: .default,
            profiles: [
                .starterGlobalProfile(),
                .starterBrowserProfile()
            ]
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
        case .forceTouch: return "Force Touch 用力按压触控板（推荐）"
        case .modifierClick: return "修饰键 + 触控板点按（零冲突）"
        case .threeFingerTap: return "三指轻拍触控板（单手盲操）"
        }
    }
}

public enum MouseTriggerButton: Int, Codable, CaseIterable, Equatable, Sendable {
    case middle = 2
    case sideBack = 3
    case sideForward = 4

    public var displayName: String {
        switch self {
        case .middle: return "鼠标中键（滚轮按下）"
        case .sideBack: return "鼠标侧键 1（后退键）"
        case .sideForward: return "鼠标侧键 2（前进键）"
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

public struct AppearanceConfig: Codable, Equatable, Sendable {
    public var glassStyle: GlassStyleOption
    public var accentTintHex: String?
    public var showDirectionalBeam: Bool
    public var showSliceLabels: Bool

    public init(
        glassStyle: GlassStyleOption = .regular,
        accentTintHex: String? = nil,
        showDirectionalBeam: Bool = true,
        showSliceLabels: Bool = true
    ) {
        self.glassStyle = glassStyle
        self.accentTintHex = accentTintHex
        self.showDirectionalBeam = showDirectionalBeam
        self.showSliceLabels = showSliceLabels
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
        case .cleanPDFLineBreaks: return "清理 PDF 多余换行与空格"
        case .collapseWhitespace: return "折叠多余空白"
        case .normalizePunctuation: return "规范中英文标点与间距"
        case .plainTextTrim: return "去除首尾空白转纯文本"
        case .markdownQuote: return "格式化为 Markdown 引用"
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
        case .leftHalf: return "窗口靠左半屏"
        case .rightHalf: return "窗口靠右半屏"
        case .maximize: return "窗口铺满当前屏幕"
        case .center80: return "窗口居中 (80%)"
        case .nextDisplay: return "移动到下一显示器"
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
        case .colorSamplerHex: return "屏幕放大镜取色 (复制 #HEX)"
        case .screenshotToClipboard: return "区域截图到剪贴板"
        case .screenshotToDesktop: return "区域截图保存到桌面"
        case .toggleAppearance: return "切换系统深色/浅色外观"
        case .toggleMute: return "一键静音 / 取消静音"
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
        case .jpeg: return "JPG（体积小通用）"
        case .png: return "PNG（无损透明）"
        case .webp: return "WebP（网页高压缩）"
        case .heic: return "HEIC（苹果高效率）"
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
            if let maxW { return "图片转 \(fmt.rawValue.uppercased()) (宽≤\(maxW))" }
            return "图片批量转 \(fmt.rawValue.uppercased())"
        case .batchUnzip: return "批量解压到独立目录"
        case .compressToZip: return "打包选中文件为 ZIP"
        case .wordToPDF: return "Word 文档导出 PDF"
        case .formatDocx(let spec): return "Word 自动排版（\(spec.bodyFont)）"
        case .mergePDFsAndImages: return "多图 / PDF 一键合订"
        case .compressPDF: return "PDF 轻量瘦身压缩"
        case .screenshotOCR: return "离线截图 OCR 识字"
        case .batchPrefixDate: return "批量添加日期前缀"
        case .archiveToDatedFolder: return "一键归档到今日文件夹"
        case .copySelectedPaths: return "复制选中文件路径清单"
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
        case .saveToSheying: return "保存到捨影（公众号 / 飞书卡片）"
        case .saveArticleWithImages: return "一键收藏当前图文（公众号 / 小红书 → Eagle）"
        case .collectImages: return "批量保存图片（预览与筛选）"
        case .capturePagePDF: return "整页图文 PDF（文字可选 → Eagle）"
        case .captureArea: return "区域截图（→ Eagle）"
        case .captureVisible: return "可视区域截图（→ Eagle）"
        case .captureFullPage: return "整页长截图（→ Eagle）"
        case .saveBookmark: return "保存网页链接（网址与预览 → Eagle）"
        case .openExtensionPopup: return "打开拾影面板（视频识别与队列）"
        }
    }

    public var shortBadge: String {
        switch self {
        case .saveToSheying: return "存捨影"
        case .saveArticleWithImages: return "收图文"
        case .collectImages: return "批量图"
        case .capturePagePDF: return "图文PDF"
        case .captureArea: return "区域图"
        case .captureVisible: return "可视屏"
        case .captureFullPage: return "整页图"
        case .saveBookmark: return "存链接"
        case .openExtensionPopup: return "拾影面板"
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
    case runAppleShortcut(name: String, passSelection: Bool)
    case runShellCommand(command: String)
    case appMenuCommand(menuPath: String)
    case macro(steps: [MacroStep])
    case recentFilesGroup(folderPath: String, limit: Int)
    case clipboardHistoryGroup(limit: Int)
    case submenu(items: [WheelItem])

    public var kindLabel: String {
        switch self {
        case .hotkey: return "模拟快捷键"
        case .launchOrToggleApp: return "启动/切换应用"
        case .openPath: return "打开文件/文件夹"
        case .openURL: return "打开网址"
        case .pasteSnippet: return "插入文本片段"
        case .transformClipboard: return "剪贴板文本清洗"
        case .windowAction: return "窗口快速分屏"
        case .systemAction: return "系统效率工具"
        case .officeAction: return "办公文档自动化"
        case .shiyingAction: return "拾影 · 网页采集插件"
        case .runAppleShortcut: return "运行 Apple 快捷指令"
        case .runShellCommand: return "运行 Shell 命令"
        case .appMenuCommand: return "直达 App 菜单命令"
        case .macro: return "多步工作区连招 (Macro)"
        case .recentFilesGroup: return "动态分组：最近文件"
        case .clipboardHistoryGroup: return "动态分组：最近复制"
        case .submenu: return "多级分组弧带"
        }
    }
}
