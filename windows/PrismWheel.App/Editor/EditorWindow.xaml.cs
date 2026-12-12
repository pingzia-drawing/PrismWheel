using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using PrismWheel.App.Native;
using PrismWheel.App.Services;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;
using PrismWheel.Core.Storage;

namespace PrismWheel.App.Editor;

public partial class EditorWindow : Window
{
    private const double CanvasDim = 370.0;
    private const double Center = CanvasDim / 2.0;

    private static readonly string[] PresetColors =
    {
        "#0A84FF", "#FF453A", "#FF9F0A", "#FFD60A", "#30D158", "#64D2FF", "#BF5AF2", "#8E8E93"
    };

    private static readonly string[] SymbolGlyphs =
    {
        "✦", "⚡", "◧", "◨", "◫", "▣", "⬜",
        "✂", "🔍", "🔗", "＋", "✕", "↶", "↷",
        "↻", "⌘", ">_", "Aa", "❝", "★", "◈",
        "☰", "⚙", "▶", "⏸", "🔊", "🔇", "☀"
    };

    private static readonly string[] EmojiGlyphs =
    {
        "📄", "📋", "📂", "💾", "📤", "📥", "🗑",
        "✨", "🎨", "🖌", "📐", "📸", "🎬", "🎵",
        "🌐", "💻", "🤖", "🚀", "🔥", "💎", "🎯",
        "📌", "🔖", "📝", "🔎", "🧠", "⏱", "🔒"
    };

    private WheelConfiguration _config;
    private readonly Action<WheelConfiguration> _onConfigSaved;
    private readonly Action<WheelProfile?> _onPreviewWheel;
    private readonly Action<WheelItem> _onTestAction;
    private readonly string _configPath;

    private string? _selectedProfileId;
    private readonly List<string> _submenuPath = new();
    private string? _selectedSliceId;
    private bool _isLoading = true;
    private bool _isRecordingHotkey;

    private readonly Stack<string> _undoStack = new();
    private readonly Stack<string> _redoStack = new();
    private string _lastSavedSnapshot = string.Empty;

    public EditorWindow(
        WheelConfiguration config,
        string configPath,
        Action<WheelConfiguration> onConfigSaved,
        Action<WheelProfile?> onPreviewWheel,
        Action<WheelItem> onTestAction)
    {
        _config = config;
        _configPath = configPath;
        _onConfigSaved = onConfigSaved;
        _onPreviewWheel = onPreviewWheel;
        _onTestAction = onTestAction;
        _isLoading = true;

        InitializeComponent();
        SourceInitialized += (_, _) => Win32.ApplyDarkTitleBar(new WindowInteropHelper(this).Handle);

        _lastSavedSnapshot = ProfileStore.Serialize(_config);
        _selectedProfileId = _config.Profiles.FirstOrDefault()?.Id;
        _selectedSliceId = _config.Profiles.FirstOrDefault()?.Items.FirstOrDefault()?.Id;

        BuildColorSwatches();
        LoadAllUi();
    }

    // MARK: - Full UI Hydration

    private void LoadAllUi()
    {
        _isLoading = true;
        try
        {
            ApplyLocalizedLabels();

            LanguageCombo.ItemsSource = Enum.GetValues<AppLanguage>()
                .Select(lang => new ComboOption<AppLanguage>(lang, L10n.LanguageDisplayName(lang)))
                .ToList();
            LanguageCombo.SelectedValuePath = "Value";
            LanguageCombo.DisplayMemberPath = "Label";
            LanguageCombo.SelectedValue = _config.Language;

            ActionKindCombo.ItemsSource = Enum.GetValues<ActionKind>()
                .Select(k => new ComboOption<ActionKind>(k, WheelItem.ActionDisplayName(k)))
                .ToList();
            ActionKindCombo.SelectedValuePath = "Value";
            ActionKindCombo.DisplayMemberPath = "Label";

            WindowTileCombo.ItemsSource = Enum.GetValues<WindowTileKind>()
                .Select(t => new ComboOption<WindowTileKind>(t, WheelItem.WindowTileDisplayName(t)))
                .ToList();
            WindowTileCombo.SelectedValuePath = "Value";
            WindowTileCombo.DisplayMemberPath = "Label";

            TextRuleCombo.ItemsSource = Enum.GetValues<TextTransformRule>()
                .Select(r => new ComboOption<TextTransformRule>(r, WheelItem.TextRuleDisplayName(r)))
                .ToList();
            TextRuleCombo.SelectedValuePath = "Value";
            TextRuleCombo.DisplayMemberPath = "Label";

            NetworkActionCombo.ItemsSource = Enum.GetValues<NetworkActionKind>()
                .Select(n => new ComboOption<NetworkActionKind>(n, WheelItem.NetworkActionDisplayName(n)))
                .ToList();
            NetworkActionCombo.SelectedValuePath = "Value";
            NetworkActionCombo.DisplayMemberPath = "Label";

            HoldModifierCombo.ItemsSource = new List<ComboOption<TriggerModifierKey>>
            {
                new(TriggerModifierKey.Alt, "Alt"),
                new(TriggerModifierKey.Control, "Ctrl"),
                new(TriggerModifierKey.Win, "Win")
            };
            HoldModifierCombo.SelectedValuePath = "Value";
            HoldModifierCombo.DisplayMemberPath = "Label";

            MouseButtonCombo.ItemsSource = new List<ComboOption<MouseTriggerButton>>
            {
                new(MouseTriggerButton.Middle, L10n.T("鼠标中键（滚轮按下）", "Middle Mouse Button")),
                new(MouseTriggerButton.XButton1, L10n.T("鼠标侧键 1（后退键）", "Mouse Side Button 1 (Back)")),
                new(MouseTriggerButton.XButton2, L10n.T("鼠标侧键 2（前进键）", "Mouse Side Button 2 (Forward)"))
            };
            MouseButtonCombo.SelectedValuePath = "Value";
            MouseButtonCombo.DisplayMemberPath = "Label";

            TriggerModeCombo.ItemsSource = new List<ComboOption<TriggerMode>>
            {
                new(TriggerMode.HoldAndRelease, L10n.T("按住唤起 → 划向扇区 → 松手即执行（盲操推荐）", "Hold → Swipe → Release to Execute (Recommended)")),
                new(TriggerMode.TapAndClick, L10n.T("呼出后保持打开 → 移动点击执行（Tap-Click）", "Toggle Open → Move & Click (Tap-Click)"))
            };
            TriggerModeCombo.SelectedValuePath = "Value";
            TriggerModeCombo.DisplayMemberPath = "Label";

            // Settings tab values
            EnableKeyboardCheck.IsChecked = _config.Trigger.EnableKeyboardTrigger;
            HoldModifierCombo.SelectedValue = _config.Trigger.HoldModifier;
            HoldDurationSlider.Value = Math.Clamp(_config.Trigger.HoldDurationMs, 200, 1200);
            HoldDurationValueText.Text = $"{_config.Trigger.HoldDurationMs / 1000.0:0.00} s";
            EnableMouseCheck.IsChecked = _config.Trigger.EnableMouseTrigger;
            MouseButtonCombo.SelectedValue = _config.Trigger.MouseButton == MouseTriggerButton.None
                ? MouseTriggerButton.Middle
                : _config.Trigger.MouseButton;
            TriggerModeCombo.SelectedValue = _config.Trigger.Mode;
            DarkGlassCheck.IsChecked = _config.Appearance.DarkGlass;
            ShowLabelsCheck.IsChecked = _config.Appearance.ShowSliceLabels;
            GlassOpacitySlider.Value = Math.Clamp(_config.Appearance.GlassOpacity, 0.60, 0.96);
            GlassOpacityValueText.Text = $"{(int)(_config.Appearance.GlassOpacity * 100)}%";
            StartupCheck.IsChecked = StartupManager.IsEnabled();
            DiagTriggerValue.Text = _config.Trigger.SummaryText();

            EnsureValidSelection();
            RenderProfileCards();
            RefreshCenterHeaderAndCanvas();
            LoadSelectedSliceInspector();
            RebuildIconGrid();
            RenderNetworkRulesList();
            UpdateUndoRedoButtons();
        }
        finally
        {
            _isLoading = false;
        }
    }

