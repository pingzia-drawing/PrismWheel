using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows;
using PrismWheel.App.Native;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;
using PrismWheel.Core.TextTransform;

namespace PrismWheel.App.Services;

internal sealed class ActionExecutor
{
    public event Action<string>? FeedbackRaised;
    public event Action? OpenNetworkManagerRequested;
    public event Action<NetworkBlockRule>? NetworkRuleUpdated;
    public Func<string, bool>? IsPathCurrentlyBlocked;

    public async Task ExecuteAsync(WheelItem item, IntPtr targetWindow)
    {
        switch (item.ActionKind)
        {
            case ActionKind.Hotkey:
                await SendHotkeyAsync(item.Payload);
                FeedbackRaised?.Invoke($"{item.Title} ({item.Payload})");
                break;

            case ActionKind.WindowTile:
                TileWindow(targetWindow, item.WindowTile);
                FeedbackRaised?.Invoke(WheelItem.WindowTileDisplayName(item.WindowTile));
                break;

            case ActionKind.LaunchOrActivateApp:
                LaunchOrActivateApp(item.Payload);
                FeedbackRaised?.Invoke(L10n.T($"已切换至 {item.Title}", $"Switched to {item.Title}"));
                break;

            case ActionKind.OpenPath:
                OpenShellTarget(Environment.ExpandEnvironmentVariables(item.Payload));
                FeedbackRaised?.Invoke(item.Title);
                break;

            case ActionKind.OpenUrl:
                string clip = SafeGetClipboardText();
                string url = TextTransformEngine.RenderUrlTemplate(item.Payload, clip);
                OpenShellTarget(url);
                FeedbackRaised?.Invoke(item.Title);
                break;

            case ActionKind.PasteSnippet:
                await PasteTextAsync(item.Payload, item.RestoreClipboard);
                FeedbackRaised?.Invoke(L10n.T($"已插入：{item.Title}", $"Pasted: {item.Title}"));
                break;

            case ActionKind.TransformClipboard:
                string source = SafeGetClipboardText();
                if (string.IsNullOrEmpty(source))
                {
                    FeedbackRaised?.Invoke(L10n.T("剪贴板为空", "Clipboard is empty"));
                    break;
                }
                string transformed = TextTransformEngine.Transform(source, item.TextRule);
                SafeSetClipboardText(transformed);
                await SendHotkeyAsync("Ctrl+V");
                FeedbackRaised?.Invoke(WheelItem.TextRuleDisplayName(item.TextRule));
                break;

            case ActionKind.NetworkControl:
                await ExecuteNetworkControlAsync(item.NetworkAction, targetWindow);
                break;
        }
    }

    private async Task ExecuteNetworkControlAsync(NetworkActionKind kind, IntPtr targetWindow)
    {
        if (kind == NetworkActionKind.OpenNetworkManager)
        {
            OpenNetworkManagerRequested?.Invoke();
            return;
        }

        string appName = string.Empty;
        string exePath = string.Empty;
        if (targetWindow != IntPtr.Zero)
        {
            _ = Win32.GetWindowThreadProcessId(targetWindow, out uint pid);
            if (pid > 0)
            {
                exePath = Win32.TryGetProcessExecutablePath((int)pid) ?? string.Empty;
                appName = string.IsNullOrEmpty(exePath) ? string.Empty : System.IO.Path.GetFileNameWithoutExtension(exePath);
            }
        }
        if (string.IsNullOrEmpty(exePath))
        {
            var info = Win32.InspectForegroundProcessInfo();
            if (!info.IsDesktop)
            {
                appName = info.ProcessName;
                exePath = info.ExecutablePath;
            }
        }

        if (string.IsNullOrEmpty(exePath))
        {
            FeedbackRaised?.Invoke(L10n.T("未识别到前台应用程序", "No foreground app detected"));
            return;
        }

        bool currentlyBlocked = IsPathCurrentlyBlocked?.Invoke(exePath) ?? false;
        bool wantBlock = kind switch
        {
            NetworkActionKind.ToggleFrontmostAppBlock => !currentlyBlocked,
            NetworkActionKind.BlockFrontmostApp => true,
            NetworkActionKind.UnblockFrontmostApp => false,
            _ => false
        };

        var (ok, msg) = await WindowsFirewallService.SetAppBlockedAsync(appName, exePath, wantBlock);
        FeedbackRaised?.Invoke(msg);
        if (ok)
        {
            NetworkRuleUpdated?.Invoke(new NetworkBlockRule
            {
                AppName = appName,
                ExecutablePath = exePath,
                IsBlocked = wantBlock
            });
        }
    }

