using System.Drawing;
using System.IO;
using System.Windows;
using Forms = System.Windows.Forms;
using PrismWheel.App.Editor;
using PrismWheel.App.Native;
using PrismWheel.App.Overlay;
using PrismWheel.App.Services;
using PrismWheel.Core.Context;
using PrismWheel.Core.Localization;
using PrismWheel.Core.Models;
using PrismWheel.Core.Storage;

namespace PrismWheel.App;

public partial class App : System.Windows.Application
{
    private Mutex? _singleInstanceMutex;
    private readonly ProfileStore _store = new();
    private WheelConfiguration _config = new();
    private InputHookService? _hookService;
    private WheelOverlayWindow? _overlayWindow;
    private EditorWindow? _editorWindow;
    private readonly ActionExecutor _executor = new();
    private Forms.NotifyIcon? _trayIcon;
    private IntPtr _capturedTargetWindow = IntPtr.Zero;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        DispatcherUnhandledException += (_, args) =>
        {
            args.Handled = true;
            System.Windows.MessageBox.Show(
                $"{L10n.T("PrismWheel 遇到未处理异常：", "PrismWheel encountered an unexpected error:")}\n{args.Exception.Message}",
                "PrismWheel",
                MessageBoxButton.OK,
                MessageBoxImage.Warning);
        };

        _singleInstanceMutex = new Mutex(true, "PrismWheel_Windows_SingleInstance_v1", out bool createdNew);
        if (!createdNew)
        {
            Shutdown();
            return;
        }

        _config = _store.LoadOrCreateDefault();
        L10n.Current = _config.Language;

        _overlayWindow = new WheelOverlayWindow();
        _hookService = new InputHookService(_config.Trigger, Dispatcher);
        _hookService.WheelRequested += OnWheelRequested;
        _hookService.PointerMoved += OnPointerMoved;
        _hookService.WheelCommitted += OnWheelCommitted;
        _hookService.WheelCancelled += OnWheelCancelled;
        _hookService.Start();

        SetupTrayIcon();
        L10n.LanguageChanged += () => Dispatcher.BeginInvoke(RebuildTrayMenu);

        _executor.FeedbackRaised += msg => Dispatcher.BeginInvoke(() =>
        {
            _trayIcon?.ShowBalloonTip(2500, "PrismWheel", msg, Forms.ToolTipIcon.Info);
        });
        _executor.OpenNetworkManagerRequested += () => Dispatcher.BeginInvoke(() => OpenEditor(openNetworkTab: true));
        _executor.IsPathCurrentlyBlocked = exePath =>
            _config.NetworkBlockRules.Any(r => r.IsBlocked && r.ExecutablePath.Equals(exePath, StringComparison.OrdinalIgnoreCase));
        _executor.NetworkRuleUpdated += rule => Dispatcher.BeginInvoke(() =>
        {
            var existing = _config.NetworkBlockRules.FirstOrDefault(r => r.ExecutablePath.Equals(rule.ExecutablePath, StringComparison.OrdinalIgnoreCase));
            if (existing is not null)
            {
                existing.IsBlocked = rule.IsBlocked;
                existing.AppName = rule.AppName;
            }
            else
            {
                _config.NetworkBlockRules.Insert(0, rule);
            }
            _store.Save(_config);
            _editorWindow?.RefreshNetworkRulesFromOutside();
        });