    private void ApplyLocalizedLabels()
    {
        Title = L10n.T("PrismWheel · 轮盘编排器与设置", "PrismWheel · Wheel Editor & Settings");
        NavWheelsRadio.Content = L10n.T("轮盘编排", "Wheels");
        NavTriggerRadio.Content = L10n.T("触发与玻璃外观", "Trigger & Glass");
        NavNetworkRadio.Content = L10n.T("网络管控", "Network");
        NavDiagRadio.Content = L10n.T("诊断与备份", "Diagnostics");
        PreviewWheelBtn.Content = L10n.T("实时预览轮盘", "Preview Wheel");

        ProfilesHeaderText.Text = L10n.T("场景轮盘", "Profiles");
        ShareCopyBtn.Content = L10n.T("分享 / 复制 ▾", "Share / Copy ▾");
        GlobalDefaultCheck.Content = L10n.T("设为全局默认", "Global Default");
        PickProfileAppBtn.Content = L10n.T("选择 App...", "Pick App...");
        BackLevelBtn.Content = L10n.T("‹ 返回上一级", "‹ Back");
        BatchAddAppsBtn.Content = L10n.T("⊞ 选应用", "⊞ Add App");
        AddSliceBtn.Content = L10n.T("⊕ 添加扇区", "⊕ Add Slice");

        ActionSectionLabel.Text = L10n.T("功能与快捷键设置", "Action & Shortcut");
        SliceNameLabel.Text = L10n.T("名称", "Name");
        ActionKindLabel.Text = L10n.T("功能", "Action");
        TestRunSliceBtn.Content = L10n.T("▶ 试跑", "▶ Test");
        HotkeyHintText.Text = L10n.T("点击上方按钮后，直接在键盘按下组合键即可自动录制（如 Ctrl+Shift+T）", "Click above then press any key combo on your keyboard (e.g. Ctrl+Shift+T).");
        PasteClipboardPayloadBtn.Content = L10n.T("粘贴剪贴板", "Paste Clipboard");
        ClearPayloadBtn.Content = L10n.T("清空", "Clear");
        RestoreClipboardCheck.Content = L10n.T("粘贴后自动恢复原剪贴板", "Restore original clipboard after pasting");
        WindowTileLabel.Text = L10n.T("分屏布局", "Window Layout");
        TextRuleLabel.Text = L10n.T("文本清洗规则", "Text Cleanup Rule");
        NetworkActionLabel.Text = L10n.T("防火墙断网动作", "Firewall Action");
        NetworkActionHint.Text = L10n.T(
            "通过 Windows Defender 防火墙原生拦截当前前台应用的出站与入站连接（弹窗确认一次 UAC 管理员权限即可生效）。",
            "Uses native Windows Defender Firewall to block outbound + inbound traffic for the foreground app (one UAC confirmation).");
        NetworkPageHeader.Text = L10n.T("Windows 应用断网管控（Windows Defender 防火墙 · 出站 + 入站全拦截）", "App Network Blocker (Windows Defender Firewall · Outbound + Inbound)");
        NetworkPageDesc.Text = L10n.T(
            "选择任意 .exe 应用程序，即可通过系统自带的 Windows Defender 防火墙一键写入出站与入站阻断规则（即时生效、重启后持续有效、随时一键恢复联网；已自动保护系统核心进程防误封）。",
            "Pick any .exe application to add or remove native Windows Defender Firewall outbound + inbound block rules (persists across reboots; critical OS processes are protected).");
        AddNetworkExeBtn.Content = L10n.T("+ 浏览 .exe 添加管控...", "+ Browse .exe...");
        AddRunningNetworkAppBtn.Content = L10n.T("捕获正在运行的应用 ▾", "Capture Running App ▾");
        UnblockAllAppsBtn.Content = L10n.T("全部恢复联网", "Unblock All Apps");
        NetworkListHeader.Text = L10n.T("已管控的应用列表", "Managed Apps");
        EnterSubmenuInspectorBtn.Content = L10n.T("进入编辑子轮盘 ▸", "Edit Submenu Arc ▸");
        DeleteSubmenuInspectorBtn.Content = L10n.T("删除此分组及全部子项", "Delete Group & Children");

        IconColorSectionLabel.Text = L10n.T("扇区图标与高亮色", "Icon & Accent Color");
        AccentColorLabel.Text = L10n.T("高亮颜色（预设 + 自定义 HEX）", "Accent Color (Presets + HEX)");
        IconTabSymbols.Content = L10n.T("符号图标", "Symbols");
        IconTabEmoji.Content = "Emoji";
        IconTabCustom.Content = L10n.T("自定义", "Custom");
        CustomIconHint.Text = L10n.T("输入任意 1–2 个文字、符号或 Emoji：", "Type any 1–2 characters, symbols, or Emoji:");

        KeyboardGroupHeader.Text = L10n.T("键盘呼出", "Keyboard Trigger");
        EnableKeyboardCheck.Content = L10n.T("开启键盘长按修饰键呼出（不影响 Alt+Tab / Ctrl+C 等常规快捷键）", "Enable hold-modifier trigger (never conflicts with Alt+Tab / Ctrl+C)");
        HoldKeyLabel.Text = L10n.T("目标修饰键", "Modifier Key");
        HoldDurationLabel.Text = L10n.T("长按时长", "Hold Duration");
        TriggerModeLabel.Text = L10n.T("交互方式", "Interaction Mode");

        MouseGroupHeader.Text = L10n.T("鼠标中键 / 侧键呼出", "Mouse Middle / Side Button");
        EnableMouseCheck.Content = L10n.T("开启鼠标按键零延迟呼出（与键盘呼出并行生效）", "Enable zero-latency mouse button trigger alongside keyboard");
        MouseButtonLabel.Text = L10n.T("鼠标触发按键", "Mouse Button");

        AppearanceGroupHeader.Text = L10n.T("毛玻璃外观（类 Liquid Glass 质感）", "Frosted Glass Appearance");
        DarkGlassCheck.Content = L10n.T("深色高透磨砂玻璃（推荐 · 贴近 macOS 暗色 Liquid Glass）", "Dark Frosted Glass (Recommended · macOS Liquid Glass style)");
        ShowLabelsCheck.Content = L10n.T("在轮盘扇区中显示文字标签", "Show Slice Text Labels");
        OpacityLabel.Text = L10n.T("玻璃透明度", "Glass Opacity");
        SystemGroupHeader.Text = L10n.T("系统集成", "System Integration");
        StartupCheck.Content = L10n.T("随 Windows 登录自动启动 PrismWheel", "Launch PrismWheel on Windows Startup");

        DiagStatusHeader.Text = L10n.T("运行状态与引擎信息", "Runtime & Engine Status");
        DiagHookLabel.Text = L10n.T("全局输入监听引擎", "Global Input Hook Engine");
        DiagTriggerLabel.Text = L10n.T("当前激活方式", "Active Trigger");
        DiagConfigPathLabel.Text = L10n.T("本地配置路径", "Local Config Location");
        OpenConfigFolderBtn.Content = L10n.T("打开配置目录", "Open Folder");
        DiagBackupHeader.Text = L10n.T("配置备份与迁移（JSON）", "Backup & Migration (JSON)");
        ExportJsonBtn.Content = L10n.T("导出配置 JSON...", "Export JSON...");
        ImportJsonBtn.Content = L10n.T("导入配置 JSON...", "Import JSON...");
        ResetDefaultsBtn.Content = L10n.T("恢复出厂默认预设", "Reset to Factory Defaults");
    }

    // MARK: - Tree Navigation & Selection Helpers

    private WheelProfile? CurrentProfile =>
        _config.Profiles.FirstOrDefault(p => p.Id == _selectedProfileId) ?? _config.Profiles.FirstOrDefault();

    private int CurrentLevel => _submenuPath.Count + 1;

    private List<WheelItem> CurrentItemsList()
    {
        var profile = CurrentProfile;
        if (profile is null) return new List<WheelItem>();
        var list = profile.Items;
        foreach (var id in _submenuPath)
        {
            var parent = list.FirstOrDefault(i => i.Id == id);
            if (parent is null || parent.ActionKind != ActionKind.Submenu)
            {
                _submenuPath.Clear();
                return profile.Items;
            }
            list = parent.Children;
        }
        return list;
    }

    private WheelItem? CurrentSlice
    {
        get
        {
            var list = CurrentItemsList();
            return list.FirstOrDefault(i => i.Id == _selectedSliceId) ?? list.FirstOrDefault();
        }
    }

    private void EnsureValidSelection()
    {
        if (_config.Profiles.Count == 0) return;
        if (CurrentProfile is null || _config.Profiles.All(p => p.Id != _selectedProfileId))
        {
            _selectedProfileId = _config.Profiles[0].Id;
            _submenuPath.Clear();
        }
        var items = CurrentItemsList();
        if (items.All(i => i.Id != _selectedSliceId))
        {
            _selectedSliceId = items.FirstOrDefault()?.Id;
        }
    }

    // MARK: - Left Sidebar: Styled Profile Cards

    private void RenderProfileCards()
    {
        ProfileCardsHost.Children.Clear();
        foreach (var profile in _config.Profiles)
        {
            bool isSelected = profile.Id == _selectedProfileId;
            var card = new Border
            {
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(10, 8, 10, 8),
                Margin = new Thickness(0, 2, 0, 2),
                Cursor = System.Windows.Input.Cursors.Hand,
                Background = new SolidColorBrush(isSelected
                    ? System.Windows.Media.Color.FromRgb(42, 60, 88)
                    : System.Windows.Media.Color.FromArgb(0, 0, 0, 0)),
                BorderBrush = new SolidColorBrush(isSelected
                    ? System.Windows.Media.Color.FromRgb(58, 130, 246)
                    : System.Windows.Media.Color.FromArgb(0, 0, 0, 0)),
                BorderThickness = new Thickness(1)
            };

            var row = new DockPanel();
            var iconGlyph = profile.IsGlobalDefault ? "✦" : (profile.Items.FirstOrDefault()?.IconGlyph ?? "◈");
            var badge = new Border
            {
                Width = 28,
                Height = 28,
                CornerRadius = new CornerRadius(7),
                Background = new SolidColorBrush(profile.IsGlobalDefault
                    ? System.Windows.Media.Color.FromRgb(46, 56, 74)
                    : ParseColor(profile.Items.FirstOrDefault()?.AccentHex, System.Windows.Media.Color.FromRgb(10, 132, 255))),
                Margin = new Thickness(0, 0, 9, 0),
                Child = new TextBlock
                {
                    Text = iconGlyph,
                    FontSize = 13,
                    Foreground = System.Windows.Media.Brushes.White,
                    HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
                    VerticalAlignment = System.Windows.VerticalAlignment.Center
                }
            };
            DockPanel.SetDock(badge, Dock.Left);
            row.Children.Add(badge);

            var textStack = new StackPanel { VerticalAlignment = System.Windows.VerticalAlignment.Center };
            var titleRow = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal };
            titleRow.Children.Add(new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(profile.Name) ? L10n.T("未命名轮盘", "Untitled") : profile.Name,
                FontSize = 12.5,
                FontWeight = isSelected ? FontWeights.SemiBold : FontWeights.Medium,
                Foreground = new SolidColorBrush(Colors.White),
                MaxWidth = 122,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            if (profile.IsGlobalDefault)
            {
                titleRow.Children.Add(new Border
                {
                    Background = new SolidColorBrush(System.Windows.Media.Color.FromRgb(55, 65, 81)),
                    CornerRadius = new CornerRadius(4),
                    Padding = new Thickness(5, 1, 5, 1),
                    Margin = new Thickness(6, 0, 0, 0),
                    Child = new TextBlock
                    {
                        Text = L10n.T("默认", "Default"),
                        FontSize = 10,
                        Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(203, 213, 225))
                    }
                });
            }
            textStack.Children.Add(titleRow);

            var sub = profile.IsGlobalDefault
                ? L10n.T("所有未匹配应用", "All unmatched apps")
                : (profile.TargetProcessNames.Count > 0 ? string.Join(", ", profile.TargetProcessNames) : L10n.T("未绑定应用进程", "No app bound"));
            textStack.Children.Add(new TextBlock
            {
                Text = sub,
                FontSize = 10.5,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(148, 163, 184)),
                MaxWidth = 158,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            row.Children.Add(textStack);
            card.Child = row;

            var capturedId = profile.Id;
            card.MouseLeftButtonDown += (_, _) =>
            {
                _selectedProfileId = capturedId;
                _submenuPath.Clear();
                _selectedSliceId = CurrentItemsList().FirstOrDefault()?.Id;
                LoadAllUi();
            };

            ProfileCardsHost.Children.Add(card);
        }

        DeleteProfileBtn.IsEnabled = CurrentProfile is { IsGlobalDefault: false } && _config.Profiles.Count > 1;
    }

