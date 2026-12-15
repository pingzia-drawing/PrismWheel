import AppKit
import Observation
import PrismWheelCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class EditorViewModel {
    enum EditorTab: String, CaseIterable, Identifiable {
        case wheels
        case trigger
        case network
        case diagnostics
        var id: String { rawValue }

        var title: String {
            switch self {
            case .wheels: return L10n.t("轮盘编辑", "Wheel Editor")
            case .trigger: return L10n.t("触发与外观", "Trigger & Glass")
            case .network: return L10n.t("网络管控", "Network")
            case .diagnostics: return L10n.t("权限与诊断", "Diagnostics")
            }
        }
    }

    enum InspectorTab: String, CaseIterable, Identifiable {
        case action
        case appearance
        var id: String { rawValue }

        var title: String {
            switch self {
            case .action: return L10n.t("动作", "Action")
            case .appearance: return L10n.t("外观", "Appearance")
            }
        }
    }

    var configuration: WheelConfiguration
    var selectedTab: EditorTab = .wheels
    var inspectorTab: InspectorTab = .action
    var profileSearchText: String = ""
    var showProfileSettingsPopover: Bool = false
    var showMoreSliceOptions: Bool = false
    var selectedProfileID: UUID?
    /// Breadcrumb stack of parent submenu UUIDs (0 = Level 1, 1 = Level 2, 2 = Level 3).
    var editingSubmenuPath: [UUID] = []
    var selectedItemID: UUID?
    var statusMessage: String?

    let sliceHotkeyRecorder = HotkeyRecorderState()
    let globalTriggerRecorder = HotkeyRecorderState()
    let iconColorPickerState = IconColorPickerState()
    let communityBrowserModel = CommunityBrowserModel()

    /// Drag-to-reorder live state on the Style A radial wheel canvas.
    var draggingFromIndex: Int?
    var draggingOverIndex: Int?
    var dragTranslation: CGSize = .zero
    var draggingProfileID: UUID?
    var launchAtLogin: Bool = LaunchAtLoginManager.isEnabled
    var showAdvancedGeometry: Bool = false
    var showCommunityBrowser: Bool = false
    var autoSaveTask: Task<Void, Never>?

    struct EditorSnapshot: Equatable {
        let configuration: WheelConfiguration
        let selectedProfileID: UUID?
        let editingSubmenuPath: [UUID]
        let selectedItemID: UUID?
    }

    var undoStack: [EditorSnapshot] = []
    var redoStack: [EditorSnapshot] = []
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    init(configuration: WheelConfiguration) {
        self.configuration = configuration
        self.selectedProfileID = configuration.profiles.first?.id
        self.selectedItemID = configuration.profiles.first?.items.first?.id
    }

    func recordUndoSnapshot() {
        let snap = EditorSnapshot(
            configuration: configuration,
            selectedProfileID: selectedProfileID,
            editingSubmenuPath: editingSubmenuPath,
            selectedItemID: selectedItemID
        )
        if undoStack.last == snap { return }
        undoStack.append(snap)
        if undoStack.count > 50 {
            undoStack.removeFirst(undoStack.count - 50)
        }
        redoStack.removeAll()
    }

    @discardableResult
    func undo() -> Bool {
        guard let previous = undoStack.popLast() else { return false }
        let current = EditorSnapshot(
            configuration: configuration,
            selectedProfileID: selectedProfileID,
            editingSubmenuPath: editingSubmenuPath,
            selectedItemID: selectedItemID
        )
        redoStack.append(current)
        configuration = previous.configuration
        selectedProfileID = previous.selectedProfileID
        editingSubmenuPath = previous.editingSubmenuPath
        selectedItemID = previous.selectedItemID
        statusMessage = L10n.t("已撤销上一步操作 (⌘Z)", "Undid last change (⌘Z)")
        return true
    }

    @discardableResult
    func redo() -> Bool {
        guard let next = redoStack.popLast() else { return false }
        let current = EditorSnapshot(
            configuration: configuration,
            selectedProfileID: selectedProfileID,
            editingSubmenuPath: editingSubmenuPath,
            selectedItemID: selectedItemID
        )
        undoStack.append(current)
        configuration = next.configuration
        selectedProfileID = next.selectedProfileID
        editingSubmenuPath = next.editingSubmenuPath
        selectedItemID = next.selectedItemID
        statusMessage = L10n.t("已重做操作 (⇧⌘Z)", "Redid change (⇧⌘Z)")
        return true
    }
}

struct EditorWindowView: View {
    @Bindable var vm: EditorViewModel
    let permissionManager: PermissionManager
    let onSave: (WheelConfiguration) -> Void
    let onPreviewWheel: (WheelProfile?) -> Void
    let onTestAction: (WheelItem) -> Void
    let onOpenOnboarding: () -> Void

    private var themeAccentHex: String {
        vm.configuration.appearance.gradientBottomHex
    }

    private var themeAccentColor: Color {
        LGToken.vividAccent(fromHex: themeAccentHex)
    }

    private var themeAccentHighlight: Color {
        LGToken.vividAccentHighlight(fromHex: themeAccentHex)
    }

