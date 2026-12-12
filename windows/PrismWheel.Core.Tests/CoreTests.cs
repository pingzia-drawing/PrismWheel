using PrismWheel.Core.Context;
using PrismWheel.Core.Geometry;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;
using PrismWheel.Core.Storage;
using PrismWheel.Core.TextTransform;
using Xunit;

namespace PrismWheel.Core.Tests;

public sealed class CoreTests
{
    [Fact]
    public void CardinalAnglesMapClockwiseFromTwelveOClock()
    {
        var origin = new Point2D(500, 500);
        Assert.Equal(0, RadialGeometry.SliceIndexForAngle(RadialGeometry.PolarFromCenter(origin, new Point2D(500, 400)).AngleDegrees, 4, null));
        Assert.Equal(1, RadialGeometry.SliceIndexForAngle(RadialGeometry.PolarFromCenter(origin, new Point2D(600, 500)).AngleDegrees, 4, null));
        Assert.Equal(2, RadialGeometry.SliceIndexForAngle(RadialGeometry.PolarFromCenter(origin, new Point2D(500, 600)).AngleDegrees, 4, null));
        Assert.Equal(3, RadialGeometry.SliceIndexForAngle(RadialGeometry.PolarFromCenter(origin, new Point2D(400, 500)).AngleDegrees, 4, null));
    }

    [Fact]
    public void HysteresisPreventsBoundaryJitterAcrossZeroWrap()
    {
        // For 4 slices, boundary between slice 0 (0°) and slice 1 (90°) is at 45°
        Assert.Equal(0, RadialGeometry.SliceIndexForAngle(47.0, 4, previousIndex: 0, hysteresisDegrees: 4.0));
        Assert.Equal(1, RadialGeometry.SliceIndexForAngle(50.0, 4, previousIndex: 0, hysteresisDegrees: 4.0));

        // Wrap around 315° boundary between slice 3 (270°) and slice 0 (0°)
        Assert.Equal(0, RadialGeometry.SliceIndexForAngle(313.0, 4, previousIndex: 0, hysteresisDegrees: 4.0));
    }

    [Fact]
    public void ThreeRingConcentricHitTestResolvesNestedLeafAndDeadZone()
    {
        var leaf3 = new WheelItem { Title = "Export 2x", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+E" };
        var group2 = new WheelItem { Title = "Export", ActionKind = ActionKind.Submenu, Children = new() { leaf3 } };
        var group1 = new WheelItem { Title = "Design", ActionKind = ActionKind.Submenu, Children = new() { group2 } };
        var other = new WheelItem { Title = "Other", ActionKind = ActionKind.Hotkey, Payload = "Ctrl+C" };
        var items = new List<WheelItem> { group1, other };

        var trigger = new TriggerConfig();
        var origin = new Point2D(500, 500);

        // Inside dead zone -> no selection
        var dead = RadialGeometry.HitTestConcentric(origin, new Point2D(500, 490), items, trigger, null);
        Assert.Equal(0, dead.RingLevel);
        Assert.Null(dead.ActiveLeaf);

        // Ring 1 (top)
        var r1 = RadialGeometry.HitTestConcentric(origin, new Point2D(500, 420), items, trigger, dead);
        Assert.Equal(1, r1.RingLevel);
        Assert.Equal(0, r1.Ring1Index);

        // Ring 2 (further up)
        var r2 = RadialGeometry.HitTestConcentric(origin, new Point2D(500, 350), items, trigger, r1);
        Assert.Equal(2, r2.RingLevel);
        Assert.Equal(0, r2.Ring2Index);

        // Ring 3 (outermost)
        var r3 = RadialGeometry.HitTestConcentric(origin, new Point2D(500, 270), items, trigger, r2);
        Assert.Equal(3, r3.RingLevel);
        Assert.Equal("Export 2x", r3.ActiveLeaf?.Title);
    }

    [Fact]
    public void ContextRouterMatchesWindowsProcessesAndFallsBackOnDesktop()
    {
        var config = PresetCatalog.CreateStarterConfiguration();
        var global = config.Profiles.First(p => p.IsGlobalDefault);

        var chrome = ContextRouter.ResolveProfile(new ForegroundAppContext("chrome.exe", false), config.Profiles);
        Assert.Contains("chrome", chrome!.TargetProcessNames, StringComparer.OrdinalIgnoreCase);

        var vscode = ContextRouter.ResolveProfile(new ForegroundAppContext("Code", false), config.Profiles);
        Assert.Contains("Code", vscode!.TargetProcessNames, StringComparer.OrdinalIgnoreCase);

        // Desktop surface always falls back to Global Default
        var desktop = ContextRouter.ResolveProfile(new ForegroundAppContext("explorer.exe", true), config.Profiles);
        Assert.Equal(global.Id, desktop?.Id);
    }

    [Fact]
    public void TextTransformCleansPdfLineBreaksAndEncodesUrl()
    {
        var dirty = "面向桌面交互的\n径向菜单研究\n\ninter-\naction design";
        var cleaned = TextTransformEngine.Transform(dirty, TextTransformRule.CleanPdfLineBreaks);
        Assert.Equal("面向桌面交互的径向菜单研究\n\ninteraction design", cleaned);

        var url = TextTransformEngine.RenderUrlTemplate("https://example.com/?q={clipboard}", "Liquid Glass 轮盘");
        Assert.Contains("Liquid%20Glass", url);
    }

    [Fact]
    public void ConfigurationJsonRoundTripAndBilingualLocalizationWork()
    {
        var prev = L10n.Current;
        try
        {
            var config = PresetCatalog.CreateStarterConfiguration();
            config.Language = AppLanguage.En;
            var json = ProfileStore.Serialize(config);
            var decoded = ProfileStore.Deserialize(json);

            Assert.NotNull(decoded);
            Assert.Equal(AppLanguage.En, decoded!.Language);
            Assert.Equal(config.Profiles.Count, decoded.Profiles.Count);

            L10n.Current = AppLanguage.En;
            Assert.True(L10n.IsEnglish);
            Assert.Equal("Snap Left Half", WheelItem.WindowTileDisplayName(WindowTileKind.LeftHalf));

            L10n.Current = AppLanguage.ZhHans;
            Assert.False(L10n.IsEnglish);
            Assert.Equal("窗口靠左半屏", WheelItem.WindowTileDisplayName(WindowTileKind.LeftHalf));
        }
        finally
        {
            L10n.Current = prev;
        }
    }

    [Fact]
    public void NetworkBlockRuleAndNetworkControlActionRoundTripThroughJson()
    {
        var config = PresetCatalog.CreateStarterConfiguration();
        config.NetworkBlockRules.Add(new NetworkBlockRule
        {
            AppName = "Affinity",
            ExecutablePath = @"C:\Program Files\Affinity\Designer 2\Designer.exe",
            IsBlocked = true
        });
        config.Profiles[0].Items.Add(new WheelItem
        {
            Title = "Toggle Net",
            ActionKind = ActionKind.NetworkControl,
            NetworkAction = NetworkActionKind.ToggleFrontmostAppBlock
        });

        var json = ProfileStore.Serialize(config);
        var decoded = ProfileStore.Deserialize(json);

        Assert.NotNull(decoded);
        Assert.Single(decoded!.NetworkBlockRules);
        Assert.True(decoded.NetworkBlockRules[0].IsBlocked);
        Assert.Equal(ActionKind.NetworkControl, decoded.Profiles[0].Items[^1].ActionKind);
    }
}
