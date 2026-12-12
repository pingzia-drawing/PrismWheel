using PrismWheel.Core.Models;

namespace PrismWheel.Core.Geometry;

public readonly record struct Point2D(double X, double Y);

public readonly record struct Rect2D(double Left, double Top, double Width, double Height)
{
    public double Right => Left + Width;
    public double Bottom => Top + Height;
}

public readonly record struct ArcSliceRange(double StartDegrees, double EndDegrees, double CenterDegrees);

public sealed record ConcentricHitResult(
    int RingLevel,
    int? Ring1Index,
    int? Ring2Index,
    int? Ring3Index,
    WheelItem? ActiveLeaf
);

/// <summary>
/// Pure math engine for 3-ring concentric radial marking menus:
/// 0° = 12 o'clock (top), increasing clockwise in screen coordinates (+Y downward).
/// </summary>
public static class RadialGeometry
{
    public static double NormalizeAngle(double degrees)
    {
        var r = degrees % 360.0;
        return r < 0 ? r + 360.0 : r;
    }

    public static double ShortestAngularDelta(double a, double b)
    {
        var diff = (b - a + 540.0) % 360.0 - 180.0;
        return diff < -180.0 ? diff + 360.0 : diff;
    }

    /// <summary>
    /// Computes distance and clockwise 12-o'clock angle in standard screen coordinates (+X right, +Y down).
    /// </summary>
    public static (double Distance, double AngleDegrees) PolarFromCenter(Point2D origin, Point2D cursor)
    {
        var dx = cursor.X - origin.X;
        var dy = cursor.Y - origin.Y;
        var distance = Math.Sqrt(dx * dx + dy * dy);
        // 12 o'clock is (0, -1) in screen space
        var rad = Math.Atan2(dx, -dy);
        var deg = NormalizeAngle(rad * (180.0 / Math.PI));
        return (distance, deg);
    }

    public static int? SliceIndexForAngle(
        double angleDegrees,
        int sliceCount,
        int? previousIndex,
        double hysteresisDegrees = 4.0)
    {
        if (sliceCount <= 0) return null;
        var step = 360.0 / sliceCount;
        var normalized = NormalizeAngle(angleDegrees);
        var halfStep = step / 2.0;

        // Slice 0 is centered at 0° (12 o'clock)
        var rawIndex = (int)Math.Floor(NormalizeAngle(normalized + halfStep) / step) % sliceCount;

        if (previousIndex is int prev && prev >= 0 && prev < sliceCount && prev != rawIndex)
        {
            var prevCenter = prev * step;
            var distFromPrev = Math.Abs(ShortestAngularDelta(prevCenter, normalized));
            if (distFromPrev <= halfStep + hysteresisDegrees)
            {
                return prev;
            }
        }

        return rawIndex;
    }

    public static List<ArcSliceRange> ComputeSubmenuArcs(double parentCenterDeg, int childCount, double arcSpanPerChild = 34.0)
    {
        var result = new List<ArcSliceRange>(childCount);
        if (childCount <= 0) return result;

        var clampedSpan = Math.Min(arcSpanPerChild, 220.0 / childCount);
        var totalSpan = clampedSpan * childCount;
        var startBase = parentCenterDeg - totalSpan / 2.0;

        for (int i = 0; i < childCount; i++)
        {
            var s = startBase + i * clampedSpan;
            var e = s + clampedSpan;
            var c = s + clampedSpan / 2.0;
            result.Add(new ArcSliceRange(s, e, NormalizeAngle(c)));
        }
        return result;
    }

    public static int? SubmenuIndexForAngle(
        double angleDegrees,
        double parentCenterDeg,
        int childCount,
        int? previousIndex,
        double hysteresisDegrees = 4.0)
    {
        if (childCount <= 0) return null;
        var arcs = ComputeSubmenuArcs(parentCenterDeg, childCount);
        var normalized = NormalizeAngle(angleDegrees);

        int? best = null;
        double bestDist = double.MaxValue;
        for (int i = 0; i < arcs.Count; i++)
        {
            var half = (arcs[i].EndDegrees - arcs[i].StartDegrees) / 2.0;
            var delta = Math.Abs(ShortestAngularDelta(arcs[i].CenterDegrees, normalized));
            if (delta <= half + 10.0 && delta < bestDist)
            {
                bestDist = delta;
                best = i;
            }
        }

        if (previousIndex is int prev && prev >= 0 && prev < arcs.Count && best != prev)
        {
            var half = (arcs[prev].EndDegrees - arcs[prev].StartDegrees) / 2.0;
            var delta = Math.Abs(ShortestAngularDelta(arcs[prev].CenterDegrees, normalized));
            if (delta <= half + hysteresisDegrees)
            {
                return prev;
            }
        }

        return best;
    }

