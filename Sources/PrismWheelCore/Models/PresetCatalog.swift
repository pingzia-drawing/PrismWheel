import Foundation

/// Curated role-based & inspiration radial menu presets (pure data, non-destructive import).
public enum PresetCatalog {
    public struct Entry: Identifiable, Sendable {
        public let id: String
        public let menuTitle: String
        public let subtitle: String
        public let buildProfile: @Sendable () -> WheelProfile
    }

    public static let allPresets: [Entry] = [
        Entry(
            id: "shiying-chrome-collector",
            menuTitle: "🧲 谷歌浏览器 · 拾影全能盘（1级浏览 + 2/3级拾影采集）",
            subtitle: "第1级常用浏览器操作，划入「拾影采集」展开第2/3级保存到捨影、一键收图文、批量存图、PDF与截图",
            buildProfile: { shiyingChromeCollectorPreset() }
        ),
        Entry(
            id: "office-academic-pro",
            menuTitle: "💼 办公与文档效率盘（转图 / 解压 / Word排PDF / OCR）",
            subtitle: "图片格式转换、批量解压归档、学校规范自动排版、PDF 合订压缩与离线 OCR",
            buildProfile: { officeAndAcademicPreset() }
        ),
        Entry(
            id: "designer-inspiration-web",
            menuTitle: "🧭 设计师灵感网址盘（小红书 / 站酷 / Behance）",
            subtitle: "一键直达高频设计灵感网站与搜图",
            buildProfile: { designerWebInspirationPreset() }
        ),
        Entry(
            id: "designer-pro",
            menuTitle: "🎨 设计师预设（Affinity / Figma / PS）",
            subtitle: "绘图工具弧带、取色 #HEX、编组与导出",
            buildProfile: { designerProPreset() }
        ),
        Entry(
            id: "antigravity-pro",
            menuTitle: "🤖 Antigravity 专属效率盘",
            subtitle: "斜杠指令弧带、高频提词套路、截屏发图与对照分屏",
            buildProfile: { antigravityPreset() }
        ),
        Entry(
            id: "chatgpt-pro",
            menuTitle: "💬 ChatGPT 专属效率盘",
            subtitle: "随行浮窗 ⌥Space、翻译润色弧带与截屏提问",
            buildProfile: { chatGPTPreset() }
        ),
        Entry(
            id: "video-editor",
            menuTitle: "🎬 剪辑师预设（FCP / 达芬奇 / PR / 剪映）",
            subtitle: "刀片切割、JKL 回放、打标记与导出",
            buildProfile: { videoEditorPreset() }
        ),
        Entry(
            id: "developer",
            menuTitle: "💻 开发者效率预设（VS Code / Cursor / Xcode）",
            subtitle: "命令面板、全局搜索、窗口分屏与剪贴板历史",
            buildProfile: { developerPreset() }
        ),
        Entry(
            id: "browser-research",
            menuTitle: "🌐 浏览器调研预设（Safari / Chrome / Arc）",
            subtitle: "标签管理、刷新与选中词搜索",
            buildProfile: { WheelProfile.starterBrowserProfile() }
        )
    ]

