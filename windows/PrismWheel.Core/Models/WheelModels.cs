using System.Text.Json.Serialization;
using PrismWheel.Core.Localization;

namespace PrismWheel.Core.Models;

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum TriggerModifierKey
{
    Alt,
    Control,
    Win
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum TriggerMode
{
    HoldAndRelease,
    TapAndClick
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum MouseTriggerButton
{
    None,
    Middle,
    XButton1,
    XButton2
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum ActionKind
{
    Hotkey,
    LaunchOrActivateApp,
    OpenPath,
    OpenUrl,
    PasteSnippet,
    TransformClipboard,
    WindowTile,
    NetworkControl,
    Submenu
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum NetworkActionKind
{
    ToggleFrontmostAppBlock,
    BlockFrontmostApp,
    UnblockFrontmostApp,
    OpenNetworkManager
}

public sealed class NetworkBlockRule
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string AppName { get; set; } = string.Empty;
    public string ExecutablePath { get; set; } = string.Empty;
    public bool IsBlocked { get; set; }
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum WindowTileKind
{
    LeftHalf,
    RightHalf,
    TopHalf,
    BottomHalf,
    Center80,
    Maximize,
    Restore
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum TextTransformRule
{
    CleanPdfLineBreaks,
    CollapseWhitespace,
    NormalizePunctuation,
    PlainTextTrim,
    MarkdownQuote
}

public sealed class TriggerConfig
{
    public bool EnableKeyboardTrigger { get; set; } = true;
    public TriggerModifierKey HoldModifier { get; set; } = TriggerModifierKey.Alt;
    public int HoldDurationMs { get; set; } = 450;
    public MouseTriggerButton MouseButton { get; set; } = MouseTriggerButton.Middle;
    public bool EnableMouseTrigger { get; set; } = true;
    public TriggerMode Mode { get; set; } = TriggerMode.HoldAndRelease;
    public double DeadZoneRadius { get; set; } = 34.0;
    public double Ring1OuterRadius { get; set; } = 114.0;
    public double Ring2OuterRadius { get; set; } = 186.0;
    public double Ring3OuterRadius { get; set; } = 252.0;
    public double HysteresisDegrees { get; set; } = 4.0;

    public string SummaryText()
    {
        var parts = new List<string>();
        if (EnableKeyboardTrigger)
        {
            var keyName = HoldModifier switch
            {
                TriggerModifierKey.Alt => "Alt",
                TriggerModifierKey.Control => "Ctrl",
                TriggerModifierKey.Win => "Win",
                _ => "Alt"
            };
            parts.Add(L10n.T($"长按 {keyName} {HoldDurationMs / 1000.0:0.0}s", $"Hold {keyName} {HoldDurationMs / 1000.0:0.0}s"));
        }
        if (EnableMouseTrigger && MouseButton != MouseTriggerButton.None)
        {
            var btn = MouseButton switch
            {
                MouseTriggerButton.Middle => L10n.T("鼠标中键", "Middle Click"),
                MouseTriggerButton.XButton1 => L10n.T("鼠标侧键 1", "Mouse Side 1"),
                MouseTriggerButton.XButton2 => L10n.T("鼠标侧键 2", "Mouse Side 2"),
                _ => ""
            };
            if (!string.IsNullOrEmpty(btn)) parts.Add(btn);
        }
        return parts.Count == 0 ? L10n.T("未开启触发", "Disabled") : string.Join(" / ", parts);
    }
}

public sealed class AppearanceConfig
{
    public bool DarkGlass { get; set; } = true;
    public bool ShowSliceLabels { get; set; } = true;
    public double GlassOpacity { get; set; } = 0.88;
}

public sealed class WheelItem
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Title { get; set; } = string.Empty;
    public string IconGlyph { get; set; } = "✦";
    public string AccentHex { get; set; } = "#0A84FF";
    public ActionKind ActionKind { get; set; } = ActionKind.Hotkey;

    /// <summary>
    /// Action-specific payload:
    /// - Hotkey: e.g. "Ctrl+C", "Ctrl+Shift+T", "Win+Shift+S"
    /// - LaunchOrActivateApp: executable path or name (e.g. "notepad.exe", "wt.exe", "chrome.exe")
    /// - OpenPath: file or folder path (supports %USERPROFILE% etc.)
    /// - OpenUrl: URL template supporting {clipboard}
    /// - PasteSnippet: text snippet to paste
    /// </summary>
    public string Payload { get; set; } = string.Empty;
    public bool RestoreClipboard { get; set; } = true;
    public WindowTileKind WindowTile { get; set; } = WindowTileKind.LeftHalf;
    public TextTransformRule TextRule { get; set; } = TextTransformRule.CleanPdfLineBreaks;
    public NetworkActionKind NetworkAction { get; set; } = NetworkActionKind.ToggleFrontmostAppBlock;
    public List<WheelItem> Children { get; set; } = new();

    [JsonIgnore]
    public bool IsSubmenu => ActionKind == ActionKind.Submenu && Children.Count > 0;

    public static string ActionDisplayName(ActionKind kind) => kind switch
    {
        ActionKind.Hotkey => L10n.T("模拟快捷键", "Keyboard Shortcut"),
        ActionKind.LaunchOrActivateApp => L10n.T("启动 / 切换应用", "Launch / Switch App"),
        ActionKind.OpenPath => L10n.T("打开文件 / 文件夹", "Open File / Folder"),
        ActionKind.OpenUrl => L10n.T("打开网址", "Open URL"),
        ActionKind.PasteSnippet => L10n.T("插入文本片段", "Paste Text Snippet"),
        ActionKind.TransformClipboard => L10n.T("剪贴板文本清洗", "Clean Clipboard Text"),
        ActionKind.WindowTile => L10n.T("窗口快速分屏", "Window Tiling"),
        ActionKind.NetworkControl => L10n.T("应用断网管控（防火墙）", "App Network Blocker (Firewall)"),
        ActionKind.Submenu => L10n.T("多级分组弧带", "Nested Submenu Arc"),
        _ => kind.ToString()
    };

    public static string NetworkActionDisplayName(NetworkActionKind kind) => kind switch
    {
        NetworkActionKind.ToggleFrontmostAppBlock => L10n.T("一键切换当前 App 断网 / 恢复联网", "Toggle Frontmost App Block / Allow"),
        NetworkActionKind.BlockFrontmostApp => L10n.T("禁止当前前台 App 联网（防火墙）", "Block Frontmost App Network"),
        NetworkActionKind.UnblockFrontmostApp => L10n.T("恢复当前前台 App 联网", "Allow Frontmost App Network"),
        NetworkActionKind.OpenNetworkManager => L10n.T("打开「应用网络管控」面板", "Open App Network Blocker"),
        _ => kind.ToString()
    };

    public static string WindowTileDisplayName(WindowTileKind tile) => tile switch
    {
        WindowTileKind.LeftHalf => L10n.T("窗口靠左半屏", "Snap Left Half"),
        WindowTileKind.RightHalf => L10n.T("窗口靠右半屏", "Snap Right Half"),
        WindowTileKind.TopHalf => L10n.T("窗口靠上半屏", "Snap Top Half"),
        WindowTileKind.BottomHalf => L10n.T("窗口靠下半屏", "Snap Bottom Half"),
        WindowTileKind.Center80 => L10n.T("窗口居中 (80%)", "Center Window (80%)"),
        WindowTileKind.Maximize => L10n.T("窗口最大化", "Maximize Window"),
        WindowTileKind.Restore => L10n.T("还原窗口大小", "Restore Window"),
        _ => tile.ToString()
    };

    public static string TextRuleDisplayName(TextTransformRule rule) => rule switch
    {
        TextTransformRule.CleanPdfLineBreaks => L10n.T("清理 PDF 多余换行", "Clean PDF Line Breaks"),
        TextTransformRule.CollapseWhitespace => L10n.T("折叠多余空白", "Collapse Whitespace"),
        TextTransformRule.NormalizePunctuation => L10n.T("规范中英文间距标点", "Normalize Spacing & Punctuation"),
        TextTransformRule.PlainTextTrim => L10n.T("去首尾空白纯文本", "Trim as Plain Text"),
        TextTransformRule.MarkdownQuote => L10n.T("转为 Markdown 引用", "Format as Markdown Quote"),
        _ => rule.ToString()
    };
}

public sealed class WheelProfile
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = string.Empty;
    public bool IsGlobalDefault { get; set; }
    /// <summary>
    /// Target Windows process names without or with .exe (case-insensitive, e.g. "chrome", "msedge", "Code").
    /// </summary>
    public List<string> TargetProcessNames { get; set; } = new();
    public List<WheelItem> Items { get; set; } = new();
}

public sealed class WheelConfiguration
{
    public int SchemaVersion { get; set; } = 1;
    [JsonConverter(typeof(JsonStringEnumConverter))]
    public AppLanguage Language { get; set; } = AppLanguage.System;
    public TriggerConfig Trigger { get; set; } = new();
    public AppearanceConfig Appearance { get; set; } = new();
    public List<WheelProfile> Profiles { get; set; } = new();
    public List<NetworkBlockRule> NetworkBlockRules { get; set; } = new();
}
