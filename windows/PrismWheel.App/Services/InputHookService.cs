using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows.Threading;
using PrismWheel.App.Native;
using PrismWheel.Core.Models;

namespace PrismWheel.App.Services;

internal sealed class InputHookService : IDisposable
{
    private IntPtr _keyboardHook = IntPtr.Zero;
    private IntPtr _mouseHook = IntPtr.Zero;
    private Win32.LowLevelHookProc? _keyboardProc;
    private Win32.LowLevelHookProc? _mouseProc;

    private readonly Dispatcher _dispatcher;
    private readonly DispatcherTimer _holdTimer;

    private bool _modifierHeld;
    private bool _modifierTainted;
    private bool _activeFromMouse;

    public TriggerConfig Config { get; set; }
    public bool IsPaused { get; set; }
    public bool IsWheelVisible { get; set; }
    /// <summary>
    /// True when opened via Tray/Editor "Preview Wheel" so left-click commits and right-click/Esc cancels cleanly.
    /// </summary>
    public bool IsPreviewMode { get; set; }

    public event Action<Win32.POINT>? WheelRequested;
    public event Action<Win32.POINT>? PointerMoved;
    public event Action<Win32.POINT>? WheelCommitted;
    public event Action? WheelCancelled;

    public InputHookService(TriggerConfig config, Dispatcher dispatcher)
    {
        Config = config;
        _dispatcher = dispatcher;
        _holdTimer = new DispatcherTimer(DispatcherPriority.Input, dispatcher);
        _holdTimer.Tick += OnHoldTimerElapsed;
    }

    public void Start()
    {
        if (_keyboardHook != IntPtr.Zero) return;

        using var process = Process.GetCurrentProcess();
        using var module = process.MainModule;
        IntPtr hMod = Win32.GetModuleHandle(module?.ModuleName);

        _keyboardProc = KeyboardHookCallback;
        _mouseProc = MouseHookCallback;

        _keyboardHook = Win32.SetWindowsHookEx(Win32.WH_KEYBOARD_LL, _keyboardProc, hMod, 0);
        _mouseHook = Win32.SetWindowsHookEx(Win32.WH_MOUSE_LL, _mouseProc, hMod, 0);
    }

    public void Stop()
    {
        _holdTimer.Stop();
        if (_keyboardHook != IntPtr.Zero)
        {
            Win32.UnhookWindowsHookEx(_keyboardHook);
            _keyboardHook = IntPtr.Zero;
        }
        if (_mouseHook != IntPtr.Zero)
        {
            Win32.UnhookWindowsHookEx(_mouseHook);
            _mouseHook = IntPtr.Zero;
        }
    }

    private void OnHoldTimerElapsed(object? sender, EventArgs e)
    {
        _holdTimer.Stop();
        if (IsPaused || !_modifierHeld || _modifierTainted || IsWheelVisible) return;

        if (Win32.GetCursorPos(out var pt))
        {
            _activeFromMouse = false;
            WheelRequested?.Invoke(pt);
        }
    }

    private bool MatchesConfiguredModifier(uint vkCode) => Config.HoldModifier switch
    {
        TriggerModifierKey.Alt => vkCode is 0xA4 or 0xA5 or 0x12,
        TriggerModifierKey.Control => vkCode is 0xA2 or 0xA3 or 0x11,
        TriggerModifierKey.Win => vkCode is 0x5B or 0x5C,
        _ => false
    };

