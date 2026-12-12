using System.Text.Json;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;

namespace PrismWheel.Core.Storage;

public sealed class ProfileStore
{
    public static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    };

    public string ConfigPath { get; }

    public ProfileStore(string? customPath = null)
    {
        if (!string.IsNullOrWhiteSpace(customPath))
        {
            ConfigPath = customPath;
        }
        else
        {
            var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            ConfigPath = Path.Combine(appData, "PrismWheel", "config.json");
        }
    }

    public WheelConfiguration LoadOrCreateDefault()
    {
        try
        {
            if (File.Exists(ConfigPath))
            {
                var json = File.ReadAllText(ConfigPath);
                var parsed = JsonSerializer.Deserialize<WheelConfiguration>(json, JsonOptions);
                if (parsed is not null && parsed.Profiles.Count > 0)
                {
                    return parsed;
                }
            }
        }
        catch
        {
            // Fall back to fresh default configuration on corrupted file.
        }

        var starter = PresetCatalog.CreateStarterConfiguration();
        Save(starter);
        return starter;
    }

    public void Save(WheelConfiguration configuration)
    {
        var dir = Path.GetDirectoryName(ConfigPath);
        if (!string.IsNullOrEmpty(dir))
        {
            Directory.CreateDirectory(dir);
        }
        var json = Serialize(configuration);
        File.WriteAllText(ConfigPath, json);
    }

    public static string Serialize(WheelConfiguration configuration) =>
        JsonSerializer.Serialize(configuration, JsonOptions);

    public static WheelConfiguration? Deserialize(string json) =>
        JsonSerializer.Deserialize<WheelConfiguration>(json, JsonOptions);
}

public static class PresetCatalog
{
    public static WheelConfiguration CreateStarterConfiguration()
    {
        return new WheelConfiguration
        {
            SchemaVersion = 1,
            Language = AppLanguage.System,
            Trigger = new TriggerConfig(),
            Appearance = new AppearanceConfig(),
            Profiles = new List<WheelProfile>
            {
                CreateGlobalProfile(),
                CreateBrowserProfile(),
                CreateDeveloperProfile()
            }
        };
    }

    public static WheelProfile CreateGlobalProfile() => new()
    {
        Name = L10n.T("全局效率轮盘", "Global Wheel"),
        IsGlobalDefault = true,
        Items = new List<WheelItem>
        {
            new()
            {
                Title = L10n.T("智能分屏", "Window Tile"),
                IconGlyph = "◫",
                AccentHex = "#0A84FF",
                ActionKind = ActionKind.Submenu,
                Children = new List<WheelItem>
                {
                    new() { Title = L10n.T("左半屏", "Left Half"), IconGlyph = "◧", AccentHex = "#0A84FF", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.LeftHalf },
                    new() { Title = L10n.T("右半屏", "Right Half"), IconGlyph = "◨", AccentHex = "#0A84FF", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.RightHalf },
                    new() { Title = L10n.T("居中 80%", "Center 80%"), IconGlyph = "▣", AccentHex = "#5E5CE6", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.Center80 },
                    new() { Title = L10n.T("最大化", "Maximize"), IconGlyph = "⬜", AccentHex = "#34C759", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.Maximize }
                }
            },
            new()
            {
                Title = L10n.T("文本清洗", "Clean Text"),
                IconGlyph = "✨",
                AccentHex = "#30D158",
                ActionKind = ActionKind.Submenu,
                Children = new List<WheelItem>
                {
                    new() { Title = L10n.T("去 PDF 换行", "Fix PDF Wrap"), IconGlyph = "📄", AccentHex = "#30D158", ActionKind = ActionKind.TransformClipboard, TextRule = TextTransformRule.CleanPdfLineBreaks },
                    new() { Title = L10n.T("规范中英间距", "Fix Spacing"), IconGlyph = "Aa", AccentHex = "#30D158", ActionKind = ActionKind.TransformClipboard, TextRule = TextTransformRule.NormalizePunctuation },
                    new() { Title = L10n.T("MD 引用", "MD Quote"), IconGlyph = "❝", AccentHex = "#30D158", ActionKind = ActionKind.TransformClipboard, TextRule = TextTransformRule.MarkdownQuote }
                }
            },
            new()
            {
                Title = L10n.T("系统截图", "Screenshot"),
                IconGlyph = "✂",
                AccentHex = "#FF9F0A",
                ActionKind = ActionKind.Hotkey,
                Payload = "Win+Shift+S"
            },
            new()
            {
                Title = L10n.T("搜索剪贴板", "Web Search"),
                IconGlyph = "🔍",
                AccentHex = "#FF375F",
                ActionKind = ActionKind.OpenUrl,
                Payload = "https://www.google.com/search?q={clipboard}"
            },
            new()
            {
                Title = L10n.T("剪贴板历史", "Clipboard"),
                IconGlyph = "📋",
                AccentHex = "#BF5AF2",
                ActionKind = ActionKind.Hotkey,
                Payload = "Win+V"
            },
            new()
            {
                Title = L10n.T("终端", "Terminal"),
                IconGlyph = ">_",
                AccentHex = "#64D2FF",
                ActionKind = ActionKind.LaunchOrActivateApp,
                Payload = "wt.exe"
            }
        }
    };

