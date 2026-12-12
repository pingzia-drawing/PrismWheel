using System.Globalization;

namespace PrismWheel.Core.Localization;

public enum AppLanguage
{
    System,
    ZhHans,
    En
}

/// <summary>
/// Thread-safe bilingual localization helper (Simplified Chinese + English).
/// </summary>
public static class L10n
{
    private static readonly object SyncLock = new();
    private static AppLanguage _current = AppLanguage.System;

    public static event Action? LanguageChanged;

    public static AppLanguage Current
    {
        get
        {
            lock (SyncLock)
            {
                return _current;
            }
        }
        set
        {
            bool changed;
            lock (SyncLock)
            {
                changed = _current != value;
                _current = value;
            }
            if (changed)
            {
                LanguageChanged?.Invoke();
            }
        }
    }

    public static bool IsEnglish
    {
        get
        {
            return Current switch
            {
                AppLanguage.En => true,
                AppLanguage.ZhHans => false,
                _ => !CultureInfo.CurrentUICulture.Name.StartsWith("zh", StringComparison.OrdinalIgnoreCase)
            };
        }
    }

    public static string T(string zh, string en) => IsEnglish ? en : zh;

    public static string LanguageDisplayName(AppLanguage language) => language switch
    {
        AppLanguage.System => T("跟随系统", "Follow System"),
        AppLanguage.ZhHans => "简体中文",
        AppLanguage.En => "English",
        _ => "English"
    };
}