    private static void TileWindow(IntPtr hwnd, WindowTileKind tile)
    {
        if (hwnd == IntPtr.Zero) return;

        if (tile == WindowTileKind.Maximize)
        {
            Win32.ShowWindow(hwnd, Win32.SW_MAXIMIZE);
            return;
        }
        if (tile == WindowTileKind.Restore)
        {
            Win32.ShowWindow(hwnd, Win32.SW_RESTORE);
            return;
        }

        // Restore first if currently maximized/minimized so SetWindowPos works cleanly
        Win32.ShowWindow(hwnd, Win32.SW_RESTORE);
        var work = Win32.GetWorkAreaForWindow(hwnd);

        int x = work.Left, y = work.Top, w = work.Width, h = work.Height;
        switch (tile)
        {
            case WindowTileKind.LeftHalf:
                w = work.Width / 2;
                break;
            case WindowTileKind.RightHalf:
                w = work.Width / 2;
                x = work.Left + w;
                break;
            case WindowTileKind.TopHalf:
                h = work.Height / 2;
                break;
            case WindowTileKind.BottomHalf:
                h = work.Height / 2;
                y = work.Top + h;
                break;
            case WindowTileKind.Center80:
                w = (int)(work.Width * 0.8);
                h = (int)(work.Height * 0.8);
                x = work.Left + (work.Width - w) / 2;
                y = work.Top + (work.Height - h) / 2;
                break;
        }

        Win32.SetWindowPos(hwnd, IntPtr.Zero, x, y, w, h, Win32.SWP_NOZORDER | Win32.SWP_SHOWWINDOW);
    }

    private static void LaunchOrActivateApp(string target)
    {
        if (string.IsNullOrWhiteSpace(target)) return;
        string expanded = Environment.ExpandEnvironmentVariables(target.Trim());
        string procName = System.IO.Path.GetFileNameWithoutExtension(expanded);

        // Try activating an existing window first (including restoring minimized windows!)
        if (!string.IsNullOrEmpty(procName))
        {
            var existing = Process.GetProcessesByName(procName)
                .FirstOrDefault(p => p.MainWindowHandle != IntPtr.Zero);
            if (existing is not null)
            {
                IntPtr h = existing.MainWindowHandle;
                if (Win32.IsIconic(h))
                {
                    Win32.ShowWindow(h, Win32.SW_RESTORE);
                }
                Win32.SetForegroundWindow(h);
                return;
            }
        }

        OpenShellTarget(expanded);
    }