    // MARK: - Center Column: Interactive Radial Wheel Canvas (Exact macOS Feel)

    private void RefreshCenterHeaderAndCanvas()
    {
        var profile = CurrentProfile;
        if (profile is null) return;

        bool isRoot = _submenuPath.Count == 0;
        Level1HeaderPanel.Visibility = isRoot ? Visibility.Visible : Visibility.Collapsed;
        BreadcrumbHeaderPanel.Visibility = isRoot ? Visibility.Collapsed : Visibility.Visible;

        if (isRoot)
        {
            ProfileNameBox.Text = profile.Name;
            GlobalDefaultCheck.IsChecked = profile.IsGlobalDefault;
            TargetProcessesBox.Text = string.Join(", ", profile.TargetProcessNames);
            TargetProcessesBox.IsEnabled = !profile.IsGlobalDefault;
            PickProfileAppBtn.IsEnabled = !profile.IsGlobalDefault;
        }
        else
        {
            var crumbs = new List<string> { profile.Name };
            var walk = profile.Items;
            foreach (var id in _submenuPath)
            {
                var p = walk.FirstOrDefault(x => x.Id == id);
                if (p is null) break;
                crumbs.Add(p.Title);
                walk = p.Children;
            }
            BreadcrumbPathText.Text = $"{string.Join("  ›  ", crumbs)}  ({L10n.T($"第 {CurrentLevel} 级弧带", $"Level {CurrentLevel} Arc")})";
            DeleteGroupBtn.Content = L10n.T($"删除整个第 {CurrentLevel} 级分组", $"Delete Level-{CurrentLevel} Group");
        }

        var items = CurrentItemsList();
        var selected = CurrentSlice;
        int selIdx = selected is not null ? items.FindIndex(i => i.Id == selected.Id) : -1;

        // Bottom canvas action buttons
        AddSliceBtn.IsEnabled = items.Count < 12;
        BatchAddAppsBtn.IsEnabled = items.Count < 12;
        MoveLeftBtn.IsEnabled = selIdx > 0;
        MoveRightBtn.IsEnabled = selIdx >= 0 && selIdx < items.Count - 1;
        DeleteSliceBtn.IsEnabled = selIdx >= 0 && (CurrentLevel > 1 || items.Count > 2);

        if (CurrentLevel < 3 && selected is not null)
        {
            SubmenuActionBtn.Visibility = Visibility.Visible;
            if (selected.ActionKind == ActionKind.Submenu)
            {
                SubmenuActionBtn.Content = L10n.T($"进入「{selected.Title}」▸", $"Open \"{selected.Title}\" ▸");
                SubmenuActionBtn.Style = (Style)FindResource("PrimaryPillButton");
            }
            else
            {
                SubmenuActionBtn.Content = L10n.T(
                    $"📁 为选中项建{(CurrentLevel == 1 ? "二级" : "三级")}分组",
                    $"📁 Make Level-{CurrentLevel + 1} Group");
                SubmenuActionBtn.Style = (Style)FindResource("DarkButton");
            }
        }
        else
        {
            SubmenuActionBtn.Visibility = Visibility.Collapsed;
        }

        CanvasHintText.Text = CurrentLevel == 1
            ? L10n.T(
                "点击任意扇区选中并编辑；选中扇区点「为选中项建二级分组」可创建嵌套子轮盘；双击带 ▸ 扇区进入编辑。",
                "Click any slice to edit; click \"Make Level-2 Group\" to nest a submenu; double-click items with ▸ to drill in.")
            : L10n.T(
                $"第 {CurrentLevel} 级弯月弧带：点击扇区编辑、点中心圆返回上一级，或点右上角删除整个第 {CurrentLevel} 级分组。",
                $"Level-{CurrentLevel} Arc: Click slices to edit, click the center hub to go back, or delete the entire group.");

        DrawInteractiveEditorWheel(items, selected?.Id);
    }

    private void DrawInteractiveEditorWheel(List<WheelItem> items, string? selectedId)
    {
        EditorWheelCanvas.Children.Clear();
        if (items.Count == 0) return;

        double innerR = 54.0;
        double outerR = 164.0;
        double step = 360.0 / items.Count;

        // Outer subtle glass backing ring
        var outerDisc = new Ellipse
        {
            Width = outerR * 2 + 6,
            Height = outerR * 2 + 6,
            Fill = new SolidColorBrush(System.Windows.Media.Color.FromArgb(40, 15, 23, 42)),
            Stroke = new SolidColorBrush(System.Windows.Media.Color.FromArgb(55, 255, 255, 255)),
            StrokeThickness = 1
        };
        Canvas.SetLeft(outerDisc, Center - outerDisc.Width / 2.0);
        Canvas.SetTop(outerDisc, Center - outerDisc.Height / 2.0);
        EditorWheelCanvas.Children.Add(outerDisc);

        for (int i = 0; i < items.Count; i++)
        {
            var item = items[i];
            bool isSelected = item.Id == selectedId;
            double centerDeg = i * step;
            double startDeg = items.Count == 1 ? 0.5 : centerDeg - step / 2.0 + 1.0;
            double endDeg = items.Count == 1 ? 359.5 : centerDeg + step / 2.0 - 1.0;

            var accent = ParseColor(item.AccentHex, System.Windows.Media.Color.FromRgb(10, 132, 255));
            System.Windows.Media.Brush fill = isSelected
                ? new LinearGradientBrush(
                    System.Windows.Media.Color.FromArgb(185, accent.R, accent.G, accent.B),
                    System.Windows.Media.Color.FromArgb(135, accent.R, accent.G, accent.B),
                    45)
                : new SolidColorBrush(System.Windows.Media.Color.FromArgb(115, 62, 68, 84));

            var slicePath = new System.Windows.Shapes.Path
            {
                Data = BuildAnnularSector(Center, Center, innerR, outerR, startDeg, endDeg),
                Fill = fill,
                Stroke = new SolidColorBrush(isSelected
                    ? System.Windows.Media.Color.FromArgb(240, accent.R, accent.G, accent.B)
                    : System.Windows.Media.Color.FromArgb(80, 255, 255, 255)),
                StrokeThickness = isSelected ? 2.0 : 1.0,
                Cursor = System.Windows.Input.Cursors.Hand
            };

            var capturedItem = item;
            slicePath.MouseLeftButtonDown += (_, e) =>
            {
                if (e.ClickCount >= 2 && capturedItem.ActionKind == ActionKind.Submenu && CurrentLevel < 3)
                {
                    EnterSubmenu(capturedItem);
                }
                else
                {
                    _selectedSliceId = capturedItem.Id;
                    _isRecordingHotkey = false;
                    RefreshCenterHeaderAndCanvas();
                    LoadSelectedSliceInspector();
                }
            };
            EditorWheelCanvas.Children.Add(slicePath);

            // Label & Icon on the slice
            double midDeg = items.Count == 1 ? 0.0 : (startDeg + endDeg) / 2.0;
            double midR = (innerR + outerR) / 2.0;
            var pt = Polar(Center, Center, midR, midDeg);

            var stack = new StackPanel
            {
                IsHitTestVisible = false,
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            };
            stack.Children.Add(new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(item.IconGlyph) ? "✦" : item.IconGlyph,
                FontSize = 19,
                Foreground = System.Windows.Media.Brushes.White,
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });
            stack.Children.Add(new TextBlock
            {
                Text = item.Title,
                FontSize = 11.5,
                FontWeight = FontWeights.SemiBold,
                Foreground = System.Windows.Media.Brushes.White,
                MaxWidth = 86,
                TextTrimming = TextTrimming.CharacterEllipsis,
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
                Margin = new Thickness(0, 2, 0, 0)
            });

            string subBadge = item.ActionKind == ActionKind.Submenu
                ? L10n.T($"{item.Children.Count} 项 ▸", $"{item.Children.Count} items ▸")
                : ShortActionBadge(item);
            stack.Children.Add(new TextBlock
            {
                Text = subBadge,
                FontSize = 9.5,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromArgb(200, 226, 232, 240)),
                MaxWidth = 84,
                TextTrimming = TextTrimming.CharacterEllipsis,
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });

            stack.Measure(new System.Windows.Size(100, 70));
            Canvas.SetLeft(stack, pt.X - stack.DesiredSize.Width / 2.0);
            Canvas.SetTop(stack, pt.Y - stack.DesiredSize.Height / 2.0);
            EditorWheelCanvas.Children.Add(stack);