        // Open editor on launch so users immediately see PrismWheel is running and ready
        OpenEditor();
    }

    private void SetupTrayIcon()
    {
        Icon appIcon = SystemIcons.Application;
        try
        {
            var res = GetResourceStream(new Uri("pack://application:,,,/Assets/AppIcon.ico"));
            if (res?.Stream is not null)
            {
                appIcon = new Icon(res.Stream);
            }
            else
            {
                var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "AppIcon.ico");
                if (File.Exists(iconPath))
                {
                    appIcon = new Icon(iconPath);
                }
            }
        }
        catch
        {
            // Fall back to default icon
        }

        _trayIcon = new Forms.NotifyIcon
        {
            Icon = appIcon,
            Visible = true,
            Text = "PrismWheel"
        };
        _trayIcon.DoubleClick += (_, _) => OpenEditor();
        RebuildTrayMenu();
        _trayIcon.ShowBalloonTip(
            3000,
            "PrismWheel",
            L10n.T(
                $"已就绪！{_config.Trigger.SummaryText()} 呼出轮盘。",
                $"Ready! {_config.Trigger.SummaryText()} to open wheel."),
            Forms.ToolTipIcon.Info);
    }

    private void RebuildTrayMenu()
    {
        if (_trayIcon is null) return;
        var menu = new Forms.ContextMenuStrip();

        var statusItem = new Forms.ToolStripMenuItem(_config.Trigger.SummaryText()) { Enabled = false };
        menu.Items.Add(statusItem);
        menu.Items.Add(new Forms.ToolStripSeparator());

        menu.Items.Add(L10n.T("预览效率轮盘", "Preview Wheel"), null, (_, _) => ShowCenterPreview(null));
        menu.Items.Add(L10n.T("轮盘编排器与设置...", "Wheel Editor & Settings..."), null, (_, _) => OpenEditor());
        menu.Items.Add(L10n.T("应用网络管控（禁止联网）...", "App Network Blocker..."), null, (_, _) => OpenEditor(openNetworkTab: true));

        bool paused = _hookService?.IsPaused ?? false;
        menu.Items.Add(
            paused ? L10n.T("恢复全局呼出监听", "Resume Global Trigger") : L10n.T("暂停全局呼出监听", "Pause Global Trigger"),
            null,
            (_, _) =>
            {
                if (_hookService is not null)
                {
                    _hookService.IsPaused = !_hookService.IsPaused;
                    RebuildTrayMenu();
                }
            });

        var langMenu = new Forms.ToolStripMenuItem(L10n.T("界面语言 (Language)", "Language (语言)"));
        foreach (var lang in Enum.GetValues<AppLanguage>())
        {
            var item = new Forms.ToolStripMenuItem(L10n.LanguageDisplayName(lang))
            {
                Checked = _config.Language == lang
            };
            var captured = lang;
            item.Click += (_, _) =>
            {
                _config.Language = captured;
                L10n.Current = captured;
                _store.Save(_config);
                RebuildTrayMenu();
            };
            langMenu.DropDownItems.Add(item);
        }
        menu.Items.Add(langMenu);

        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(L10n.T("退出 PrismWheel", "Quit PrismWheel"), null, (_, _) => ExitApp());

        _trayIcon.ContextMenuStrip = menu;
    }

    private void OnWheelRequested(Win32.POINT screenPx)
    {
        if (_overlayWindow is null || _hookService is null) return;
        var (hwnd, procName, isDesktop) = Win32.InspectForegroundWindow();
        _capturedTargetWindow = hwnd;

        var profile = ContextRouter.ResolveProfile(
            new ForegroundAppContext(procName, isDesktop),
            _config.Profiles);
        if (profile is null) return;

        _hookService.IsPreviewMode = false;
        _hookService.IsWheelVisible = true;
        _overlayWindow.ShowAtScreenPoint(screenPx, profile, _config);
    }

    private void OnPointerMoved(Win32.POINT screenPx)
    {
        _overlayWindow?.UpdatePointer(screenPx);
    }

    private void OnWheelCommitted(Win32.POINT screenPx)
    {
        if (_overlayWindow is null || _hookService is null) return;
        bool wasPreview = _hookService.IsPreviewMode;
        _hookService.IsPreviewMode = false;
        _hookService.IsWheelVisible = false;
        var leaf = _overlayWindow.CommitAndHide(screenPx);
        if (leaf is not null && !wasPreview)
        {
            _ = _executor.ExecuteAsync(leaf, _capturedTargetWindow);
        }
    }

    private void OnWheelCancelled()
    {
        if (_overlayWindow is null || _hookService is null) return;
        _hookService.IsPreviewMode = false;
        _hookService.IsWheelVisible = false;
        _overlayWindow.CancelAndHide();
    }

    private void ShowCenterPreview(WheelProfile? profile)
    {
        if (_overlayWindow is null || _hookService is null) return;
        var targetProfile = profile ?? _config.Profiles.FirstOrDefault();
        if (targetProfile is null) return;

        Win32.GetCursorPos(out var pt);
        _capturedTargetWindow = Win32.GetForegroundWindow();
        _hookService.IsPreviewMode = true;
        _hookService.IsWheelVisible = true;
        _overlayWindow.ShowAtScreenPoint(pt, targetProfile, _config);
    }

    private void OpenEditor(bool openNetworkTab = false)
    {
        if (_editorWindow is { IsLoaded: true })
        {
            if (openNetworkTab) _editorWindow.SelectNetworkTab();
            _editorWindow.Activate();
            return;
        }

        _editorWindow = new EditorWindow(
            _config,
            _store.ConfigPath,
            onConfigSaved: updated =>
            {
                _config = updated;
                L10n.Current = updated.Language;
                if (_hookService is not null) _hookService.Config = updated.Trigger;
                _store.Save(updated);
                RebuildTrayMenu();
            },
            onPreviewWheel: ShowCenterPreview,
            onTestAction: item =>
            {
                var target = Win32.GetForegroundWindow();
                _ = _executor.ExecuteAsync(item, target);
            });

        _editorWindow.Closed += (_, _) => _editorWindow = null;
        if (openNetworkTab) _editorWindow.SelectNetworkTab();
        _editorWindow.Show();
        _editorWindow.Activate();
    }

    private void ExitApp()
    {
        _hookService?.Dispose();
        if (_trayIcon is not null)
        {
            _trayIcon.Visible = false;
            _trayIcon.Dispose();
        }
        _singleInstanceMutex?.ReleaseMutex();
        _singleInstanceMutex?.Dispose();
        Shutdown();
    }
}
