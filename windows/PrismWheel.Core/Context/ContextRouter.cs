using PrismWheel.Core.Models;

namespace PrismWheel.Core.Context;

public readonly record struct ForegroundAppContext(string? ProcessName, bool IsDesktopSurface);

/// <summary>
/// Resolves the best-matching wheel profile for the foreground Windows process.
/// Falls back to the Global Default wheel on Windows Desktop (Progman/WorkerW) or unmatched apps.
/// </summary>
public static class ContextRouter
{
    public static string NormalizeProcessName(string? name)
    {
        if (string.IsNullOrWhiteSpace(name)) return string.Empty;
        var trimmed = name.Trim().ToLowerInvariant();
        return trimmed.EndsWith(".exe", StringComparison.Ordinal) ? trimmed[..^4] : trimmed;
    }

    public static WheelProfile? ResolveProfile(ForegroundAppContext context, IReadOnlyList<WheelProfile> profiles)
    {
        if (profiles.Count == 0) return null;

        var globalDefault = profiles.FirstOrDefault(p => p.IsGlobalDefault) ?? profiles[0];
        if (context.IsDesktopSurface)
        {
            return globalDefault;
        }

        var target = NormalizeProcessName(context.ProcessName);
        if (!string.IsNullOrEmpty(target))
        {
            foreach (var profile in profiles)
            {
                if (profile.IsGlobalDefault) continue;
                if (profile.TargetProcessNames.Any(p => NormalizeProcessName(p) == target))
                {
                    return profile;
                }
            }
        }

        return globalDefault;
    }
}
