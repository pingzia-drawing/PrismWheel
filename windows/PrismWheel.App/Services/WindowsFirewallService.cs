using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;

namespace PrismWheel.App.Services;

/// <summary>
/// Manages native Windows Defender Firewall outbound + inbound per-executable blocking rules via `netsh advfirewall`.
/// Batches outbound & inbound changes into a single UAC elevation prompt for smooth UX.
/// </summary>
internal static class WindowsFirewallService
{
    private static readonly HashSet<string> ProtectedProcessNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "PrismWheel",
        "explorer",
        "svchost",
        "csrss",
        "lsass",
        "wininit",
        "dwm",
        "winlogon",
        "services",
        "smss",
        "SearchHost",
        "StartMenuExperienceHost",
        "ShellExperienceHost"
    };

    public static bool IsProtected(string? processNameOrPath)
    {
        if (string.IsNullOrWhiteSpace(processNameOrPath)) return true;
        var name = Path.GetFileNameWithoutExtension(processNameOrPath.Trim());
        return ProtectedProcessNames.Contains(name);
    }

    public static (string OutRuleName, string InRuleName) RuleNamesFor(string appName, string executablePath)
    {
        var safeName = SanitizeRuleLabel(appName);
        var hash = ShortPathHash(executablePath);
        return (
            $"PrismWheel Block Out - {safeName} [{hash}]",
            $"PrismWheel Block In - {safeName} [{hash}]"
        );
    }

    public static async Task<(bool Success, string Message)> SetAppBlockedAsync(string appName, string executablePath, bool block)
    {
        if (string.IsNullOrWhiteSpace(executablePath) || !File.Exists(executablePath))
        {
            return (false, L10n.T($"找不到可执行文件：{executablePath}", $"Executable not found: {executablePath}"));
        }

        if (block && IsProtected(executablePath))
        {
            return (false, L10n.T($"系统核心进程「{appName}」受保护，禁止断网", $"Protected system process \"{appName}\" cannot be blocked"));
        }

        var (outRule, inRule) = RuleNamesFor(appName, executablePath);
        var safeExe = executablePath.Replace("\"", string.Empty);

        var commands = new List<string>
        {
            $"netsh advfirewall firewall delete rule name=\"{outRule}\" >nul 2>&1",
            $"netsh advfirewall firewall delete rule name=\"{inRule}\" >nul 2>&1"
        };

        if (block)
        {
            commands.Add($"netsh advfirewall firewall add rule name=\"{outRule}\" dir=out action=block program=\"{safeExe}\" enable=yes profile=any >nul");
            commands.Add($"netsh advfirewall firewall add rule name=\"{inRule}\" dir=in action=block program=\"{safeExe}\" enable=yes profile=any >nul");
        }

        bool ok = await RunElevatedBatchAsync(commands);
        if (!ok)
        {
            return (false, L10n.T("管理员 UAC 授权已取消或防火墙规则写入失败", "UAC authorization was cancelled or firewall update failed"));
        }

        return block
            ? (true, L10n.T($"已禁止「{appName}」联网（Windows 防火墙出站 + 入站拦截）", $"Blocked \"{appName}\" via Windows Firewall (Out + In)"))
            : (true, L10n.T($"已恢复「{appName}」联网（已清除防火墙规则）", $"Allowed \"{appName}\" (removed firewall block rules)"));
    }

    public static async Task<(bool Success, string Message)> UnblockAllAsync(IEnumerable<NetworkBlockRule> rules)
    {
        var commands = new List<string>();
        foreach (var rule in rules)
        {
            var (outRule, inRule) = RuleNamesFor(rule.AppName, rule.ExecutablePath);
            commands.Add($"netsh advfirewall firewall delete rule name=\"{outRule}\" >nul 2>&1");
            commands.Add($"netsh advfirewall firewall delete rule name=\"{inRule}\" >nul 2>&1");
        }
        if (commands.Count == 0)
        {
            return (true, L10n.T("没有需要恢复的规则", "No rules to clear"));
        }

        bool ok = await RunElevatedBatchAsync(commands);
        return ok
            ? (true, L10n.T("已恢复全部已管控应用的联网权限", "Restored network access for all managed apps"))
            : (false, L10n.T("管理员 UAC 授权已取消", "UAC authorization was cancelled"));
    }

    private static async Task<bool> RunElevatedBatchAsync(List<string> commands)
    {
        string tempBat = Path.Combine(Path.GetTempPath(), $"prismwheel_fw_{Guid.NewGuid():N}.cmd");
        try
        {
            var lines = new List<string> { "@echo off", "chcp 65001 >nul" };
            lines.AddRange(commands);
            lines.Add("exit /b 0");
            await File.WriteAllTextAsync(tempBat, string.Join("\r\n", lines), new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));

            var psi = new ProcessStartInfo
            {
                FileName = "cmd.exe",
                Arguments = $"/c \"\"{tempBat}\"\"",
                UseShellExecute = true,
                Verb = "runas",
                WindowStyle = ProcessWindowStyle.Hidden,
                CreateNoWindow = true
            };

            using var proc = Process.Start(psi);
            if (proc is null) return false;
            await proc.WaitForExitAsync();
            return proc.ExitCode == 0;
        }
        catch
        {
            return false;
        }
        finally
        {
            try { if (File.Exists(tempBat)) File.Delete(tempBat); } catch { }
        }
    }

    private static string SanitizeRuleLabel(string raw)
    {
        var sb = new StringBuilder();
        foreach (char c in raw)
        {
            if (char.IsLetterOrDigit(c) || c is ' ' or '-' or '_' or '.')
            {
                sb.Append(c);
            }
        }
        var cleaned = sb.ToString().Trim();
        return string.IsNullOrEmpty(cleaned) ? "App" : cleaned;
    }

    private static string ShortPathHash(string path)
    {
        var bytes = SHA256.HashData(Encoding.UTF8.GetBytes(path.Trim().ToLowerInvariant()));
        return Convert.ToHexString(bytes)[..8];
    }
}