    public static WheelProfile CreateBrowserProfile() => new()
    {
        Name = L10n.T("浏览器专属", "Browser Wheel"),
        IsGlobalDefault = false,
        TargetProcessNames = new List<string> { "chrome", "msedge", "firefox", "brave", "arc" },
        Items = new List<WheelItem>
        {
            new() { Title = L10n.T("新建标签", "New Tab"), IconGlyph = "＋", AccentHex = "#0A84FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+T" },
            new() { Title = L10n.T("关闭标签", "Close Tab"), IconGlyph = "✕", AccentHex = "#FF453A", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+W" },
            new() { Title = L10n.T("恢复标签", "Reopen Tab"), IconGlyph = "↶", AccentHex = "#30D158", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Shift+T" },
            new() { Title = L10n.T("地址栏", "Address Bar"), IconGlyph = "🔗", AccentHex = "#5E5CE6", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+L" },
            new() { Title = L10n.T("刷新页面", "Reload"), IconGlyph = "↻", AccentHex = "#FF9F0A", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+R" },
            new() { Title = L10n.T("开发者工具", "DevTools"), IconGlyph = "⌘", AccentHex = "#64D2FF", ActionKind = ActionKind.Hotkey, Payload = "F12" }
        }
    };

    public static WheelProfile CreateDeveloperProfile() => new()
    {
        Name = L10n.T("开发者效率盘", "Developer Wheel"),
        IsGlobalDefault = false,
        TargetProcessNames = new List<string> { "Code", "Cursor", "devenv", "rider64", "idea64" },
        Items = new List<WheelItem>
        {
            new() { Title = L10n.T("命令面板", "Commands"), IconGlyph = "⚡", AccentHex = "#0A84FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Shift+P" },
            new() { Title = L10n.T("全局搜索", "Find Files"), IconGlyph = "🔍", AccentHex = "#5E5CE6", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Shift+F" },
            new() { Title = L10n.T("快速打开", "Quick Open"), IconGlyph = "📂", AccentHex = "#30D158", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+P" },
            new() { Title = L10n.T("格式化代码", "Format"), IconGlyph = "✦", AccentHex = "#FF9F0A", ActionKind = ActionKind.Hotkey, Payload = "Alt+Shift+F" },
            new() { Title = L10n.T("切换终端", "Terminal"), IconGlyph = ">_", AccentHex = "#64D2FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+`" },
            new() { Title = L10n.T("左半屏", "Snap Left"), IconGlyph = "◧", AccentHex = "#BF5AF2", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.LeftHalf }
        }
    };

    public static WheelProfile CreateDesignerProfile() => new()
    {
        Name = L10n.T("设计师效率盘", "Designer Wheel"),
        IsGlobalDefault = false,
        TargetProcessNames = new List<string> { "Photoshop", "Figma", "Illustrator", "Affinity", "Blender" },
        Items = new List<WheelItem>
        {
            new() { Title = L10n.T("导出图像", "Export"), IconGlyph = "📤", AccentHex = "#0A84FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Shift+E" },
            new() { Title = L10n.T("撤销", "Undo"), IconGlyph = "↶", AccentHex = "#5E5CE6", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+Z" },
            new() { Title = L10n.T("截图取样", "Capture"), IconGlyph = "✂", AccentHex = "#FF9F0A", ActionKind = ActionKind.Hotkey, Payload = "Win+Shift+S" },
            new() { Title = L10n.T("放大视图", "Zoom In"), IconGlyph = "🔍", AccentHex = "#30D158", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+=" },
            new() { Title = L10n.T("缩小视图", "Zoom Out"), IconGlyph = "🔎", AccentHex = "#64D2FF", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+-" },
            new() { Title = L10n.T("居中画布", "Center"), IconGlyph = "▣", AccentHex = "#BF5AF2", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.Center80 }
        }
    };

    public static WheelProfile CreateOfficeProfile() => new()
    {
        Name = L10n.T("办公与文档效率盘", "Office & Writing Wheel"),
        IsGlobalDefault = false,
        TargetProcessNames = new List<string> { "WINWORD", "wps", "EXCEL", "POWERPNT", "Notion", "Obsidian" },
        Items = new List<WheelItem>
        {
            new() { Title = L10n.T("去 PDF 换行", "Fix PDF Wrap"), IconGlyph = "📄", AccentHex = "#30D158", ActionKind = ActionKind.TransformClipboard, TextRule = TextTransformRule.CleanPdfLineBreaks },
            new() { Title = L10n.T("规范中英间距", "Fix Spacing"), IconGlyph = "Aa", AccentHex = "#0A84FF", ActionKind = ActionKind.TransformClipboard, TextRule = TextTransformRule.NormalizePunctuation },
            new() { Title = L10n.T("保存文档", "Save"), IconGlyph = "💾", AccentHex = "#5E5CE6", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+S" },
            new() { Title = L10n.T("查找替换", "Find & Replace"), IconGlyph = "🔍", AccentHex = "#FF9F0A", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+H" },
            new() { Title = L10n.T("左半屏对照", "Snap Left"), IconGlyph = "◧", AccentHex = "#64D2FF", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.LeftHalf },
            new() { Title = L10n.T("右半屏对照", "Snap Right"), IconGlyph = "◨", AccentHex = "#BF5AF2", ActionKind = ActionKind.WindowTile, WindowTile = WindowTileKind.RightHalf }
        }
    };
}