    private IntPtr KeyboardHookCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && !IsPaused)
        {
            int msg = wParam.ToInt32();
            var info = Marshal.PtrToStructure<Win32.KBDLLHOOKSTRUCT>(lParam);

            // Ignore injected synthetic events from PrismWheel itself
            if ((info.flags & 0x10) != 0)
            {
                return Win32.CallNextHookEx(_keyboardHook, nCode, wParam, lParam);
            }

            bool isDown = msg is Win32.WM_KEYDOWN or Win32.WM_SYSKEYDOWN;
            bool isUp = msg is Win32.WM_KEYUP or Win32.WM_SYSKEYUP;

            // Escape cancels an open wheel
            if (isDown && info.vkCode == 0x1B && IsWheelVisible)
            {
                _dispatcher.BeginInvoke(() => WheelCancelled?.Invoke());
                return (IntPtr)1;
            }

            if (Config.EnableKeyboardTrigger)
            {
                if (MatchesConfiguredModifier(info.vkCode))
                {
                    if (isDown && !_modifierHeld)
                    {
                        _modifierHeld = true;
                        _modifierTainted = false;
                        var delayMs = Math.Clamp(Config.HoldDurationMs, 150, 1500);
                        _dispatcher.BeginInvoke(() =>
                        {
                            _holdTimer.Interval = TimeSpan.FromMilliseconds(delayMs);
                            _holdTimer.Stop();
                            _holdTimer.Start();
                        });
                    }
                    else if (isUp && _modifierHeld)
                    {
                        _modifierHeld = false;
                        bool shouldCommit = IsWheelVisible && !_activeFromMouse && !IsPreviewMode && Config.Mode == TriggerMode.HoldAndRelease;
                        _dispatcher.BeginInvoke(() =>
                        {
                            _holdTimer.Stop();
                            if (shouldCommit && Win32.GetCursorPos(out var pt))
                            {
                                WheelCommitted?.Invoke(pt);
                            }
                        });
                        // Swallow Alt key-up when committing a wheel so the foreground app's menu bar isn't accidentally activated
                        if (shouldCommit && Config.HoldModifier == TriggerModifierKey.Alt)
                        {
                            return (IntPtr)1;
                        }
                    }
                }
                else if (isDown && _modifierHeld)
                {
                    // Another key pressed (e.g. Alt+Tab or Ctrl+C) -> taint hold so wheel never fires
                    _modifierTainted = true;
                    _dispatcher.BeginInvoke(() => _holdTimer.Stop());
                }
            }
        }

        return Win32.CallNextHookEx(_keyboardHook, nCode, wParam, lParam);
    }

    private IntPtr MouseHookCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && !IsPaused)
        {
            int msg = wParam.ToInt32();
            var info = Marshal.PtrToStructure<Win32.MSLLHOOKSTRUCT>(lParam);

            if (msg == Win32.WM_MOUSEMOVE)
            {
                if (IsWheelVisible)
                {
                    var pt = info.pt;
                    _dispatcher.BeginInvoke(() => PointerMoved?.Invoke(pt));
                }
                return Win32.CallNextHookEx(_mouseHook, nCode, wParam, lParam);
            }

            // Tap-and-Click mode OR Preview mode: left click executes, right click cancels
            if (IsWheelVisible && (Config.Mode == TriggerMode.TapAndClick || IsPreviewMode))
            {
                if (msg == Win32.WM_LBUTTONDOWN)
                {
                    var pt = info.pt;
                    _dispatcher.BeginInvoke(() => WheelCommitted?.Invoke(pt));
                    return (IntPtr)1;
                }
                if (msg == Win32.WM_RBUTTONDOWN)
                {
                    _dispatcher.BeginInvoke(() => WheelCancelled?.Invoke());
                    return (IntPtr)1;
                }
            }

            // If user clicks mouse while holding modifier before wheel opened, taint the modifier hold
            if (_modifierHeld && !IsWheelVisible && msg is Win32.WM_LBUTTONDOWN or Win32.WM_RBUTTONDOWN)
            {
                _modifierTainted = true;
                _dispatcher.BeginInvoke(() => _holdTimer.Stop());
            }

            // Mouse button trigger (Middle / XButton1 / XButton2)
            if (Config.EnableMouseTrigger && Config.MouseButton != MouseTriggerButton.None)
            {
                bool isDown = MatchesMouseButton(msg, info.mouseData, isDown: true);
                bool isUp = MatchesMouseButton(msg, info.mouseData, isDown: false);

                if (isDown)
                {
                    var pt = info.pt;
                    _activeFromMouse = true;
                    _dispatcher.BeginInvoke(() =>
                    {
                        if (IsWheelVisible && Config.Mode == TriggerMode.TapAndClick)
                        {
                            WheelCancelled?.Invoke();
                        }
                        else
                        {
                            WheelRequested?.Invoke(pt);
                        }
                    });
                    return (IntPtr)1;
                }
                if (isUp && IsWheelVisible && _activeFromMouse && Config.Mode == TriggerMode.HoldAndRelease)
                {
                    var pt = info.pt;
                    _dispatcher.BeginInvoke(() => WheelCommitted?.Invoke(pt));
                    return (IntPtr)1;
                }
            }
        }

        return Win32.CallNextHookEx(_mouseHook, nCode, wParam, lParam);
    }

    private bool MatchesMouseButton(int msg, uint mouseData, bool isDown)
    {
        if (Config.MouseButton == MouseTriggerButton.Middle)
        {
            return isDown ? msg == Win32.WM_MBUTTONDOWN : msg == Win32.WM_MBUTTONUP;
        }
        int xBtn = (int)((mouseData >> 16) & 0xFFFF);
        if (Config.MouseButton == MouseTriggerButton.XButton1)
        {
            return xBtn == 1 && (isDown ? msg == Win32.WM_XBUTTONDOWN : msg == Win32.WM_XBUTTONUP);
        }
        if (Config.MouseButton == MouseTriggerButton.XButton2)
        {
            return xBtn == 2 && (isDown ? msg == Win32.WM_XBUTTONDOWN : msg == Win32.WM_XBUTTONUP);
        }
        return false;
    }

    public void Dispose()
    {
        Stop();
    }
}
