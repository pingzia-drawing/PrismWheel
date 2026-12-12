using System.IO;
using System.Windows;
using System.Windows.Controls;
using Microsoft.Win32;
using PrismWheel.App.Services;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;
using PrismWheel.Core.Storage;

namespace PrismWheel.App.Editor;

public partial class EditorWindow : Window
{
    private WheelConfiguration _config;
    private readonly Action<WheelConfiguration> _onConfigSaved;
    private readonly Action<WheelProfile?> _onPreviewWheel;
    private bool _isLoading = true;

    public EditorWindow(
        WheelConfiguration config,
        Action<WheelConfiguration> onConfigSaved,
        Action<WheelProfile?> onPreviewWheel)
    {
        _config = config;
        _onConfigSaved = onConfigSaved;
        _onPreviewWheel = onPreviewWheel;
        _isLoading = true;

        InitializeComponent();
        LoadAllUi();
    }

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
                new(MouseTriggerButton.XButton1, L10n.T("鼠标侧键 1（后退）", "Mouse Side Button 1 (Back)")),
                new(MouseTriggerButton.XButton2, L10n.T("鼠标侧键 2（前进）", "Mouse Side Button 2 (Forward)"))
            };
            MouseButtonCombo.SelectedValuePath = "Value";
            MouseButtonCombo.DisplayMemberPath = "Label";

            TriggerModeCombo.ItemsSource = new List<ComboOption<TriggerMode>>
            {
                new(TriggerMode.HoldAndRelease, L10n.T("按住唤起 → 划向扇区 → 松手即执行（推荐）", "Hold → Swipe → Release to Execute (Recommended)")),
                new(TriggerMode.TapAndClick, L10n.T("呼出后保持打开 → 移动点击执行（Tap-Click）", "Toggle Open → Move & Click (Tap-Click)"))
            };
            TriggerModeCombo.SelectedValuePath = "Value";
            TriggerModeCombo.DisplayMemberPath = "Label";

            // Settings values
            EnableKeyboardCheck.IsChecked = _config.Trigger.EnableKeyboardTrigger;
            HoldModifierCombo.SelectedValue = _config.Trigger.HoldModifier;
            HoldDurationSlider.Value = _config.Trigger.HoldDurationMs;
            HoldDurationValueText.Text = $"{_config.Trigger.HoldDurationMs} ms";
            EnableMouseCheck.IsChecked = _config.Trigger.EnableMouseTrigger;
            MouseButtonCombo.SelectedValue = _config.Trigger.MouseButton == MouseTriggerButton.None ? MouseTriggerButton.Middle : _config.Trigger.MouseButton;
            TriggerModeCombo.SelectedValue = _config.Trigger.Mode;
            DarkGlassCheck.IsChecked = _config.Appearance.DarkGlass;
            ShowLabelsCheck.IsChecked = _config.Appearance.ShowSliceLabels;
            StartupCheck.IsChecked = StartupManager.IsEnabled();

            RefreshProfileList(preserveIndex: 0);
        }
        finally
        {
            _isLoading = false;
        }
    }

    private void ApplyLocalizedLabels()
    {
        Title = L10n.T("PrismWheel · 轮盘编排器与设置", "PrismWheel · Wheel Editor & Settings");
        TriggerSummaryBadge.Text = _config.Trigger.SummaryText();
        LanguageLabel.Text = L10n.T("语言:", "Language:");
        ExportJsonBtn.Content = L10n.T("导出 JSON", "Export JSON");
        ImportJsonBtn.Content = L10n.T("导入 JSON", "Import JSON");
        PreviewWheelBtn.Content = L10n.T("实时预览轮盘", "Preview Wheel");

        TabWheelsHeader.Header = L10n.T("轮盘编排", "Wheels");
        TabSettingsHeader.Header = L10n.T("触发与外观设置", "Trigger & Glass");
        ProfilesHeaderText.Text = L10n.T("场景轮盘", "Profiles");
        ProfileNameLabel.Text = L10n.T("轮盘名称", "Profile Name");
        TargetProcessesLabel.Text = L10n.T("绑定进程名（逗号分隔，如 chrome, Code）", "Target Processes (comma-separated, e.g. chrome, Code)");
        SlicesHeaderText.Text = L10n.T("扇区列表", "Slices");
        InspectorTitleText.Text = L10n.T("扇区属性设置", "Slice Inspector");
        SliceNameLabel.Text = L10n.T("扇区名称", "Title");
        SliceIconLabel.Text = L10n.T("图标 / Emoji", "Icon / Emoji");
        SliceColorLabel.Text = L10n.T("高亮色 HEX", "Accent HEX");
        ActionKindLabel.Text = L10n.T("动作类型", "Action Type");
        WindowTileLabel.Text = L10n.T("分屏布局", "Window Layout");
        TextRuleLabel.Text = L10n.T("文本清洗规则", "Text Cleanup Rule");
        RestoreClipboardCheck.Content = L10n.T("粘贴片段后自动恢复原剪贴板", "Restore original clipboard after pasting");

        KeyboardGroupHeader.Text = L10n.T("键盘触发设置", "Keyboard Trigger");
        EnableKeyboardCheck.Content = L10n.T("开启长按修饰键呼出（不影响 Alt+Tab / Ctrl+C 等常规组合键）", "Enable hold-modifier activation (never conflicts with Alt+Tab / Ctrl+C)");
        HoldKeyLabel.Text = L10n.T("长按修饰键:", "Hold Modifier:");
        HoldDurationLabel.Text = L10n.T("长按时长 (ms):", "Hold Duration:");
        MouseGroupHeader.Text = L10n.T("鼠标触发与交互模式", "Mouse Trigger & Interaction Mode");
        EnableMouseCheck.Content = L10n.T("开启鼠标按键零延迟呼出", "Enable zero-latency mouse button trigger");
        MouseButtonLabel.Text = L10n.T("鼠标触发按键:", "Mouse Button:");
        TriggerModeLabel.Text = L10n.T("交互模式:", "Interaction Mode:");
        AppearanceGroupHeader.Text = L10n.T("玻璃外观与开机自启", "Glass Appearance & Startup");
        DarkGlassCheck.Content = L10n.T("深色毛玻璃主题（Dark Glass）", "Dark Frosted Glass Theme");
        ShowLabelsCheck.Content = L10n.T("在扇区中显示文字标签", "Show Slice Text Labels");
        StartupCheck.Content = L10n.T("随 Windows 登录自动启动 PrismWheel", "Launch PrismWheel on Windows Startup");
        ResetDefaultsBtn.Content = L10n.T("恢复出厂默认配置", "Reset to Factory Defaults");
    }

    private void RefreshProfileList(int preserveIndex = 0)
    {
        ProfileListBox.ItemsSource = null;
        ProfileListBox.ItemsSource = _config.Profiles;
        if (_config.Profiles.Count > 0)
        {
            ProfileListBox.SelectedIndex = Math.Clamp(preserveIndex, 0, _config.Profiles.Count - 1);
        }
    }

    private WheelProfile? SelectedProfile => ProfileListBox.SelectedItem as WheelProfile;
    private WheelItem? SelectedSlice => SliceListBox.SelectedItem as WheelItem;

    private void ProfileListBox_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        var profile = SelectedProfile;
        if (profile is null) return;

        bool prev = _isLoading;
        _isLoading = true;
        try
        {
            ProfileNameBox.Text = profile.Name;
            TargetProcessesBox.Text = string.Join(", ", profile.TargetProcessNames);
            TargetProcessesBox.IsEnabled = !profile.IsGlobalDefault;
            DeleteProfileBtn.IsEnabled = !profile.IsGlobalDefault && _config.Profiles.Count > 1;

            SliceListBox.ItemsSource = null;
            SliceListBox.ItemsSource = profile.Items;
            if (profile.Items.Count > 0)
            {
                SliceListBox.SelectedIndex = 0;
            }
        }
        finally
        {
            _isLoading = prev;
        }
        LoadSelectedSliceInspector();
    }

    private void SliceListBox_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_isLoading) return;
        LoadSelectedSliceInspector();
    }

    private void LoadSelectedSliceInspector()
    {
        var slice = SelectedSlice;
        InspectorPanel.IsEnabled = slice is not null;
        if (slice is null) return;

        bool prev = _isLoading;
        _isLoading = true;
        try
        {
            SliceTitleBox.Text = slice.Title;
            SliceIconBox.Text = slice.IconGlyph;
            SliceColorBox.Text = slice.AccentHex;
            ActionKindCombo.SelectedValue = slice.ActionKind;
            PayloadBox.Text = slice.Payload;
            WindowTileCombo.SelectedValue = slice.WindowTile;
            TextRuleCombo.SelectedValue = slice.TextRule;
            RestoreClipboardCheck.IsChecked = slice.RestoreClipboard;
            UpdateInspectorVisibility(slice);
        }
        finally
        {
            _isLoading = prev;
        }
    }

    private void UpdateInspectorVisibility(WheelItem slice)
    {
        PayloadSection.Visibility = Visibility.Collapsed;
        WindowTileSection.Visibility = Visibility.Collapsed;
        TextRuleSection.Visibility = Visibility.Collapsed;
        RestoreClipboardCheck.Visibility = Visibility.Collapsed;
        SubmenuNotePanel.Visibility = Visibility.Collapsed;

        switch (slice.ActionKind)
        {
            case ActionKind.Hotkey:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("快捷键组合（如 Ctrl+Shift+T / Win+Shift+S）", "Shortcut Combo (e.g. Ctrl+Shift+T / Win+Shift+S)");
                break;
            case ActionKind.LaunchOrActivateApp:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("应用可执行文件或路径（如 chrome.exe / wt.exe）", "Executable Name or Path (e.g. chrome.exe / wt.exe)");
                break;
            case ActionKind.OpenPath:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("文件或文件夹路径（支持 %USERPROFILE%）", "File or Folder Path (supports %USERPROFILE%)");
                break;
            case ActionKind.OpenUrl:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("网址模板（支持 {clipboard} 占位符）", "URL Template (supports {clipboard})");
                break;
            case ActionKind.PasteSnippet:
                PayloadSection.Visibility = Visibility.Visible;
                PayloadLabel.Text = L10n.T("要粘贴的文本片段", "Text Snippet to Paste");
                RestoreClipboardCheck.Visibility = Visibility.Visible;
                break;
            case ActionKind.WindowTile:
                WindowTileSection.Visibility = Visibility.Visible;
                break;
            case ActionKind.TransformClipboard:
                TextRuleSection.Visibility = Visibility.Visible;
                break;
            case ActionKind.Submenu:
                SubmenuNotePanel.Visibility = Visibility.Visible;
                SubmenuHintText.Text = L10n.T(
                    $"当前包含 {slice.Children.Count} 个二级子扇区（可在导出的 JSON 中自定义 2/3 级嵌套弧带）。",
                    $"Contains {slice.Children.Count} nested Level-2 slices (you can customize Level-2/3 arcs via JSON export/import).");
                break;
        }
    }

    private void SaveChanges()
    {
        if (_isLoading) return;
        TriggerSummaryBadge.Text = _config.Trigger.SummaryText();
        _onConfigSaved(_config);
        SaveStatusText.Text = L10n.T($"✓ 已自动保存 ({DateTime.Now:HH:mm:ss})", $"✓ Saved ({DateTime.Now:HH:mm:ss})");
    }

    private void ProfileMeta_Changed(object sender, TextChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || SelectedProfile is not { } profile) return;
        profile.Name = ProfileNameBox.Text.Trim();
        if (!profile.IsGlobalDefault)
        {
            profile.TargetProcessNames = TargetProcessesBox.Text
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .ToList();
        }
        ProfileListBox.Items.Refresh();
        SaveChanges();
    }

    private void SliceText_Changed(object sender, TextChangedEventArgs e) => ApplySliceFields();

    private void SliceField_Changed(object sender, RoutedEventArgs e) => ApplySliceFields();

    private void ApplySliceFields()
    {
        if (!IsInitialized || _isLoading || SelectedSlice is not { } slice) return;
        slice.Title = SliceTitleBox.Text;
        slice.IconGlyph = SliceIconBox.Text;
        slice.AccentHex = SliceColorBox.Text;
        slice.Payload = PayloadBox.Text;
        slice.RestoreClipboard = RestoreClipboardCheck.IsChecked == true;
        SliceListBox.Items.Refresh();
        SaveChanges();
    }

    private void ActionKindCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || SelectedSlice is not { } slice || ActionKindCombo.SelectedValue is not ActionKind kind) return;
        slice.ActionKind = kind;
        if (kind == ActionKind.Submenu && slice.Children.Count == 0)
        {
            slice.Children.Add(new WheelItem
            {
                Title = L10n.T("子项 1", "Child 1"),
                IconGlyph = "✦",
                ActionKind = ActionKind.Hotkey,
                Payload = "Ctrl+C"
            });
        }
        UpdateInspectorVisibility(slice);
        SaveChanges();
    }

    private void SliceCombo_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!IsInitialized || _isLoading || SelectedSlice is not { } slice) return;
        if (WindowTileCombo.SelectedValue is WindowTileKind tile) slice.WindowTile = tile;
        if (TextRuleCombo.SelectedValue is TextTransformRule rule) slice.TextRule = rule;
        SaveChanges();
    }

    private void AddProfileBtn_Click(object sender, RoutedEventArgs e)
    {
        var profile = new WheelProfile
        {
            Name = L10n.T("自定义场景盘", "Custom Profile"),
            TargetProcessNames = new List<string> { "notepad" },
            Items = new List<WheelItem>
            {
                new() { Title = L10n.T("复制", "Copy"), IconGlyph = "📋", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+C" },
                new() { Title = L10n.T("粘贴", "Paste"), IconGlyph = "📥", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+V" },
                new() { Title = L10n.T("左半屏", "Left Half"), IconGlyph = "◧", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.LeftHalf },
                new() { Title = L10n.T("右半屏", "Right Half"), IconGlyph = "◨", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.RightHalf }
            }
        };
        _config.Profiles.Add(profile);
        RefreshProfileList(_config.Profiles.Count - 1);
        SaveChanges();
    }

    private void DeleteProfileBtn_Click(object sender, RoutedEventArgs e)
    {
        if (SelectedProfile is not { } profile || profile.IsGlobalDefault || _config.Profiles.Count <= 1) return;
        _config.Profiles.Remove(profile);
        RefreshProfileList(0);
        SaveChanges();
    }

    private void AddSliceBtn_Click(object sender, RoutedEventArgs e)
    {
        if (SelectedProfile is not { } profile || profile.Items.Count >= 12) return;
        profile.Items.Add(new WheelItem
        {
            Title = L10n.T($"新扇区 {profile.Items.Count + 1}", $"Slice {profile.Items.Count + 1}"),
            IconGlyph = "✦",
            AccentHex = "#0A84FF",
            ActionKind = ActionKind.Hotkey,
            Payload = "Ctrl+C"
        });
        SliceListBox.Items.Refresh();
        SliceListBox.SelectedIndex = profile.Items.Count - 1;
        SaveChanges();
    }

    private void RemoveSliceBtn_Click(object sender, RoutedEventArgs e)
    {
        if (SelectedProfile is not { } profile || SelectedSlice is not { } slice || profile.Items.Count <= 2) return;
        profile.Items.Remove(slice);
        SliceListBox.Items.Refresh();
        SliceListBox.SelectedIndex = 0;
        SaveChanges();
    }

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
            TriggerModeCombo is null || DarkGlassCheck is null || ShowLabelsCheck is null)
        {
            return;
        }
        _config.Trigger.EnableKeyboardTrigger = EnableKeyboardCheck.IsChecked == true;
        if (HoldModifierCombo.SelectedValue is TriggerModifierKey mod) _config.Trigger.HoldModifier = mod;
        _config.Trigger.HoldDurationMs = (int)HoldDurationSlider.Value;
        HoldDurationValueText.Text = $"{_config.Trigger.HoldDurationMs} ms";
        _config.Trigger.EnableMouseTrigger = EnableMouseCheck.IsChecked == true;
        if (MouseButtonCombo.SelectedValue is MouseTriggerButton btn) _config.Trigger.MouseButton = btn;
        if (TriggerModeCombo.SelectedValue is TriggerMode mode) _config.Trigger.Mode = mode;
        _config.Appearance.DarkGlass = DarkGlassCheck.IsChecked == true;
        _config.Appearance.ShowSliceLabels = ShowLabelsCheck.IsChecked == true;
        SaveChanges();
    }

    private void StartupCheck_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsInitialized || _isLoading) return;
        StartupManager.SetEnabled(StartupCheck.IsChecked == true);
    }

    private void ResetDefaultsBtn_Click(object sender, RoutedEventArgs e)
    {
        var currentLang = _config.Language;
        _config = PresetCatalog.CreateStarterConfiguration();
        _config.Language = currentLang;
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
            SaveStatusText.Text = L10n.T("✓ 已导出 JSON 配置", "✓ Exported JSON configuration");
        }
    }

    private void ImportJsonBtn_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new Microsoft.Win32.OpenFileDialog
        {
            Filter = "PrismWheel JSON (*.json)|*.json"
        };
        if (dlg.ShowDialog() == true)
        {
            try
            {
                var imported = ProfileStore.Deserialize(File.ReadAllText(dlg.FileName));
                if (imported is not null && imported.Profiles.Count > 0)
                {
                    _config = imported;
                    L10n.Current = _config.Language;
                    _onConfigSaved(_config);
                    LoadAllUi();
                    SaveStatusText.Text = L10n.T("✓ 已导入 JSON 配置", "✓ Imported JSON configuration");
                }
            }
            catch (Exception ex)
            {
                System.Windows.MessageBox.Show(ex.Message, "PrismWheel", MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }
    }

    private void PreviewWheelBtn_Click(object sender, RoutedEventArgs e)
    {
        _onPreviewWheel(SelectedProfile);
    }

    private sealed record ComboOption<T>(T Value, string Label);
}