    /// Reusable Level-2 + Level-3 ShiYing (拾影) concentric submenu item that can sit cleanly inside any Chrome/Browser wheel.
    public static func shiyingSubmenuItem() -> WheelItem {
        WheelItem(
            title: "拾影采集",
            icon: .sfSymbol("tray.and.arrow.down.fill"),
            tintHex: "#10B981",
            action: .submenu(items: [
                WheelItem(
                    title: "保存到捨影",
                    icon: .sfSymbol("doc.richtext.fill"),
                    tintHex: "#10B981",
                    action: .shiyingAction(.saveToSheying)
                ),
                WheelItem(
                    title: "一键收图文",
                    icon: .sfSymbol("photo.stack.fill"),
                    tintHex: "#1D6BF3",
                    action: .shiyingAction(.saveArticleWithImages)
                ),
                WheelItem(
                    title: "批量存图",
                    icon: .sfSymbol("square.grid.2x2.fill"),
                    tintHex: "#6B4CE6",
                    action: .shiyingAction(.collectImages)
                ),
                WheelItem(
                    title: "截图与PDF",
                    icon: .sfSymbol("viewfinder"),
                    tintHex: "#007AFF",
                    action: .submenu(items: [
                        WheelItem(title: "整页图文 PDF", icon: .sfSymbol("doc.text.viewfinder"), tintHex: "#FF3B30", action: .shiyingAction(.capturePagePDF)),
                        WheelItem(title: "区域截图", icon: .sfSymbol("viewfinder"), tintHex: "#007AFF", action: .shiyingAction(.captureArea)),
                        WheelItem(title: "可视区域", icon: .sfSymbol("macwindow"), tintHex: "#34C759", action: .shiyingAction(.captureVisible)),
                        WheelItem(title: "整页长截图", icon: .sfSymbol("scroll.fill"), tintHex: "#AF52DE", action: .shiyingAction(.captureFullPage))
                    ])
                ),
                WheelItem(
                    title: "链接与视频",
                    icon: .sfSymbol("link.circle.fill"),
                    tintHex: "#F59E0B",
                    action: .submenu(items: [
                        WheelItem(title: "存网页链接", icon: .sfSymbol("link.circle.fill"), tintHex: "#F59E0B", action: .shiyingAction(.saveBookmark)),
                        WheelItem(title: "视频与队列", icon: .sfSymbol("play.rectangle.fill"), tintHex: "#E11D48", action: .shiyingAction(.openExtensionPopup))
                    ])
                )
            ])
        )
    }