    /// <summary>
    /// Full 3-ring concentric hit test with Safe Steering Corridor (keeps Ring 1/2 parent locked while outside inner ring).
    /// </summary>
    public static ConcentricHitResult HitTestConcentric(
        Point2D origin,
        Point2D cursor,
        IReadOnlyList<WheelItem> rootItems,
        TriggerConfig trigger,
        ConcentricHitResult? previous)
    {
        if (rootItems.Count == 0)
        {
            return new ConcentricHitResult(0, null, null, null, null);
        }

        var (distance, angle) = PolarFromCenter(origin, cursor);
        if (distance < trigger.DeadZoneRadius)
        {
            return new ConcentricHitResult(0, null, null, null, null);
        }

        var step = 360.0 / rootItems.Count;

        // Ring 1 selection (with Safe Steering Corridor if already in Ring 2/3)
        int r1Index;
        if (distance > trigger.Ring1OuterRadius
            && previous?.Ring1Index is int lockedR1
            && lockedR1 >= 0 && lockedR1 < rootItems.Count
            && rootItems[lockedR1].IsSubmenu)
        {
            var parentCenter = lockedR1 * step;
            var parentDelta = Math.Abs(ShortestAngularDelta(parentCenter, angle));
            var corridorHalf = Math.Max(step / 2.0 + 16.0, Math.Min(115.0, rootItems[lockedR1].Children.Count * 18.0 + 18.0));
            if (parentDelta <= corridorHalf)
            {
                r1Index = lockedR1;
            }
            else
            {
                r1Index = SliceIndexForAngle(angle, rootItems.Count, previous.Ring1Index, trigger.HysteresisDegrees) ?? 0;
            }
        }
        else
        {
            r1Index = SliceIndexForAngle(angle, rootItems.Count, previous?.Ring1Index, trigger.HysteresisDegrees) ?? 0;
        }

        var r1Item = rootItems[r1Index];
        if (!r1Item.IsSubmenu || distance <= trigger.Ring1OuterRadius)
        {
            return new ConcentricHitResult(1, r1Index, null, null, r1Item.IsSubmenu ? null : r1Item);
        }

        // Ring 2
        var r1Center = r1Index * step;
        var r2Items = r1Item.Children;
        var r2Arcs = ComputeSubmenuArcs(r1Center, r2Items.Count);

        int? r2Index;
        if (distance > trigger.Ring2OuterRadius
            && previous?.Ring1Index == r1Index
            && previous.Ring2Index is int lockedR2
            && lockedR2 >= 0 && lockedR2 < r2Items.Count
            && r2Items[lockedR2].IsSubmenu)
        {
            var r2Center = r2Arcs[lockedR2].CenterDegrees;
            var delta = Math.Abs(ShortestAngularDelta(r2Center, angle));
            if (delta <= Math.Max(30.0, r2Items[lockedR2].Children.Count * 18.0 + 14.0))
            {
                r2Index = lockedR2;
            }
            else
            {
                r2Index = SubmenuIndexForAngle(angle, r1Center, r2Items.Count, previous.Ring2Index, trigger.HysteresisDegrees);
            }
        }
        else
        {
            r2Index = SubmenuIndexForAngle(angle, r1Center, r2Items.Count, previous?.Ring1Index == r1Index ? previous.Ring2Index : null, trigger.HysteresisDegrees);
        }

        if (r2Index is not int validR2 || validR2 < 0 || validR2 >= r2Items.Count)
        {
            return new ConcentricHitResult(1, r1Index, null, null, null);
        }

        var r2Item = r2Items[validR2];
        if (!r2Item.IsSubmenu || distance <= trigger.Ring2OuterRadius)
        {
            return new ConcentricHitResult(2, r1Index, validR2, null, r2Item.IsSubmenu ? null : r2Item);
        }

        // Ring 3
        var r2CenterDeg = r2Arcs[validR2].CenterDegrees;
        var r3Items = r2Item.Children;
        var r3Index = SubmenuIndexForAngle(
            angle,
            r2CenterDeg,
            r3Items.Count,
            previous?.Ring2Index == validR2 ? previous.Ring3Index : null,
            trigger.HysteresisDegrees);

        if (r3Index is int validR3 && validR3 >= 0 && validR3 < r3Items.Count)
        {
            return new ConcentricHitResult(3, r1Index, validR2, validR3, r3Items[validR3]);
        }

        return new ConcentricHitResult(2, r1Index, validR2, null, null);
    }

    public static Point2D ClampOriginToBounds(Point2D desired, double halfExtent, Rect2D bounds)
    {
        var minX = bounds.Left + halfExtent;
        var maxX = bounds.Right - halfExtent;
        var minY = bounds.Top + halfExtent;
        var maxY = bounds.Bottom - halfExtent;
        var clampedX = minX > maxX ? (bounds.Left + bounds.Right) / 2.0 : Math.Clamp(desired.X, minX, maxX);
        var clampedY = minY > maxY ? (bounds.Top + bounds.Bottom) / 2.0 : Math.Clamp(desired.Y, minY, maxY);
        return new Point2D(clampedX, clampedY);
    }
}