            // Small blue indicator dot on submenu slices (just like macOS!)
            if (item.ActionKind == ActionKind.Submenu)
            {
                var dotPt = Polar(Center, Center, innerR + 14, midDeg + 14);
                var dot = new Ellipse
                {
                    Width = 8,
                    Height = 8,
                    Fill = new SolidColorBrush(System.Windows.Media.Color.FromRgb(10, 132, 255)),
                    IsHitTestVisible = false
                };
                Canvas.SetLeft(dot, dotPt.X - 4);
                Canvas.SetTop(dot, dotPt.Y - 4);
                EditorWheelCanvas.Children.Add(dot);
            }
        }

        // Center Hub (Click to go back when in Level 2/3)
        var hub = new Border
        {
            Width = 90,
            Height = 90,
            CornerRadius = new CornerRadius(45),
            Background = new SolidColorBrush(System.Windows.Media.Color.FromArgb(225, 36, 42, 56)),
            BorderBrush = new SolidColorBrush(System.Windows.Media.Color.FromArgb(110, 255, 255, 255)),
            BorderThickness = new Thickness(1.2),
            Cursor = CurrentLevel > 1 ? System.Windows.Input.Cursors.Hand : System.Windows.Input.Cursors.Arrow,
            Effect = new DropShadowEffect { BlurRadius = 14, ShadowDepth = 2, Opacity = 0.35, Color = Colors.Black }
        };

        var hubStack = new StackPanel
        {
            VerticalAlignment = System.Windows.VerticalAlignment.Center,
            HorizontalAlignment = System.Windows.HorizontalAlignment.Center
        };
        if (CurrentLevel == 1)
        {
            hubStack.Children.Add(new TextBlock
            {
                Text = "✦",
                FontSize = 22,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(10, 132, 255)),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });
            hubStack.Children.Add(new TextBlock
            {
                Text = CurrentProfile?.Name ?? "PrismWheel",
                FontSize = 9.5,
                MaxWidth = 74,
                TextTrimming = TextTrimming.CharacterEllipsis,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(203, 213, 225)),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });
        }
        else
        {
            hubStack.Children.Add(new TextBlock
            {
                Text = "‹",
                FontSize = 20,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(96, 165, 250)),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });
            hubStack.Children.Add(new TextBlock
            {
                Text = L10n.T($"返回第 {CurrentLevel - 1} 级", $"Back to L{CurrentLevel - 1}"),
                FontSize = 9.5,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(203, 213, 225)),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center
            });
            hub.MouseLeftButtonDown += (_, _) => NavigateUpOneLevel();
        }
        hub.Child = hubStack;
        Canvas.SetLeft(hub, Center - 45);
        Canvas.SetTop(hub, Center - 45);
        EditorWheelCanvas.Children.Add(hub);
    }

    private static string ShortActionBadge(WheelItem item) => item.ActionKind switch
    {
        ActionKind.Hotkey => string.IsNullOrWhiteSpace(item.Payload) ? "Hotkey" : item.Payload,
        ActionKind.WindowTile => WheelItem.WindowTileDisplayName(item.WindowTile),
        ActionKind.LaunchOrActivateApp => System.IO.Path.GetFileNameWithoutExtension(item.Payload),
        ActionKind.OpenUrl => "URL",
        ActionKind.OpenPath => "Path",
        ActionKind.PasteSnippet => L10n.T("文本片段", "Snippet"),
        ActionKind.TransformClipboard => L10n.T("文本清洗", "Clean"),
        ActionKind.NetworkControl => L10n.T("断网管控", "Firewall"),
        _ => ""
    };

    // MARK: - Right Inspector Hydration

    private void LoadSelectedSliceInspector()
    {
        var items = CurrentItemsList();
        var slice = CurrentSlice;
        InspectorRoot.IsEnabled = slice is not null;
        if (slice is null) return;

        int idx = Math.Max(0, items.FindIndex(i => i.Id == slice.Id));
        bool prev = _isLoading;
        _isLoading = true;
        try
        {
            var accent = ParseColor(slice.AccentHex, System.Windows.Media.Color.FromRgb(10, 132, 255));
            InspectorIconBadge.Background = new SolidColorBrush(System.Windows.Media.Color.FromArgb(190, accent.R, accent.G, accent.B));
            InspectorBadgeGlyph.Text = string.IsNullOrWhiteSpace(slice.IconGlyph) ? "✦" : slice.IconGlyph;
            InspectorHeadingText.Text = L10n.T($"第 {CurrentLevel} 级 · 扇区 #{idx + 1}", $"Level {CurrentLevel} · Slice #{idx + 1}");
            InspectorSubheadingText.Text = WheelItem.ActionDisplayName(slice.ActionKind);
            TestRunSliceBtn.IsEnabled = slice.ActionKind != ActionKind.Submenu;

            SliceTitleBox.Text = slice.Title;
            SliceIconBox.Text = slice.IconGlyph;
            SliceColorBox.Text = slice.AccentHex;
            ActionKindCombo.SelectedValue = slice.ActionKind;
            PayloadBox.Text = slice.Payload;
            WindowTileCombo.SelectedValue = slice.WindowTile;
            TextRuleCombo.SelectedValue = slice.TextRule;
            NetworkActionCombo.SelectedValue = slice.NetworkAction;
            RestoreClipboardCheck.IsChecked = slice.RestoreClipboard;
            HotkeyRecorderBtn.Content = string.IsNullOrWhiteSpace(slice.Payload)
                ? L10n.T("点击录制快捷键...", "Click to Record Shortcut...")
                : slice.Payload;

            UpdateInspectorSections(slice);
        }
        finally
        {
            _isLoading = prev;
        }
    }

    private void UpdateInspectorSections(WheelItem slice)
    {
        HotkeySection.Visibility = Visibility.Collapsed;
        PayloadSection.Visibility = Visibility.Collapsed;
        BrowsePayloadBtn.Visibility = Visibility.Collapsed;
        PasteClipboardPayloadBtn.Visibility = Visibility.Collapsed;
        ClearPayloadBtn.Visibility = Visibility.Collapsed;
        RestoreClipboardCheck.Visibility = Visibility.Collapsed;
        WindowTileSection.Visibility = Visibility.Collapsed;
        TextRuleSection.Visibility = Visibility.Collapsed;
        NetworkActionSection.Visibility = Visibility.Collapsed;
        SubmenuSection.Visibility = Visibility.Collapsed;

        switch (slice.ActionKind)
        {
            case ActionKind.Hotkey:
                HotkeySection.Visibility = Visibility.Visible;
                break;

            case ActionKind.LaunchOrActivateApp:
                PayloadSection.Visibility = Visibility.Visible;
                BrowsePayloadBtn.Visibility = Visibility.Visible;
                BrowsePayloadBtn.Content = L10n.T("选择 .exe...", "Browse .exe...");
                PayloadLabel.Text = L10n.T("应用进程或路径（如 chrome.exe / wt.exe）", "App Executable or Path (e.g. chrome.exe / wt.exe)");
                PayloadBox.MinHeight = 30;
                break;

            case ActionKind.OpenPath:
                PayloadSection.Visibility = Visibility.Visible;
                BrowsePayloadBtn.Visibility = Visibility.Visible;
                BrowsePayloadBtn.Content = L10n.T("浏览文件...", "Browse...");
                PayloadLabel.Text = L10n.T("文件或文件夹路径（支持 %USERPROFILE%）", "File or Folder Path (supports %USERPROFILE%)");
                PayloadBox.MinHeight = 30;
                break;

            case ActionKind.OpenUrl:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("网址模板（支持 {clipboard} 自动搜索剪贴板）", "URL Template (supports {clipboard})");
                PayloadBox.MinHeight = 30;
                break;

            case ActionKind.PasteSnippet:
                PayloadSection.Visibility = Visibility.Visible;
                PasteClipboardPayloadBtn.Visibility = Visibility.Visible;
                ClearPayloadBtn.Visibility = Visibility.Visible;
                RestoreClipboardCheck.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("要自动粘贴的文本片段", "Text Snippet to Insert");
                PayloadBox.MinHeight = 76;
                break;

            case ActionKind.WindowTile:
                WindowTileSection.Visibility = Visibility.Visible;
                break;

            case ActionKind.TransformClipboard:
                TextRuleSection.Visibility = Visibility.Visible;
                break;

            case ActionKind.NetworkControl:
                NetworkActionSection.Visibility = Visibility.Visible;
                break;

            case ActionKind.Submenu:
                SubmenuSection.Visibility = Visibility.Visible;
                SubmenuHintText.Text = L10n.T(
                    $"当前分组包含 {slice.Children.Count} 个下级扇区，可点击下方按钮进入编辑或整体移除。",
                    $"This group has {slice.Children.Count} child slices. Enter to edit or delete the whole group.");
                EnterSubmenuInspectorBtn.IsEnabled = CurrentLevel < 3;
                break;
        }
    }

    // MARK: - Color Swatches & Icon Grid

    private void BuildColorSwatches()
    {
        ColorSwatchesPanel.Children.Clear();
        foreach (var hex in PresetColors)
        {
            var col = ParseColor(hex, Colors.DodgerBlue);
            var btn = new System.Windows.Controls.Button
            {
                Width = 24,
                Height = 24,
                Margin = new Thickness(0, 0, 7, 0),
                Cursor = System.Windows.Input.Cursors.Hand,
                Tag = hex,
                Template = CreateColorDotTemplate(col)
            };
            var capturedHex = hex;
            btn.Click += (_, _) =>
            {
                if (CurrentSlice is not { } slice) return;
                RecordUndoSnapshot();
                slice.AccentHex = capturedHex;
                SliceColorBox.Text = capturedHex;
                RefreshCenterHeaderAndCanvas();
                LoadSelectedSliceInspector();
                SaveChanges(recordUndo: false);
            };
            ColorSwatchesPanel.Children.Add(btn);
        }
    }

    private static ControlTemplate CreateColorDotTemplate(System.Windows.Media.Color color)
    {
        var template = new ControlTemplate(typeof(System.Windows.Controls.Button));
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.WidthProperty, 22.0);
        border.SetValue(Border.HeightProperty, 22.0);
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(11));
        border.SetValue(Border.BackgroundProperty, new SolidColorBrush(color));
        border.SetValue(Border.BorderBrushProperty, new SolidColorBrush(System.Windows.Media.Color.FromArgb(140, 255, 255, 255)));
        border.SetValue(Border.BorderThicknessProperty, new Thickness(1.2));
        template.VisualTree = border;
        return template;
    }

    private void RebuildIconGrid()
    {
        if (IconGridPanel is null || CustomIconPanel is null) return;
        if (IconTabCustom.IsChecked == true)
        {
            IconGridPanel.Visibility = Visibility.Collapsed;
            CustomIconPanel.Visibility = Visibility.Visible;
            return;
        }

        IconGridPanel.Visibility = Visibility.Visible;
        CustomIconPanel.Visibility = Visibility.Collapsed;
        IconGridPanel.Children.Clear();

        var glyphs = IconTabEmoji.IsChecked == true ? EmojiGlyphs : SymbolGlyphs;
        string currentGlyph = CurrentSlice?.IconGlyph ?? "";

        foreach (var glyph in glyphs)
        {
            bool active = glyph == currentGlyph;
            var btn = new System.Windows.Controls.Button
            {
                Content = glyph,
                Width = 38,
                Height = 34,
                Margin = new Thickness(2.5),
                FontSize = 15,
                Style = (Style)FindResource(active ? "PrimaryPillButton" : "DarkButton"),
                Padding = new Thickness(0)
            };
            var captured = glyph;
            btn.Click += (_, _) =>
            {
                if (CurrentSlice is not { } slice) return;
                RecordUndoSnapshot();
                slice.IconGlyph = captured;
                SliceIconBox.Text = captured;
                RefreshCenterHeaderAndCanvas();
                LoadSelectedSliceInspector();
                RebuildIconGrid();
                SaveChanges(recordUndo: false);
            };
            IconGridPanel.Children.Add(btn);
        }
    }

    private void IconTab_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsInitialized) return;
        RebuildIconGrid();
    }

    // MARK: - Undo / Redo (50-step JSON Snapshots)

    private void RecordUndoSnapshot()
    {
        if (string.IsNullOrEmpty(_lastSavedSnapshot)) return;
        if (_undoStack.Count == 0 || _undoStack.Peek() != _lastSavedSnapshot)
        {
            _undoStack.Push(_lastSavedSnapshot);
            if (_undoStack.Count > 50)
            {
                var trimmed = _undoStack.Take(50).Reverse().ToList();
                _undoStack.Clear();
                foreach (var s in trimmed) _undoStack.Push(s);
            }
            _redoStack.Clear();
            UpdateUndoRedoButtons();
        }
    }

    private void UpdateUndoRedoButtons()
    {
        if (UndoBtn is null || RedoBtn is null) return;
        UndoBtn.IsEnabled = _undoStack.Count > 0;
        RedoBtn.IsEnabled = _redoStack.Count > 0;
    }

    private void PerformUndo()
    {
        if (_undoStack.Count == 0) return;
        var current = ProfileStore.Serialize(_config);
        _redoStack.Push(current);
        var prevJson = _undoStack.Pop();
        var restored = ProfileStore.Deserialize(prevJson);
        if (restored is null) return;
        _config = restored;
        _lastSavedSnapshot = prevJson;
        _onConfigSaved(_config);
        LoadAllUi();
        StatusText.Text = L10n.T("已撤销 (Ctrl+Z)", "Undid (Ctrl+Z)");
    }

    private void PerformRedo()
    {
        if (_redoStack.Count == 0) return;
        var current = ProfileStore.Serialize(_config);
        _undoStack.Push(current);
        var nextJson = _redoStack.Pop();
        var restored = ProfileStore.Deserialize(nextJson);
        if (restored is null) return;
        _config = restored;
        _lastSavedSnapshot = nextJson;
        _onConfigSaved(_config);
        LoadAllUi();
        StatusText.Text = L10n.T("已重做 (Ctrl+Shift+Z)", "Redid (Ctrl+Shift+Z)");
    }

    private void UndoBtn_Click(object sender, RoutedEventArgs e) => PerformUndo();
    private void RedoBtn_Click(object sender, RoutedEventArgs e) => PerformRedo();

    private void Window_PreviewKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (_isRecordingHotkey) return;
        if ((Keyboard.Modifiers & ModifierKeys.Control) != 0 && e.Key == Key.Z)
        {
            // Let TextBox handle its own text undo when focused
            if (Keyboard.FocusedElement is System.Windows.Controls.TextBox) return;
            if ((Keyboard.Modifiers & ModifierKeys.Shift) != 0) PerformRedo();
            else PerformUndo();
            e.Handled = true;
        }
    }

    // MARK: - Persistence & Field Handlers

    private void SaveChanges(bool recordUndo = true)
    {
        if (!IsInitialized || _isLoading || _config is null) return;
        if (recordUndo) RecordUndoSnapshot();
        _lastSavedSnapshot = ProfileStore.Serialize(_config);
        _onConfigSaved(_config);
        DiagTriggerValue.Text = _config.Trigger.SummaryText();
        StatusText.Text = L10n.T($"已自动生效 ({DateTime.Now:HH:mm:ss})", $"Auto-saved ({DateTime.Now:HH:mm:ss})");
        UpdateUndoRedoButtons();
    }

    private void NavTab_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsInitialized || PageWheels is null || PageTrigger is null || PageNetwork is null || PageDiag is null) return;
        PageWheels.Visibility = NavWheelsRadio.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        PageTrigger.Visibility = NavTriggerRadio.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        PageNetwork.Visibility = NavNetworkRadio.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        PageDiag.Visibility = NavDiagRadio.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
    }

    public void SelectNetworkTab()
    {
        if (NavNetworkRadio is not null)
        {
            NavNetworkRadio.IsChecked = true;
            RenderNetworkRulesList();
        }
    }

    public void RefreshNetworkRulesFromOutside()
    {
        RenderNetworkRulesList();
    }

    private void ProfileMeta_Changed(object sender, TextChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || CurrentProfile is not { } profile) return;
        profile.Name = ProfileNameBox.Text.Trim();
        if (!profile.IsGlobalDefault)
        {
            profile.TargetProcessNames = TargetProcessesBox.Text
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .ToList();
        }
        RenderProfileCards();
        SaveChanges();
    }

    private void GlobalDefaultCheck_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsInitialized || _isLoading || CurrentProfile is not { } profile) return;
        if (GlobalDefaultCheck.IsChecked == true)
        {
            RecordUndoSnapshot();
            foreach (var p in _config.Profiles) p.IsGlobalDefault = (p.Id == profile.Id);
            LoadAllUi();
            SaveChanges(recordUndo: false);
        }
    }

    private void SliceText_Changed(object sender, TextChangedEventArgs e) => ApplySliceFields();
    private void SliceField_Changed(object sender, RoutedEventArgs e) => ApplySliceFields();

    private void ApplySliceFields()
    {
        if (!IsInitialized || _isLoading || CurrentSlice is not { } slice) return;
        slice.Title = SliceTitleBox.Text;
        slice.IconGlyph = SliceIconBox.Text;
        slice.AccentHex = SliceColorBox.Text;
        if (slice.ActionKind != ActionKind.Hotkey)
        {
            slice.Payload = PayloadBox.Text;
        }
        slice.RestoreClipboard = RestoreClipboardCheck.IsChecked == true;
        RefreshCenterHeaderAndCanvas();
        SaveChanges();
    }

    private void ActionKindCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || CurrentSlice is not { } slice || ActionKindCombo.SelectedValue is not ActionKind kind) return;
        if (slice.ActionKind == kind) return;

        RecordUndoSnapshot();
        slice.ActionKind = kind;

        // Clean sensible default payload when switching action types (prevents stale "Ctrl+C" in OpenUrl etc.!)
        slice.Payload = kind switch
        {
            ActionKind.Hotkey => "Ctrl+C",
            ActionKind.LaunchOrActivateApp => "notepad.exe",
            ActionKind.OpenPath => @"%USERPROFILE%\Desktop",
            ActionKind.OpenUrl => "https://www.google.com/search?q={clipboard}",
            ActionKind.PasteSnippet => string.Empty,
            _ => string.Empty
        };

        if (kind == ActionKind.Submenu && slice.Children.Count == 0)
        {
            slice.Children.Add(new WheelItem
            {
                Title = L10n.T("子项 1", "Child 1"),
                IconGlyph = "✦",
                AccentHex = slice.AccentHex,
                ActionKind = ActionKind.Hotkey,
                Payload = "Ctrl+C"
            });
            slice.Children.Add(new WheelItem
            {
                Title = L10n.T("子项 2", "Child 2"),
                IconGlyph = "⚡",
                AccentHex = slice.AccentHex,
                ActionKind = ActionKind.Hotkey,
                Payload = "Ctrl+V"
            });
        }

        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void SliceCombo_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || CurrentSlice is not { } slice) return;
        if (WindowTileCombo.SelectedValue is WindowTileKind tile) slice.WindowTile = tile;
        if (TextRuleCombo.SelectedValue is TextTransformRule rule) slice.TextRule = rule;
        if (NetworkActionCombo.SelectedValue is NetworkActionKind net) slice.NetworkAction = net;
        RefreshCenterHeaderAndCanvas();
        SaveChanges();
    }

    // MARK: - Live Hotkey Recorder

    private void HotkeyRecorderBtn_Click(object sender, RoutedEventArgs e)
    {
        _isRecordingHotkey = true;
        HotkeyRecorderBtn.Content = L10n.T("请按下快捷键组合... (Esc 取消)", "Press Shortcut Combo... (Esc to Cancel)");
        HotkeyRecorderBtn.Focus();
    }

    private void HotkeyRecorderBtn_LostFocus(object sender, RoutedEventArgs e)
    {
        if (!_isRecordingHotkey) return;
        _isRecordingHotkey = false;
        LoadSelectedSliceInspector();
    }

    private void HotkeyRecorderBtn_PreviewKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (!_isRecordingHotkey || CurrentSlice is not { } slice) return;
        e.Handled = true;

        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        if (key == Key.Escape)
        {
            _isRecordingHotkey = false;
            LoadSelectedSliceInspector();
            return;
        }
        if (key is Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt or Key.LeftShift or Key.RightShift or Key.LWin or Key.RWin)
        {
            return;
        }

        var parts = new List<string>();
        var mods = Keyboard.Modifiers;
        if ((mods & ModifierKeys.Control) != 0) parts.Add("Ctrl");
        if ((mods & ModifierKeys.Alt) != 0) parts.Add("Alt");
        if ((mods & ModifierKeys.Shift) != 0) parts.Add("Shift");
        if ((mods & ModifierKeys.Windows) != 0) parts.Add("Win");
        parts.Add(FormatKeyName(key));

        RecordUndoSnapshot();
        slice.Payload = string.Join("+", parts);
        _isRecordingHotkey = false;
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private static string FormatKeyName(Key key)
    {
        if (key is >= Key.A and <= Key.Z) return key.ToString();
        if (key is >= Key.D0 and <= Key.D9) return key.ToString()[1..];
        if (key is >= Key.F1 and <= Key.F24) return key.ToString();
        return key switch
        {
            Key.Space => "Space",
            Key.Return => "Enter",
            Key.Tab => "Tab",
            Key.Back => "Backspace",
            Key.Delete => "Delete",
            Key.Oem3 => "`",
            Key.OemMinus => "-",
            Key.OemPlus => "=",
            _ => key.ToString()
        };
    }

    // MARK: - Submenu Navigation & Canvas Buttons

    private void EnterSubmenu(WheelItem parent)
    {
        if (parent.ActionKind != ActionKind.Submenu || CurrentLevel >= 3) return;
        _submenuPath.Add(parent.Id);
        _selectedSliceId = parent.Children.FirstOrDefault()?.Id;
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
    }

    private void NavigateUpOneLevel()
    {
        if (_submenuPath.Count == 0) return;
        var popped = _submenuPath[^1];
        _submenuPath.RemoveAt(_submenuPath.Count - 1);
        _selectedSliceId = popped;
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
    }

    private void BackLevelBtn_Click(object sender, RoutedEventArgs e) => NavigateUpOneLevel();

    private void DeleteGroupBtn_Click(object sender, RoutedEventArgs e)
    {
        if (_submenuPath.Count == 0) return;
        RecordUndoSnapshot();
        var groupId = _submenuPath[^1];
        _submenuPath.RemoveAt(_submenuPath.Count - 1);
        var parentList = CurrentItemsList();
        var target = parentList.FirstOrDefault(i => i.Id == groupId);
        if (target is not null)
        {
            if (_submenuPath.Count == 0 && parentList.Count <= 2)
            {
                // Keep minimum 2 root slices by converting back to simple action
                target.ActionKind = ActionKind.Hotkey;
                target.Payload = "Ctrl+C";
                target.Children.Clear();
            }
            else
            {
                parentList.Remove(target);
            }
        }
        _selectedSliceId = parentList.FirstOrDefault()?.Id;
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void SubmenuActionBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentSlice is not { } slice || CurrentLevel >= 3) return;
        if (slice.ActionKind == ActionKind.Submenu)
        {
            EnterSubmenu(slice);
        }
        else
        {
            RecordUndoSnapshot();
            slice.ActionKind = ActionKind.Submenu;
            slice.Children = new List<WheelItem>
            {
                new() { Title = L10n.T("子项 1", "Child 1"), IconGlyph = "✦", AccentHex = slice.AccentHex, ActionKind = ActionKind.Hotkey, Payload = "Ctrl+C" },
                new() { Title = L10n.T("子项 2", "Child 2"), IconGlyph = "⚡", AccentHex = slice.AccentHex, ActionKind = ActionKind.Hotkey, Payload = "Ctrl+V" }
            };
            EnterSubmenu(slice);
            SaveChanges(recordUndo: false);
        }
    }

    private void EnterSubmenuInspectorBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentSlice is { ActionKind: ActionKind.Submenu } slice) EnterSubmenu(slice);
    }

    private void DeleteSubmenuInspectorBtn_Click(object sender, RoutedEventArgs e)
    {
        var items = CurrentItemsList();
        if (CurrentSlice is not { } slice) return;
        RecordUndoSnapshot();
        if (CurrentLevel == 1 && items.Count <= 2)
        {
            slice.ActionKind = ActionKind.Hotkey;
            slice.Payload = "Ctrl+C";
            slice.Children.Clear();
        }
        else
        {
            items.Remove(slice);
            if (items.Count == 0 && _submenuPath.Count > 0)
            {
                DeleteGroupBtn_Click(sender, e);
                return;
            }
            _selectedSliceId = items.FirstOrDefault()?.Id;
        }
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void AddSliceBtn_Click(object sender, RoutedEventArgs e)
    {
        var items = CurrentItemsList();
        if (items.Count >= 12) return;
        RecordUndoSnapshot();
        var item = new WheelItem
        {
            Title = L10n.T($"扇区 {items.Count + 1}", $"Slice {items.Count + 1}"),
            IconGlyph = "✦",
            AccentHex = PresetColors[items.Count % PresetColors.Length],
            ActionKind = ActionKind.Hotkey,
            Payload = "Ctrl+C"
        };
        items.Add(item);
        _selectedSliceId = item.Id;
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void BatchAddAppsBtn_Click(object sender, RoutedEventArgs e)
    {
        var items = CurrentItemsList();
        if (items.Count >= 12) return;
        var dlg = new Microsoft.Win32.OpenFileDialog
        {
            Filter = "Windows Applications (*.exe)|*.exe|All Files (*.*)|*.*",
            Multiselect = true
        };
        if (dlg.ShowDialog() != true) return;
        RecordUndoSnapshot();
        foreach (var path in dlg.FileNames)
        {
            if (items.Count >= 12) break;
            var name = System.IO.Path.GetFileNameWithoutExtension(path);
            var item = new WheelItem
            {
                Title = name,
                IconGlyph = "💻",
                AccentHex = PresetColors[items.Count % PresetColors.Length],
                ActionKind = ActionKind.LaunchOrActivateApp,
                Payload = path
            };
            items.Add(item);
            _selectedSliceId = item.Id;
        }
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void MoveLeftBtn_Click(object sender, RoutedEventArgs e) => MoveSelectedSlice(-1);
    private void MoveRightBtn_Click(object sender, RoutedEventArgs e) => MoveSelectedSlice(1);

    private void MoveSelectedSlice(int delta)
    {
        var items = CurrentItemsList();
        if (CurrentSlice is not { } slice) return;
        int idx = items.FindIndex(i => i.Id == slice.Id);
        int target = idx + delta;
        if (idx < 0 || target < 0 || target >= items.Count) return;
        RecordUndoSnapshot();
        (items[idx], items[target]) = (items[target], items[idx]);
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    private void DeleteSliceBtn_Click(object sender, RoutedEventArgs e)
    {
        var items = CurrentItemsList();
        if (CurrentSlice is not { } slice) return;
        if (CurrentLevel == 1 && items.Count <= 2) return;
        RecordUndoSnapshot();
        int idx = items.FindIndex(i => i.Id == slice.Id);
        items.Remove(slice);

        // If Level 2/3 group became empty, remove the empty group and step up automatically!
        if (items.Count == 0 && _submenuPath.Count > 0)
        {
            var emptyGroupId = _submenuPath[^1];
            _submenuPath.RemoveAt(_submenuPath.Count - 1);
            var parentList = CurrentItemsList();
            var emptyParent = parentList.FirstOrDefault(i => i.Id == emptyGroupId);
            if (emptyParent is not null)
            {
                if (_submenuPath.Count == 0 && parentList.Count <= 2)
                {
                    emptyParent.ActionKind = ActionKind.Hotkey;
                    emptyParent.Payload = "Ctrl+C";
                    emptyParent.Children.Clear();
                }
                else
                {
                    parentList.Remove(emptyParent);
                }
            }
            _selectedSliceId = parentList.FirstOrDefault()?.Id;
        }
        else
        {
            _selectedSliceId = items[Math.Clamp(idx, 0, items.Count - 1)].Id;
        }
        RefreshCenterHeaderAndCanvas();
        LoadSelectedSliceInspector();
        SaveChanges(recordUndo: false);
    }

    // MARK: - App Network Blocker Tab (Windows Defender Firewall)

    private void RenderNetworkRulesList()
    {
        if (NetworkRulesHost is null) return;
        NetworkRulesHost.Children.Clear();

        if (_config.NetworkBlockRules.Count == 0)
        {
            NetworkRulesHost.Children.Add(new TextBlock
            {
                Text = L10n.T(
                    "暂无管控应用。点击上方「浏览 .exe 添加管控」或「捕获正在运行的应用」，也可在轮盘扇区中选择「应用断网管控」一键断网当前软件。",
                    "No managed apps yet. Click \"Browse .exe\" or \"Capture Running App\" above, or add an \"App Network Blocker\" wheel slice."),
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(155, 163, 180)),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(4)
            });
            return;
        }

        foreach (var rule in _config.NetworkBlockRules.ToList())
        {
            var rowBorder = new Border
            {
                Background = new SolidColorBrush(System.Windows.Media.Color.FromRgb(27, 29, 34)),
                BorderBrush = new SolidColorBrush(System.Windows.Media.Color.FromRgb(51, 56, 69)),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(12, 9, 12, 9),
                Margin = new Thickness(0, 3, 0, 3)
            };

            var dock = new DockPanel();

            var actions = new StackPanel
            {
                Orientation = System.Windows.Controls.Orientation.Horizontal,
                VerticalAlignment = System.Windows.VerticalAlignment.Center
            };
            DockPanel.SetDock(actions, Dock.Right);

            var toggleBtn = new System.Windows.Controls.Button
            {
                Content = rule.IsBlocked ? L10n.T("恢复联网", "Allow Network") : L10n.T("禁止联网", "Block Network"),
                Style = (Style)FindResource(rule.IsBlocked ? "PrimaryPillButton" : "DangerButton"),
                Padding = new Thickness(12, 5, 12, 5),
                Margin = new Thickness(0, 0, 6, 0)
            };
            var capturedRule = rule;
            toggleBtn.Click += async (_, _) =>
            {
                bool targetBlock = !capturedRule.IsBlocked;
                var (ok, msg) = await WindowsFirewallService.SetAppBlockedAsync(capturedRule.AppName, capturedRule.ExecutablePath, targetBlock);
                if (ok)
                {
                    capturedRule.IsBlocked = targetBlock;
                    SaveChanges(recordUndo: false);
                    RenderNetworkRulesList();
                }
                StatusText.Text = msg;
            };
            actions.Children.Add(toggleBtn);

            var removeBtn = new System.Windows.Controls.Button
            {
                Content = "🗑",
                Style = (Style)FindResource("DarkButton"),
                Width = 30,
                Padding = new Thickness(0, 4, 0, 4)
            };
            removeBtn.Click += async (_, _) =>
            {
                if (capturedRule.IsBlocked)
                {
                    await WindowsFirewallService.SetAppBlockedAsync(capturedRule.AppName, capturedRule.ExecutablePath, block: false);
                }
                _config.NetworkBlockRules.Remove(capturedRule);
                SaveChanges(recordUndo: false);
                RenderNetworkRulesList();
            };
            actions.Children.Add(removeBtn);
            dock.Children.Add(actions);

            var info = new StackPanel { VerticalAlignment = System.Windows.VerticalAlignment.Center };
            var topLine = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal };
            topLine.Children.Add(new TextBlock
            {
                Text = capturedRule.AppName,
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Foreground = System.Windows.Media.Brushes.White
            });
            topLine.Children.Add(new Border
            {
                CornerRadius = new CornerRadius(9),
                Padding = new Thickness(7, 1, 7, 1),
                Margin = new Thickness(8, 0, 0, 0),
                Background = new SolidColorBrush(capturedRule.IsBlocked
                    ? System.Windows.Media.Color.FromArgb(48, 255, 69, 58)
                    : System.Windows.Media.Color.FromArgb(44, 48, 209, 88)),
                Child = new TextBlock
                {
                    Text = capturedRule.IsBlocked ? L10n.T("已禁止联网", "Blocked") : L10n.T("允许联网", "Allowed"),
                    FontSize = 10.5,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = new SolidColorBrush(capturedRule.IsBlocked
                        ? System.Windows.Media.Color.FromRgb(255, 107, 99)
                        : System.Windows.Media.Color.FromRgb(48, 209, 88))
                }
            });
            info.Children.Add(topLine);

            info.Children.Add(new TextBlock
            {
                Text = capturedRule.ExecutablePath,
                FontSize = 11,
                Foreground = new SolidColorBrush(System.Windows.Media.Color.FromRgb(148, 163, 184)),
                TextTrimming = TextTrimming.CharacterEllipsis,
                Margin = new Thickness(0, 2, 12, 0)
            });

            dock.Children.Add(info);
            rowBorder.Child = dock;
            NetworkRulesHost.Children.Add(rowBorder);
        }
    }

    private async void AddNetworkExeBtn_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new Microsoft.Win32.OpenFileDialog
        {
            Filter = "Windows Applications (*.exe)|*.exe"
        };
        if (dlg.ShowDialog() != true) return;
        await AddAndBlockExecutableAsync(System.IO.Path.GetFileNameWithoutExtension(dlg.FileName), dlg.FileName);
    }

    private void AddRunningNetworkAppBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        var running = Win32.ListRunningWindowApps()
            .Where(a => !string.IsNullOrWhiteSpace(a.ExecutablePath) && !WindowsFirewallService.IsProtected(a.ExecutablePath))
            .ToList();

        if (running.Count == 0)
        {
            menu.Items.Add(new MenuItem { Header = L10n.T("暂无可管控的运行中应用", "No eligible running apps"), IsEnabled = false });
        }
        else
        {
            foreach (var app in running.Take(20))
            {
                var mi = new MenuItem { Header = $"{app.ProcessName}  ({Truncate(app.Title, 24)})" };
                var pName = app.ProcessName;
                var pPath = app.ExecutablePath;
                mi.Click += async (_, _) => await AddAndBlockExecutableAsync(pName, pPath);
                menu.Items.Add(mi);
            }
        }
        menu.PlacementTarget = AddRunningNetworkAppBtn;
        menu.IsOpen = true;
    }

    private async Task AddAndBlockExecutableAsync(string appName, string exePath)
    {
        var existing = _config.NetworkBlockRules.FirstOrDefault(r => r.ExecutablePath.Equals(exePath, StringComparison.OrdinalIgnoreCase));
        var (ok, msg) = await WindowsFirewallService.SetAppBlockedAsync(appName, exePath, block: true);
        if (ok)
        {
            if (existing is not null)
            {
                existing.IsBlocked = true;
            }
            else
            {
                _config.NetworkBlockRules.Insert(0, new NetworkBlockRule
                {
                    AppName = appName,
                    ExecutablePath = exePath,
                    IsBlocked = true
                });
            }
            SaveChanges(recordUndo: false);
            RenderNetworkRulesList();
        }
        StatusText.Text = msg;
    }

    private async void UnblockAllAppsBtn_Click(object sender, RoutedEventArgs e)
    {
        var blocked = _config.NetworkBlockRules.Where(r => r.IsBlocked).ToList();
        if (blocked.Count == 0) return;
        var (ok, msg) = await WindowsFirewallService.UnblockAllAsync(blocked);
        if (ok)
        {
            foreach (var r in _config.NetworkBlockRules) r.IsBlocked = false;
            SaveChanges(recordUndo: false);
            RenderNetworkRulesList();
        }
        StatusText.Text = msg;
    }

    // MARK: - Menus: Add Profile / Share / Browse / Test Run

    private void AddProfileMenuBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();

        // 1. Running Windows Apps
        var runningMenu = new MenuItem { Header = L10n.T("捕获正在运行的应用", "Capture Running App") };
        var running = Win32.ListRunningWindowApps();
        if (running.Count == 0)
        {
            runningMenu.Items.Add(new MenuItem { Header = L10n.T("暂无可捕获窗口", "No active apps"), IsEnabled = false });
        }
        else
        {
            foreach (var app in running.Take(20))
            {
                var mi = new MenuItem { Header = $"{app.ProcessName}  ({Truncate(app.Title, 24)})" };
                var proc = app.ProcessName;
                mi.Click += (_, _) => AddCustomAppProfile(proc);
                runningMenu.Items.Add(mi);
            }
        }
        menu.Items.Add(runningMenu);

        // 2. Browse .exe
        var browseItem = new MenuItem { Header = L10n.T("浏览 .exe 应用创建专属盘...", "Browse .exe to Create Profile...") };
        browseItem.Click += (_, _) =>
        {
            var dlg = new Microsoft.Win32.OpenFileDialog { Filter = "Windows Applications (*.exe)|*.exe" };
            if (dlg.ShowDialog() == true)
            {
                AddCustomAppProfile(System.IO.Path.GetFileNameWithoutExtension(dlg.FileName));
            }
        };
        menu.Items.Add(browseItem);

        menu.Items.Add(new Separator());

        // 3. Curated Presets
        var presetsMenu = new MenuItem { Header = L10n.T("职业与场景预设模板", "Curated Presets") };
        AddPresetMenuItem(presetsMenu, L10n.T("浏览器专属盘", "Browser Wheel"), PresetCatalog.CreateBrowserProfile);
        AddPresetMenuItem(presetsMenu, L10n.T("开发者效率盘", "Developer Wheel"), PresetCatalog.CreateDeveloperProfile);
        AddPresetMenuItem(presetsMenu, L10n.T("设计师效率盘", "Designer Wheel"), PresetCatalog.CreateDesignerProfile);
        AddPresetMenuItem(presetsMenu, L10n.T("办公与文档效率盘", "Office & Writing Wheel"), PresetCatalog.CreateOfficeProfile);
        menu.Items.Add(presetsMenu);

        menu.PlacementTarget = AddProfileMenuBtn;
        menu.IsOpen = true;
    }

    private void AddPresetMenuItem(MenuItem parent, string header, Func<WheelProfile> factory)
    {
        var mi = new MenuItem { Header = header };
        mi.Click += (_, _) =>
        {
            RecordUndoSnapshot();
            var profile = factory();
            int insertIdx = Math.Min(1, _config.Profiles.Count);
            _config.Profiles.Insert(insertIdx, profile);
            _selectedProfileId = profile.Id;
            _submenuPath.Clear();
            _selectedSliceId = profile.Items.FirstOrDefault()?.Id;
            LoadAllUi();
            SaveChanges(recordUndo: false);
        };
        parent.Items.Add(mi);
    }

    private void AddCustomAppProfile(string processName)
    {
        if (string.IsNullOrWhiteSpace(processName)) return;
        RecordUndoSnapshot();
        var profile = new WheelProfile
        {
            Name = L10n.T($"{processName} 专属", $"{processName} Wheel"),
            TargetProcessNames = new List<string> { processName },
            Items = new List<WheelItem>
            {
                new() { Title = L10n.T("复制", "Copy"), IconGlyph = "📋", AccentHex = "#0A84FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+C" },
                new() { Title = L10n.T("粘贴", "Paste"), IconGlyph = "📥", AccentHex = "#30D158", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+V" },
                new() { Title = L10n.T("撤销", "Undo"), IconGlyph = "↶", AccentHex = "#FF9F0A", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Z" },
                new() { Title = L10n.T("保存", "Save"), IconGlyph = "💾", AccentHex = "#5E5CE6", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+S" },
                new() { Title = L10n.T("左半屏", "Left Half"), IconGlyph = "◧", AccentHex = "#64D2FF", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.LeftHalf },
                new() { Title = L10n.T("右半屏", "Right Half"), IconGlyph = "◨", AccentHex = "#BF5AF2", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.RightHalf }
            }
        };
        int insertIdx = Math.Min(1, _config.Profiles.Count);
        _config.Profiles.Insert(insertIdx, profile);
        _selectedProfileId = profile.Id;
        _submenuPath.Clear();
        _selectedSliceId = profile.Items.FirstOrDefault()?.Id;
        LoadAllUi();
        SaveChanges(recordUndo: false);
    }

    private void PickProfileAppBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentProfile is not { IsGlobalDefault: false } profile) return;
        var dlg = new Microsoft.Win32.OpenFileDialog { Filter = "Windows Applications (*.exe)|*.exe" };
        if (dlg.ShowDialog() != true) return;
        var proc = System.IO.Path.GetFileNameWithoutExtension(dlg.FileName);
        if (!profile.TargetProcessNames.Contains(proc, StringComparer.OrdinalIgnoreCase))
        {
            RecordUndoSnapshot();
            profile.TargetProcessNames.Add(proc);
            LoadAllUi();
            SaveChanges(recordUndo: false);
        }
    }

    private void ShareCopyBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        var exportItem = new MenuItem { Header = L10n.T("导出配置 JSON...", "Export JSON...") };
        exportItem.Click += ExportJsonBtn_Click;
        menu.Items.Add(exportItem);

        var dupItem = new MenuItem { Header = L10n.T("复制一份当前轮盘", "Duplicate Current Profile") };
        dupItem.Click += (_, _) =>
        {
            if (CurrentProfile is not { } current) return;
            RecordUndoSnapshot();
            var clonedConfig = ProfileStore.Deserialize(ProfileStore.Serialize(_config));
            var copy = clonedConfig?.Profiles.FirstOrDefault(p => p.Id == current.Id);
            if (copy is null) return;
            copy.Id = Guid.NewGuid().ToString("N");
            copy.IsGlobalDefault = false;
            copy.Name = $"{current.Name} {L10n.T("副本", "Copy")}";
            _config.Profiles.Add(copy);
            _selectedProfileId = copy.Id;
            _submenuPath.Clear();
            LoadAllUi();
            SaveChanges(recordUndo: false);
        };
        menu.Items.Add(dupItem);

        menu.PlacementTarget = ShareCopyBtn;
        menu.IsOpen = true;
    }

    private void DeleteProfileBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentProfile is not { IsGlobalDefault: false } profile || _config.Profiles.Count <= 1) return;
        RecordUndoSnapshot();
        _config.Profiles.Remove(profile);
        _selectedProfileId = _config.Profiles[0].Id;
        _submenuPath.Clear();
        _selectedSliceId = _config.Profiles[0].Items.FirstOrDefault()?.Id;
        LoadAllUi();
        SaveChanges(recordUndo: false);
    }

    private void BrowsePayloadBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentSlice is not { } slice) return;
        var dlg = new Microsoft.Win32.OpenFileDialog
        {
            Filter = slice.ActionKind == ActionKind.LaunchOrActivateApp
                ? "Windows Applications (*.exe)|*.exe|All Files (*.*)|*.*"
                : "All Files (*.*)|*.*"
        };
        if (dlg.ShowDialog() == true)
        {
            PayloadBox.Text = dlg.FileName;
        }
    }

    private void PasteClipboardPayloadBtn_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (System.Windows.Clipboard.ContainsText())
            {
                PayloadBox.Text = System.Windows.Clipboard.GetText();
            }
        }
        catch { }
    }

    private void ClearPayloadBtn_Click(object sender, RoutedEventArgs e) => PayloadBox.Text = string.Empty;

    private void TestRunSliceBtn_Click(object sender, RoutedEventArgs e)
    {
        if (CurrentSlice is { } slice && slice.ActionKind != ActionKind.Submenu)
        {
            _onTestAction(slice);
        }
    }

    // MARK: - Settings / Language / JSON Import-Export

    private void LanguageCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || LanguageCombo.SelectedValue is not AppLanguage lang) return;
        _config.Language = lang;
        L10n.Current = lang;
        _onConfigSaved(_config);
        LoadAllUi();
    }

    private void SettingsCombo_Changed(object sender, SelectionChangedEventArgs e) => ApplySettings();
    private void SettingsSlider_Changed(object sender, RoutedPropertyChangedEventArgs<double> e) => ApplySettings();
    private void Settings_Changed(object sender, RoutedEventArgs e) => ApplySettings();

    private void ApplySettings()
    {
        if (!IsInitialized || _isLoading || _config is null) return;
        if (EnableKeyboardCheck is null || HoldModifierCombo is null || HoldDurationSlider is null ||
            HoldDurationValueText is null || EnableMouseCheck is null || MouseButtonCombo is null ||
            TriggerModeCombo is null || DarkGlassCheck is null || ShowLabelsCheck is null ||
            GlassOpacitySlider is null || GlassOpacityValueText is null)
        {
            return;
        }

        _config.Trigger.EnableKeyboardTrigger = EnableKeyboardCheck.IsChecked == true;
        if (HoldModifierCombo.SelectedValue is TriggerModifierKey mod) _config.Trigger.HoldModifier = mod;
        _config.Trigger.HoldDurationMs = (int)HoldDurationSlider.Value;
        HoldDurationValueText.Text = $"{_config.Trigger.HoldDurationMs / 1000.0:0.00} s";
        _config.Trigger.EnableMouseTrigger = EnableMouseCheck.IsChecked == true;
        if (MouseButtonCombo.SelectedValue is MouseTriggerButton btn) _config.Trigger.MouseButton = btn;
        if (TriggerModeCombo.SelectedValue is TriggerMode mode) _config.Trigger.Mode = mode;
        _config.Appearance.DarkGlass = DarkGlassCheck.IsChecked == true;
        _config.Appearance.ShowSliceLabels = ShowLabelsCheck.IsChecked == true;
        _config.Appearance.GlassOpacity = Math.Round(GlassOpacitySlider.Value, 2);
        GlassOpacityValueText.Text = $"{(int)(_config.Appearance.GlassOpacity * 100)}%";
        SaveChanges(recordUndo: false);
    }

    private void StartupCheck_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsInitialized || _isLoading) return;
        StartupManager.SetEnabled(StartupCheck.IsChecked == true);
    }

    private void OpenConfigFolderBtn_Click(object sender, RoutedEventArgs e)
    {
        var dir = System.IO.Path.GetDirectoryName(_configPath);
        if (!string.IsNullOrEmpty(dir) && Directory.Exists(dir))
        {
            Process.Start(new ProcessStartInfo { FileName = dir, UseShellExecute = true });
        }
    }

    private void ResetDefaultsBtn_Click(object sender, RoutedEventArgs e)
    {
        RecordUndoSnapshot();
        var lang = _config.Language;
        _config = PresetCatalog.CreateStarterConfiguration();
        _config.Language = lang;
        _submenuPath.Clear();
        _selectedProfileId = _config.Profiles.FirstOrDefault()?.Id;
        _selectedSliceId = _config.Profiles.FirstOrDefault()?.Items.FirstOrDefault()?.Id;
        _onConfigSaved(_config);
        LoadAllUi();
    }

    private void ExportJsonBtn_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new Microsoft.Win32.SaveFileDialog
        {
            Filter = "PrismWheel JSON (*.json)|*.json",
            FileName = "prismwheel-config.json"
        };
        if (dlg.ShowDialog() == true)
        {
            File.WriteAllText(dlg.FileName, ProfileStore.Serialize(_config));
            StatusText.Text = L10n.T("已导出 JSON 配置", "Exported JSON");
        }
    }

    private void ImportJsonBtn_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new Microsoft.Win32.OpenFileDialog { Filter = "PrismWheel JSON (*.json)|*.json" };
        if (dlg.ShowDialog() != true) return;
        try
        {
            var imported = ProfileStore.Deserialize(File.ReadAllText(dlg.FileName));
            if (imported is not null && imported.Profiles.Count > 0)
            {
                RecordUndoSnapshot();
                _config = imported;
                L10n.Current = _config.Language;
                _submenuPath.Clear();
                _selectedProfileId = _config.Profiles.FirstOrDefault()?.Id;
                _selectedSliceId = _config.Profiles.FirstOrDefault()?.Items.FirstOrDefault()?.Id;
                _onConfigSaved(_config);
                LoadAllUi();
                StatusText.Text = L10n.T("已导入 JSON 配置", "Imported JSON");
            }
        }
        catch (Exception ex)
        {
            System.Windows.MessageBox.Show(ex.Message, "PrismWheel", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    private void PreviewWheelBtn_Click(object sender, RoutedEventArgs e)
    {
        _onPreviewWheel(CurrentProfile);
    }

    // MARK: - Geometry Utilities

    private static StreamGeometry BuildAnnularSector(double cx, double cy, double innerR, double outerR, double startDeg, double endDeg)
    {
        var geom = new StreamGeometry();
        using var ctx = geom.Open();
        bool largeArc = (endDeg - startDeg) > 180.0;
        var p1 = Polar(cx, cy, outerR, startDeg);
        var p2 = Polar(cx, cy, outerR, endDeg);
        var p3 = Polar(cx, cy, innerR, endDeg);
        var p4 = Polar(cx, cy, innerR, startDeg);

        ctx.BeginFigure(p1, true, true);
        ctx.ArcTo(p2, new System.Windows.Size(outerR, outerR), 0, largeArc, SweepDirection.Clockwise, true, false);
        ctx.LineTo(p3, true, false);
        ctx.ArcTo(p4, new System.Windows.Size(innerR, innerR), 0, largeArc, SweepDirection.Counterclockwise, true, false);
        geom.Freeze();
        return geom;
    }

    private static System.Windows.Point Polar(double cx, double cy, double r, double angleDegFrom12)
    {
        double rad = angleDegFrom12 * (Math.PI / 180.0);
        return new System.Windows.Point(cx + r * Math.Sin(rad), cy - r * Math.Cos(rad));
    }

    private static System.Windows.Media.Color ParseColor(string? hex, System.Windows.Media.Color fallback)
    {
        if (string.IsNullOrWhiteSpace(hex)) return fallback;
        try { return (System.Windows.Media.Color)System.Windows.Media.ColorConverter.ConvertFromString(hex); }
        catch { return fallback; }
    }

    private static string Truncate(string s, int max) => s.Length <= max ? s : s[..max] + "…";

    private sealed record ComboOption<T>(T Value, string Label);
}