    /// Chrome All-in-One Wheel: Level 1 everyday browser actions + Level 2/3 ShiYing (拾影) concentric arcs!
    public static func shiyingChromeCollectorPreset() -> WheelProfile {
        WheelProfile(
            name: "谷歌浏览器 · 拾影盘",
            isGlobalDefault: false,
            targetBundleIDs: [
                "com.google.Chrome",
                "com.google.Chrome.canary",
                "company.thebrowser.Browser",
                "com.brave.Browser",
                "com.microsoft.edgemac"
            ],
            items: [
                shiyingSubmenuItem(),
                WheelItem(
                    title: "新建标签",
                    icon: .sfSymbol("plus.square"),
                    tintHex: "#1D6BF3",
                    action: .hotkey(keyCode: 17, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "刷新页面",
                    icon: .sfSymbol("arrow.clockwise"),
                    tintHex: "#34C759",
                    action: .hotkey(keyCode: 15, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "关闭标签",
                    icon: .sfSymbol("xmark.square"),
                    tintHex: "#FF3B30",
                    action: .hotkey(keyCode: 13, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "恢复关闭",
                    icon: .sfSymbol("arrow.uturn.backward"),
                    tintHex: "#AF52DE",
                    action: .hotkey(keyCode: 17, modifiers: ModifierMask.command | ModifierMask.shift)
                ),
                WheelItem(
                    title: "搜索选中",
                    icon: .sfSymbol("magnifyingglass"),
                    tintHex: "#F59E0B",
                    action: .openURL(template: "https://www.google.com/search?q={selection}")
                )
            ]
        )
    }

    /// Office & Academic Document Automation Wheel (Finder / WPS / Pages / Daily Office).
    public static func officeAndAcademicPreset() -> WheelProfile {
        WheelProfile(
            name: "办公与文档效率盘",
            isGlobalDefault: false,
            targetBundleIDs: ["com.apple.finder", "com.kingsoft.wpsoffice.mac", "com.apple.iWork.Pages", "com.microsoft.Word"],
            items: [
                WheelItem(
                    title: "图片转换",
                    icon: .sfSymbol("photo.stack.fill"),
                    tintHex: "#007AFF",
                    action: .submenu(items: [
                        WheelItem(title: "批量转 JPG", icon: .sfSymbol("photo"), action: .officeAction(.convertImages(format: .jpeg, maxWidth: nil))),
                        WheelItem(title: "批量转 PNG", icon: .sfSymbol("photo.fill"), action: .officeAction(.convertImages(format: .png, maxWidth: nil))),
                        WheelItem(title: "批量转 WebP", icon: .sfSymbol("globe"), action: .officeAction(.convertImages(format: .webp, maxWidth: nil))),
                        WheelItem(title: "压缩高清图", icon: .sfSymbol("arrow.down.right.and.arrow.up.left"), action: .officeAction(.convertImages(format: .jpeg, maxWidth: 1920)))
                    ])
                ),
                WheelItem(
                    title: "文档与PDF",
                    icon: .sfSymbol("doc.richtext.fill"),
                    tintHex: "#FF3B30",
                    action: .submenu(items: [
                        WheelItem(title: "学校规范排版", icon: .sfSymbol("text.alignleft"), tintHex: "#AF52DE", action: .officeAction(.formatDocx(.universityOfficialDoc))),
                        WheelItem(title: "Word 导 PDF", icon: .sfSymbol("doc.badge.arrow.up"), tintHex: "#FF3B30", action: .officeAction(.wordToPDF)),
                        WheelItem(title: "多图/PDF合订", icon: .sfSymbol("doc.on.doc.fill"), tintHex: "#007AFF", action: .officeAction(.mergePDFsAndImages)),
                        WheelItem(title: "PDF 瘦身压缩", icon: .sfSymbol("arrow.down.doc.fill"), tintHex: "#34C759", action: .officeAction(.compressPDF(quality: 0.65)))
                    ])
                ),
                WheelItem(
                    title: "压缩归档",
                    icon: .sfSymbol("archivebox.fill"),
                    tintHex: "#FF9500",
                    action: .submenu(items: [
                        WheelItem(title: "批量解压", icon: .sfSymbol("shippingbox.and.arrow.backward.fill"), action: .officeAction(.batchUnzip)),
                        WheelItem(title: "打包为 ZIP", icon: .sfSymbol("doc.zipper"), action: .officeAction(.compressToZip)),
                        WheelItem(title: "加日期前缀", icon: .sfSymbol("calendar.badge.plus"), action: .officeAction(.batchPrefixDate)),
                        WheelItem(title: "归档今日目录", icon: .sfSymbol("folder.badge.plus"), action: .officeAction(.archiveToDatedFolder)),
                        WheelItem(title: "复制路径清单", icon: .sfSymbol("list.bullet.rectangle"), action: .officeAction(.copySelectedPaths))
                    ])
                ),
                WheelItem(
                    title: "截图 OCR",
                    icon: .sfSymbol("text.viewfinder"),
                    tintHex: "#34C759",
                    action: .officeAction(.screenshotOCR(cleanLineBreaks: true))
                ),
                WheelItem(
                    title: "文本清洗",
                    icon: .sfSymbol("sparkles"),
                    tintHex: "#AF52DE",
                    action: .submenu(items: [
                        WheelItem(title: "去 PDF 换行", icon: .sfSymbol("sparkles"), action: .transformClipboard(rule: .cleanPDFLineBreaks, autoPaste: true)),
                        WheelItem(title: "规范中英标点", icon: .sfSymbol("character.book.closed"), action: .transformClipboard(rule: .normalizePunctuation, autoPaste: true)),
                        WheelItem(title: "纯文本粘贴", icon: .sfSymbol("doc.plaintext"), action: .transformClipboard(rule: .plainTextTrim, autoPaste: true))
                    ])
                ),
                WheelItem(
                    title: "常用填表",
                    icon: .sfSymbol("list.clipboard.fill"),
                    tintHex: "#FFCC00",
                    action: .submenu(items: [
                        WheelItem(title: "学校/单位全称", icon: .sfSymbol("building.columns.fill"), action: .pasteSnippet(text: "请替换为你的学校/单位全称", restoreClipboard: true)),
                        WheelItem(title: "常用邮箱", icon: .sfSymbol("envelope.fill"), action: .pasteSnippet(text: "your_email@example.edu.cn", restoreClipboard: true)),
                        WheelItem(title: "联系地址", icon: .sfSymbol("mappin.and.ellipse"), action: .pasteSnippet(text: "请替换为你的办公/邮寄地址", restoreClipboard: true)),
                        WheelItem(title: "落款模板", icon: .sfSymbol("signature"), action: .pasteSnippet(text: "特此报告。\n\n联系人：___\n日期：2026年12月", restoreClipboard: true))
                    ])
                )
            ]
        )
    }

    /// Designer Inspiration Web Hub: Xiaohongshu, ZCOOL, Behance, Dribbble, Pinterest, + More Inspiration Group.
    public static func designerWebInspirationPreset() -> WheelProfile {
        WheelProfile(
            name: "设计师灵感网址",
            isGlobalDefault: false,
            targetBundleIDs: [],
            items: [
                WheelItem(
                    title: "小红书",
                    icon: .emoji("📕"),
                    tintHex: "#FF3B30",
                    action: .openURL(template: "https://www.xiaohongshu.com/explore")
                ),
                WheelItem(
                    title: "站酷",
                    icon: .emoji("🟡"),
                    tintHex: "#FFCC00",
                    action: .openURL(template: "https://www.zcool.com.cn")
                ),
                WheelItem(
                    title: "Behance",
                    icon: .sfSymbol("b.square.fill"),
                    tintHex: "#007AFF",
                    action: .openURL(template: "https://www.behance.net")
                ),
                WheelItem(
                    title: "Dribbble",
                    icon: .sfSymbol("basketball.fill"),
                    tintHex: "#FF2D55",
                    action: .openURL(template: "https://dribbble.com")
                ),
                WheelItem(
                    title: "Pinterest",
                    icon: .sfSymbol("pin.fill"),
                    tintHex: "#FF3B30",
                    action: .openURL(template: "https://www.pinterest.com")
                ),
                WheelItem(
                    title: "更多图库",
                    icon: .sfSymbol("sparkles.rectangle.stack.fill"),
                    tintHex: "#AF52DE",
                    action: .submenu(items: [
                        WheelItem(
                            title: "花瓣网",
                            icon: .emoji("🌸"),
                            tintHex: "#FF2D55",
                            action: .openURL(template: "https://huaban.com")
                        ),
                        WheelItem(
                            title: "优设网",
                            icon: .sfSymbol("paintbrush.pointed.fill"),
                            tintHex: "#FF9500",
                            action: .openURL(template: "https://www.uisdc.com")
                        ),
                        WheelItem(
                            title: "Unsplash",
                            icon: .sfSymbol("photo.on.rectangle.angled"),
                            tintHex: "#8E8E93",
                            action: .openURL(template: "https://unsplash.com")
                        ),
                        WheelItem(
                            title: "站酷搜词",
                            icon: .sfSymbol("magnifyingglass"),
                            tintHex: "#FFCC00",
                            action: .openURL(template: "https://www.zcool.com.cn/search/content?word={selection}")
                        ),
                        WheelItem(
                            title: "小红书搜词",
                            icon: .sfSymbol("magnifyingglass.circle.fill"),
                            tintHex: "#FF3B30",
                            action: .openURL(template: "https://www.xiaohongshu.com/search_result?keyword={selection}")
                        )
                    ])
                )
            ]
        )
    }

    public static func designerProPreset() -> WheelProfile {
        WheelProfile(
            name: "设计师效率盘",
            isGlobalDefault: false,
            targetBundleIDs: [
                "com.canva.affinity",
                "com.seriflabs.affinitydesigner2",
                "com.seriflabs.affinityphoto2",
                "com.figma.Desktop",
                "com.adobe.Photoshop"
            ],
            items: [
                WheelItem(
                    title: "绘图工具",
                    icon: .sfSymbol("square.on.circle"),
                    tintHex: "#007AFF",
                    action: .submenu(items: [
                        WheelItem(title: "矩形 (M)", icon: .sfSymbol("rectangle"), action: .hotkey(keyCode: 46, modifiers: 0)),
                        WheelItem(title: "钢笔 (P)", icon: .sfSymbol("pencil.tip"), action: .hotkey(keyCode: 35, modifiers: 0)),
                        WheelItem(title: "节点 (A)", icon: .sfSymbol("point.topleft.down.curvedto.point.bottomright.up"), action: .hotkey(keyCode: 0, modifiers: 0)),
                        WheelItem(title: "文字 (T)", icon: .sfSymbol("textformat"), action: .hotkey(keyCode: 17, modifiers: 0)),
                        WheelItem(title: "画笔 (B)", icon: .sfSymbol("paintbrush.fill"), action: .hotkey(keyCode: 11, modifiers: 0))
                    ])
                ),
                WheelItem(
                    title: "取色 #HEX",
                    icon: .sfSymbol("eyedropper"),
                    tintHex: "#FF9500",
                    action: .systemAction(.colorSamplerHex)
                ),
                WheelItem(
                    title: "图层编组",
                    icon: .sfSymbol("square.stack.3d.up"),
                    tintHex: "#AF52DE",
                    action: .submenu(items: [
                        WheelItem(title: "编组", icon: .sfSymbol("rectangle.3.group"), action: .hotkey(keyCode: 5, modifiers: ModifierMask.command)),
                        WheelItem(title: "取消编组", icon: .sfSymbol("rectangle.3.group.bubble"), action: .hotkey(keyCode: 5, modifiers: ModifierMask.command | ModifierMask.shift)),
                        WheelItem(title: "栅格化", icon: .sfSymbol("checkerboard.rectangle"), action: .appMenuCommand(menuPath: "图层 > 栅格化"))
                    ])
                ),
                WheelItem(
                    title: "导出面板",
                    icon: .sfSymbol("square.and.arrow.up"),
                    tintHex: "#34C759",
                    action: .hotkey(keyCode: 14, modifiers: ModifierMask.command | ModifierMask.option | ModifierMask.shift)
                ),
                WheelItem(
                    title: "适应画布",
                    icon: .sfSymbol("viewfinder"),
                    action: .hotkey(keyCode: 29, modifiers: ModifierMask.command)
                ),
                WheelItem(
                    title: "最近色值",
                    icon: .sfSymbol("doc.on.clipboard"),
                    tintHex: "#007AFF",
                    action: .clipboardHistoryGroup(limit: 6)
                )
            ]
        )
    }

    /// Dedicated Antigravity Agent Workflow Preset (`com.google.antigravity`).
    public static func antigravityPreset() -> WheelProfile {
        WheelProfile(
            name: "Antigravity 专属",
            isGlobalDefault: false,
            targetBundleIDs: ["com.google.antigravity"],
            items: [
                WheelItem(
                    title: "斜杠指令",
                    icon: .sfSymbol("command"),
                    tintHex: "#007AFF",
                    action: .submenu(items: [
                        WheelItem(title: "/plan 规划", icon: .sfSymbol("list.bullet.clipboard"), action: .pasteSnippet(text: "/plan ", restoreClipboard: true)),
                        WheelItem(title: "/grill-me 访谈", icon: .sfSymbol("questionmark.bubble"), action: .pasteSnippet(text: "/grill-me ", restoreClipboard: true)),
                        WheelItem(title: "/boost 深度思考", icon: .sfSymbol("bolt.fill"), action: .pasteSnippet(text: "/boost ", restoreClipboard: true)),
                        WheelItem(title: "/compact 压缩", icon: .sfSymbol("arrow.down.right.and.arrow.up.left"), action: .pasteSnippet(text: "/compact", restoreClipboard: true)),
                        WheelItem(title: "/learn 沉淀规则", icon: .sfSymbol("brain.head.profile"), action: .pasteSnippet(text: "/learn ", restoreClipboard: true))
                    ])
                ),
                WheelItem(
                    title: "高频提词",
                    icon: .sfSymbol("sparkles"),
                    tintHex: "#AF52DE",
                    action: .submenu(items: [
                        WheelItem(title: "先给文本方案", icon: .sfSymbol("doc.text"), action: .pasteSnippet(text: "先给我文本方案参考，暂不修改代码，我确认后再执行。", restoreClipboard: true)),
                        WheelItem(title: "自评拉满满分", icon: .sfSymbol("checkmark.seal"), action: .pasteSnippet(text: "请对以上方案进行严格自我评分，找出潜在问题并直接修正到满分。", restoreClipboard: true)),
                        WheelItem(title: "根因与防再犯", icon: .sfSymbol("wrench.and.screwdriver"), action: .pasteSnippet(text: "请排查这个问题的根本原因，说明下次如何避免，并同步修复。", restoreClipboard: true)),
                        WheelItem(title: "零认知负担", icon: .sfSymbol("leaf"), action: .pasteSnippet(text: "优化时保持极简克制，功能之间互不排斥，不增加额外认知负担。", restoreClipboard: true))
                    ])
                ),
                WheelItem(
                    title: "截图发 AI",
                    icon: .sfSymbol("camera.viewfinder"),
                    tintHex: "#FF9500",
                    action: .systemAction(.screenshotToClipboard)
                ),
                WheelItem(
                    title: "对照分屏",
                    icon: .sfSymbol("rectangle.split.2x1"),
                    tintHex: "#34C759",
                    action: .submenu(items: [
                        WheelItem(title: "靠左半屏", icon: .sfSymbol("rectangle.lefthalf.filled"), action: .windowAction(.leftHalf)),
                        WheelItem(title: "靠右半屏", icon: .sfSymbol("rectangle.righthalf.filled"), action: .windowAction(.rightHalf)),
                        WheelItem(title: "铺满屏幕", icon: .sfSymbol("arrow.up.left.and.arrow.down.right"), action: .windowAction(.maximize))
                    ])
                ),
                WheelItem(
                    title: "最近复制",
                    icon: .sfSymbol("doc.on.clipboard"),
                    action: .clipboardHistoryGroup(limit: 6)
                ),
                WheelItem(
                    title: "新建会话",
                    icon: .sfSymbol("plus.bubble"),
                    tintHex: "#007AFF",
                    action: .hotkey(keyCode: 45, modifiers: ModifierMask.command) // Cmd+N
                )
            ]
        )
    }

    /// Dedicated ChatGPT macOS Desktop Preset (`com.openai.chat`).
    public static func chatGPTPreset() -> WheelProfile {
        WheelProfile(
            name: "ChatGPT 专属",
            isGlobalDefault: false,
            targetBundleIDs: ["com.openai.chat"],
            items: [
                WheelItem(
                    title: "随行浮窗",
                    icon: .sfSymbol("bubble.left.and.text.bubble.right.fill"),
                    tintHex: "#34C759",
                    action: .hotkey(keyCode: 49, modifiers: ModifierMask.option) // Option+Space
                ),
                WheelItem(
                    title: "高频加工",
                    icon: .sfSymbol("wand.and.stars"),
                    tintHex: "#AF52DE",
                    action: .submenu(items: [
                        WheelItem(title: "地道中文翻译", icon: .sfSymbol("character.bubble"), action: .pasteSnippet(text: "请将以下内容翻译成自然地道的中文，保留专业术语：\n", restoreClipboard: true)),
                        WheelItem(title: "专业润色精简", icon: .sfSymbol("pencil.and.outline"), action: .pasteSnippet(text: "请帮我润色以下文案，使其更专业、精炼、有说服力：\n", restoreClipboard: true)),
                        WheelItem(title: "提炼核心要点", icon: .sfSymbol("list.bullet.indent"), action: .pasteSnippet(text: "请提炼以下内容最关键的 3 条结论与可执行建议：\n", restoreClipboard: true)),
                        WheelItem(title: "方案优劣对比", icon: .sfSymbol("scale.3d"), action: .pasteSnippet(text: "请用表格对比以下方案的优缺点、适用场景，并给出明确推荐：\n", restoreClipboard: true))
                    ])
                ),
                WheelItem(
                    title: "截屏提问",
                    icon: .sfSymbol("camera.viewfinder"),
                    tintHex: "#FF9500",
                    action: .systemAction(.screenshotToClipboard)
                ),
                WheelItem(
                    title: "搜对话",
                    icon: .sfSymbol("magnifyingglass"),
                    tintHex: "#007AFF",
                    action: .hotkey(keyCode: 40, modifiers: ModifierMask.command) // Cmd+K
                ),
                WheelItem(
                    title: "新建对话",
                    icon: .sfSymbol("plus.square"),
                    action: .hotkey(keyCode: 45, modifiers: ModifierMask.command) // Cmd+N
                ),
                WheelItem(
                    title: "净复制清洗",
                    icon: .sfSymbol("sparkles"),
                    action: .transformClipboard(rule: .cleanPDFLineBreaks, autoPaste: true)
                )
            ]
        )
    }

    public static func videoEditorPreset() -> WheelProfile {
        WheelProfile(
            name: "剪辑师效率盘",
            isGlobalDefault: false,
            targetBundleIDs: [
                "com.apple.FinalCut",
                "com.blackmagic-design.DaVinciResolve",
                "com.adobe.PremierePro.24",
                "com.adobe.PremierePro.25",
                "com.lemon.lvpro"
            ],
            items: [
                WheelItem(
                    title: "剪辑刀片",
                    icon: .sfSymbol("scissors"),
                    tintHex: "#FF3B30",
                    action: .submenu(items: [
                        WheelItem(title: "切割 (⌘B)", icon: .sfSymbol("scissors"), action: .hotkey(keyCode: 11, modifiers: ModifierMask.command)),
                        WheelItem(title: "选择 (A)", icon: .sfSymbol("cursorarrow"), action: .hotkey(keyCode: 0, modifiers: 0)),
                        WheelItem(title: "裁剪 (T)", icon: .sfSymbol("crop"), action: .hotkey(keyCode: 17, modifiers: 0)),
                        WheelItem(title: "波纹删除", icon: .sfSymbol("delete.left"), action: .hotkey(keyCode: 51, modifiers: ModifierMask.shift))
                    ])
                ),
                WheelItem(
                    title: "回放缩放",
                    icon: .sfSymbol("play.rectangle.fill"),
                    tintHex: "#007AFF",
                    action: .submenu(items: [
                        WheelItem(title: "倒放 (J)", icon: .sfSymbol("backward.fill"), action: .hotkey(keyCode: 38, modifiers: 0)),
                        WheelItem(title: "暂停 (K)", icon: .sfSymbol("pause.fill"), action: .hotkey(keyCode: 40, modifiers: 0)),
                        WheelItem(title: "快进 (L)", icon: .sfSymbol("forward.fill"), action: .hotkey(keyCode: 37, modifiers: 0)),
                        WheelItem(title: "放大时间线", icon: .sfSymbol("plus.magnifyingglass"), action: .hotkey(keyCode: 24, modifiers: ModifierMask.command)),
                        WheelItem(title: "缩小时间线", icon: .sfSymbol("minus.magnifyingglass"), action: .hotkey(keyCode: 27, modifiers: ModifierMask.command))
                    ])
                ),
                WheelItem(
                    title: "打标记 (M)",
                    icon: .sfSymbol("bookmark.fill"),
                    tintHex: "#FFCC00",
                    action: .hotkey(keyCode: 46, modifiers: 0)
                ),
                WheelItem(
                    title: "撤销重做",
                    icon: .sfSymbol("arrow.uturn.backward"),
                    tintHex: "#8E8E93",
                    action: .submenu(items: [
                        WheelItem(title: "撤销", icon: .sfSymbol("arrow.uturn.backward"), action: .hotkey(keyCode: 6, modifiers: ModifierMask.command)),
                        WheelItem(title: "重做", icon: .sfSymbol("arrow.uturn.forward"), action: .hotkey(keyCode: 6, modifiers: ModifierMask.command | ModifierMask.shift))
                    ])
                ),
                WheelItem(
                    title: "截参考帧",
                    icon: .sfSymbol("camera.viewfinder"),
                    tintHex: "#AF52DE",
                    action: .systemAction(.screenshotToClipboard)
                ),
                WheelItem(
                    title: "导出成片",
                    icon: .sfSymbol("film.stack"),
                    tintHex: "#34C759",
                    action: .hotkey(keyCode: 14, modifiers: ModifierMask.command)
                )
            ]
        )
    }

    public static func developerPreset() -> WheelProfile {
        WheelProfile(
            name: "开发者效率盘",
            isGlobalDefault: false,
            targetBundleIDs: [
                "com.microsoft.VSCode",
                "com.todesktop.230313mzl4w4u92",
                "com.apple.dt.Xcode",
                "com.google.antigravity"
            ],
            items: [
                WheelItem(
                    title: "命令面板",
                    icon: .sfSymbol("command"),
                    tintHex: "#007AFF",
                    action: .hotkey(keyCode: 35, modifiers: ModifierMask.command | ModifierMask.shift)
                ),
                WheelItem(
                    title: "全局搜索",
                    icon: .sfSymbol("magnifyingglass"),
                    tintHex: "#FF9500",
                    action: .hotkey(keyCode: 3, modifiers: ModifierMask.command | ModifierMask.shift)
                ),
                WheelItem(
                    title: "窗口分屏",
                    icon: .sfSymbol("rectangle.split.2x1"),
                    tintHex: "#34C759",
                    action: .submenu(items: [
                        WheelItem(title: "左半屏", icon: .sfSymbol("rectangle.lefthalf.filled"), action: .windowAction(.leftHalf)),
                        WheelItem(title: "右半屏", icon: .sfSymbol("rectangle.righthalf.filled"), action: .windowAction(.rightHalf)),
                        WheelItem(title: "铺满屏幕", icon: .sfSymbol("arrow.up.left.and.arrow.down.right"), action: .windowAction(.maximize)),
                        WheelItem(title: "下一显示器", icon: .sfSymbol("display.2"), action: .windowAction(.nextDisplay))
                    ])
                ),
                WheelItem(
                    title: "终端",
                    icon: .appBundle("com.apple.Terminal"),
                    action: .launchOrToggleApp(bundleID: "com.apple.Terminal", appPath: "/System/Applications/Utilities/Terminal.app")
                ),
                WheelItem(
                    title: "最近复制",
                    icon: .sfSymbol("doc.on.clipboard"),
                    tintHex: "#AF52DE",
                    action: .clipboardHistoryGroup(limit: 6)
                ),
                WheelItem(
                    title: "文本清洗",
                    icon: .sfSymbol("sparkles"),
                    action: .transformClipboard(rule: .cleanPDFLineBreaks, autoPaste: true)
                )
            ]
        )
    }
}