    var body: some View {
        // Touch language so SwiftUI immediately re-renders all L10n strings when toggled
        let _ = vm.configuration.language
        let clarity = vm.configuration.appearance.glassClarity
        let gradTopHex = vm.configuration.appearance.gradientTopHex
        let gradBottomHex = vm.configuration.appearance.gradientBottomHex

        ZStack {
            // Full-bleed Custom / Deep Prussian Blue -> Translucent Liquid Glass window shell
            // Default clarity is `.balanced` (0.18 bottom floor); switches live across 3 tiers + custom gradient colors!
            PrussianLiquidGlassBackground(
                cornerRadius: 16,
                topHex: gradTopHex,
                bottomHex: gradBottomHex,
                startOpacity: 0.96,
                floorOpacity: clarity.windowFloorOpacity,
                anchorFraction: clarity.anchorFraction,
                featherFraction: clarity.featherFraction,
                steepness: clarity.steepness,
                includeBehindWindowBlur: false
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                LGHairlineDivider(horizontalInset: 0)

                Group {
                    switch vm.selectedTab {
                    case .wheels:
                        wheelEditorTab
                    case .trigger:
                        triggerAndAppearanceTab
                    case .network:
                        networkBlockerTab
                    case .diagnostics:
                        diagnosticsTab
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .toolbar {
            editorToolbarContent
        }
        .frame(minWidth: 1040, minHeight: 680)
        .tint(themeAccentColor)
        .onChange(of: vm.configuration) { _, _ in
            scheduleAutoSave()
        }
        .sheet(isPresented: $vm.showCommunityBrowser) {
            CommunityBrowserView(
                model: vm.communityBrowserModel,
                onImportProfile: { profile, feedback in
                    appendPresetProfile(profile)
                    vm.statusMessage = feedback
                    vm.showCommunityBrowser = false
                },
                onClose: {
                    vm.showCommunityBrowser = false
                }
            )
        }
    }

    // MARK: - Native Unified Single-Row Toolbar (Vertically Centered with Traffic Lights)

    @ToolbarContentBuilder
    private var editorToolbarContent: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .navigation) {
                toolbarBrandAndTabs
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarSpacer(.flexible)

            ToolbarItem(placement: .primaryAction) {
                toolbarTrailingControls
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) {
                toolbarBrandAndTabs
            }
            ToolbarItem(placement: .automatic) {
                Spacer()
            }
            ToolbarItem(placement: .primaryAction) {
                toolbarTrailingControls
            }
        }
    }

    private var toolbarBrandAndTabs: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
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
                    .lgGlassTextShadow()
            }

            HStack(spacing: 4) {
                ForEach(EditorViewModel.EditorTab.allCases) { tab in
                    let active = vm.selectedTab == tab
                    Button {
                        vm.selectedTab = tab
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? Color.white : LGToken.inkSecondary)
                            .padding(.horizontal, 14)
                            .frame(height: LGToken.controlSM)
                            .background(
                                RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                                    .fill(active ? themeAccentColor.opacity(0.95) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: LGToken.radiusMD, style: .continuous)
                    .fill(LGToken.segmentTrackFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LGToken.radiusMD, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
            )
        }
        .fixedSize()
    }

    private var toolbarTrailingControls: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(AppLanguage.allCases, id: \.self) { lang in
                    Button {
                        L10n.current = lang
                        vm.configuration.language = lang
                        saveNow()
                    } label: {
                        if vm.configuration.language == lang {
                            Label(lang.displayName, systemImage: "checkmark")
                        } else {
                            Text(lang.displayName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                    Text(vm.configuration.language.shortLabel)
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(LGToken.inkPrimary)
                .padding(.horizontal, 10)
                .frame(height: LGToken.controlSM)
                .background(
                    RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                        .fill(LGToken.statusPillFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(L10n.t("切换界面语言（简体中文 / English）", "Switch UI Language (English / 简体中文)"))

            LGStatusPill(
                text: vm.statusMessage ?? L10n.t("已自动生效", "Auto-saved"),
                dotColor: LGToken.accentEmerald
            )
        }
        .fixedSize()
    }

    // MARK: - Tab 1: Visual 3-Level Style A Wheel Editor

    private var wheelEditorTab: some View {
        let filteredProfiles = vm.configuration.profiles.filter { profile in
            let q = vm.profileSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return profile.name.localizedCaseInsensitiveContains(q)
                || profile.targetBundleIDs.contains { $0.localizedCaseInsensitiveContains(q) }
        }

        return HStack(spacing: 0) {
            // Left Column: Airy Profile Sidebar with Search Bar (reference mockup layout)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(L10n.t("场景轮盘", "Profiles"))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(LGToken.inkPrimary)
                    Spacer()
                    addProfileMenuButton
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

                // Search bar (reference mockup)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(LGToken.inkTertiary)
                    TextField(L10n.t("搜索场景", "Search profiles"), text: $vm.profileSearchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(LGToken.inkPrimary)
                    if !vm.profileSearchText.isEmpty {
                        Button {
                            vm.profileSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(LGToken.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .frame(height: LGToken.controlSM)
                .background(
                    RoundedRectangle(cornerRadius: LGToken.radiusXS, style: .continuous)
                        .fill(LGToken.inputFieldFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LGToken.radiusXS, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredProfiles) { profile in
                            profileSidebarRow(profile)
                                .onDrag {
                                    vm.draggingProfileID = profile.id
                                    return NSItemProvider(object: profile.id.uuidString as NSString)
                                }
                                .onDrop(
                                    of: [UTType.text],
                                    delegate: ProfileRowDropDelegate(
                                        targetProfileID: profile.id,
                                        vm: vm,
                                        onCommit: { saveNow() }
                                    )
                                )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                }

                LGHairlineDivider(horizontalInset: 10)

                // Quiet Bottom Bar: Local contrast micro-pills floating over crystal-clear lower glass
                HStack(spacing: 8) {
                    Button {
                        vm.selectedTab = .trigger
                    } label: {
                        Label(L10n.t("设置", "Settings"), systemImage: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.94))
                            .lgGlassTextShadow()
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(LGToken.prussianObsidian.opacity(0.68))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if let idx = currentProfileIndex {
                        let currentProfile = vm.configuration.profiles[idx]
                        HStack(spacing: 8) {
                            Menu {
                                Button(L10n.t("导出当前轮盘模板 (.json)...", "Export Profile Template (.json)...")) {
                                    exportSingleTemplate(profile: currentProfile)
                                }
                                Button(L10n.t("复制社区投稿 JSON", "Copy Community JSON")) {
                                    copyCommunitySubmissionJSON(profile: currentProfile)
                                }
                                Button(L10n.t("复制一份当前轮盘", "Duplicate Profile")) {
                                    duplicateProfile(currentProfile)
                                }
                                Divider()
                                Button(L10n.t("完整备份全部配置 (.json)...", "Export Full Backup (.json)...")) {
                                    exportJSON()
                                }
                                Button(L10n.t("从备份恢复全部配置...", "Restore Full Backup...")) {
                                    importJSON()
                                }
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.92))
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help(L10n.t("分享 / 复制当前场景轮盘", "Share / Duplicate Profile"))

                            if vm.configuration.profiles.count > 1 && !currentProfile.isGlobalDefault {
                                Button(role: .destructive) {
                                    deleteCurrentProfile(at: idx)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color(red: 1.0, green: 0.58, blue: 0.56))
                                }
                                .help(L10n.t("删除当前场景轮盘", "Delete Current Profile"))
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(
                            Capsule(style: .continuous)
                                .fill(LGToken.prussianObsidian.opacity(0.68))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .frame(width: 214)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
                LinearGradient(
                    colors: [
                        LGToken.prussianObsidian.opacity(0.42),
                        LGToken.prussianObsidian.opacity(0.24),
                        LGToken.prussianObsidian.opacity(0.05)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Rectangle()
                .fill(LGToken.hairlineDivider)
                .frame(width: 0.5)

            // Center Column: Spacious Canvas Header + Heroic Radial Wheel + Floating Pill Dock
            if let profileIndex = currentProfileIndex {
                let currentLevel = vm.editingSubmenuPath.count + 1 // 1, 2, or 3
                let activeItems = itemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath)
                let profile = vm.configuration.profiles[profileIndex]
                let conflict = higherPriorityConflict(for: profileIndex)

                VStack(spacing: 12) {
                    // Single-line Minimal Canvas Header (reference mockup: Breadcrumb left | Undo/Redo + Preview right)
                    HStack(spacing: 8) {
                        if vm.editingSubmenuPath.isEmpty {
                            HStack(spacing: 6) {
                                Text(profile.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(LGToken.inkPrimary)
                                Text("/")
                                    .foregroundStyle(LGToken.inkTertiary)
                                Text(L10n.t("主轮盘", "Main Wheel"))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(LGToken.inkSecondary)

                                Button {
                                    vm.showProfileSettingsPopover.toggle()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "slider.horizontal.3")
                                            .font(.system(size: 11, weight: .medium))
                                        if conflict != nil {
                                            Circle()
                                                .fill(LGToken.accentAmber)
                                                .frame(width: 6, height: 6)
                                        }
                                    }
                                    .foregroundStyle(conflict != nil ? LGToken.accentAmber : LGToken.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .frame(height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(Color.white.opacity(0.07))
                                    )
                                }
                                .buttonStyle(.plain)
                                .help(L10n.t("配置场景名称、绑定应用与优先级", "Edit profile name, bound apps & priority"))
                                .popover(isPresented: $vm.showProfileSettingsPopover, arrowEdge: .bottom) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text(L10n.t("场景轮盘属性", "Profile Settings"))
                                            .font(.system(size: 13, weight: .semibold))
                                        profileHeader(profileIndex: profileIndex)
                                    }
                                    .padding(14)
                                    .frame(width: 340)
                                }
                            }
                        } else {
                            breadcrumbHeader(profileIndex: profileIndex)
                        }

                        Spacer()

                        HStack(spacing: 6) {
                            Button {
                                if vm.undo() { onSave(vm.configuration) }
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .iconCircle))
                            .help(L10n.t("撤销 (⌘Z)", "Undo (⌘Z)"))
                            .disabled(!vm.canUndo)

                            Button {
                                if vm.redo() { onSave(vm.configuration) }
                            } label: {
                                Image(systemName: "arrow.uturn.forward")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .iconCircle))
                            .help(L10n.t("重做 (⇧⌘Z)", "Redo (⇧⌘Z)"))
                            .disabled(!vm.canRedo)

                            Rectangle()
                                .fill(LGToken.hairlineDivider)
                                .frame(width: 0.5, height: 16)
                                .padding(.horizontal, 2)

                            Button {
                                saveNow()
                                onPreviewWheel(profile)
                            } label: {
                                Label(L10n.t("预览", "Preview"), systemImage: "play.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .lgGlassTextShadow()
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true, accentHex: themeAccentHex))
                            .help(L10n.t("在屏幕中央实时预览并试滑当前轮盘", "Preview and test this wheel live in screen center"))
                        }
                    }
                    .padding(.horizontal, 4)

                    // Heroic Interactive Radial Wheel Canvas (generous breathing room)
                    styleARadialEditorCanvas(
                        profileIndex: profileIndex,
                        currentLevel: currentLevel,
                        items: activeItems
                    )
                    .frame(maxHeight: .infinity)
                    .onExitCommand {
                        if !vm.editingSubmenuPath.isEmpty {
                            navigateUpOneLevel(profileIndex: profileIndex)
                        }
                    }

                    // Floating Capsule Action Dock (reference mockup floating bottom pill!)
                    floatingCanvasActionDock(
                        profileIndex: profileIndex,
                        currentLevel: currentLevel,
                        activeItems: activeItems
                    )
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                Rectangle()
                    .fill(LGToken.hairlineDivider)
                    .frame(width: 0.5)

                // Right Column: Clean Segmented Inspector (Action | Appearance)
                if let itemIdx = currentActiveItemIndex(in: activeItems),
                   let itemBinding = bindingForItem(profileIndex: profileIndex, path: vm.editingSubmenuPath, itemIndex: itemIdx)
                {
                    sliceInspector(
                        itemBinding: itemBinding,
                        itemIndex: itemIdx,
                        currentLevel: currentLevel,
                        profileIndex: profileIndex
                    )
                    .frame(width: 328)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(
                        LinearGradient(
                            colors: [
                                LGToken.prussianObsidian.opacity(0.36),
                                LGToken.prussianObsidian.opacity(0.18),
                                LGToken.prussianObsidian.opacity(0.04)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                } else {
                    ContentUnavailableView(L10n.t("请点击轮盘扇区", "Select a Slice"), systemImage: "cursorarrow.click")
                        .frame(width: 328)
                        .frame(maxHeight: .infinity)
                }
            } else {
                ContentUnavailableView(L10n.t("暂无轮盘配置", "No Profiles"), systemImage: "circle.hexagongrid")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// Floating glass pill dock below the radial wheel (clean single-capsule grouping per reference mockup).
    @ViewBuilder
    private func floatingCanvasActionDock(
        profileIndex: Int,
        currentLevel: Int,
        activeItems: [WheelItem]
    ) -> some View {
        let selIdx = currentActiveItemIndex(in: activeItems)
        let selectedItem = selIdx.flatMap { $0 < activeItems.count ? activeItems[$0] : nil }
        let pill = Capsule(style: .continuous)

        HStack(spacing: 2) {
            dockButton(
                title: L10n.t("添加扇区", "Add"),
                systemImage: "plus.circle",
                disabled: activeItems.count >= 12
            ) {
                addSlice(profileIndex: profileIndex)
            }

            dockSeparator

            if currentLevel < 3, let idx = selIdx, let item = selectedItem {
                if item.isStaticSubmenu {
                    dockButton(
                        title: L10n.t("进入分组", "Open"),
                        systemImage: "arrow.right.circle.fill",
                        tint: themeAccentHighlight
                    ) {
                        enterSubmenu(parentItem: item)
                    }
                } else {
                    dockButton(
                        title: L10n.t("建组", "Group"),
                        systemImage: "square.stack.3d.up"
                    ) {
                        convertSelectedToSubmenu(profileIndex: profileIndex, itemIndex: idx)
                    }
                }
                dockSeparator
            }

            dockButton(
                title: L10n.t("选 App", "Apps"),
                systemImage: "square.grid.2x2",
                disabled: activeItems.count >= 12
            ) {
                batchAddApps(profileIndex: profileIndex)
            }

            if let idx = selIdx {
                dockSeparator

                Button {
                    moveSlice(profileIndex: profileIndex, from: idx, delta: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(idx == 0 ? Color.white.opacity(0.32) : Color.white.opacity(0.95))
                .disabled(idx == 0)
                .help(L10n.t("前移扇区", "Move Left"))

                Button {
                    moveSlice(profileIndex: profileIndex, from: idx, delta: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(idx >= activeItems.count - 1 ? Color.white.opacity(0.32) : Color.white.opacity(0.95))
                .disabled(idx >= activeItems.count - 1)
                .help(L10n.t("后移扇区", "Move Right"))

                dockSeparator

                dockButton(
                    title: L10n.t("删除", "Delete"),
                    systemImage: "trash",
                    tint: (currentLevel == 1 && activeItems.count <= 2) ? Color.white.opacity(0.32) : Color(red: 1.0, green: 0.58, blue: 0.56),
                    disabled: currentLevel == 1 && activeItems.count <= 2
                ) {
                    removeSlice(profileIndex: profileIndex, at: idx)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background {
            ZStack {
                pill.fill(.ultraThinMaterial)
                pill.fill(
                    LinearGradient(
                        colors: [
                            LGToken.prussianObsidian.opacity(0.86),
                            LGToken.prussianDeep.opacity(0.82)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .overlay(pill.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.75))
        .shadow(color: LGToken.prussianObsidian.opacity(0.48), radius: 14, y: 5)
    }

    private var dockSeparator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 0.5, height: 16)
            .padding(.horizontal, 4)
    }

    private func dockButton(
        title: String,
        systemImage: String,
        tint: Color = Color.white.opacity(0.95),
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(disabled ? Color.white.opacity(0.36) : tint)
            .lgGlassTextShadow()
            .padding(.horizontal, 8)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - Breadcrumb Header (Supports Level 1 -> Level 2 -> Level 3!)

    private func breadcrumbHeader(profileIndex: Int) -> some View {
        let profileName = vm.configuration.profiles[profileIndex].name
        let titles = breadcrumbTitles(profileIndex: profileIndex, path: vm.editingSubmenuPath)

        return HStack(spacing: 6) {
            Button {
                navigateUpOneLevel(profileIndex: profileIndex)
            } label: {
                Label(L10n.t("返回上一级", "Back"), systemImage: "chevron.backward")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(profileName) {
                vm.editingSubmenuPath = []
                vm.selectedItemID = vm.configuration.profiles[profileIndex].items.first?.id
            }
            .buttonStyle(.link)
            .font(.caption)

            ForEach(Array(titles.enumerated()), id: \.offset) { idx, title in
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if idx == titles.count - 1 {
                    Text("\(title)（第 \(idx + 2) 级弧带）")
                        .font(.caption.weight(.semibold))
                } else {
                    Button(title) {
                        vm.editingSubmenuPath = Array(vm.editingSubmenuPath.prefix(idx + 1))
                        vm.selectedItemID = itemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath).first?.id
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            Spacer()

            Button(role: .destructive) {
                deleteCurrentSubmenuGroup(profileIndex: profileIndex)
            } label: {
                Label(
                    L10n.t("删除整个第 \(vm.editingSubmenuPath.count + 1) 级分组", "Delete Level-\(vm.editingSubmenuPath.count + 1) Group"),
                    systemImage: "trash"
                )
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.small)
            .help("直接删除当前整个第 \(vm.editingSubmenuPath.count + 1) 级分组并返回上一级（可 ⌘Z 撤销）")
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func profileSidebarRow(_ profile: WheelProfile) -> some View {
        let isSelected = (profile.id == vm.selectedProfileID) || (vm.selectedProfileID == nil && profile.id == vm.configuration.profiles.first?.id)
        let appImg = primaryAppIcon(for: profile)
        let rowIdx = vm.configuration.profiles.firstIndex(where: { $0.id == profile.id })
        let conflict = rowIdx.flatMap { higherPriorityConflict(for: $0) }

        Button {
            vm.selectedProfileID = profile.id
            vm.editingSubmenuPath = []
            vm.selectedItemID = profile.items.first?.id
            vm.sliceHotkeyRecorder.stop()
        } label: {
            HStack(spacing: 10) {
                if let appImg {
                    Image(nsImage: appImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if profile.isGlobalDefault {
                    Image(nsImage: BrandIcon.appIconImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                } else {
                    Image(systemName: "app.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(isSelected ? themeAccentColor : Color.secondary)
                        .frame(width: 26, height: 26)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(profile.name)
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(Color.white.opacity(0.95))
                            .lgGlassTextShadow()
                            .lineLimit(1)
                        if profile.isGlobalDefault {
                            Text(L10n.t("默认", "Default"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(themeAccentColor.opacity(0.55)))
                        } else if let conflict {
                            Text(L10n.t("被覆盖", "Shadowed"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(LGToken.accentAmber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(LGToken.accentAmber.opacity(0.20)))
                                .help(L10n.t(
                                    "「\(conflict.bundleID)」已被上方的「\(conflict.winnerName)」优先匹配，拖拽到上方或右键置顶即可生效",
                                    "\"\(conflict.bundleID)\" is shadowed by \"\(conflict.winnerName)\" above. Drag higher or right-click to promote."
                                ))
                        }
                    }
                    Text(profile.isGlobalDefault ? L10n.t("所有未匹配应用", "All unmatched apps") : (profile.targetBundleIDs.first ?? L10n.t("未绑定 App", "No app bound")))
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lgGlassTextShadow()
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                    .fill(isSelected ? themeAccentColor.opacity(0.38) : LGToken.prussianObsidian.opacity(0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                    .strokeBorder(isSelected ? themeAccentHighlight.opacity(0.65) : Color.white.opacity(0.05), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let idx = rowIdx {
                if conflict != nil || (!profile.isGlobalDefault && idx > 1) {
                    Button(L10n.t("置顶优先匹配", "Promote to Top Priority")) {
                        promoteProfilePriority(profileIndex: idx)
                    }
                }
                if idx > 0 {
                    Button(L10n.t("上移一层", "Move Up")) {
                        moveProfile(from: idx, delta: -1)
                    }
                }
                if idx < vm.configuration.profiles.count - 1 {
                    Button(L10n.t("下移一层", "Move Down")) {
                        moveProfile(from: idx, delta: 1)
                    }
                }
                Divider()
            }
            Button(L10n.t("复制一份", "Duplicate")) {
                duplicateProfile(profile)
            }
            Button(L10n.t("导出分享模板 (.json)...", "Export Template (.json)...")) {
                exportSingleTemplate(profile: profile)
            }
            Button(L10n.t("复制社区投稿 JSON", "Copy Community JSON")) {
                copyCommunitySubmissionJSON(profile: profile)
            }
            if !profile.isGlobalDefault && vm.configuration.profiles.count > 1,
               let idx = rowIdx
            {
                Divider()
                Button(L10n.t("删除此轮盘", "Delete Profile"), role: .destructive) {
                    deleteCurrentProfile(at: idx)
                }
            }
        }
    }

    private func profileHeader(profileIndex: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField("轮盘名称", text: $vm.configuration.profiles[profileIndex].name)
                    .textFieldStyle(.roundedBorder)

                Toggle("设为全局默认", isOn: Binding(
                    get: { vm.configuration.profiles[profileIndex].isGlobalDefault },
                    set: { isOn in
                        if isOn {
                            for idx in vm.configuration.profiles.indices {
                                vm.configuration.profiles[idx].isGlobalDefault = (idx == profileIndex)
                            }
                        } else {
                            vm.configuration.profiles[profileIndex].isGlobalDefault = false
                        }
                    }
                ))
                .toggleStyle(.checkbox)
            }

            if !vm.configuration.profiles[profileIndex].isGlobalDefault {
                HStack(spacing: 8) {
                    TextField(
                        "目标 App Bundle ID（逗号分隔）",
                        text: Binding(
                            get: { vm.configuration.profiles[profileIndex].targetBundleIDs.joined(separator: ", ") },
                            set: { raw in
                                vm.configuration.profiles[profileIndex].targetBundleIDs = raw
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .filter { !$0.isEmpty }
                            }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                    Button("选择 App...") {
                        pickAppToBindProfile(profileIndex: profileIndex)
                    }
                    .controlSize(.small)
                }

                if vm.configuration.profiles[profileIndex].targetBundleIDs.contains(where: {
                    $0.lowercased() == FrontmostAppContext.finderBundleID
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                        Text("访达智能区分：在桌面或未选文件时自动呼出「全局轮盘」，仅在访达窗口选中文件时激活此盘")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let conflict = higherPriorityConflict(for: profileIndex) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Text("「\(conflict.bundleID)」已被上方的「\(conflict.winnerName)」优先匹配，当前轮盘不会在该 App 弹出")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                        Spacer(minLength: 4)
                        Button("设为优先") {
                            promoteProfilePriority(profileIndex: profileIndex)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    // MARK: - Style A Continuous Annular Ring Editor Canvas

    private func styleARadialEditorCanvas(
        profileIndex: Int,
        currentLevel: Int,
        items: [WheelItem]
    ) -> some View {
        let profile = vm.configuration.profiles[profileIndex]
        let count = max(1, items.count)
        let step = 360.0 / Double(count)
        let rIn: CGFloat = 52
        let rOut: CGFloat = 164
        let rMid: Double = Double(rIn + rOut) / 2.0
        let selectedIdx = currentActiveItemIndex(in: items)
        let centerAppIcon = currentLevel == 1 ? primaryAppIcon(for: profile) : nil
        let parentTitle = breadcrumbTitles(profileIndex: profileIndex, path: vm.editingSubmenuPath).last

        return ZStack {
            // Open Crystal Stage (NO Glass-on-Glass! Lets the window's unified Prussian -> Crystal-Clear bottom shine straight through!)
            RoundedRectangle(cornerRadius: LGToken.radius2XL, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            LGToken.prussianObsidian.opacity(0.26),
                            LGToken.prussianCore.opacity(0.08),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LGToken.radius2XL, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.14),
                                    Color.white.opacity(0.05),
                                    Color.white.opacity(0.10)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.5
                        )
                )
                .allowsHitTesting(false)

            // LAYER 0: Pure Liquid Glass background disc (strictly native analytic Circle!)
            let wheelClarity = vm.configuration.appearance.glassClarity
            let wheelTopHex = vm.configuration.appearance.gradientTopHex
            let wheelBottomHex = vm.configuration.appearance.gradientBottomHex
            Group {
                if #available(macOS 26.0, *) {
                    GlassEffectContainer(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Color.clear)
                                .frame(width: rOut * 2, height: rOut * 2)
                                .glassEffect(.clear, in: Circle())
                            Circle()
                                .fill(
                                    LinearGradient(
                                        stops: LGToken.prussianFeatherStops(
                                            topHex: wheelTopHex,
                                            bottomHex: wheelBottomHex,
                                            startOpacity: 0.80,
                                            floorOpacity: wheelClarity.wheelFloorOpacity,
                                            anchorFraction: 0.20,
                                            featherFraction: 0.68,
                                            steepness: wheelClarity.steepness
                                        ),
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: rOut * 2, height: rOut * 2)
                        }
                        .shadow(color: LGToken.prussianObsidian.opacity(0.42), radius: 16, y: 6)
                    }
                } else {
                    ZStack {
                        Circle()
                            .fill(.ultraThinMaterial)
                        Circle()
                            .fill(
                                LinearGradient(
                                    stops: LGToken.prussianFeatherStops(
                                        topHex: wheelTopHex,
                                        bottomHex: wheelBottomHex,
                                        startOpacity: 0.80,
                                        floorOpacity: wheelClarity.wheelFloorOpacity,
                                        anchorFraction: 0.20,
                                        featherFraction: 0.68,
                                        steepness: wheelClarity.steepness
                                    ),
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        Circle()
                            .strokeBorder(LGToken.windowTopLitGradient, lineWidth: 0.75)
                    }
                    .frame(width: rOut * 2, height: rOut * 2)
                    .shadow(color: LGToken.prussianObsidian.opacity(0.36), radius: 14, y: 5)
                }
            }
            .allowsHitTesting(false)
            .zIndex(0)

            // LAYER 1: Crisp Foreground (Highlights, Dividers, Clickable Slices, Center Hub)
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(0.36), lineWidth: 0.75)
                    .frame(width: rOut * 2, height: rOut * 2)
                Circle()
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                    .frame(width: rIn * 2, height: rIn * 2)

                // Highlighted slice wedge (and live drag-drop target indicator!)
                if let idx = selectedIdx, idx < items.count {
                    let startDeg = Double(idx) * step - step / 2.0
                    let itemTint = items[idx].tintHex.flatMap { Color(hex: $0) } ?? Color.accentColor
                    let wedge = ConcentricArcBandShape(
                        innerRadius: rIn + 1.5,
                        outerRadius: rOut - 1.5,
                        startDegrees: startDeg + 0.8,
                        endDegrees: startDeg + step - 0.8,
                        cornerRadius: 8
                    )
                    wedge.fill(itemTint.opacity(0.24))
                    wedge.stroke(itemTint.opacity(0.78), lineWidth: 1.4)
                }

                if let dropIdx = vm.draggingOverIndex,
                   let fromIdx = vm.draggingFromIndex,
                   dropIdx != fromIdx,
                   dropIdx < items.count
                {
                    let startDeg = Double(dropIdx) * step - step / 2.0
                    let dropWedge = ConcentricArcBandShape(
                        innerRadius: rIn + 2,
                        outerRadius: rOut - 2,
                        startDegrees: startDeg + 1.0,
                        endDegrees: startDeg + step - 1.0,
                        cornerRadius: 8
                    )
                    dropWedge.fill(Color.cyan.opacity(0.18))
                    dropWedge.stroke(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 2, dash: [5, 3])
                    )
                }

                // 0.5pt hairline radial dividers
                RadialDividersShape(
                    innerRadius: rIn + 4,
                    outerRadius: rOut - 4,
                    anglesDegrees: (0..<count).map { Double($0) * step - step / 2.0 }
                )
                .stroke(Color.primary.opacity(0.15), lineWidth: 0.5)

                // Interactive slice targets with direct Drag-to-Reorder!
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    let angleDeg = RadialGeometry.sliceCenterDegrees(index: idx, sliceCount: count)
                    let pt = RadialGeometry.swiftUIPoint(angleDegrees: angleDeg, radius: rMid)
                    let isSelected = item.id == vm.selectedItemID
                    let isDraggingThis = vm.draggingFromIndex == idx

                    VStack(spacing: 3) {
                        ZStack {
                            editorSliceIconView(for: item, isSelected: isSelected)
                            if item.isStaticSubmenu {
                                Image(systemName: "chevron.right.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tint)
                                    .offset(x: 17, y: -12)
                            }
                        }
                        Text(item.title)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(Color.white.opacity(0.96))
                            .lgGlassTextShadow()
                            .lineLimit(1)
                            .frame(maxWidth: 68)
                        if let badge = shortActionBadge(for: item.action) {
                            Text(badge)
                                .font(.system(size: 8.5, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.76))
                                .lgGlassTextShadow()
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 72, height: 64)
                    .scaleEffect(isDraggingThis ? 1.12 : 1.0)
                    .opacity(isDraggingThis ? 0.88 : 1.0)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        if currentLevel < 3 && item.isStaticSubmenu {
                            enterSubmenu(parentItem: item)
                        }
                    }
                    .onTapGesture(count: 1) {
                        vm.selectedItemID = item.id
                        vm.sliceHotkeyRecorder.stop()
                    }
                    .contextMenu {
                        if currentLevel < 3 {
                            if item.isStaticSubmenu {
                                Button(L10n.t("进入第 \(currentLevel + 1) 级子分组", "Open Level-\(currentLevel + 1) Group")) {
                                    enterSubmenu(parentItem: item)
                                }
                            } else {
                                Button(L10n.t("转换为第 \(currentLevel + 1) 级子分组", "Convert to Level-\(currentLevel + 1) Group")) {
                                    convertSelectedToSubmenu(profileIndex: profileIndex, itemIndex: idx)
                                }
                            }
                        }
                        if !item.isSubmenu {
                            Button(L10n.t("测试执行", "Test Action")) {
                                onTestAction(item)
                            }
                        }
                        Button(L10n.t("复制扇区", "Duplicate Slice")) {
                            duplicateSlice(profileIndex: profileIndex, at: idx)
                        }
                        .disabled(items.count >= 12)
                        Divider()
                        Button(L10n.t("前移扇区", "Move Left")) {
                            moveSlice(profileIndex: profileIndex, from: idx, delta: -1)
                        }
                        .disabled(idx == 0)
                        Button(L10n.t("后移扇区", "Move Right")) {
                            moveSlice(profileIndex: profileIndex, from: idx, delta: 1)
                        }
                        .disabled(idx >= items.count - 1)
                        Divider()
                        Button(L10n.t("删除扇区", "Delete Slice"), role: .destructive) {
                            removeSlice(profileIndex: profileIndex, at: idx)
                        }
                        .disabled(currentLevel == 1 && items.count <= 2)
                    }
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in
                                if vm.draggingFromIndex == nil {
                                    vm.draggingFromIndex = idx
                                    vm.selectedItemID = item.id
                                    vm.sliceHotkeyRecorder.stop()
                                }
                                vm.dragTranslation = value.translation
                                // Compute pointer vector relative to wheel center (in AppKit +Y up coords)
                                let draggedX = pt.x + value.translation.width
                                let draggedY = -(pt.y + value.translation.height)
                                let resolved = RadialGeometry.resolveSliceIndex(
                                    origin: .zero,
                                    cursor: Point2D(x: draggedX, y: draggedY),
                                    sliceCount: count,
                                    deadZoneRadius: 24,
                                    previousIndex: vm.draggingOverIndex,
                                    hysteresisDegrees: 2.0
                                )
                                vm.draggingOverIndex = resolved
                            }
                            .onEnded { _ in
                                if let from = vm.draggingFromIndex,
                                   let to = vm.draggingOverIndex,
                                   from != to
                                {
                                    reorderSlice(profileIndex: profileIndex, from: from, to: to)
                                }
                                vm.draggingFromIndex = nil
                                vm.draggingOverIndex = nil
                                vm.dragTranslation = .zero
                            }
                    )
                    .offset(
                        x: pt.x + (isDraggingThis ? vm.dragTranslation.width : 0),
                        y: pt.y + (isDraggingThis ? vm.dragTranslation.height : 0)
                    )
                    .zIndex(isDraggingThis ? 10 : 1)
                }

                // Center Hub
                Button {
                    if currentLevel > 1 {
                        navigateUpOneLevel(profileIndex: profileIndex)
                    } else if !profile.isGlobalDefault {
                        pickAppToBindProfile(profileIndex: profileIndex)
                    } else {
                        pickAppAndAddProfile()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(.ultraThinMaterial)
                        Circle()
                            .fill(LGToken.prussianObsidian.opacity(0.42))

                        if let parentTitle {
                            VStack(spacing: 2) {
                                Image(systemName: "chevron.backward")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(red: 0.48, green: 0.72, blue: 1.0))
                                Text(parentTitle)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.95))
                                    .lineLimit(1)
                                Text("返回第 \(currentLevel - 1) 级")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(Color.white.opacity(0.72))
                            }
                            .padding(.horizontal, 6)
                        } else if let centerAppIcon {
                            Image(nsImage: centerAppIcon)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .frame(width: 42, height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
                        } else {
                            VStack(spacing: 1) {
                                Image(nsImage: BrandIcon.appIconImage)
                                    .resizable()
                                    .interpolation(.high)
                                    .scaledToFit()
                                    .frame(width: 36, height: 36)
                                Text("全局")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.86))
                                    .lgGlassTextShadow()
                            }
                        }
                    }
                    .frame(width: 78, height: 78)
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.40), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
                }
                .buttonStyle(.plain)
                .help(
                    currentLevel > 1
                        ? "点击返回上一级轮盘"
                        : (profile.isGlobalDefault ? "点击选择一个 App 创建专属轮盘" : "点击更换绑定的应用程序")
                )
            }
            .zIndex(1)
        }
        .frame(minHeight: 400)
    }

    @ViewBuilder
    private func editorSliceIconView(for item: WheelItem, isSelected: Bool) -> some View {
        switch item.icon {
        case .sfSymbol(let name):
            Image(systemName: name)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(isSelected ? (item.tintHex.flatMap { Color(hex: $0) } ?? Color.accentColor) : Color.primary)
        case .emoji(let emoji):
            Text(emoji)
                .font(.system(size: 22))
        case .svgCode(let code):
            if let img = IconCache.shared.svgImage(code: code) {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 26, height: 26)
            } else {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 18))
            }
        case .appBundle(let bundleID):
            if let img = IconCache.shared.appIcon(bundleID: bundleID) {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 20))
            }
        case .customImage(let path):
            if let img = IconCache.shared.customImage(path: path) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 19))
            }
        }
    }

    // MARK: - Right Slice Inspector (Shared for Levels 1, 2, and 3)

    private func sliceInspector(
        itemBinding: Binding<WheelItem>,
        itemIndex: Int,
        currentLevel: Int,
        profileIndex: Int
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header: Icon badge + "扇区设置" + Test Action
                HStack(spacing: 10) {
                    editorSliceIconView(for: itemBinding.wrappedValue, isSelected: true)
                        .frame(width: 34, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                                .fill(themeAccentColor.opacity(0.32))
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("扇区设置", "Slice Inspector"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(LGToken.inkPrimary)
                        Text(L10n.t("第 \(currentLevel) 级 · 扇区 #\(itemIndex + 1)", "Level \(currentLevel) · Slice #\(itemIndex + 1)"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(LGToken.inkSecondary)
                    }
                    Spacer()
                    if !itemBinding.wrappedValue.isSubmenu {
                        Button {
                            onTestAction(itemBinding.wrappedValue)
                        } label: {
                            Label(L10n.t("测试", "Test"), systemImage: "play.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                        .help(L10n.t("立即测试执行该扇区动作", "Run this slice action immediately"))
                    }
                }

                // Segmented Sub-Tabs: Action | Appearance (follows theme accent color!)
                HStack(spacing: 3) {
                    ForEach(EditorViewModel.InspectorTab.allCases) { subTab in
                        let isSelected = vm.inspectorTab == subTab
                        Button {
                            vm.inspectorTab = subTab
                        } label: {
                            Text(subTab.title)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.white : LGToken.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: LGToken.controlSM)
                                .background(
                                    RoundedRectangle(cornerRadius: LGToken.radiusXS, style: .continuous)
                                        .fill(isSelected ? themeAccentColor.opacity(0.90) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                        .fill(LGToken.segmentTrackFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )

                if vm.inspectorTab == .action {
                    // Single-layer Inset Card for Action Settings (No Glass-on-Glass)
                    LGInsetCard(cornerRadius: LGToken.radiusLG, padding: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                Text(L10n.t("名称", "Name"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(LGToken.inkSecondary)
                                    .frame(width: 40, alignment: .leading)
                                TextField(L10n.t("扇区显示标题", "Slice Title"), text: itemBinding.title)
                                    .textFieldStyle(.roundedBorder)
                            }

                            HStack(spacing: 10) {
                                Text(L10n.t("类型", "Type"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(LGToken.inkSecondary)
                                    .frame(width: 40, alignment: .leading)
                                actionTypePicker(binding: itemBinding.action, allowSubmenu: currentLevel < 3)
                                    .labelsHidden()
                            }

                            LGHairlineDivider(horizontalInset: 0)

                            actionDetailEditor(
                                binding: itemBinding.action,
                                itemBinding: itemBinding,
                                currentLevel: currentLevel
                            )
                        }
                    }

                    // Quick shortcut card to jump to Appearance or More Options (matches reference mockup)
                    LGInsetCard(cornerRadius: LGToken.radiusLG, padding: 12) {
                        VStack(spacing: 10) {
                            Button {
                                vm.inspectorTab = .appearance
                            } label: {
                                HStack {
                                    Label(L10n.t("图标与颜色", "Icon & Color"), systemImage: "photo.on.rectangle.angled")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(LGToken.inkPrimary)
                                    Spacer()
                                    if let hex = itemBinding.wrappedValue.tintHex, let c = Color(hex: hex) {
                                        Circle()
                                            .fill(c)
                                            .frame(width: 12, height: 12)
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(LGToken.inkTertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            LGHairlineDivider(horizontalInset: 0)

                            DisclosureGroup(isExpanded: $vm.showMoreSliceOptions) {
                                let currentList = itemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Button {
                                            duplicateSlice(profileIndex: profileIndex, at: itemIndex)
                                        } label: {
                                            Label(L10n.t("复制扇区", "Duplicate"), systemImage: "doc.on.doc")
                                                .font(.system(size: 11.5, weight: .medium))
                                        }
                                        .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                                        .disabled(currentList.count >= 12)

                                        if currentLevel < 3 && !itemBinding.wrappedValue.isStaticSubmenu {
                                            Button {
                                                convertSelectedToSubmenu(profileIndex: profileIndex, itemIndex: itemIndex)
                                            } label: {
                                                Label(
                                                    L10n.t("建第 \(currentLevel + 1) 级分组", "Make Group"),
                                                    systemImage: "folder.badge.plus"
                                                )
                                                .font(.system(size: 11.5, weight: .medium))
                                            }
                                            .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                                        }
                                    }

                                    Button(role: .destructive) {
                                        removeSlice(profileIndex: profileIndex, at: itemIndex)
                                    } label: {
                                        let labelText: String = {
                                            if case .submenu(let subItems) = itemBinding.wrappedValue.action {
                                                return L10n.t("删除此分组及 \(subItems.count) 个子项", "Delete Group (\(subItems.count) items)")
                                            }
                                            return L10n.t("删除此扇区", "Delete Slice")
                                        }()
                                        Label(labelText, systemImage: "trash")
                                            .font(.system(size: 11.5, weight: .medium))
                                    }
                                    .buttonStyle(LGGlassButtonStyle(variant: .danger, compact: true))
                                    .disabled(currentLevel == 1 && currentList.count <= 2)
                                }
                                .padding(.top, 8)
                            } label: {
                                Label(L10n.t("更多选项", "More Options"), systemImage: "slider.horizontal.3")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(LGToken.inkPrimary)
                            }
                        }
                    }
                } else {
                    // Dedicated Appearance Tab: full uncluttered Icon & Color Picker!
                    LGInsetCard(cornerRadius: LGToken.radiusLG, padding: 14) {
                        AppleIconColorPickerView(
                            icon: itemBinding.icon,
                            tintHex: itemBinding.tintHex,
                            state: vm.iconColorPickerState
                        ) {
                            pickAppIcon(for: itemBinding)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private func actionTypePicker(binding: Binding<ActionPayload>, allowSubmenu: Bool) -> some View {
        Picker("动作类型", selection: Binding<String>(
            get: { actionKindTag(binding.wrappedValue) },
            set: { newTag in
                vm.sliceHotkeyRecorder.stop()
                switch newTag {
                case "hotkey": binding.wrappedValue = .hotkey(keyCode: 8, modifiers: ModifierMask.command)
                case "app": binding.wrappedValue = .launchOrToggleApp(bundleID: "com.apple.Safari", appPath: nil)
                case "path": binding.wrappedValue = .openPath(path: "~/Downloads", withAppBundleID: nil)
                case "url": binding.wrappedValue = .openURL(template: "https://www.google.com/search?q={selection}")
                case "snippet": binding.wrappedValue = .pasteSnippet(text: "", restoreClipboard: true)
                case "transform": binding.wrappedValue = .transformClipboard(rule: .cleanPDFLineBreaks, autoPaste: true)
                case "window": binding.wrappedValue = .windowAction(.leftHalf)
                case "system": binding.wrappedValue = .systemAction(.colorSamplerHex)
                case "office": binding.wrappedValue = .officeAction(.formatDocx(.universityOfficialDoc))
                case "shiying": binding.wrappedValue = .shiyingAction(.saveToSheying)
                case "network": binding.wrappedValue = .networkAction(.toggleFrontmostAppOffline)
                case "menu": binding.wrappedValue = .appMenuCommand(menuPath: "文件 > 导出")
                case "macro": binding.wrappedValue = .macro(steps: [
                    MacroStep(title: "步骤 1：窗口左半屏", delayAfterMs: 120, action: .windowAction(.leftHalf)),
                    MacroStep(title: "步骤 2：区域截图", delayAfterMs: 0, action: .systemAction(.screenshotToClipboard))
                ])
                case "shortcut": binding.wrappedValue = .runAppleShortcut(name: "", passSelection: false)
                case "shell": binding.wrappedValue = .runShellCommand(command: "")
                case "recentFiles": binding.wrappedValue = .recentFilesGroup(folderPath: "~/Downloads", limit: 6)
                case "clipboardHistory": binding.wrappedValue = .clipboardHistoryGroup(limit: 6)
                case "submenu": binding.wrappedValue = .submenu(items: [
                    WheelItem(title: "子项 1", icon: .sfSymbol("star"), action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)),
                    WheelItem(title: "子项 2", icon: .sfSymbol("sparkles"), action: .systemAction(.colorSamplerHex))
                ])
                default: break
                }
            }
        )) {
            Text("模拟快捷键（按键录制）").tag("hotkey")
            Text("启动 / 切换应用程序").tag("app")
            if allowSubmenu {
                Text("多级分组弧带（自由打组）").tag("submenu")
                Text("动态分组：文件夹最近文件").tag("recentFiles")
                Text("动态分组：剪贴板最近复制").tag("clipboardHistory")
            }
            Text("多步工作区连招 (Workspace Macro)").tag("macro")
            Text("直达 App 顶部菜单命令").tag("menu")
            Text("窗口快速分屏（左/右/铺满/居中）").tag("window")
            Text("系统效率工具（取色/截图/外观/静音）").tag("system")
            Text("办公文档自动化（转图/解压/Word排版/PDF/OCR）").tag("office")
            Text("拾影 · 网页采集插件（Chrome → 捨影 / Eagle）").tag("shiying")
            Text(L10n.t("应用断网管控（离线沙盒 / 防火墙）", "App Network Blocker (Offline Sandbox / Firewall)")).tag("network")
            Text("打开文件 / 文件夹").tag("path")
            Text("打开网址（支持 {selection}）").tag("url")
            Text("插入文本片段").tag("snippet")
            Text("剪贴板文本清洗").tag("transform")
            Text("运行 Apple 快捷指令").tag("shortcut")
            Text("运行 Shell 命令").tag("shell")
        }
    }

    @ViewBuilder
    private func actionDetailEditor(
        binding: Binding<ActionPayload>,
        itemBinding: Binding<WheelItem>,
        currentLevel: Int
    ) -> some View {
        switch binding.wrappedValue {
        case .hotkey(let keyCode, let modifiers):
            VStack(alignment: .leading, spacing: 8) {
                Text("点击下方框后，直接在键盘按下组合键即可录制：")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HotkeyRecorderButton(
                    keyCode: keyCode,
                    modifiers: modifiers,
                    recorder: vm.sliceHotkeyRecorder
                ) { newCode, newMods in
                    binding.wrappedValue = .hotkey(keyCode: newCode, modifiers: newMods)
                }
            }

        case .launchOrToggleApp(let bundleID, let appPath):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let img = IconCache.shared.appIcon(bundleID: bundleID) {
                        Image(nsImage: img)
                            .resizable()
                            .frame(width: 24, height: 24)
                    }
                    Button("从「应用程序」选择 App...") {
                        pickAppForAction(itemBinding: itemBinding)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                TextField("Bundle ID", text: Binding(
                    get: { bundleID },
                    set: { binding.wrappedValue = .launchOrToggleApp(bundleID: $0, appPath: appPath) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)

                TextField("应用路径（可选）", text: Binding(
                    get: { appPath ?? "" },
                    set: { binding.wrappedValue = .launchOrToggleApp(bundleID: bundleID, appPath: $0.isEmpty ? nil : $0) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)
            }

        case .appMenuCommand(let menuPath):
            VStack(alignment: .leading, spacing: 6) {
                TextField("菜单路径（用 > 分隔，如：图层 > 栅格化 或 File > Export）", text: Binding(
                    get: { menuPath },
                    set: { binding.wrappedValue = .appMenuCommand(menuPath: $0) }
                ))
                .textFieldStyle(.roundedBorder)
                Text("无需软件内置快捷键，直接通过辅助功能触发当前前台 App 的顶部菜单栏命令（支持 Affinity / Safari / VS Code 等）。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        case .macro(let steps):
            VStack(alignment: .leading, spacing: 8) {
                Text("松手后按顺序自动执行以下全部步骤（一键搭建工作区）：")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                ForEach(Array(steps.enumerated()), id: \.element.id) { sIdx, step in
                    HStack(spacing: 6) {
                        Text("\(sIdx + 1).")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Text("\(step.action.kindLabel) · 间隔 \(step.delayAfterMs)ms")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            var updated = steps
                            updated.remove(at: sIdx)
                            binding.wrappedValue = .macro(steps: updated)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.5)))
                }

                HStack(spacing: 6) {
                    Button("+ 打开 App") {
                        if let app = runAppOpenPanel(allowsMultiple: false).first {
                            var updated = steps
                            updated.append(MacroStep(
                                title: "打开 \(app.name)",
                                delayAfterMs: 250,
                                action: .launchOrToggleApp(bundleID: app.bundleID, appPath: app.path)
                            ))
                            binding.wrappedValue = .macro(steps: updated)
                        }
                    }
                    .controlSize(.small)

                    Button("+ 打开目录") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            var updated = steps
                            updated.append(MacroStep(
                                title: "打开 \(url.lastPathComponent)",
                                delayAfterMs: 180,
                                action: .openPath(path: url.path, withAppBundleID: nil)
                            ))
                            binding.wrappedValue = .macro(steps: updated)
                        }
                    }
                    .controlSize(.small)

                    Menu("+ 系统/分屏") {
                        ForEach(WindowActionKind.allCases, id: \.self) { wk in
                            Button(wk.displayName) {
                                var updated = steps
                                updated.append(MacroStep(title: wk.displayName, delayAfterMs: 120, action: .windowAction(wk)))
                                binding.wrappedValue = .macro(steps: updated)
                            }
                        }
                        Divider()
                        ForEach(SystemActionKind.allCases, id: \.self) { sk in
                            Button(sk.displayName) {
                                var updated = steps
                                updated.append(MacroStep(title: sk.displayName, delayAfterMs: 120, action: .systemAction(sk)))
                                binding.wrappedValue = .macro(steps: updated)
                            }
                        }
                    }
                    .controlSize(.small)
                }
            }

        case .recentFilesGroup(let folderPath, let limit):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("扫描文件夹（如 ~/Downloads）", text: Binding(
                        get: { folderPath },
                        set: { binding.wrappedValue = .recentFilesGroup(folderPath: $0, limit: limit) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                    Button("选择目录...") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            binding.wrappedValue = .recentFilesGroup(folderPath: url.path, limit: limit)
                        }
                    }
                    .controlSize(.small)
                }
                Stepper("动态展示最近 \(limit) 个文件", value: Binding(
                    get: { limit },
                    set: { binding.wrappedValue = .recentFilesGroup(folderPath: folderPath, limit: $0) }
                ), in: 2...8)
                Text("划入此扇区时自动在外侧展开该目录最新修改的文件弧带，松手直接打开。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        case .clipboardHistoryGroup(let limit):
            VStack(alignment: .leading, spacing: 8) {
                Stepper("动态展示最近 \(limit) 条复制记录", value: Binding(
                    get: { limit },
                    set: { binding.wrappedValue = .clipboardHistoryGroup(limit: $0) }
                ), in: 2...8)
                Text("自动记录最近复制的文字、色值与链接（自动跳过密码等敏感内容），划入此扇区外侧即展开历史快贴弧带。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        case .windowAction(let kind):
            Picker("窗口排布动作", selection: Binding(
                get: { kind },
                set: { binding.wrappedValue = .windowAction($0) }
            )) {
                ForEach(WindowActionKind.allCases, id: \.self) { k in
                    Text(k.displayName).tag(k)
                }
            }

        case .systemAction(let kind):
            VStack(alignment: .leading, spacing: 6) {
                Picker("系统工具动作", selection: Binding(
                    get: { kind },
                    set: { binding.wrappedValue = .systemAction($0) }
                )) {
                    ForEach(SystemActionKind.allCases, id: \.self) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                if kind == .colorSamplerHex {
                    Text("触发后呼出 macOS 原生放大镜取色器，点击屏幕任意像素即自动复制 #HEX 色值到剪贴板。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

        case .officeAction(let officeKind):
            officeActionDetailEditor(officeKind: officeKind, binding: binding)

        case .shiyingAction(let shiyingKind):
            VStack(alignment: .leading, spacing: 8) {
                Picker("拾影插件动作", selection: Binding<ShiYingActionKind>(
                    get: { shiyingKind },
                    set: { newKind in
                        binding.wrappedValue = .shiyingAction(newKind)
                        itemBinding.wrappedValue.icon = .sfSymbol(newKind.symbolName)
                    }
                )) {
                    ForEach(ShiYingActionKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                Text("通过 ⌃⇧Y 指令通道联动「拾影 v1.7.4+」Chrome 扩展，原地触发且自动还原原剪贴板。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        case .networkAction(let netKind):
            VStack(alignment: .leading, spacing: 8) {
                Picker(L10n.t("网络管控动作", "Network Action"), selection: Binding<NetworkActionKind>(
                    get: { netKind },
                    set: { newKind in
                        binding.wrappedValue = .networkAction(newKind)
                        itemBinding.wrappedValue.icon = .sfSymbol(newKind == .relaunchFrontmostOnline ? "wifi" : "wifi.slash")
                    }
                )) {
                    ForEach(NetworkActionKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                Text(L10n.t(
                    "macOS 离线沙盒模式会通过系统 deny network* 规则断网重启目标 App（阻断出站与入站），无需付费证书；点击「网络管控」标签可集中管理所有应用。",
                    "macOS Offline Sandbox relaunches the target app under macOS deny network* rules (blocks both outbound & inbound without a paid developer cert)."
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

        case .runAppleShortcut(let name, let passSelection):
            VStack(alignment: .leading, spacing: 8) {
                TextField("快捷指令名称（与 Apple 快捷指令 App 完全一致）", text: Binding(
                    get: { name },
                    set: { binding.wrappedValue = .runAppleShortcut(name: $0, passSelection: passSelection) }
                ))
                .textFieldStyle(.roundedBorder)
                Toggle("将当前选中文本作为输入传给快捷指令", isOn: Binding(
                    get: { passSelection },
                    set: { binding.wrappedValue = .runAppleShortcut(name: name, passSelection: $0) }
                ))
            }

        case .runShellCommand(let command):
            VStack(alignment: .leading, spacing: 6) {
                Text("Shell 命令（可用环境变量 $PRISMWHEEL_CLIPBOARD）：")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                TextEditor(text: Binding(
                    get: { command },
                    set: { binding.wrappedValue = .runShellCommand(command: $0) }
                ))
                .font(.system(.caption, design: .monospaced))
                .frame(height: 68)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))
            }

        case .openPath(let path, let withApp):
            HStack {
                TextField("文件/目录路径（支持 ~）", text: Binding(
                    get: { path },
                    set: { binding.wrappedValue = .openPath(path: $0, withAppBundleID: withApp) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)

                Button("浏览...") {
                    pickFileOrFolder(binding: binding, withApp: withApp)
                }
                .controlSize(.small)
            }

        case .openURL(let template):
            VStack(alignment: .leading, spacing: 6) {
                TextField("URL 模板", text: Binding(
                    get: { template },
                    set: { binding.wrappedValue = .openURL(template: $0) }
                ))
                .textFieldStyle(.roundedBorder)
                Text("可使用 {selection}（当前选中文本）或 {clipboard} 占位符")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        case .pasteSnippet(let text, let restore):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("文本内容（支持 ⌘V 直接粘贴）")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        if let clip = NSPasteboard.general.string(forType: .string), !clip.isEmpty {
                            vm.recordUndoSnapshot()
                            binding.wrappedValue = .pasteSnippet(text: clip, restoreClipboard: restore)
                        }
                    } label: {
                        Label("粘贴剪贴板", systemImage: "doc.on.clipboard")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("将当前系统剪贴板中的纯文本直接填入输入框")

                    if !text.isEmpty {
                        Button("清空") {
                            vm.recordUndoSnapshot()
                            binding.wrappedValue = .pasteSnippet(text: "", restoreClipboard: restore)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }

                TextEditor(text: Binding(
                    get: { text },
                    set: { binding.wrappedValue = .pasteSnippet(text: $0, restoreClipboard: restore) }
                ))
                .font(.body)
                .frame(height: 96)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))

                Toggle("粘贴后自动恢复原剪贴板", isOn: Binding(
                    get: { restore },
                    set: { binding.wrappedValue = .pasteSnippet(text: text, restoreClipboard: $0) }
                ))
            }

        case .transformClipboard(let rule, let autoPaste):
            VStack(alignment: .leading, spacing: 8) {
                Picker("清洗规则", selection: Binding(
                    get: { rule },
                    set: { binding.wrappedValue = .transformClipboard(rule: $0, autoPaste: autoPaste) }
                )) {
                    ForEach(TextTransformRule.allCases, id: \.self) { r in
                        Text(r.displayName).tag(r)
                    }
                }
                Toggle("清洗后自动替换粘贴", isOn: Binding(
                    get: { autoPaste },
                    set: { binding.wrappedValue = .transformClipboard(rule: rule, autoPaste: $0) }
                ))
            }

        case .submenu(let subItems):
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t(
                    "此分组当前包含 \(subItems.count) 个第 \(currentLevel + 1) 级弧带扇区。指针滑入此扇区即可立即在外圈绽放弯月玻璃弧带。",
                    "This group contains \(subItems.count) Level-\(currentLevel + 1) arc slices. Glide into it to fan out the glass arc."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)

                Button {
                    enterSubmenu(parentItem: itemBinding.wrappedValue)
                } label: {
                    HStack {
                        Image(systemName: "circle.hexagongrid.fill")
                        Text(L10n.t(
                            "进入「\(itemBinding.wrappedValue.title)」编辑第 \(currentLevel + 1) 级弧带",
                            "Edit \"\(itemBinding.wrappedValue.title)\" Level-\(currentLevel + 1) Arc"
                        ))
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    @ViewBuilder
    private func officeActionDetailEditor(
        officeKind: OfficeActionKind,
        binding: Binding<ActionPayload>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("办公工具", selection: Binding<String>(
                get: { officeKindTag(officeKind) },
                set: { tag in
                    switch tag {
                    case "img": binding.wrappedValue = .officeAction(.convertImages(format: .jpeg, maxWidth: nil))
                    case "unzip": binding.wrappedValue = .officeAction(.batchUnzip)
                    case "zip": binding.wrappedValue = .officeAction(.compressToZip)
                    case "wordpdf": binding.wrappedValue = .officeAction(.wordToPDF)
                    case "docx": binding.wrappedValue = .officeAction(.formatDocx(.universityOfficialDoc))
                    case "mergepdf": binding.wrappedValue = .officeAction(.mergePDFsAndImages)
                    case "compresspdf": binding.wrappedValue = .officeAction(.compressPDF(quality: 0.65))
                    case "ocr": binding.wrappedValue = .officeAction(.screenshotOCR(cleanLineBreaks: true))
                    case "prefixdate": binding.wrappedValue = .officeAction(.batchPrefixDate)
                    case "archive": binding.wrappedValue = .officeAction(.archiveToDatedFolder)
                    case "copypaths": binding.wrappedValue = .officeAction(.copySelectedPaths)
                    default: break
                    }
                }
            )) {
                Text("图片格式转换与缩放").tag("img")
                Text("批量解压缩（独立文件夹）").tag("unzip")
                Text("打包选中文件为 ZIP").tag("zip")
                Text("Word / Pages 文档导出 PDF").tag("wordpdf")
                Text("学校标准 Word (.docx) 一键排版").tag("docx")
                Text("多图 / PDF 一键合订").tag("mergepdf")
                Text("PDF 轻量瘦身压缩").tag("compresspdf")
                Text("离线截图 OCR 识字").tag("ocr")
                Text("批量加今日日期前缀").tag("prefixdate")
                Text("归档到今日文件夹").tag("archive")
                Text("复制选中文件路径清单").tag("copypaths")
            }

            switch officeKind {
            case .convertImages(let fmt, let maxWidth):
                Picker("输出格式", selection: Binding(
                    get: { fmt },
                    set: { binding.wrappedValue = .officeAction(.convertImages(format: $0, maxWidth: maxWidth)) }
                )) {
                    ForEach(ImageOutputFormat.allCases, id: \.self) { f in
                        Text(f.displayName).tag(f)
                    }
                }
                Toggle("限制最大宽度（适合发文档/网页压缩）", isOn: Binding(
                    get: { maxWidth != nil },
                    set: { on in
                        binding.wrappedValue = .officeAction(.convertImages(format: fmt, maxWidth: on ? 1920 : nil))
                    }
                ))
                if let maxW = maxWidth {
                    Stepper("最大宽度：\(maxW) px", value: Binding(
                        get: { maxW },
                        set: { binding.wrappedValue = .officeAction(.convertImages(format: fmt, maxWidth: $0)) }
                    ), in: 640...4096, step: 160)
                }

            case .formatDocx(let spec):
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Button("国标公文/申报书") {
                            binding.wrappedValue = .officeAction(.formatDocx(.universityOfficialDoc))
                        }
                        .controlSize(.small)
                        Button("高校论文/报告") {
                            binding.wrappedValue = .officeAction(.formatDocx(.universityAcademicPaper))
                        }
                        .controlSize(.small)
                    }

                    HStack(spacing: 6) {
                        TextField("主标题字体", text: Binding(
                            get: { spec.titleFont },
                            set: { var s = spec; s.titleFont = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        Stepper("\(Int(spec.titleSizePt))pt", value: Binding(
                            get: { spec.titleSizePt },
                            set: { var s = spec; s.titleSizePt = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ), in: 12...36, step: 1)
                        .font(.caption)
                    }

                    HStack(spacing: 6) {
                        TextField("正文字体", text: Binding(
                            get: { spec.bodyFont },
                            set: { var s = spec; s.bodyFont = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        Stepper("\(Int(spec.bodySizePt))pt", value: Binding(
                            get: { spec.bodySizePt },
                            set: { var s = spec; s.bodySizePt = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ), in: 9...24, step: 1)
                        .font(.caption)
                    }

                    HStack(spacing: 6) {
                        TextField("一级标题字体", text: Binding(
                            get: { spec.heading1Font },
                            set: { var s = spec; s.heading1Font = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        TextField("二级标题字体", text: Binding(
                            get: { spec.heading2Font },
                            set: { var s = spec; s.heading2Font = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    }

                    Stepper("固定行距：\(Int(spec.lineSpacingPt)) 磅", value: Binding(
                        get: { spec.lineSpacingPt },
                        set: { var s = spec; s.lineSpacingPt = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                    ), in: 14...42, step: 1)
                    .font(.caption)

                    Stepper("正文首行缩进：\(spec.firstLineIndentChars) 字符", value: Binding(
                        get: { spec.firstLineIndentChars },
                        set: { var s = spec; s.firstLineIndentChars = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                    ), in: 0...4)
                    .font(.caption)

                    HStack(spacing: 4) {
                        Text("页边距(cm)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        marginField("上", value: spec.marginTopCm) { v in
                            var s = spec; s.marginTopCm = v; binding.wrappedValue = .officeAction(.formatDocx(s))
                        }
                        marginField("下", value: spec.marginBottomCm) { v in
                            var s = spec; s.marginBottomCm = v; binding.wrappedValue = .officeAction(.formatDocx(s))
                        }
                        marginField("左", value: spec.marginLeftCm) { v in
                            var s = spec; s.marginLeftCm = v; binding.wrappedValue = .officeAction(.formatDocx(s))
                        }
                        marginField("右", value: spec.marginRightCm) { v in
                            var s = spec; s.marginRightCm = v; binding.wrappedValue = .officeAction(.formatDocx(s))
                        }
                    }

                    Toggle("自动清除多余空行与杂乱底色", isOn: Binding(
                        get: { spec.removeBlankLines },
                        set: { var s = spec; s.removeBlankLines = $0; binding.wrappedValue = .officeAction(.formatDocx(s)) }
                    ))
                    .font(.caption)

                    Text("安全保证：始终在同目录生成 *_已规范排版.docx，绝不覆盖原稿。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

            case .compressPDF(let quality):
                Slider(
                    value: Binding(
                        get: { quality },
                        set: { binding.wrappedValue = .officeAction(.compressPDF(quality: $0)) }
                    ),
                    in: 0.35...0.90,
                    step: 0.05
                ) {
                    Text("压缩画质：\(Int(quality * 100))%")
                }

            case .screenshotOCR(let clean):
                Toggle("自动清理识别结果中的多余换行", isOn: Binding(
                    get: { clean },
                    set: { binding.wrappedValue = .officeAction(.screenshotOCR(cleanLineBreaks: $0)) }
                ))
                Text("调用 macOS 原生 Vision 引擎离线识别中英文，零第三方依赖。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

            default:
                Text("在访达选中文件后触发即可直接处理；若未选中文件会自动弹出文件选择框。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func marginField(_ label: String, value: Double, onChange: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            TextField("", value: Binding(get: { value }, set: { onChange(max(0.5, min(6.0, $0))) }), format: .number.precision(.fractionLength(1...2)))
                .textFieldStyle(.roundedBorder)
                .font(.caption2)
                .frame(width: 40)
        }
    }

    private func officeKindTag(_ kind: OfficeActionKind) -> String {
        switch kind {
        case .convertImages: return "img"
        case .batchUnzip: return "unzip"
        case .compressToZip: return "zip"
        case .wordToPDF: return "wordpdf"
        case .formatDocx: return "docx"
        case .mergePDFsAndImages: return "mergepdf"
        case .compressPDF: return "compresspdf"
        case .screenshotOCR: return "ocr"
        case .batchPrefixDate: return "prefixdate"
        case .archiveToDatedFolder: return "archive"
        case .copySelectedPaths: return "copypaths"
        }
    }

    // MARK: - Tab 2: Three Independent Device Trigger Cards + Liquid Glass Appearance (Unified LGInsetCard Design)

    private var triggerAndAppearanceTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Card 1: Liquid Glass Appearance, 3-Tier Clarity & Custom Gradient Colors (Put upfront for instant delight!)
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        settingsCardHeader(
                            icon: "sparkles.rectangle.stack",
                            title: L10n.t("液态玻璃外观与自定义渐变配色", "Liquid Glass Clarity & Custom Gradient Theme"),
                            badge: vm.configuration.appearance.glassClarity.displayName,
                            isActive: true
                        )

                        // 1) Three-tier Glass Bottom Clarity Switch (Ultra Clear 6% / Balanced 18% / Focused 46%)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(L10n.t("玻璃底部通透度", "Glass Bottom Clarity"))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(LGToken.inkPrimary)
                                Spacer()
                                Text("\(Int(round(vm.configuration.appearance.glassClarity.windowFloorOpacity * 100)))% \(L10n.t("底染", "Floor"))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(LGToken.inkSecondary)
                            }

                            Picker("", selection: $vm.configuration.appearance.glassClarity) {
                                ForEach(GlassClarityPreset.allCases, id: \.self) { preset in
                                    Text(preset.displayName).tag(preset)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()

                            Text(vm.configuration.appearance.glassClarity.subtitle)
                                .font(.caption2)
                                .foregroundStyle(LGToken.inkSecondary)
                        }

                        LGHairlineDivider(horizontalInset: 0)

                        // 2) Custom Gradient Colors (6 Curated Presets + Top/Bottom ColorPickers + Live Preview)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(L10n.t("渐变主题色（窗口、强调色与悬浮轮盘实时联动）", "Gradient Theme Colors (Live Window, Accent & Wheel)"))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(LGToken.inkPrimary)
                                Spacer()
                                if vm.configuration.appearance.gradientTopHex.uppercased() != AppearanceConfig.defaultGradientTopHex
                                    || vm.configuration.appearance.gradientBottomHex.uppercased() != AppearanceConfig.defaultGradientBottomHex
                                {
                                    Button(L10n.t("恢复普蓝默认", "Reset Prussian")) {
                                        vm.configuration.appearance.gradientTopHex = AppearanceConfig.defaultGradientTopHex
                                        vm.configuration.appearance.gradientBottomHex = AppearanceConfig.defaultGradientBottomHex
                                    }
                                    .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                                }
                            }

                            HStack(spacing: 10) {
                                ForEach(LGToken.gradientPresets) { preset in
                                    let isSelected = vm.configuration.appearance.gradientTopHex.uppercased() == preset.topHex.uppercased()
                                        && vm.configuration.appearance.gradientBottomHex.uppercased() == preset.bottomHex.uppercased()
                                    Button {
                                        vm.configuration.appearance.gradientTopHex = preset.topHex
                                        vm.configuration.appearance.gradientBottomHex = preset.bottomHex
                                    } label: {
                                        VStack(spacing: 4) {
                                            Circle()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [
                                                            LGToken.color(fromHex: preset.topHex, fallback: LGToken.prussianObsidian),
                                                            LGToken.color(fromHex: preset.bottomHex, fallback: LGToken.prussianCobalt)
                                                        ],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                                .frame(width: 28, height: 28)
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(
                                                            isSelected ? Color.white : Color.white.opacity(0.24),
                                                            lineWidth: isSelected ? 2 : 0.75
                                                        )
                                                )
                                                .shadow(
                                                    color: isSelected ? LGToken.color(fromHex: preset.bottomHex, fallback: .blue).opacity(0.55) : .clear,
                                                    radius: 5
                                                )

                                            Text(L10n.t(preset.zhName, preset.enName))
                                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                                                .foregroundStyle(isSelected ? Color.white : LGToken.inkSecondary)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 14) {
                                HStack(spacing: 8) {
                                    ColorPicker(
                                        L10n.t("顶部深色", "Top Anchor"),
                                        selection: Binding(
                                            get: {
                                                LGToken.color(
                                                    fromHex: vm.configuration.appearance.gradientTopHex,
                                                    fallback: LGToken.prussianObsidian
                                                )
                                            },
                                            set: { newColor in
                                                vm.configuration.appearance.gradientTopHex = LGToken.hexString(from: newColor)
                                            }
                                        ),
                                        supportsOpacity: false
                                    )
                                    Text(vm.configuration.appearance.gradientTopHex.uppercased())
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(LGToken.inkSecondary)
                                }

                                Rectangle()
                                    .fill(LGToken.hairlineDivider)
                                    .frame(width: 0.5, height: 16)

                                HStack(spacing: 8) {
                                    ColorPicker(
                                        L10n.t("底部羽化色", "Bottom Tint"),
                                        selection: Binding(
                                            get: {
                                                LGToken.color(
                                                    fromHex: vm.configuration.appearance.gradientBottomHex,
                                                    fallback: LGToken.prussianCobalt
                                                )
                                            },
                                            set: { newColor in
                                                vm.configuration.appearance.gradientBottomHex = LGToken.hexString(from: newColor)
                                            }
                                        ),
                                        supportsOpacity: false
                                    )
                                    Text(vm.configuration.appearance.gradientBottomHex.uppercased())
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(LGToken.inkSecondary)
                                }

                                Spacer(minLength: 4)

                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            stops: LGToken.prussianFeatherStops(
                                                topHex: vm.configuration.appearance.gradientTopHex,
                                                bottomHex: vm.configuration.appearance.gradientBottomHex,
                                                startOpacity: 0.96,
                                                floorOpacity: vm.configuration.appearance.glassClarity.windowFloorOpacity,
                                                anchorFraction: vm.configuration.appearance.glassClarity.anchorFraction,
                                                featherFraction: vm.configuration.appearance.glassClarity.featherFraction,
                                                steepness: vm.configuration.appearance.glassClarity.steepness
                                            ),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: 96, height: 22)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.75)
                                    )
                            }
                        }

                        LGHairlineDivider(horizontalInset: 0)

                        HStack {
                            Text(L10n.t("悬浮轮盘玻璃材质", "Floating Wheel Glass Style"))
                                .font(.subheadline)
                            Spacer()
                            Picker("", selection: $vm.configuration.appearance.glassStyle) {
                                Text(L10n.t("Regular（标准通透）", "Regular (Balanced)")).tag(GlassStyleOption.regular)
                                Text(L10n.t("Clear（极简高折射）", "Clear (Ultra-Clear)")).tag(GlassStyleOption.clear)
                            }
                            .labelsHidden()
                            .frame(width: 200)
                        }

                        Toggle(L10n.t("显示扇区文字标签", "Show Slice Labels"), isOn: $vm.configuration.appearance.showSliceLabels)
                        Toggle(L10n.t("触控板切换扇区/层级微震动反馈（Haptics）", "Haptic Feedback on Slice / Ring Change"), isOn: $vm.configuration.trigger.enableHaptics)

                        DisclosureGroup(L10n.t("高级几何微调", "Advanced Geometry"), isExpanded: $vm.showAdvancedGeometry) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(L10n.t("中心 App 图标死区半径：\(Int(vm.configuration.trigger.deadZoneRadius)) pt", "Center Dead Zone Radius: \(Int(vm.configuration.trigger.deadZoneRadius)) pt"))
                                        .font(.caption)
                                        .foregroundStyle(LGToken.inkSecondary)
                                        .frame(width: 220, alignment: .leading)
                                    Slider(value: $vm.configuration.trigger.deadZoneRadius, in: 26...46, step: 2)
                                }
                                HStack {
                                    Text(L10n.t("一级主环外半径：\(Int(vm.configuration.trigger.ringRadius)) pt", "Ring 1 Outer Radius: \(Int(vm.configuration.trigger.ringRadius)) pt"))
                                        .font(.caption)
                                        .foregroundStyle(LGToken.inkSecondary)
                                        .frame(width: 220, alignment: .leading)
                                    Slider(value: $vm.configuration.trigger.ringRadius, in: 96...132, step: 4)
                                }
                            }
                            .padding(.top, 6)
                        }
                    }
                }

                // Card 2: Keyboard Trigger
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "keyboard",
                            title: L10n.t("键盘呼出", "Keyboard Trigger"),
                            badge: vm.configuration.trigger.keyboardSummary,
                            isActive: vm.configuration.trigger.enableKeyboardTrigger
                        )

                        Toggle(L10n.t("开启键盘呼出", "Enable Keyboard Trigger"), isOn: $vm.configuration.trigger.enableKeyboardTrigger)

                        if vm.configuration.trigger.enableKeyboardTrigger {
                            LGHairlineDivider(horizontalInset: 0)

                            HStack {
                                Text(L10n.t("键盘触发方式", "Keyboard Trigger Style"))
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: $vm.configuration.trigger.kind) {
                                    Text(L10n.t("单修饰键长按（推荐：长按 ⌘ 0.5 秒）", "Hold Single Modifier (Recommended: Hold ⌘ 0.5s)")).tag(TriggerKind.longPressModifier)
                                    Text(L10n.t("快速双击修饰键（如双击 ⌥ 立即弹出）", "Double-Tap Modifier (e.g. Double-Tap ⌥)")).tag(TriggerKind.doubleTapModifier)
                                    Text(L10n.t("组合快捷键（修饰键 + 主键）", "Key Combination (Modifier + Key)")).tag(TriggerKind.hotkeyCombo)
                                }
                                .labelsHidden()
                                .frame(width: 310)
                            }

                            if vm.configuration.trigger.kind == .longPressModifier {
                                HStack {
                                    Text(String(format: L10n.t("长按时长：%.1f 秒", "Hold Duration: %.1fs"), Double(vm.configuration.trigger.holdDurationMs) / 1000.0))
                                        .font(.subheadline)
                                        .frame(width: 150, alignment: .leading)
                                    Slider(
                                        value: Binding(
                                            get: { Double(vm.configuration.trigger.holdDurationMs) },
                                            set: { vm.configuration.trigger.holdDurationMs = Int($0) }
                                        ),
                                        in: 200...1500,
                                        step: 100
                                    )
                                }

                                modifierKeycapsRow(
                                    title: L10n.t("目标修饰键", "Modifier Key"),
                                    mask: $vm.configuration.trigger.modifiers
                                )

                                Text(L10n.t(
                                    "仅在单独按住选中修饰键且未按其他键或点击鼠标时触发，不影响 ⌘C / ⌘V / ⌘Tab。",
                                    "Triggers only when holding the modifier alone with no other keys or clicks; never interferes with ⌘C / ⌘V / ⌘Tab."
                                ))
                                .font(.caption2)
                                .foregroundStyle(LGToken.inkSecondary)
                            } else if vm.configuration.trigger.kind == .doubleTapModifier {
                                modifierKeycapsRow(
                                    title: L10n.t("双击修饰键", "Double-Tap Modifier"),
                                    mask: $vm.configuration.trigger.modifiers
                                )

                                Text(L10n.t(
                                    "在 0.36 秒内连续轻拍两次选中修饰键即可立即弹出轮盘（弹出后保持打开，轻移光标点击触发）。",
                                    "Double-tap the selected modifier within 0.36s to toggle the wheel open, then click a slice."
                                ))
                                .font(.caption2)
                                .foregroundStyle(LGToken.inkSecondary)
                            } else {
                                HotkeyRecorderButton(
                                    keyCode: vm.configuration.trigger.keyCode,
                                    modifiers: vm.configuration.trigger.modifiers,
                                    recorder: vm.globalTriggerRecorder
                                ) { newCode, newMods in
                                    vm.configuration.trigger.keyCode = newCode
                                    vm.configuration.trigger.modifiers = newMods
                                }
                            }

                            if vm.configuration.trigger.kind != .doubleTapModifier {
                                HStack {
                                    Text(L10n.t("按住交互方式", "Interaction Mode"))
                                        .font(.subheadline)
                                    Spacer()
                                    Picker("", selection: $vm.configuration.trigger.mode) {
                                        Text(L10n.t("按住唤起 → 划向扇区 → 松开即执行（推荐）", "Hold → Swipe → Release (Recommended)")).tag(TriggerMode.holdAndRelease)
                                        Text(L10n.t("唤起后保持打开 → 移动光标点击执行", "Toggle Open → Move & Click")).tag(TriggerMode.tapAndClick)
                                    }
                                    .labelsHidden()
                                    .frame(width: 310)
                                }
                            }
                        }
                    }
                }

                // Card 3: Trackpad & Mouse Triggers (Clean 2-section card)
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "hand.tap",
                            title: L10n.t("苹果触控板呼出", "Apple Trackpad Trigger"),
                            badge: vm.configuration.trigger.trackpadSummary,
                            isActive: vm.configuration.trigger.enableTrackpadTrigger
                        )

                        Toggle(L10n.t("开启苹果触控板专属呼出", "Enable Apple Trackpad Trigger"), isOn: $vm.configuration.trigger.enableTrackpadTrigger)

                        if vm.configuration.trigger.enableTrackpadTrigger {
                            HStack {
                                Text(L10n.t("触控板触发手势", "Trackpad Gesture"))
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: $vm.configuration.trigger.trackpadTriggerKind) {
                                    ForEach(TrackpadTriggerKind.allCases, id: \.self) { kind in
                                        Text(kind.displayName).tag(kind)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 310)
                            }

                            if vm.configuration.trigger.trackpadTriggerKind == .forceTouch {
                                Text(L10n.t("提示：用力按下触控板（感受到第二段清脆反馈）立即出盘；建议在「系统设置 → 触控板」关闭“用力点按查询”以避免重叠。", "Press firmly (Force Click) to pop the wheel; disable System Settings -> Trackpad -> Look up for best results."))
                                    .font(.caption2)
                                    .foregroundStyle(LGToken.inkSecondary)
                            } else if vm.configuration.trigger.trackpadTriggerKind == .modifierClick {
                                modifierKeycapsRow(
                                    title: L10n.t("搭配修饰键", "Modifier Key"),
                                    mask: $vm.configuration.trigger.trackpadClickModifiers
                                )

                                if vm.configuration.trigger.enableKeyboardTrigger
                                    && vm.configuration.trigger.kind == .longPressModifier
                                    && vm.configuration.trigger.modifiers == vm.configuration.trigger.trackpadClickModifiers
                                {
                                    Label(L10n.t("建议与键盘长按错开不同修饰键（例如键盘用 ⌘、触控板点按用 ⌥），体验更清爽。", "Use a different modifier from keyboard hold (e.g. ⌘ for keyboard, ⌥ for trackpad)."), systemImage: "info.circle")
                                        .font(.caption2)
                                        .foregroundStyle(LGToken.accentAmber)
                                } else {
                                    Text(L10n.t("按住选中修饰键并轻点触控板即刻出盘（100% 公开 API，零系统手势冲突）。", "Hold the modifier and click the trackpad to open immediately."))
                                        .font(.caption2)
                                        .foregroundStyle(LGToken.inkSecondary)
                                }
                            } else if vm.configuration.trigger.trackpadTriggerKind == .threeFingerTap {
                                Text(L10n.t("单手三指轻拍触控板即出盘，随后单指滑动并点击执行（无需碰键盘）。", "Tap trackpad with three fingers to toggle open, then swipe and click."))
                                    .font(.caption2)
                                    .foregroundStyle(LGToken.inkSecondary)
                            }

                            HStack {
                                Text(L10n.t("触控板呼出目标", "Trackpad Target Profile"))
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: Binding<UUID?>(
                                    get: { vm.configuration.trigger.trackpadTriggerProfileID },
                                    set: { vm.configuration.trigger.trackpadTriggerProfileID = $0 }
                                )) {
                                    Text(L10n.t("跟随当前前台 App 自动切换（默认）", "Follow Frontmost App (Default)")).tag(UUID?.none)
                                    Divider()
                                    ForEach(vm.configuration.profiles) { profile in
                                        Text(L10n.t("固定呼出：\(profile.name)", "Pinned: \(profile.name)")).tag(Optional(profile.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 310)
                            }
                        }

                        LGHairlineDivider(horizontalInset: 0)

                        settingsCardHeader(
                            icon: "computermouse",
                            title: L10n.t("鼠标中键 / 侧键呼出", "Mouse Middle / Side Button"),
                            badge: vm.configuration.trigger.mouseSummary,
                            isActive: vm.configuration.trigger.enableMouseButtonTrigger
                        )

                        Toggle(L10n.t("开启鼠标按键零延迟呼出", "Enable Zero-Latency Mouse Button Trigger"), isOn: $vm.configuration.trigger.enableMouseButtonTrigger)

                        if vm.configuration.trigger.enableMouseButtonTrigger {
                            HStack {
                                Text(L10n.t("鼠标触发按键", "Mouse Button"))
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: $vm.configuration.trigger.mouseButton) {
                                    ForEach(MouseTriggerButton.allCases, id: \.self) { btn in
                                        Text(btn.displayName).tag(btn)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 310)
                            }

                            HStack {
                                Text(L10n.t("鼠标按键呼出目标", "Mouse Target Profile"))
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: Binding<UUID?>(
                                    get: { vm.configuration.trigger.mouseTriggerProfileID },
                                    set: { vm.configuration.trigger.mouseTriggerProfileID = $0 }
                                )) {
                                    Text(L10n.t("跟随当前前台 App 自动切换（默认）", "Follow Frontmost App (Default)")).tag(UUID?.none)
                                    Divider()
                                    ForEach(vm.configuration.profiles) { profile in
                                        Text(L10n.t("固定呼出：\(profile.name)", "Pinned: \(profile.name)")).tag(Optional(profile.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 310)
                            }
                        }
                    }
                }

                // Card 4: System Integration, Language & Full Configuration Backup
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "gearshape.2",
                            title: L10n.t("系统集成、语言与整套配置备份", "System, Language & Full Backup"),
                            badge: "\(vm.configuration.profiles.count) \(L10n.t("套场景", "Profiles"))",
                            isActive: true
                        )

                        HStack {
                            Text(L10n.t("界面语言 (Language)", "UI Language (语言)"))
                                .font(.subheadline)
                            Spacer()
                            Picker("", selection: Binding(
                                get: { vm.configuration.language },
                                set: { newLang in
                                    L10n.current = newLang
                                    vm.configuration.language = newLang
                                    saveNow()
                                }
                            )) {
                                ForEach(AppLanguage.allCases, id: \.self) { lang in
                                    Text(lang.displayName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 220)
                        }

                        Toggle(L10n.t("开机登录时自动启动 PrismWheel", "Launch PrismWheel at Login"), isOn: Binding(
                            get: { vm.launchAtLogin },
                            set: { enabled in
                                if LaunchAtLoginManager.setEnabled(enabled) {
                                    vm.launchAtLogin = enabled
                                    vm.statusMessage = enabled
                                        ? L10n.t("已开启开机自启", "Launch at login enabled")
                                        : L10n.t("已关闭开机自启", "Launch at login disabled")
                                } else {
                                    vm.statusMessage = L10n.t("开机自启设置失败（请确认应用位于 /Applications）", "Failed to toggle launch at login (ensure app is in /Applications)")
                                }
                            }
                        ))

                        LGHairlineDivider(horizontalInset: 0)

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.t("整套配置一键备份与迁移", "Full Configuration Backup & Restore"))
                                    .font(.subheadline.weight(.medium))
                                Text(L10n.t("完整保存全部场景轮盘、触发方式、渐变配色与断网规则，换机秒恢复。", "Exports all profiles, triggers, gradient theme, and network rules into one JSON file."))
                                    .font(.caption2)
                                    .foregroundStyle(LGToken.inkSecondary)
                            }
                            Spacer()
                            Button {
                                exportJSON()
                            } label: {
                                Label(L10n.t("导出完整备份", "Export Backup"), systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true, accentHex: themeAccentHex))

                            Button {
                                importJSON()
                            } label: {
                                Label(L10n.t("恢复备份", "Restore"), systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                        }
                    }
                }
            }
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
    }

    private func settingsCardHeader(icon: String, title: String, badge: String, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(isActive ? themeAccentHighlight : LGToken.inkSecondary)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(LGToken.inkPrimary)
            Spacer()
            Text(badge)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(isActive ? themeAccentColor.opacity(0.24) : Color.white.opacity(0.08)))
                .foregroundStyle(isActive ? themeAccentHighlight : LGToken.inkSecondary)
        }
    }

    /// Clean macOS keycap pill selector replacing ambiguous horizontal switches.
    private func modifierKeycapsRow(title: String, mask: Binding<UInt64>) -> some View {
        let keys: [(symbol: String, label: String, bit: UInt64)] = [
            ("⌘", "Command", ModifierMask.command),
            ("⌥", "Option", ModifierMask.option),
            ("⌃", "Control", ModifierMask.control),
            ("⇧", "Shift", ModifierMask.shift)
        ]

        return HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
            Spacer()
            HStack(spacing: 6) {
                ForEach(keys, id: \.bit) { key in
                    let isSelected = (mask.wrappedValue & key.bit) != 0
                    Button {
                        var updated = mask.wrappedValue
                        if isSelected {
                            let candidate = updated & ~key.bit
                            if candidate != 0 { updated = candidate }
                        } else {
                            updated |= key.bit
                        }
                        mask.wrappedValue = updated
                    } label: {
                        HStack(spacing: 4) {
                            Text(key.symbol)
                                .font(.system(size: 13, weight: .semibold))
                            Text(key.label)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? themeAccentColor : Color.white.opacity(0.07))
                        )
                        .foregroundStyle(isSelected ? Color.white : LGToken.inkPrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(isSelected ? themeAccentHighlight : Color.white.opacity(0.12), lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Tab 3: App Network Blocker (Unified LGInsetCard Design)

    private var networkBlockerTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(LGToken.accentCoral)
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                                        .fill(LGToken.accentCoral.opacity(0.16))
                                )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.t("macOS 应用断网管控（离线沙盒 + 系统防火墙）", "macOS App Network Blocker (Offline Sandbox + Firewall)"))
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(LGToken.inkPrimary)
                                Text(L10n.t(
                                    "「断网重启」会使用 macOS 原生 sandbox-exec (deny network*) 规则重启该 App，真实切断其出站与入站网络连接（无需关闭 SIP 或付费证书）；「入站防火墙」可同步写入 macOS 系统防火墙拦截入站连接。",
                                    "\"Relaunch Offline\" restarts the app inside a native macOS sandbox-exec (deny network*) sandbox to block both outbound and inbound sockets without disabling SIP; \"Inbound Firewall\" adds a macOS Application Firewall block rule."
                                ))
                                .font(.caption)
                                .foregroundStyle(LGToken.inkSecondary)
                            }
                        }

                        LGHairlineDivider(horizontalInset: 0)

                        HStack(spacing: 10) {
                            Button {
                                addAppsToNetworkBlocker()
                            } label: {
                                Label(L10n.t("选择 .app 添加管控...", "Pick .app to Block..."), systemImage: "plus.app")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true, accentHex: themeAccentHex))

                            Menu {
                                let running = runningRegularApps().filter { !AppNetworkBlockerService.shared.isProtected(bundleID: $0.bundleID) }
                                if running.isEmpty {
                                    Text(L10n.t("暂无可捕获的应用", "No eligible running apps"))
                                } else {
                                    ForEach(running, id: \.bundleID) { app in
                                        Button(app.name) {
                                            addRunningAppToNetworkBlocker(name: app.name, bundleID: app.bundleID)
                                        }
                                    }
                                }
                            } label: {
                                Label(L10n.t("添加正在运行的 App", "Add Running App"), systemImage: "macwindow")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(LGToken.inkPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: LGToken.controlSM)
                                    .background(
                                        RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                                            .fill(LGToken.prussianObsidian.opacity(0.68))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LGToken.radiusSM, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75)
                                    )
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()

                            Spacer()

                            if !vm.configuration.networkBlockRules.isEmpty {
                                Button(role: .destructive) {
                                    restoreAllBlockedApps()
                                } label: {
                                    Label(L10n.t("全部恢复联网", "Restore All Online"), systemImage: "wifi")
                                }
                                .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                            }
                        }
                    }
                }

                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "shield.lefthalf.filled",
                            title: L10n.t("已管控的应用列表", "Managed Apps"),
                            badge: "\(vm.configuration.networkBlockRules.count)",
                            isActive: !vm.configuration.networkBlockRules.isEmpty
                        )

                        if vm.configuration.networkBlockRules.isEmpty {
                            Text(L10n.t(
                                "尚未添加应用。点击上方「选择 .app 添加管控」或在轮盘扇区中选择「应用断网管控」一键断网重启当前前台 App。",
                                "No apps added yet. Click \"Pick .app to Block\" above or add an \"App Network Blocker\" slice to your wheel."
                            ))
                            .font(.caption)
                            .foregroundStyle(LGToken.inkSecondary)
                            .padding(.vertical, 6)
                        } else {
                            ForEach(Array(vm.configuration.networkBlockRules.enumerated()), id: \.element.id) { idx, rule in
                                if idx > 0 {
                                    LGHairlineDivider(horizontalInset: 0)
                                }
                                let isOfflineNow = AppNetworkBlockerService.shared.isCurrentlyOffline(bundleID: rule.bundleID)
                                HStack(spacing: 12) {
                                    if let icon = IconCache.shared.appIcon(bundleID: rule.bundleID) {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .frame(width: 28, height: 28)
                                    } else {
                                        Image(systemName: "app.fill")
                                            .font(.title2)
                                            .frame(width: 28, height: 28)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(rule.appName)
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(LGToken.inkPrimary)
                                            Text(isOfflineNow ? L10n.t("离线断网中", "Offline") : L10n.t("正常联网", "Online"))
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(isOfflineNow ? Color.red.opacity(0.22) : LGToken.accentEmerald.opacity(0.18)))
                                                .foregroundStyle(isOfflineNow ? LGToken.accentCoral : LGToken.accentEmerald)
                                        }
                                        Text(rule.bundleID)
                                            .font(.caption2)
                                            .foregroundStyle(LGToken.inkSecondary)
                                    }

                                    Spacer()

                                    if isOfflineNow {
                                        Button {
                                            Task { @MainActor in
                                                let res = await AppNetworkBlockerService.shared.relaunchOnline(
                                                    appPath: rule.appPath,
                                                    bundleID: rule.bundleID,
                                                    appName: rule.appName
                                                )
                                                if idx < vm.configuration.networkBlockRules.count {
                                                    vm.configuration.networkBlockRules[idx].isOfflineActive = false
                                                }
                                                vm.statusMessage = res.message
                                                saveNow()
                                            }
                                        } label: {
                                            Label(L10n.t("恢复联网", "Restore Online"), systemImage: "wifi")
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.green)
                                        .controlSize(.small)
                                    } else {
                                        Button {
                                            Task { @MainActor in
                                                let res = await AppNetworkBlockerService.shared.relaunchOffline(
                                                    appPath: rule.appPath,
                                                    bundleID: rule.bundleID,
                                                    appName: rule.appName
                                                )
                                                if res.success, idx < vm.configuration.networkBlockRules.count {
                                                    vm.configuration.networkBlockRules[idx].isOfflineActive = true
                                                }
                                                vm.statusMessage = res.message
                                                saveNow()
                                            }
                                        } label: {
                                            Label(L10n.t("断网重启", "Relaunch Offline"), systemImage: "wifi.slash")
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.red)
                                        .controlSize(.small)
                                    }

                                    Button {
                                        let targetBlock = !rule.blockInboundFirewall
                                        Task { @MainActor in
                                            let res = await AppNetworkBlockerService.shared.setInboundFirewallBlocked(
                                                appPath: rule.appPath,
                                                blocked: targetBlock
                                            )
                                            if res.success, idx < vm.configuration.networkBlockRules.count {
                                                vm.configuration.networkBlockRules[idx].blockInboundFirewall = targetBlock
                                            }
                                            vm.statusMessage = res.message
                                            saveNow()
                                        }
                                    } label: {
                                        Text(rule.blockInboundFirewall
                                            ? L10n.t("入站已禁", "In: Blocked")
                                            : L10n.t("禁入站", "Block In"))
                                    }
                                    .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))

                                    Button(role: .destructive) {
                                        vm.configuration.networkBlockRules.remove(at: idx)
                                        saveNow()
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(LGToken.accentCoral)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
    }

    private func addAppsToNetworkBlocker() {
        let picked = runAppOpenPanel(allowsMultiple: true)
        guard !picked.isEmpty else { return }
        for app in picked {
            guard !AppNetworkBlockerService.shared.isProtected(bundleID: app.bundleID) else { continue }
            if !vm.configuration.networkBlockRules.contains(where: { $0.bundleID.caseInsensitiveCompare(app.bundleID) == .orderedSame }) {
                vm.configuration.networkBlockRules.insert(
                    NetworkBlockRule(appName: app.name, bundleID: app.bundleID, appPath: app.path),
                    at: 0
                )
            }
        }
        saveNow()
    }

    private func addRunningAppToNetworkBlocker(name: String, bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        if !vm.configuration.networkBlockRules.contains(where: { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }) {
            vm.configuration.networkBlockRules.insert(
                NetworkBlockRule(appName: name, bundleID: bundleID, appPath: url.path),
                at: 0
            )
            saveNow()
        }
    }

    private func restoreAllBlockedApps() {
        let rules = vm.configuration.networkBlockRules
        Task { @MainActor in
            for i in vm.configuration.networkBlockRules.indices {
                let rule = rules[i]
                if AppNetworkBlockerService.shared.isCurrentlyOffline(bundleID: rule.bundleID) {
                    _ = await AppNetworkBlockerService.shared.relaunchOnline(
                        appPath: rule.appPath,
                        bundleID: rule.bundleID,
                        appName: rule.appName
                    )
                }
                vm.configuration.networkBlockRules[i].isOfflineActive = false
            }
            vm.statusMessage = L10n.t("已恢复所有离线沙盒应用的正常联网", "Restored online access for all managed apps")
            saveNow()
        }
    }

    // MARK: - Tab 4: Permissions, Performance & Full Backup (Unified LGInsetCard Design)

    private var diagnosticsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "checkmark.shield",
                            title: L10n.t("系统权限与安全输入状态", "System Permissions & Secure Input"),
                            badge: permissionManager.isFullyAuthorized ? L10n.t("已就绪", "Ready") : L10n.t("待授权", "Setup"),
                            isActive: permissionManager.isFullyAuthorized
                        )

                        diagnosticRow(
                            label: L10n.t("输入监控（Input Monitoring）", "Input Monitoring"),
                            value: permissionManager.hasInputMonitoring ? L10n.t("已授权", "Granted") : L10n.t("未授权", "Not Granted"),
                            tint: permissionManager.hasInputMonitoring ? LGToken.accentEmerald : LGToken.accentAmber
                        )
                        LGHairlineDivider(horizontalInset: 0)
                        diagnosticRow(
                            label: L10n.t("辅助功能（Accessibility）", "Accessibility"),
                            value: permissionManager.hasAccessibility ? L10n.t("已授权", "Granted") : L10n.t("未授权", "Not Granted"),
                            tint: permissionManager.hasAccessibility ? LGToken.accentEmerald : LGToken.accentAmber
                        )
                        LGHairlineDivider(horizontalInset: 0)
                        diagnosticRow(
                            label: L10n.t("安全输入模式（Secure Input）", "Secure Input"),
                            value: permissionManager.isSecureInputEnabled ? L10n.t("已激活（受限）", "Active (Restricted)") : L10n.t("正常", "Normal"),
                            tint: permissionManager.isSecureInputEnabled ? LGToken.accentAmber : LGToken.accentEmerald
                        )

                        HStack {
                            Button {
                                onOpenOnboarding()
                            } label: {
                                Label(L10n.t("打开权限引导与手感练习", "Open Permissions & Hold Practice"), systemImage: "hand.point.up.left")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true, accentHex: themeAccentHex))

                            Button {
                                permissionManager.refresh()
                            } label: {
                                Label(L10n.t("刷新状态", "Refresh"), systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(.top, 4)
                    }
                }

                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        let metrics = SignpostMetrics.shared
                        settingsCardHeader(
                            icon: "gauge.with.dots.needle.67percent",
                            title: L10n.t("热唤起延迟实时指标（SLA 目标 P95 ≤ 16ms）", "Hot Activation Latency Metrics (Target P95 ≤ 16ms)"),
                            badge: "\(metrics.recentHotLatenciesMs.count) \(L10n.t("次采样", "samples"))",
                            isActive: true
                        )

                        diagnosticRow(
                            label: L10n.t("平均延迟", "Average Latency"),
                            value: metrics.averageLatencyMs.map { String(format: "%.2f ms", $0) } ?? L10n.t("暂无采样", "No samples yet"),
                            tint: LGToken.inkPrimary
                        )
                        LGHairlineDivider(horizontalInset: 0)
                        diagnosticRow(
                            label: L10n.t("P95 延迟", "P95 Latency"),
                            value: metrics.p95LatencyMs.map { String(format: "%.2f ms", $0) } ?? L10n.t("暂无采样", "No samples yet"),
                            tint: LGToken.inkPrimary
                        )
                    }
                }

                LGInsetCard(cornerRadius: LGToken.radiusXL, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsCardHeader(
                            icon: "externaldrive.badge.checkmark",
                            title: L10n.t("配置完整备份与恢复（JSON）", "Full Configuration Backup & Restore (JSON)"),
                            badge: "v1.4.0",
                            isActive: true
                        )

                        HStack(spacing: 10) {
                            Button {
                                exportJSON()
                            } label: {
                                Label(L10n.t("导出全部配置备份...", "Export Full Backup..."), systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .prussianAccent, compact: true, accentHex: themeAccentHex))

                            Button {
                                importJSON()
                            } label: {
                                Label(L10n.t("从备份恢复配置...", "Restore Backup..."), systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .secondary, compact: true))

                            Spacer()

                            Button(role: .destructive) {
                                vm.recordUndoSnapshot()
                                let lang = vm.configuration.language
                                vm.configuration = .starterDefault()
                                vm.configuration.language = lang
                                vm.editingSubmenuPath = []
                                vm.selectedProfileID = vm.configuration.profiles.first?.id
                                vm.selectedItemID = vm.configuration.profiles.first?.items.first?.id
                                saveNow()
                            } label: {
                                Label(L10n.t("恢复出厂预设", "Factory Reset"), systemImage: "arrow.counterclockwise")
                            }
                            .buttonStyle(LGGlassButtonStyle(variant: .danger, compact: true))
                        }
                    }
                }
            }
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
        .onAppear { permissionManager.refresh() }
    }

    private func diagnosticRow(label: String, value: String, tint: Color) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(LGToken.inkSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
    }

    // MARK: - 3-Level Path Tree Helpers

    private func enterSubmenu(parentItem: WheelItem) {
        guard case .submenu(let children) = parentItem.action, vm.editingSubmenuPath.count < 2 else { return }
        vm.sliceHotkeyRecorder.stop()
        vm.editingSubmenuPath.append(parentItem.id)
        vm.selectedItemID = children.first?.id
    }

    private func navigateUpOneLevel(profileIndex: Int) {
        vm.sliceHotkeyRecorder.stop()
        let popped = vm.editingSubmenuPath.popLast()
        if let popped {
            vm.selectedItemID = popped
        } else {
            vm.selectedItemID = vm.configuration.profiles[profileIndex].items.first?.id
        }
    }

    private func breadcrumbTitles(profileIndex: Int, path: [UUID]) -> [String] {
        var result: [String] = []
        var list = vm.configuration.profiles[profileIndex].items
        for id in path {
            guard let item = list.first(where: { $0.id == id }) else { break }
            result.append(item.title)
            if case .submenu(let children) = item.action {
                list = children
            } else {
                break
            }
        }
        return result
    }

    private func itemsAtPath(profileIndex: Int, path: [UUID]) -> [WheelItem] {
        var list = vm.configuration.profiles[profileIndex].items
        for id in path {
            guard let item = list.first(where: { $0.id == id }),
                  case .submenu(let children) = item.action
            else { return [] }
            list = children
        }
        return list
    }

    private func mutateItemsAtPath(
        profileIndex: Int,
        path: [UUID],
        transform: (inout [WheelItem]) -> Void
    ) {
        func apply(to list: inout [WheelItem], remaining: ArraySlice<UUID>) {
            guard let head = remaining.first else {
                transform(&list)
                return
            }
            guard let idx = list.firstIndex(where: { $0.id == head }),
                  case .submenu(var children) = list[idx].action
            else { return }
            apply(to: &children, remaining: remaining.dropFirst())
            list[idx].action = .submenu(items: children)
        }
        apply(to: &vm.configuration.profiles[profileIndex].items, remaining: path[...])
    }

    private func bindingForItem(
        profileIndex: Int,
        path: [UUID],
        itemIndex: Int
    ) -> Binding<WheelItem>? {
        let items = itemsAtPath(profileIndex: profileIndex, path: path)
        guard itemIndex < items.count else { return nil }
        return Binding<WheelItem>(
            get: {
                let current = itemsAtPath(profileIndex: profileIndex, path: path)
                guard itemIndex < current.count else {
                    return WheelItem(title: "", action: .hotkey(keyCode: 8, modifiers: ModifierMask.command))
                }
                return current[itemIndex]
            },
            set: { updated in
                mutateItemsAtPath(profileIndex: profileIndex, path: path) { list in
                    guard itemIndex < list.count else { return }
                    list[itemIndex] = updated
                }
            }
        )
    }

    private func currentActiveItemIndex(in items: [WheelItem]) -> Int? {
        if let id = vm.selectedItemID, let idx = items.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return items.isEmpty ? nil : 0
    }

    // MARK: - App & File Pickers

    private func primaryAppIcon(for profile: WheelProfile) -> NSImage? {
        for bundleID in profile.targetBundleIDs {
            if let img = IconCache.shared.appIcon(bundleID: bundleID) {
                return img
            }
        }
        return nil
    }

    private var addProfileMenuButton: some View {
        Menu {
            addProfileMenuContent
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("从正在运行的 App 一键创建、浏览应用程序或导入模板")
    }

    @ViewBuilder
    private var addProfileMenuContent: some View {
        // 1. Nested submenu so running apps NEVER stretch the primary menu!
        let running = runningRegularApps()
        Menu("捕获正在运行的 App（\(running.count)）") {
            if running.isEmpty {
                Text("暂无可捕获的应用")
            } else {
                ForEach(running, id: \.bundleID) { app in
                    Button(app.name) {
                        addProfileForApp(name: app.name, bundleID: app.bundleID)
                    }
                }
            }
        }

        // 2. Browse /Applications
        Button("从「应用程序」文件夹浏览...") {
            pickAppAndAddProfile()
        }

        // 3. Curated Role & Inspiration Presets (7 templates)
        Menu("职业与灵感预设模板") {
            ForEach(PresetCatalog.allPresets) { entry in
                Button(entry.menuTitle) {
                    appendPresetProfile(entry.buildProfile())
                }
            }
        }

        Divider()

        // 4. Zero-cost Static JSON Community Templates Browser
        Button {
            vm.showCommunityBrowser = true
        } label: {
            Label("浏览社区模板...", systemImage: "globe.asia.australia")
        }
    }

    private func runningRegularApps() -> [(name: String, bundleID: String)] {
        let ownID = Bundle.main.bundleIdentifier
        var seen: Set<String> = []
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (String, String)? in
                guard let id = app.bundleIdentifier, id != ownID, !seen.contains(id) else { return nil }
                seen.insert(id)
                let name = app.localizedName ?? id
                return (name, id)
            }
            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
    }

    private func addProfileForApp(name: String, bundleID: String) {
        if let existing = vm.configuration.profiles.first(where: { $0.targetBundleIDs.contains(bundleID) }) {
            vm.selectedProfileID = existing.id
            vm.editingSubmenuPath = []
            vm.selectedItemID = existing.items.first?.id
            vm.statusMessage = "已切换到现有的「\(existing.name)」"
            return
        }
        let profile = WheelProfile(
            name: "\(name) 专属",
            isGlobalDefault: false,
            targetBundleIDs: [bundleID],
            items: [
                WheelItem(title: "复制", icon: .sfSymbol("doc.on.doc"), action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)),
                WheelItem(title: "粘贴", icon: .sfSymbol("doc.on.clipboard"), action: .hotkey(keyCode: 9, modifiers: ModifierMask.command)),
                WheelItem(title: "撤销", icon: .sfSymbol("arrow.uturn.backward"), action: .hotkey(keyCode: 6, modifiers: ModifierMask.command)),
                WheelItem(title: "保存", icon: .sfSymbol("square.and.arrow.down"), action: .hotkey(keyCode: 1, modifiers: ModifierMask.command)),
                WheelItem(title: "取色 #HEX", icon: .sfSymbol("eyedropper"), action: .systemAction(.colorSamplerHex)),
                WheelItem(title: "左半屏", icon: .sfSymbol("rectangle.lefthalf.filled"), action: .windowAction(.leftHalf))
            ]
        )
        appendPresetProfile(profile)
    }

    private func higherPriorityConflict(for profileIndex: Int) -> (winnerName: String, bundleID: String)? {
        guard profileIndex > 0, profileIndex < vm.configuration.profiles.count else { return nil }
        let current = vm.configuration.profiles[profileIndex]
        guard !current.isGlobalDefault else { return nil }
        let currentIDs = Set(current.targetBundleIDs.map { $0.lowercased() })
        guard !currentIDs.isEmpty else { return nil }

        for earlierIdx in 0..<profileIndex {
            let earlier = vm.configuration.profiles[earlierIdx]
            guard !earlier.isGlobalDefault else { continue }
            if let matched = earlier.targetBundleIDs.first(where: { currentIDs.contains($0.lowercased()) }) {
                return (earlier.name, matched)
            }
        }
        return nil
    }

    private func promoteProfilePriority(profileIndex: Int) {
        guard profileIndex < vm.configuration.profiles.count else { return }
        vm.recordUndoSnapshot()
        let moved = vm.configuration.profiles.remove(at: profileIndex)
        let insertIdx = vm.configuration.profiles.firstIndex(where: { !$0.isGlobalDefault }) ?? 0
        vm.configuration.profiles.insert(moved, at: insertIdx)
        vm.selectedProfileID = moved.id
        saveNow()
        vm.statusMessage = "已将「\(moved.name)」置顶为最高匹配优先级"
    }

    private func appendPresetProfile(_ profile: WheelProfile) {
        vm.recordUndoSnapshot()
        var copy = profile
        copy.id = UUID()
        copy.isGlobalDefault = false
        copy.name = uniqueProfileName(base: copy.name)
        // Insert right after the Global Default so newly imported dedicated wheels take priority over older generic ones!
        let insertIdx = vm.configuration.profiles.firstIndex(where: { !$0.isGlobalDefault }) ?? vm.configuration.profiles.count
        vm.configuration.profiles.insert(copy, at: insertIdx)
        vm.editingSubmenuPath = []
        vm.selectedProfileID = copy.id
        vm.selectedItemID = copy.items.first?.id
        saveNow()
    }

    private func duplicateProfile(_ profile: WheelProfile) {
        var copy = profile
        copy.id = UUID()
        copy.isGlobalDefault = false
        copy.name = uniqueProfileName(base: "\(profile.name) 副本")
        vm.configuration.profiles.append(copy)
        vm.editingSubmenuPath = []
        vm.selectedProfileID = copy.id
        vm.selectedItemID = copy.items.first?.id
        saveNow()
    }

    private func uniqueProfileName(base: String) -> String {
        let existing = Set(vm.configuration.profiles.map(\.name))
        if !existing.contains(base) { return base }
        var suffix = 2
        while existing.contains("\(base) \(suffix)") {
            suffix += 1
        }
        return "\(base) \(suffix)"
    }

    private func exportSingleTemplate(profile: WheelProfile) {
        let template = CommunityTemplate(
            id: "user-\(UUID().uuidString.prefix(8).lowercased())",
            name: profile.name,
            author: NSFullUserName().isEmpty ? "PrismWheel User" : NSFullUserName(),
            category: .productivity,
            summary: "由 PrismWheel 导出的自定义轮盘模板（\(profile.items.count) 扇区）",
            tags: profile.targetBundleIDs,
            profile: profile
        )
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(profile.name).prismwheel.json"
        if panel.runModal() == .OK, let url = panel.url {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(template) {
                try? data.write(to: url, options: [.atomic])
                vm.statusMessage = "已导出模板「\(profile.name)」"
                FeedbackHUDController.shared.show(message: "已导出模板「\(profile.name)」", symbol: "square.and.arrow.up")
            }
        }
    }

    private func copyCommunitySubmissionJSON(profile: WheelProfile) {
        let template = CommunityTemplate(
            id: "community-\(UUID().uuidString.prefix(8).lowercased())",
            name: profile.name,
            author: NSFullUserName().isEmpty ? "PrismWheel User" : NSFullUserName(),
            category: .productivity,
            summary: "社区分享轮盘模板（\(profile.items.count) 个主扇区）",
            tags: profile.targetBundleIDs,
            profile: profile
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(template),
              let text = String(data: data, encoding: .utf8)
        else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        vm.statusMessage = "已复制社区投稿 JSON"
        FeedbackHUDController.shared.show(message: "已复制模板 JSON 到剪贴板", symbol: "doc.on.clipboard")
    }

    private func pickAppAndAddProfile() {
        guard let picked = runAppOpenPanel(allowsMultiple: false).first else { return }
        let profile = WheelProfile(
            name: "\(picked.name) 专属",
            isGlobalDefault: false,
            targetBundleIDs: [picked.bundleID],
            items: [
                WheelItem(title: "复制", icon: .sfSymbol("doc.on.doc"), action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)),
                WheelItem(title: "粘贴", icon: .sfSymbol("doc.on.clipboard"), action: .hotkey(keyCode: 9, modifiers: ModifierMask.command)),
                WheelItem(title: "撤销", icon: .sfSymbol("arrow.uturn.backward"), action: .hotkey(keyCode: 6, modifiers: ModifierMask.command)),
                WheelItem(title: "保存", icon: .sfSymbol("square.and.arrow.down"), action: .hotkey(keyCode: 1, modifiers: ModifierMask.command)),
                WheelItem(title: "取色 #HEX", icon: .sfSymbol("eyedropper"), action: .systemAction(.colorSamplerHex)),
                WheelItem(title: "左半屏", icon: .sfSymbol("rectangle.lefthalf.filled"), action: .windowAction(.leftHalf))
            ]
        )
        vm.configuration.profiles.append(profile)
        vm.editingSubmenuPath = []
        vm.selectedProfileID = profile.id
        vm.selectedItemID = profile.items.first?.id
        saveNow()
    }

    private func pickAppToBindProfile(profileIndex: Int) {
        guard let picked = runAppOpenPanel(allowsMultiple: false).first else { return }
        if !vm.configuration.profiles[profileIndex].targetBundleIDs.contains(picked.bundleID) {
            vm.configuration.profiles[profileIndex].targetBundleIDs.insert(picked.bundleID, at: 0)
        }
        if vm.configuration.profiles[profileIndex].name == "新应用轮盘" {
            vm.configuration.profiles[profileIndex].name = "\(picked.name) 专属"
        }
        saveNow()
    }

    private func batchAddApps(profileIndex: Int) {
        let pickedApps = runAppOpenPanel(allowsMultiple: true)
        guard !pickedApps.isEmpty else { return }

        let newItems: [WheelItem] = pickedApps.map { app in
            WheelItem(
                title: app.name,
                icon: .appBundle(app.bundleID),
                action: .launchOrToggleApp(bundleID: app.bundleID, appPath: app.path)
            )
        }

        vm.recordUndoSnapshot()
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            let room = max(0, 12 - list.count)
            list.append(contentsOf: newItems.prefix(room))
            vm.selectedItemID = list.last?.id
        }
        saveNow()
    }

    private func convertSelectedToSubmenu(profileIndex: Int, itemIndex: Int) {
        vm.recordUndoSnapshot()
        var convertedItem: WheelItem?
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            guard itemIndex < list.count else { return }
            var current = list[itemIndex]
            guard !current.isStaticSubmenu else {
                convertedItem = current
                return
            }
            // Preserve the slice's original action as its first child so nothing is lost!
            let preservedChild = WheelItem(
                title: current.title,
                icon: current.icon,
                tintHex: current.tintHex,
                action: current.action
            )
            let placeholderSecond = WheelItem(
                title: "新子项",
                icon: .sfSymbol("plus.circle"),
                action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)
            )
            current.action = .submenu(items: [preservedChild, placeholderSecond])
            list[itemIndex] = current
            convertedItem = current
        }
        if let convertedItem {
            enterSubmenu(parentItem: convertedItem)
            saveNow()
        }
    }

    private func reorderSlice(profileIndex: Int, from: Int, to: Int) {
        guard from != to else { return }
        vm.recordUndoSnapshot()
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            guard from >= 0, from < list.count, to >= 0, to < list.count, from != to else { return }
            let moved = list.remove(at: from)
            list.insert(moved, at: to)
            vm.selectedItemID = moved.id
        }
        saveNow()
    }

    private func pickAppForAction(itemBinding: Binding<WheelItem>) {
        guard let picked = runAppOpenPanel(allowsMultiple: false).first else { return }
        itemBinding.wrappedValue.action = .launchOrToggleApp(bundleID: picked.bundleID, appPath: picked.path)
        itemBinding.wrappedValue.icon = .appBundle(picked.bundleID)
        // Always auto-fill the picked App's display name so the user never has to retype it manually.
        itemBinding.wrappedValue.title = picked.name
    }

    private func pickAppIcon(for itemBinding: Binding<WheelItem>) {
        guard let picked = runAppOpenPanel(allowsMultiple: false).first else { return }
        itemBinding.wrappedValue.icon = .appBundle(picked.bundleID)
    }

    private func pickFileOrFolder(binding: Binding<ActionPayload>, withApp: String?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            binding.wrappedValue = .openPath(path: url.path, withAppBundleID: withApp)
        }
    }

    private func runAppOpenPanel(allowsMultiple: Bool) -> [(name: String, bundleID: String, path: String)] {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = allowsMultiple
        panel.prompt = allowsMultiple ? "添加到轮盘" : "选择应用"
        guard panel.runModal() == .OK else { return [] }

        return panel.urls.compactMap { url in
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
            let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            return (displayName, bundleID, url.path)
        }
    }

    // MARK: - Slice CRUD

    private var currentProfileIndex: Int? {
        if let id = vm.selectedProfileID,
           let idx = vm.configuration.profiles.firstIndex(where: { $0.id == id })
        {
            return idx
        }
        return vm.configuration.profiles.isEmpty ? nil : 0
    }

    private func deleteCurrentProfile(at index: Int) {
        vm.recordUndoSnapshot()
        vm.configuration.profiles.remove(at: index)
        vm.editingSubmenuPath = []
        vm.selectedProfileID = vm.configuration.profiles.first?.id
        vm.selectedItemID = vm.configuration.profiles.first?.items.first?.id
        saveNow()
    }

    private func addSlice(profileIndex: Int) {
        vm.recordUndoSnapshot()
        let item = WheelItem(
            title: "新动作",
            icon: .sfSymbol("star.fill"),
            action: .hotkey(keyCode: 8, modifiers: ModifierMask.command)
        )
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            list.append(item)
        }
        vm.selectedItemID = item.id
    }

    private func moveSlice(profileIndex: Int, from index: Int, delta: Int) {
        let target = index + delta
        vm.recordUndoSnapshot()
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            guard target >= 0, target < list.count else { return }
            list.swapAt(index, target)
        }
    }

    private func removeSlice(profileIndex: Int, at index: Int) {
        vm.recordUndoSnapshot()
        var becameEmpty = false
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            guard index < list.count else { return }
            list.remove(at: index)
            if list.isEmpty {
                becameEmpty = true
                vm.selectedItemID = nil
            } else {
                let nextIdx = min(index, list.count - 1)
                vm.selectedItemID = list[nextIdx].id
            }
        }
        // When the last child of a Level 2/3 group is deleted, automatically remove the empty group and step up!
        if becameEmpty && !vm.editingSubmenuPath.isEmpty {
            removeEmptyOrCurrentSubmenuFromParent(profileIndex: profileIndex, recordUndo: false)
            vm.statusMessage = "已删除子项并移除空分组（按 ⌘Z 可撤销）"
        } else {
            saveNow()
            vm.statusMessage = "已删除扇区（按 ⌘Z 可撤销）"
        }
    }

    /// Deletes the entire Level 2 or Level 3 group currently being edited and navigates back up one level.
    private func deleteCurrentSubmenuGroup(profileIndex: Int) {
        removeEmptyOrCurrentSubmenuFromParent(profileIndex: profileIndex, recordUndo: true)
        vm.statusMessage = "已删除整个分组（按 ⌘Z 可撤销）"
    }

    private func removeEmptyOrCurrentSubmenuFromParent(profileIndex: Int, recordUndo: Bool) {
        guard let groupID = vm.editingSubmenuPath.last else { return }
        if recordUndo {
            vm.recordUndoSnapshot()
        }
        let parentPath = Array(vm.editingSubmenuPath.dropLast())
        var parentBecameEmpty = false

        mutateItemsAtPath(profileIndex: profileIndex, path: parentPath) { parentList in
            guard let groupIdx = parentList.firstIndex(where: { $0.id == groupID }) else { return }
            if parentPath.isEmpty && parentList.count <= 2 {
                // Level 1 requires at least 2 slices: safely convert this group back into a normal slice instead of leaving < 2 slices.
                var converted = parentList[groupIdx]
                converted.action = .hotkey(keyCode: 8, modifiers: ModifierMask.command)
                parentList[groupIdx] = converted
                vm.selectedItemID = converted.id
            } else {
                parentList.remove(at: groupIdx)
                if parentList.isEmpty {
                    parentBecameEmpty = true
                    vm.selectedItemID = nil
                } else {
                    vm.selectedItemID = parentList[min(groupIdx, parentList.count - 1)].id
                }
            }
        }

        vm.editingSubmenuPath = parentPath

        // If removing a Level 3 group made its parent Level 2 group empty, cascade cleanly up to Level 1.
        if parentBecameEmpty && !vm.editingSubmenuPath.isEmpty {
            removeEmptyOrCurrentSubmenuFromParent(profileIndex: profileIndex, recordUndo: false)
            return
        }
        saveNow()
    }

    private func scheduleAutoSave() {
        vm.autoSaveTask?.cancel()
        vm.autoSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    private func saveNow() {
        vm.autoSaveTask?.cancel()
        onSave(vm.configuration)
        vm.statusMessage = "已自动生效 (\(Date.now.formatted(date: .omitted, time: .standard)))"
    }

    private func symbolName(for source: IconSource) -> String {
        switch source {
        case .sfSymbol(let name): return name
        case .emoji: return "face.smiling"
        case .svgCode: return "chevron.left.forwardslash.chevron.right"
        case .appBundle: return "app.fill"
        case .customImage: return "photo"
        }
    }

    private func shortActionBadge(for action: ActionPayload) -> String? {
        switch action {
        case .hotkey(let code, let mods):
            return KeyCodeMapper.shortcutDisplay(keyCode: code, modifiers: mods)
        case .submenu(let children):
            return "\(children.count) 项 ▸"
        case .recentFilesGroup(_, let limit):
            return "动态 \(limit) ▸"
        case .clipboardHistoryGroup(let limit):
            return "历史 \(limit) ▸"
        case .macro(let steps):
            return "\(steps.count) 步连招"
        case .appMenuCommand:
            return "菜单直达"
        case .windowAction(let kind):
            switch kind {
            case .leftHalf: return "左半屏"
            case .rightHalf: return "右半屏"
            case .maximize: return "铺满"
            case .center80: return "居中"
            case .nextDisplay: return "切屏"
            }
        case .systemAction(let kind):
            switch kind {
            case .colorSamplerHex: return "#HEX"
            case .screenshotToClipboard: return "截图"
            case .screenshotToDesktop: return "存图"
            case .toggleAppearance: return "深浅色"
            case .toggleMute: return "静音"
            }
        case .officeAction(let kind):
            switch kind {
            case .convertImages(let fmt, _): return "转\(fmt.rawValue.uppercased())"
            case .batchUnzip: return "解压"
            case .compressToZip: return "ZIP"
            case .wordToPDF: return "导PDF"
            case .formatDocx: return "自动排版"
            case .mergePDFsAndImages: return "合订PDF"
            case .compressPDF: return "缩PDF"
            case .screenshotOCR: return "OCR"
            case .batchPrefixDate: return "加日期"
            case .archiveToDatedFolder: return "归档"
            case .copySelectedPaths: return "路径"
            }
        case .shiyingAction(let kind):
            return kind.shortBadge
        case .networkAction(let kind):
            switch kind {
            case .toggleFrontmostAppOffline: return L10n.t("切断网", "Net")
            case .relaunchFrontmostOffline: return L10n.t("断网", "Offline")
            case .relaunchFrontmostOnline: return L10n.t("恢复网", "Online")
            case .openNetworkManager: return L10n.t("网控", "Firewall")
            }
        default:
            return nil
        }
    }

    private func actionKindTag(_ action: ActionPayload) -> String {
        switch action {
        case .hotkey: return "hotkey"
        case .launchOrToggleApp: return "app"
        case .openPath: return "path"
        case .openURL: return "url"
        case .pasteSnippet: return "snippet"
        case .transformClipboard: return "transform"
        case .windowAction: return "window"
        case .systemAction: return "system"
        case .officeAction: return "office"
        case .shiyingAction: return "shiying"
        case .networkAction: return "network"
        case .appMenuCommand: return "menu"
        case .macro: return "macro"
        case .runAppleShortcut: return "shortcut"
        case .runShellCommand: return "shell"
        case .recentFilesGroup: return "recentFiles"
        case .clipboardHistoryGroup: return "clipboardHistory"
        case .submenu: return "submenu"
        }
    }

    private func moveProfile(from index: Int, delta: Int) {
        let target = index + delta
        guard index >= 0, index < vm.configuration.profiles.count,
              target >= 0, target < vm.configuration.profiles.count,
              index != target else { return }
        vm.recordUndoSnapshot()
        let moved = vm.configuration.profiles.remove(at: index)
        vm.configuration.profiles.insert(moved, at: target)
        saveNow()
    }

    private func duplicateSlice(profileIndex: Int, at index: Int) {
        vm.recordUndoSnapshot()
        var createdID: UUID?
        mutateItemsAtPath(profileIndex: profileIndex, path: vm.editingSubmenuPath) { list in
            guard index >= 0, index < list.count, list.count < 12 else { return }
            let cloned = deepCloneItem(list[index], appendCopySuffix: true)
            let insertAt = min(index + 1, list.count)
            list.insert(cloned, at: insertAt)
            createdID = cloned.id
        }
        if let createdID {
            vm.selectedItemID = createdID
            vm.statusMessage = L10n.t("已复制扇区", "Slice duplicated")
            saveNow()
        }
    }

    private func deepCloneItem(_ item: WheelItem, appendCopySuffix: Bool = false) -> WheelItem {
        let clonedAction: ActionPayload = {
            if case .submenu(let children) = item.action {
                return .submenu(items: children.map { deepCloneItem($0, appendCopySuffix: false) })
            }
            return item.action
        }()
        return WheelItem(
            id: UUID(),
            title: appendCopySuffix ? "\(item.title) 2" : item.title,
            icon: item.icon,
            tintHex: item.tintHex,
            action: clonedAction
        )
    }

    private func exportJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "PrismWheel-FullBackup.json"
        if panel.runModal() == .OK, let url = panel.url {
            let store = ProfileStore(fileURL: url)
            do {
                try store.save(vm.configuration)
                vm.statusMessage = L10n.t("已导出完整配置备份", "Full backup exported")
                FeedbackHUDController.shared.show(message: L10n.t("已导出完整配置备份", "Full backup exported"), symbol: "externaldrive.badge.checkmark")
            } catch {
                vm.statusMessage = L10n.t("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)")
            }
        }
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                let decoded = try ProfileStore().decodeConfiguration(from: data)
                vm.recordUndoSnapshot()
                vm.configuration = decoded
                L10n.current = decoded.language
                vm.editingSubmenuPath = []
                vm.selectedProfileID = decoded.profiles.first?.id
                vm.selectedItemID = decoded.profiles.first?.items.first?.id
                saveNow()
                vm.statusMessage = L10n.t("已从备份恢复全部配置", "Full backup restored")
                FeedbackHUDController.shared.show(message: L10n.t("已恢复全部配置", "Backup restored"), symbol: "arrow.down.doc.fill")
            } catch {
                vm.statusMessage = L10n.t("导入失败：\(error.localizedDescription)", "Import failed: \(error.localizedDescription)")
            }
        }
    }
}

/// Enables live drag-to-reorder priority on the left profile sidebar.
private struct ProfileRowDropDelegate: DropDelegate {
    let targetProfileID: UUID
    let vm: EditorViewModel
    let onCommit: () -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedID = vm.draggingProfileID,
              draggedID != targetProfileID,
              let fromIndex = vm.configuration.profiles.firstIndex(where: { $0.id == draggedID }),
              let toIndex = vm.configuration.profiles.firstIndex(where: { $0.id == targetProfileID })
        else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            let moved = vm.configuration.profiles.remove(at: fromIndex)
            vm.configuration.profiles.insert(moved, at: toIndex)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        vm.draggingProfileID = nil
        onCommit()
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}