    private static void OpenShellTarget(string target)
    {
        if (string.IsNullOrWhiteSpace(target)) return;
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = target,
                UseShellExecute = true
            });
        }
        catch
        {
            // Ignore shell launch errors for invalid paths
        }
    }

    private static async Task PasteTextAsync(string text, bool restoreClipboard)
    {
        string? backup = restoreClipboard ? SafeGetClipboardText() : null;
        SafeSetClipboardText(text);
        await Task.Delay(35);
        await SendHotkeyAsync("Ctrl+V");

        if (restoreClipboard && backup is not null)
        {
            await Task.Delay(220);
            SafeSetClipboardText(backup);
        }
    }

    private static string SafeGetClipboardText()
    {
        try
        {
            return System.Windows.Clipboard.ContainsText() ? System.Windows.Clipboard.GetText() : string.Empty;
        }
        catch
        {
            return string.Empty;
        }
    }

    private static void SafeSetClipboardText(string text)
    {
        try
        {
            System.Windows.Clipboard.SetText(text);
        }
        catch
        {
            // Clipboard may be locked momentarily by another process
        }
    }

    private static async Task SendHotkeyAsync(string spec)
    {
        if (string.IsNullOrWhiteSpace(spec)) return;

        var parts = spec.Split('+', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        var modifiers = new List<ushort>();
        ushort mainVk = 0;

        foreach (var raw in parts)
        {
            var token = raw.ToUpperInvariant();
            switch (token)
            {
                case "CTRL":
                case "CONTROL":
                    modifiers.Add(0x11);
                    break;
                case "ALT":
                case "OPTION":
                    modifiers.Add(0x12);
                    break;
                case "SHIFT":
                    modifiers.Add(0x10);
                    break;
                case "WIN":
                case "META":
                case "CMD":
                    modifiers.Add(0x5B);
                    break;
                default:
                    mainVk = ParseVirtualKey(token);
                    break;
            }
        }

        if (mainVk == 0) return;

        // Release any physically held modifier keys briefly so target app sees a clean combo
        await Task.Delay(25);

        var inputs = new List<Win32.INPUT>();
        foreach (var mod in modifiers)
        {
            inputs.Add(MakeKeyInput(mod, keyUp: false));
        }
        inputs.Add(MakeKeyInput(mainVk, keyUp: false));
        inputs.Add(MakeKeyInput(mainVk, keyUp: true));
        for (int i = modifiers.Count - 1; i >= 0; i--)
        {
            inputs.Add(MakeKeyInput(modifiers[i], keyUp: true));
        }

        var arr = inputs.ToArray();
        Win32.SendInput((uint)arr.Length, arr, Marshal.SizeOf<Win32.INPUT>());
    }

    private static Win32.INPUT MakeKeyInput(ushort vk, bool keyUp) => new()
    {
        type = Win32.INPUT_KEYBOARD,
        U = new Win32.InputUnion
        {
            ki = new Win32.KEYBDINPUT
            {
                wVk = vk,
                wScan = 0,
                dwFlags = keyUp ? Win32.KEYEVENTF_KEYUP : 0,
                time = 0,
                dwExtraInfo = UIntPtr.Zero
            }
        }
    };

    private static ushort ParseVirtualKey(string token)
    {
        if (token.Length == 1)
        {
            char c = token[0];
            if (c is >= 'A' and <= 'Z') return c;
            if (c is >= '0' and <= '9') return c;
            return c switch
            {
                '`' => 0xC0,
                '-' => 0xBD,
                '=' => 0xBB,
                '[' => 0xDB,
                ']' => 0xDD,
                ';' => 0xBA,
                ',' => 0xBC,
                '.' => 0xBE,
                '/' => 0xBF,
                _ => 0
            };
        }

        if (token.StartsWith('F') && int.TryParse(token[1..], out int fNum) && fNum is >= 1 and <= 24)
        {
            return (ushort)(0x6F + fNum);
        }

        return token switch
        {
            "SPACE" => 0x20,
            "ENTER" or "RETURN" => 0x0D,
            "TAB" => 0x09,
            "ESC" or "ESCAPE" => 0x1B,
            "BACKSPACE" => 0x08,
            "DELETE" or "DEL" => 0x2E,
            "UP" => 0x26,
            "DOWN" => 0x28,
            "LEFT" => 0x25,
            "RIGHT" => 0x27,
            "HOME" => 0x24,
            "END" => 0x23,
            "PGUP" or "PAGEUP" => 0x21,
            "PGDN" or "PAGEDOWN" => 0x22,
            _ => 0
        };
    }
}
