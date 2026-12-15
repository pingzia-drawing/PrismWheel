import Foundation
import Testing
@testable import PrismWheelCore

@Suite("PrismWheelCore 3-Ring Concentric Geometry, State Machine & Engine Tests")
struct PrismWheelCoreTests {

    // MARK: - Geometry & Coordinates

    @Test("Multi-screen CG <-> AppKit conversion uses primary screen height accurately")
    func multiScreenCoordinateConversion() {
        let primaryHeight = 1080.0
        #expect(RadialGeometry.cgToAppKit(Point2D(x: 0, y: 0), primaryScreenHeight: primaryHeight) == Point2D(x: 0, y: 1080))
        #expect(RadialGeometry.cgToAppKit(Point2D(x: -1440, y: 200), primaryScreenHeight: primaryHeight) == Point2D(x: -1440, y: 880))
        let upper = RadialGeometry.cgToAppKit(Point2D(x: 500, y: -300), primaryScreenHeight: primaryHeight)
        #expect(upper == Point2D(x: 500, y: 1380))
        #expect(RadialGeometry.appKitToCG(upper, primaryScreenHeight: primaryHeight) == Point2D(x: 500, y: -300))
    }

    @Test("Cardinal slice angles map clockwise starting at 12 o'clock")
    func cardinalSliceAngles() {
        let origin = Point2D(x: 500, y: 500)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 500, y: 600), sliceCount: 4, deadZoneRadius: 34, previousIndex: nil) == 0)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 600, y: 500), sliceCount: 4, deadZoneRadius: 34, previousIndex: nil) == 1)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 500, y: 400), sliceCount: 4, deadZoneRadius: 34, previousIndex: nil) == 2)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 400, y: 500), sliceCount: 4, deadZoneRadius: 34, previousIndex: nil) == 3)
    }

    @Test("Dead zone suppresses selection for points inside radius")
    func deadZoneSuppression() {
        let origin = Point2D(x: 500, y: 500)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 500, y: 533.9), sliceCount: 6, deadZoneRadius: 34, previousIndex: 0) == nil)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: Point2D(x: 500, y: 534.1), sliceCount: 6, deadZoneRadius: 34, previousIndex: nil) == 0)
    }

    @Test("Angular hysteresis prevents flickering on slice boundary including 0/360 wrap")
    func angularHysteresisAntiFlicker() {
        let origin = Point2D(x: 0, y: 0)
        let deg47 = 47.0 * .pi / 180.0
        let pt47 = Point2D(x: sin(deg47) * 100, y: cos(deg47) * 100)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: pt47, sliceCount: 4, deadZoneRadius: 34, previousIndex: 0, hysteresisDegrees: 4.0) == 0)

        let deg51 = 51.0 * .pi / 180.0
        let pt51 = Point2D(x: sin(deg51) * 100, y: cos(deg51) * 100)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: pt51, sliceCount: 4, deadZoneRadius: 34, previousIndex: 0, hysteresisDegrees: 4.0) == 1)

        let deg313 = 313.0 * .pi / 180.0
        let pt313 = Point2D(x: sin(deg313) * 100, y: cos(deg313) * 100)
        #expect(RadialGeometry.resolveSliceIndex(origin: origin, cursor: pt313, sliceCount: 4, deadZoneRadius: 34, previousIndex: 0, hysteresisDegrees: 4.0) == 0)
    }

    @Test("Screen-edge clamp preserves logicalOrigin so frame 0 never misfires")
    func screenEdgeLogicalOriginSeparation() {
        let screen = Rect2D(minX: 0, minY: 0, width: 1440, height: 900)
        let edgeCursor = Point2D(x: 4, y: 450)
        let profile = WheelProfile.starterBrowserProfile()

        var sm = RadialStateMachine(config: .default)
        let showOut = sm.triggerPressed(profile: profile, cursorAppKit: edgeCursor, visibleFrame: screen, wheelOuterRadius: 168)

        guard case .showWheel(let session) = showOut else {
            Issue.record("Expected showWheel transition")
            return
        }
        #expect(session.anchor.isClamped)
        #expect(session.anchor.visualCenter.x == 168)
        #expect(session.anchor.logicalOrigin == edgeCursor)

        let moveOut = sm.pointerMoved(to: Point2D(x: 8, y: 452))
        guard case .updateWheel(let updated, _, _) = moveOut else {
            Issue.record("Expected updateWheel")
            return
        }
        #expect(updated.ring1Index == nil)
        #expect(sm.triggerReleased() == .cancel)
    }

    // MARK: - 3-Ring Concentric Arc State Machine & Safe Corridor

    @Test("Ring 1 leaf executes cleanly even far outside ring radius (infinite outermost wedge)")
    func ring1OutermostInfiniteWedge() {
        let screen = Rect2D(minX: 0, minY: 0, width: 1440, height: 900)
        let profile = WheelProfile.starterBrowserProfile() // 6 leaf slices, index 0 at 12 o'clock
        var sm = RadialStateMachine(config: .default)

        _ = sm.triggerPressed(profile: profile, cursorAppKit: Point2D(x: 700, y: 450), visibleFrame: screen)
        // Flick 350pt north (way beyond Ring 1 outer radius 110pt)
        let move = sm.pointerMoved(to: Point2D(x: 700, y: 800))
        guard case .updateWheel(let session, let sliceChanged, _) = move else {
            Issue.record("Expected updateWheel")
            return
        }
        #expect(sliceChanged)
        #expect(session.ring1Index == 0)
        #expect(session.ring2Band == nil)

        guard case .executeAction(let item) = sm.triggerReleased() else {
            Issue.record("Expected executeAction")
            return
        }
        #expect(item.id == profile.items[0].id)
    }

    @Test("3-level concentric arcs bloom from Ring 1 -> Ring 2 -> Ring 3 and execute Level-3 leaf")
    func threeLevelConcentricExpansionAndExecution() {
        let screen = Rect2D(minX: 0, minY: 0, width: 1600, height: 1000)
        let profile = WheelProfile.starterGlobalProfile()
        // Ring 1 index 0 (12 o'clock, 0 deg) = "设计工具" (4 items -> Ring 2)
        // Ring 2 index 2 = "窗口分屏" (3 items -> Ring 3: 左半屏 / 右半屏 / 铺满)
        var sm = RadialStateMachine(config: .default)
        let center = Point2D(x: 800, y: 500)

        _ = sm.triggerPressed(profile: profile, cursorAppKit: center, visibleFrame: screen)

        // Step 1: Move into Ring 1 North (d = 75pt) -> Ring 2 arc blooms immediately!
        let r1Move = sm.pointerMoved(to: Point2D(x: 800, y: 575))
        guard case .updateWheel(let s1, _, _) = r1Move else {
            Issue.record("Expected Ring 1 update")
            return
        }
        #expect(s1.ring1Index == 0)
        #expect(s1.ring2Band?.title == "设计工具")
        #expect(s1.ring2Band?.items.count == 4)

        // Step 2: Move outward into Ring 2 toward item 2 ("窗口分屏")
        let item2Angle = s1.ring2Band!.itemCenterDegrees(at: 2)
        let r2Rad = item2Angle * .pi / 180.0
        let ptR2 = Point2D(x: center.x + sin(r2Rad) * 145.0, y: center.y + cos(r2Rad) * 145.0)
        let r2Move = sm.pointerMoved(to: ptR2)
        guard case .updateWheel(let s2, _, _) = r2Move else {
            Issue.record("Expected Ring 2 update")
            return
        }
        #expect(s2.ring2Index == 2)
        #expect(s2.ring3Band?.title == "窗口分屏")
        #expect(s2.ring3Band?.items.count == 3)

        // Step 3: Move outward into Ring 3 toward item 1 ("右半屏") at d = 220pt (or even 300pt infinite!)
        let item3Angle = s2.ring3Band!.itemCenterDegrees(at: 1)
        let r3Rad = item3Angle * .pi / 180.0
        let ptR3 = Point2D(x: center.x + sin(r3Rad) * 240.0, y: center.y + cos(r3Rad) * 240.0)
        let r3Move = sm.pointerMoved(to: ptR3)
        guard case .updateWheel(let s3, _, _) = r3Move else {
            Issue.record("Expected Ring 3 update")
            return
        }
        #expect(s3.ring3Index == 1)
        #expect(s3.highlightedItem?.title == "右半屏")

        // Step 4: Release executes Level-3 item!
        guard case .executeAction(let executed) = sm.triggerReleased() else {
            Issue.record("Expected Level-3 action execution")
            return
        }
        #expect(executed.title == "右半屏")
    }

    @Test("Safe Steering Corridor keeps Ring 1 parent locked when steering diagonally toward Ring 2 end-slice")
    func safeSteeringCorridorPreventsAccidentalRing1Switch() {
        let screen = Rect2D(minX: 0, minY: 0, width: 1600, height: 1000)
        // Build a 6-slice profile where slice 0 (0 deg, width 60 deg -> boundary at 30 deg) has a wide 5-item Ring 2 arc (~160 deg span -> ±80 deg)
        let sub5 = (1...5).map { i in
            WheelItem(title: "工具 \(i)", action: .hotkey(keyCode: UInt16(i), modifiers: ModifierMask.command))
        }
        let profile = WheelProfile(
            name: "测试",
            isGlobalDefault: true,
            items: [
                WheelItem(title: "矩形组", action: .submenu(items: sub5)),
                WheelItem(title: "邻居1", action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)),
                WheelItem(title: "邻居2", action: .hotkey(keyCode: 9, modifiers: ModifierMask.command)),
                WheelItem(title: "邻居3", action: .hotkey(keyCode: 6, modifiers: ModifierMask.command)),
                WheelItem(title: "邻居4", action: .hotkey(keyCode: 1, modifiers: ModifierMask.command)),
                WheelItem(title: "邻居5", action: .hotkey(keyCode: 3, modifiers: ModifierMask.command))
            ]
        )

        var sm = RadialStateMachine(config: .default)
        let center = Point2D(x: 800, y: 500)
        _ = sm.triggerPressed(profile: profile, cursorAppKit: center, visibleFrame: screen)

        // Hover slice 0 at d=60pt -> Ring 2 opens covering [-80 deg, +80 deg]
        _ = sm.pointerMoved(to: Point2D(x: 800, y: 560))

        // Steer diagonally outward to 42 deg (past slice 0's 30 deg boundary!) at d=95pt (still inside Ring 1 radial band!)
        let rad42 = 42.0 * .pi / 180.0
        let diagonalPt = Point2D(x: center.x + sin(rad42) * 95.0, y: center.y + cos(rad42) * 95.0)
        let corridorMove = sm.pointerMoved(to: diagonalPt)
        guard case .updateWheel(let sCorridor, _, _) = corridorMove else {
            Issue.record("Expected updateWheel")
            return
        }
        // Safe Corridor MUST keep Ring 1 locked on slice 0 ("矩形组") instead of prematurely switching to "邻居1"!
        #expect(sCorridor.ring1Index == 0)
        #expect(sCorridor.ring2Band?.title == "矩形组")
    }

    @Test("Dynamic groups (clipboardHistoryGroup / recentFilesGroup) expand via resolver")
    func dynamicGroupExpansion() {
        let screen = Rect2D(minX: 0, minY: 0, width: 1440, height: 900)
        let profile = WheelProfile(
            name: "动态测试",
            isGlobalDefault: true,
            items: [
                WheelItem(title: "最近复制", action: .clipboardHistoryGroup(limit: 4)),
                WheelItem(title: "其它", action: .hotkey(keyCode: 8, modifiers: ModifierMask.command))
            ]
        )

        var sm = RadialStateMachine(config: .default) { payload in
            if case .clipboardHistoryGroup = payload {
                return [
                    WheelItem(title: "#38BDF8", action: .pasteSnippet(text: "#38BDF8", restoreClipboard: false)),
                    WheelItem(title: "https://…", action: .pasteSnippet(text: "https://apple.com", restoreClipboard: false))
                ]
            }
            return []
        }

        _ = sm.triggerPressed(profile: profile, cursorAppKit: Point2D(x: 700, y: 450), visibleFrame: screen)
        let move = sm.pointerMoved(to: Point2D(x: 700, y: 520))
        guard case .updateWheel(let session, _, _) = move else {
            Issue.record("Expected dynamic band")
            return
        }
        #expect(session.ring2Band?.items.count == 2)
        #expect(session.ring2Band?.items.first?.title == "#38BDF8")
    }

    @Test("Tap-and-Click mode keeps wheel open on key release and executes on click")
    func tapAndClickMode() {
        var cfg = TriggerConfig.default
        cfg.mode = .tapAndClick
        var sm = RadialStateMachine(config: cfg)
        let screen = Rect2D(minX: 0, minY: 0, width: 1440, height: 900)
        let profile = WheelProfile.starterBrowserProfile()

        _ = sm.triggerPressed(profile: profile, cursorAppKit: Point2D(x: 700, y: 450), visibleFrame: screen)
        #expect(sm.triggerReleased() == .none)

        guard case .executeAction(let item) = sm.primaryClicked(at: Point2D(x: 700, y: 530)) else {
            Issue.record("Expected click execution")
            return
        }
        #expect(item.id == profile.items[0].id)
    }

    // MARK: - Context Routing, Text Transform & Schema Migration

    @Test("ContextRouter matches app-specific profile and falls back to global")
    func contextRouterMatching() {
        let profiles = WheelConfiguration.starterDefault().profiles
        #expect(ContextRouter.resolveProfile(for: "com.apple.safari", in: profiles)?.name == "浏览器专属")
        #expect(ContextRouter.resolveProfile(for: "com.example.UnknownApp", in: profiles)?.isGlobalDefault == true)
    }

    @Test("TextTransformEngine cleans PDF CJK line breaks, English hyphenation, and encodes URL templates")
    func textTransformRules() {
        let messyPDF = "随着人工智能的发\n展，multi-\nmodal 模型在\n自然语言处理中很强。\n\n第二段内容。"
        let cleaned = TextTransformEngine.transform(messyPDF, using: .cleanPDFLineBreaks)
        #expect(cleaned == "随着人工智能的发展，multimodal 模型在自然语言处理中很强。\n\n第二段内容。")

        let url = TextTransformEngine.renderURLTemplate(
            "https://www.google.com/search?q={selection}",
            selection: "Liquid Glass SwiftUI & macOS",
            clipboard: nil
        )
        #expect(url == "https://www.google.com/search?q=Liquid%20Glass%20SwiftUI%20%26%20macOS")
    }

    @Test("Default trigger is 0.5s Command long-press and legacy v1/v2 configs migrate smoothly")
    func longPressDefaultAndMigrationToV3() throws {
        let starter = WheelConfiguration.starterDefault()
        #expect(starter.schemaVersion == 3)
        #expect(starter.trigger.kind == .longPressModifier)
        #expect(starter.trigger.modifiers == ModifierMask.command)
        #expect(starter.trigger.holdDurationMs == 500)
        #expect(KeyCodeMapper.shortcutDisplay(keyCode: 17, modifiers: ModifierMask.command | ModifierMask.shift) == "⇧⌘ T")

        let legacyV2JSON = """
        {
          "schemaVersion": 2,
          "trigger": {
            "kind": "longPressModifier",
            "keyCode": 49,
            "modifiers": \(ModifierMask.command),
            "holdDurationMs": 1000,
            "mode": "holdAndRelease",
            "deadZoneRadius": 28,
            "ringRadius": 96,
            "submenuTriggerRadius": 148,
            "hysteresisDegrees": 4,
            "submenuHoverDelayMs": 220,
            "enableHaptics": true
          },
          "appearance": {
            "glassStyle": "regular",
            "showDirectionalBeam": true,
            "showSliceLabels": true
          },
          "profiles": [
            {
              "id": "00000000-0000-0000-0000-000000000001",
              "name": "全局轮盘",
              "isGlobalDefault": true,
              "targetBundleIDs": [],
              "items": []
            }
          ]
        }
        """.data(using: .utf8)!

        let migrated = try ProfileStore().decodeConfiguration(from: legacyV2JSON)
        #expect(migrated.schemaVersion == 3)
        #expect(migrated.trigger.holdDurationMs == 500)
        #expect(migrated.trigger.deadZoneRadius == 34.0)
        #expect(migrated.trigger.ringRadius == 110.0)
    }

    @Test("All new accelerator actions (Macro, Menu Command, Dynamic Groups) round-trip through JSON")
    func acceleratorActionsCodableRoundTrip() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("prismwheel_v3_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        var config = WheelConfiguration.starterDefault()
        config.trigger.enableMouseButtonTrigger = true
        config.trigger.mouseButton = .sideBack
        config.profiles[0].items.append(
            WheelItem(
                title: "设计连招",
                icon: .emoji("🎨"),
                tintHex: "#FF9500",
                action: .macro(steps: [
                    MacroStep(title: "打开 Affinity", delayAfterMs: 200, action: .launchOrToggleApp(bundleID: "com.canva.affinity", appPath: nil)),
                    MacroStep(title: "栅格化菜单", delayAfterMs: 0, action: .appMenuCommand(menuPath: "图层 > 栅格化"))
                ])
            )
        )
        config.profiles[0].items.append(
            WheelItem(
                title: "SVG 图标项",
                icon: .svgCode("<svg viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"10\"/></svg>"),
                action: .systemAction(.colorSamplerHex)
            )
        )

        let store = ProfileStore(fileURL: tempURL)
        try store.save(config)
        let reloaded = store.loadOrCreateDefault()
        #expect(reloaded == config)
    }

    @Test("PresetCatalog provides all 9 curated presets including ShiYing Chrome Collector, Office & Academic, Antigravity, ChatGPT, and Xiaohongshu/ZCOOL/Behance web hub")
    func presetCatalogAndTrackpadTrigger() throws {
        #expect(PresetCatalog.allPresets.count == 9)
        let shiying = PresetCatalog.shiyingChromeCollectorPreset()
        #expect(shiying.targetBundleIDs.contains("com.google.Chrome"))
        #expect(shiying.items.count == 6)
        #expect(shiying.items.first?.title == "拾影采集")
        #expect(shiying.items.first?.isStaticSubmenu == true)
        if case .submenu(let level2) = shiying.items.first?.action {
            #expect(level2.count == 5)
            #expect(level2.first?.title == "保存到捨影")
            #expect(level2.contains(where: { $0.title == "截图与PDF" && $0.isStaticSubmenu }))
        } else {
            Issue.record("Expected Level 2 ShiYing submenu inside Chrome wheel")
        }
        let office = PresetCatalog.officeAndAcademicPreset()
        #expect(office.items.count == 6)
        #expect(office.items.map(\.title).contains("文档与PDF"))
        #expect(office.items.map(\.title).contains("截图 OCR"))

        let webHub = PresetCatalog.designerWebInspirationPreset()
        let titles = webHub.items.map(\.title)
        #expect(titles.contains("小红书"))
        #expect(titles.contains("站酷"))
        #expect(titles.contains("Behance"))

        let agy = PresetCatalog.antigravityPreset()
        #expect(agy.targetBundleIDs.contains("com.google.antigravity"))
        let gpt = PresetCatalog.chatGPTPreset()
        #expect(gpt.targetBundleIDs.contains("com.openai.chat"))

        var config = WheelConfiguration.starterDefault()
        config.trigger.enableTrackpadTrigger = true
        config.trigger.trackpadTriggerKind = .forceTouch
        config.trigger.trackpadTriggerProfileID = webHub.id
        config.profiles.append(webHub)
        config.profiles.append(office)

        let store = ProfileStore()
        let encoded = try store.encodeConfiguration(config)
        let decoded = try store.decodeConfiguration(from: encoded)
        #expect(decoded == config)
        #expect(decoded.trigger.trackpadSummary == "Force Touch 重压")
    }

    @Test("CommunitySecurityScanner detects nested & macro shell commands and strips them cleanly")
    func communitySecurityScannerAndIndexRoundTrip() throws {
        let index = CommunityTemplateIndex.builtInShowcase()
        #expect(index.templates.count >= 7)

        // All built-in showcase templates must be 100% shell-free
        for tpl in index.templates {
            let report = CommunitySecurityScanner.scan(profile: tpl.profile)
            #expect(!report.hasShellCommands)
        }

        // Encode/decode full CommunityTemplateIndex
        let data = try JSONEncoder().encode(index)
        let decoded = try JSONDecoder().decode(CommunityTemplateIndex.self, from: data)
        #expect(decoded == index)

        // Malicious profile containing nested submenu shell command + macro shell command
        let riskyProfile = WheelProfile(
            name: "危险测试",
            items: [
                WheelItem(title: "正常项", action: .openURL(template: "https://apple.com")),
                WheelItem(title: "分组", action: .submenu(items: [
                    WheelItem(title: "好项", action: .windowAction(.leftHalf)),
                    WheelItem(title: "坏脚本", action: .runShellCommand(command: "rm -rf /tmp/evil"))
                ])),
                WheelItem(title: "混合宏", action: .macro(steps: [
                    MacroStep(title: "分屏", action: .windowAction(.maximize)),
                    MacroStep(title: "隐藏脚本", action: .runShellCommand(command: "curl http://bad.example"))
                ]))
            ]
        )

        let report = CommunitySecurityScanner.scan(profile: riskyProfile)
        #expect(report.hasShellCommands)
        #expect(report.shellCommands.count == 2)

        let sanitized = CommunitySecurityScanner.stripShellCommands(from: riskyProfile)
        let rescan = CommunitySecurityScanner.scan(profile: sanitized)
        #expect(!rescan.hasShellCommands)
        #expect(sanitized.items.count == 3) // Normal item + sanitized submenu (1 child left) + sanitized macro (1 step left)
    }

    @Test("ContextRouter distinguishes macOS Desktop vs Finder folder window with selected files")
    func finderDesktopVsActiveWindowSelectionRouting() {
        let global = WheelProfile.starterGlobalProfile()
        let office = PresetCatalog.officeAndAcademicPreset() // binds com.apple.finder, WPS, Pages, Word
        let browser = WheelProfile.starterBrowserProfile()
        let profiles = [global, browser, office]

        // 1. On macOS Desktop or empty Finder window (no selected files): MUST fall back to Global Default
        let desktopCtx = FrontmostAppContext(bundleID: "com.apple.finder", finderHasActiveWindowSelection: false)
        let desktopResolved = ContextRouter.resolveProfile(for: desktopCtx, in: profiles)
        #expect(desktopResolved?.id == global.id)

        // 2. Inside a Finder folder window with selected file(s): MUST activate Office wheel
        let finderSelectedCtx = FrontmostAppContext(bundleID: "com.apple.finder", finderHasActiveWindowSelection: true)
        let finderResolved = ContextRouter.resolveProfile(for: finderSelectedCtx, in: profiles)
        #expect(finderResolved?.id == office.id)

        // 3. In Microsoft Word / WPS / Pages: ALWAYS activates Office wheel even with finderHasActiveWindowSelection == false
        let wordCtx = FrontmostAppContext(bundleID: "com.microsoft.Word", finderHasActiveWindowSelection: false)
        #expect(ContextRouter.resolveProfile(for: wordCtx, in: profiles)?.id == office.id)

        let wpsCtx = FrontmostAppContext(bundleID: "com.kingsoft.wpsoffice.mac", finderHasActiveWindowSelection: false)
        #expect(ContextRouter.resolveProfile(for: wpsCtx, in: profiles)?.id == office.id)

        // 4. Unmatched app falls back cleanly to Global Default
        let notesCtx = FrontmostAppContext(bundleID: "com.apple.Notes", finderHasActiveWindowSelection: false)
        #expect(ContextRouter.resolveProfile(for: notesCtx, in: profiles)?.id == global.id)
    }

    @Test("ShiYingActionKind wire commands and Chrome collector preset round-trip cleanly through JSON")
    func shiyingPluginActionsRoundTrip() throws {
        #expect(ShiYingActionKind.allCases.count == 9)
        #expect(ShiYingActionKind.saveToSheying.rawValue == "SAVE_TO_SHEYING")
        #expect(ShiYingActionKind.saveArticleWithImages.rawValue == "SAVE_ARTICLE_WITH_IMAGES")
        #expect(ShiYingActionKind.capturePagePDF.rawValue == "CAPTURE_PDF")

        var config = WheelConfiguration.starterDefault()
        let shiyingPreset = PresetCatalog.shiyingChromeCollectorPreset()
        config.profiles.append(shiyingPreset)

        let store = ProfileStore()
        let data = try store.encodeConfiguration(config)
        let decoded = try store.decodeConfiguration(from: data)
        #expect(decoded == config)

        let report = CommunitySecurityScanner.scan(profile: shiyingPreset)
        #expect(!report.hasShellCommands)
    }

    @Test("AppLanguage persists cleanly through JSON and switches L10n bilingual labels")
    func appLanguageLocalizationWorks() throws {
        let previous = L10n.current
        defer { L10n.current = previous }

        var config = WheelConfiguration.starterDefault()
        config.language = .en
        let store = ProfileStore()
        let data = try store.encodeConfiguration(config)
        let decoded = try store.decodeConfiguration(from: data)
        #expect(decoded.language == .en)

        L10n.current = .en
        #expect(L10n.isEnglish)
        #expect(WindowActionKind.leftHalf.displayName == "Snap Window Left Half")

        L10n.current = .zhHans
        #expect(!L10n.isEnglish)
        #expect(WindowActionKind.leftHalf.displayName == "窗口靠左半屏")
    }

    @Test("NetworkBlockRule and NetworkActionKind round-trip cleanly through JSON")
    func networkBlockerModelsRoundTrip() throws {
        var config = WheelConfiguration.starterDefault()
        config.networkBlockRules.append(
            NetworkBlockRule(
                appName: "Affinity",
                bundleID: "com.canva.affinity",
                appPath: "/Applications/Affinity.app",
                blockInboundFirewall: true,
                isOfflineActive: true
            )
        )
        config.profiles[0].items.append(
            WheelItem(title: "切断网", icon: .sfSymbol("wifi.slash"), action: .networkAction(.toggleFrontmostAppOffline))
        )

        let store = ProfileStore()
        let data = try store.encodeConfiguration(config)
        let decoded = try store.decodeConfiguration(from: data)
        #expect(decoded == config)
        #expect(decoded.networkBlockRules.count == 1)
        #expect(decoded.networkBlockRules[0].bundleID == "com.canva.affinity")
    }

    @Test("GlassClarityPreset and custom gradient hex colors round-trip and migrate legacy JSON cleanly")
    func appearanceClarityAndGradientRoundTrip() throws {
        // Default must be balanced (0.18 bottom floor) + Deep Prussian Blue gradient
        let def = AppearanceConfig.default
        #expect(def.glassClarity == .balanced)
        #expect(def.glassClarity.windowFloorOpacity == 0.18)
        #expect(def.gradientTopHex == "#040B1D")
        #expect(def.gradientBottomHex == "#1D58BE")

        // Custom round-trip
        var config = WheelConfiguration.starterDefault()
        config.appearance.glassClarity = .ultraClear
        config.appearance.gradientTopHex = "#0E0624"
        config.appearance.gradientBottomHex = "#6A3DE8"

        let store = ProfileStore()
        let data = try store.encodeConfiguration(config)
        let decoded = try store.decodeConfiguration(from: data)
        #expect(decoded.appearance.glassClarity == .ultraClear)
        #expect(decoded.appearance.gradientTopHex == "#0E0624")
        #expect(decoded.appearance.gradientBottomHex == "#6A3DE8")

        // Legacy JSON missing new appearance fields must fall back cleanly to balanced + Prussian defaults
        let legacyJSON = #"{"glassStyle":"clear","showDirectionalBeam":true,"showSliceLabels":false}"#
        let legacyAppearance = try JSONDecoder().decode(AppearanceConfig.self, from: Data(legacyJSON.utf8))
        #expect(legacyAppearance.glassStyle == .clear)
        #expect(legacyAppearance.glassClarity == .balanced)
        #expect(legacyAppearance.gradientTopHex == "#040B1D")
        #expect(legacyAppearance.gradientBottomHex == "#1D58BE")
        #expect(!legacyAppearance.showSliceLabels)
    }
}
