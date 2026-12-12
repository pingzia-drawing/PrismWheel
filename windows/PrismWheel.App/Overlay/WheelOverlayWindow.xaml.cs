using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using PrismWheel.App.Native;
using PrismWheel.Core.Geometry;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;

namespace PrismWheel.App.Overlay;

public partial class WheelOverlayWindow : Window
{
    private const double CanvasSize = 560.0;
    private const double Center = CanvasSize / 2.0;

    private WheelProfile? _activeProfile;
    private WheelConfiguration _config = new();
    private Point2D _screenOriginDip;
    private double _dpiScaleX = 1.0;
    private double _dpiScaleY = 1.0;
    private ConcentricHitResult? _currentHit;

    public WheelOverlayWindow()
    {
        InitializeComponent();
        SourceInitialized += OnSourceInitialized;
    }

    private void OnSourceInitialized(object? sender, EventArgs e)
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        int exStyle = Win32.GetWindowLong(hwnd, Win32.GWL_EXSTYLE);
        Win32.SetWindowLong(
            hwnd,
            Win32.GWL_EXSTYLE,
            exStyle | Win32.WS_EX_NOACTIVATE | Win32.WS_EX_TOOLWINDOW | Win32.WS_EX_TRANSPARENT);
    }

    internal void ShowAtScreenPoint(Win32.POINT screenPx, WheelProfile profile, WheelConfiguration config)
    {
        _activeProfile = profile;
        _config = config;
        _currentHit = null;

        var dpi = VisualTreeHelper.GetDpi(this);
        _dpiScaleX = dpi.DpiScaleX > 0 ? dpi.DpiScaleX : 1.0;
        _dpiScaleY = dpi.DpiScaleY > 0 ? dpi.DpiScaleY : 1.0;

        var workPx = Win32.GetWorkAreaForPoint(screenPx);
        var workDip = new Rect2D(
            workPx.Left / _dpiScaleX,
            workPx.Top / _dpiScaleY,
            workPx.Width / _dpiScaleX,
            workPx.Height / _dpiScaleY);

        var desiredDip = new Point2D(screenPx.X / _dpiScaleX, screenPx.Y / _dpiScaleY);
        var clampedDip = RadialGeometry.ClampOriginToBounds(desiredDip, CanvasSize / 2.0, workDip);
        _screenOriginDip = clampedDip;

        Left = clampedDip.X - CanvasSize / 2.0;
        Top = clampedDip.Y - CanvasSize / 2.0;

        RenderWheel();
        Show();
    }

    internal void UpdatePointer(Win32.POINT screenPx)
    {
        if (_activeProfile is null) return;
        var cursorDip = new Point2D(screenPx.X / _dpiScaleX, screenPx.Y / _dpiScaleY);
        var nextHit = RadialGeometry.HitTestConcentric(
            _screenOriginDip,
            cursorDip,
            _activeProfile.Items,
            _config.Trigger,
            _currentHit);

        if (!Equals(nextHit, _currentHit))
        {
            _currentHit = nextHit;
            RenderWheel();
        }
    }

    internal WheelItem? CommitAndHide(Win32.POINT screenPx)
    {
        UpdatePointer(screenPx);
        var leaf = _currentHit?.ActiveLeaf;
        Hide();
        _currentHit = null;
        return leaf;
    }

    public void CancelAndHide()
    {
        Hide();
        _currentHit = null;
    }

    private void RenderWheel()
    {
        WheelCanvas.Children.Clear();
        if (_activeProfile is null || _activeProfile.Items.Count == 0) return;

        bool dark = _config.Appearance.DarkGlass;
        double opacity = Math.Clamp(_config.Appearance.GlassOpacity, 0.55, 0.98);
        var items = _activeProfile.Items;
        double step = 360.0 / items.Count;

        double r0 = _config.Trigger.DeadZoneRadius + 4.0;
        double r1 = _config.Trigger.Ring1OuterRadius;
        double r2Inner = r1 + 8.0;
        double r2Outer = _config.Trigger.Ring2OuterRadius;
        double r3Inner = r2Outer + 8.0;
        double r3Outer = _config.Trigger.Ring3OuterRadius;

        // Soft ambient backdrop halo behind Ring 1
        var halo = new Ellipse
        {
            Width = r1 * 2 + 24,
            Height = r1 * 2 + 24,
            Fill = new RadialGradientBrush(
                dark ? System.Windows.Media.Color.FromArgb(130, 18, 22, 34) : System.Windows.Media.Color.FromArgb(95, 255, 255, 255),
                System.Windows.Media.Color.FromArgb(0, 0, 0, 0))
        };
        Canvas.SetLeft(halo, Center - halo.Width / 2);
        Canvas.SetTop(halo, Center - halo.Height / 2);
        WheelCanvas.Children.Add(halo);

        // Ring 1 slices
        for (int i = 0; i < items.Count; i++)
        {
            var item = items[i];
            bool active = _currentHit?.Ring1Index == i;
            double centerDeg = i * step;
            double startDeg = centerDeg - step / 2.0 + 1.2;
            double endDeg = centerDeg + step / 2.0 - 1.2;

            DrawArcSlice(r0, r1, startDeg, endDeg, item, active, dark, opacity, showArrow: item.IsSubmenu);
        }

        // Ring 2 submenu arc (if Ring 1 active item is a submenu)
        if (_currentHit?.Ring1Index is int r1Idx && r1Idx >= 0 && r1Idx < items.Count && items[r1Idx].IsSubmenu)
        {
            var r2Items = items[r1Idx].Children;
            var r2Arcs = RadialGeometry.ComputeSubmenuArcs(r1Idx * step, r2Items.Count);
            for (int j = 0; j < r2Items.Count; j++)
            {
                bool active2 = _currentHit.Ring2Index == j;
                DrawArcSlice(r2Inner, r2Outer, r2Arcs[j].StartDegrees + 0.9, r2Arcs[j].EndDegrees - 0.9, r2Items[j], active2, dark, opacity, showArrow: r2Items[j].IsSubmenu);
            }

            // Ring 3 submenu arc
            if (_currentHit.Ring2Index is int r2Idx && r2Idx >= 0 && r2Idx < r2Items.Count && r2Items[r2Idx].IsSubmenu)
            {
                var r3Items = r2Items[r2Idx].Children;
                var r3Arcs = RadialGeometry.ComputeSubmenuArcs(r2Arcs[r2Idx].CenterDegrees, r3Items.Count, 30.0);
                for (int k = 0; k < r3Items.Count; k++)
                {
                    bool active3 = _currentHit.Ring3Index == k;
                    DrawArcSlice(r3Inner, r3Outer, r3Arcs[k].StartDegrees + 0.8, r3Arcs[k].EndDegrees - 0.8, r3Items[k], active3, dark, opacity, showArrow: false);
                }
            }
        }

        // Center Hub (Glass Pill)
        double hubDiameter = _config.Trigger.DeadZoneRadius * 2.0;
        var hub = new Border
        {
            Width = hubDiameter,
            Height = hubDiameter,
            CornerRadius = new CornerRadius(hubDiameter / 2.0),
            Background = new SolidColorBrush(dark
                ? System.Windows.Media.Color.FromArgb(230, 26, 30, 42)
                : System.Windows.Media.Color.FromArgb(238, 250, 252, 255)),
            BorderBrush = new SolidColorBrush(dark
                ? System.Windows.Media.Color.FromArgb(140, 255, 255, 255)
                : System.Windows.Media.Color.FromArgb(200, 10, 132, 255)),
            BorderThickness = new Thickness(1.5),
            Effect = new DropShadowEffect
            {
                BlurRadius = 16,
                ShadowDepth = 3,
                Opacity = 0.25,
                Color = Colors.Black
            },
            Child = new TextBlock
            {
                Text = _currentHit?.ActiveLeaf?.IconGlyph ?? "✦",
                FontSize = 18,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(dark ? Colors.White : System.Windows.Media.Color.FromRgb(15, 23, 42)),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
                VerticalAlignment = System.Windows.VerticalAlignment.Center
            }
        };
        Canvas.SetLeft(hub, Center - hubDiameter / 2.0);
        Canvas.SetTop(hub, Center - hubDiameter / 2.0);
        WheelCanvas.Children.Add(hub);

        // Top floating status pill showing profile name or hovered action
        var statusText = _currentHit?.ActiveLeaf?.Title
            ?? (_currentHit?.Ring1Index is int hi ? items[hi].Title : $"{_activeProfile.Name} · {L10n.T("松手执行 / 中心取消", "Release to Run / Center to Cancel")}");

        var pill = new Border
        {
            Background = new SolidColorBrush(dark
                ? System.Windows.Media.Color.FromArgb(225, 20, 24, 34)
                : System.Windows.Media.Color.FromArgb(235, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(dark
                ? System.Windows.Media.Color.FromArgb(90, 255, 255, 255)
                : System.Windows.Media.Color.FromArgb(90, 10, 132, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(14),
            Padding = new Thickness(12, 5, 12, 5),
            Child = new TextBlock
            {
                Text = statusText,
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(dark ? Colors.White : System.Windows.Media.Color.FromRgb(15, 23, 42))
            }
        };
        pill.Measure(new System.Windows.Size(CanvasSize, 40));
        Canvas.SetLeft(pill, Center - pill.DesiredSize.Width / 2.0);
        Canvas.SetTop(pill, 12);
        WheelCanvas.Children.Add(pill);
    }

    private void DrawArcSlice(
        double innerRadius,
        double outerRadius,
        double startDeg,
        double endDeg,
        WheelItem item,
        bool isActive,
        bool dark,
        double opacity,
        bool showArrow)
    {
        var accent = ParseColor(item.AccentHex, System.Windows.Media.Color.FromRgb(10, 132, 255));
        byte baseAlpha = (byte)(opacity * 255);

        System.Windows.Media.Brush fillBrush;
        if (isActive)
        {
            fillBrush = new LinearGradientBrush(
                new GradientStopCollection
                {
                    new(System.Windows.Media.Color.FromArgb(245, (byte)Math.Min(255, accent.R + 28), (byte)Math.Min(255, accent.G + 28), (byte)Math.Min(255, accent.B + 28)), 0.0),
                    new(System.Windows.Media.Color.FromArgb(228, accent.R, accent.G, accent.B), 0.55),
                    new(System.Windows.Media.Color.FromArgb(220, (byte)(accent.R * 0.72), (byte)(accent.G * 0.72), (byte)(accent.B * 0.85)), 1.0)
                },
                new System.Windows.Point(0, 0),
                new System.Windows.Point(1, 1));
        }
        else if (dark)
        {
            // Liquid-Glass-inspired dark frosted specular sheen
            fillBrush = new LinearGradientBrush(
                new GradientStopCollection
                {
                    new(System.Windows.Media.Color.FromArgb(baseAlpha, 52, 58, 76), 0.0),
                    new(System.Windows.Media.Color.FromArgb((byte)(baseAlpha * 0.92), 30, 35, 48), 0.55),
                    new(System.Windows.Media.Color.FromArgb(baseAlpha, 22, 26, 36), 1.0)
                },
                new System.Windows.Point(0, 0),
                new System.Windows.Point(1, 1));
        }
        else
        {
            // Light frosted crystal sheen
            fillBrush = new LinearGradientBrush(
                new GradientStopCollection
                {
                    new(System.Windows.Media.Color.FromArgb(baseAlpha, 255, 255, 255), 0.0),
                    new(System.Windows.Media.Color.FromArgb((byte)(baseAlpha * 0.92), 238, 244, 255), 0.6),
                    new(System.Windows.Media.Color.FromArgb(baseAlpha, 226, 236, 252), 1.0)
                },
                new System.Windows.Point(0, 0),
                new System.Windows.Point(1, 1));
        }

        var path = new System.Windows.Shapes.Path
        {
            Data = BuildAnnularSectorGeometry(Center, Center, innerRadius, outerRadius, startDeg, endDeg),
            Fill = fillBrush,
            Stroke = new LinearGradientBrush(
                isActive
                    ? System.Windows.Media.Color.FromArgb(245, 255, 255, 255)
                    : (dark ? System.Windows.Media.Color.FromArgb(135, 255, 255, 255) : System.Windows.Media.Color.FromArgb(220, 255, 255, 255)),
                isActive
                    ? System.Windows.Media.Color.FromArgb(175, accent.R, accent.G, accent.B)
                    : (dark ? System.Windows.Media.Color.FromArgb(40, 255, 255, 255) : System.Windows.Media.Color.FromArgb(120, 175, 196, 230)),
                45),
            StrokeThickness = isActive ? 2.0 : 1.15,
            Effect = isActive
                ? new DropShadowEffect { BlurRadius = 22, ShadowDepth = 0, Opacity = 0.52, Color = accent }
                : new DropShadowEffect { BlurRadius = 12, ShadowDepth = 3, Opacity = 0.22, Color = Colors.Black }
        };
        WheelCanvas.Children.Add(path);

        // Place icon + label at midpoint of arc
        double midDeg = (startDeg + endDeg) / 2.0;
        double midR = (innerRadius + outerRadius) / 2.0;
        var midPt = PolarToCartesian(Center, Center, midR, midDeg);

        var stack = new StackPanel
        {
            Orientation = System.Windows.Controls.Orientation.Vertical,
            HorizontalAlignment = System.Windows.HorizontalAlignment.Center
        };

        stack.Children.Add(new TextBlock
        {
            Text = string.IsNullOrWhiteSpace(item.IconGlyph) ? "✦" : item.IconGlyph,
            FontSize = 15,
            HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
            Foreground = new SolidColorBrush(isActive ? Colors.White : (dark ? Colors.White : System.Windows.Media.Color.FromRgb(20, 30, 48)))
        });

        if (_config.Appearance.ShowSliceLabels)
        {
            stack.Children.Add(new TextBlock
            {
                Text = showArrow ? $"{item.Title} ▸" : item.Title,
                FontSize = 10.5,
                FontWeight = isActive ? FontWeights.Bold : FontWeights.Medium,
                MaxWidth = 76,
                TextTrimming = TextTrimming.CharacterEllipsis,
                HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
                Foreground = new SolidColorBrush(isActive ? Colors.White : (dark ? System.Windows.Media.Color.FromRgb(226, 232, 240) : System.Windows.Media.Color.FromRgb(30, 41, 59)))
            });
        }

        stack.Measure(new System.Windows.Size(90, 50));
        Canvas.SetLeft(stack, midPt.X - stack.DesiredSize.Width / 2.0);
        Canvas.SetTop(stack, midPt.Y - stack.DesiredSize.Height / 2.0);
        WheelCanvas.Children.Add(stack);
    }

    private static StreamGeometry BuildAnnularSectorGeometry(
        double cx,
        double cy,
        double innerR,
        double outerR,
        double startDeg,
        double endDeg)
    {
        var geom = new StreamGeometry();
        using var ctx = geom.Open();

        bool isLargeArc = (endDeg - startDeg) > 180.0;
        var pOuterStart = PolarToCartesian(cx, cy, outerR, startDeg);
        var pOuterEnd = PolarToCartesian(cx, cy, outerR, endDeg);
        var pInnerEnd = PolarToCartesian(cx, cy, innerR, endDeg);
        var pInnerStart = PolarToCartesian(cx, cy, innerR, startDeg);

        ctx.BeginFigure(pOuterStart, isFilled: true, isClosed: true);
        ctx.ArcTo(pOuterEnd, new System.Windows.Size(outerR, outerR), 0, isLargeArc, SweepDirection.Clockwise, isStroked: true, isSmoothJoin: false);
        ctx.LineTo(pInnerEnd, isStroked: true, isSmoothJoin: false);
        ctx.ArcTo(pInnerStart, new System.Windows.Size(innerR, innerR), 0, isLargeArc, SweepDirection.Counterclockwise, isStroked: true, isSmoothJoin: false);

        geom.Freeze();
        return geom;
    }

    private static System.Windows.Point PolarToCartesian(double cx, double cy, double radius, double angleDegFrom12)
    {
        double rad = angleDegFrom12 * (Math.PI / 180.0);
        return new System.Windows.Point(cx + radius * Math.Sin(rad), cy - radius * Math.Cos(rad));
    }

    private static System.Windows.Media.Color ParseColor(string? hex, System.Windows.Media.Color fallback)
    {
        if (string.IsNullOrWhiteSpace(hex)) return fallback;
        try
        {
            return (System.Windows.Media.Color)System.Windows.Media.ColorConverter.ConvertFromString(hex);
        }
        catch
        {
            return fallback;
        }
    }
}
