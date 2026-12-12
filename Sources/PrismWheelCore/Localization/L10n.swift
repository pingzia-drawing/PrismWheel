import Foundation

/// Supported UI languages for PrismWheel.
public enum AppLanguage: String, Codable, CaseIterable, Equatable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public var displayName: String {
        switch self {
        case .system: return L10n.t("跟随系统", "Follow System")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    public var shortLabel: String {
        switch self {
        case .system: return L10n.isEnglish ? "Auto" : "自动"
        case .zhHans: return "中文"
        case .en: return "EN"
        }
    }
}

public enum ResolvedLanguage: String, Sendable {
    case zhHans = "zh-Hans"
    case en = "en"
}

/// Lightweight, thread-safe bilingual localization registry (Simplified Chinese + English).
public enum L10n {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var _current: AppLanguage = .system

    public static var current: AppLanguage {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _current
        }
        set {
            lock.lock()
            _current = newValue
            lock.unlock()
        }
    }

    public static var resolved: ResolvedLanguage {
        switch current {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? .zhHans : .en
        }
    }

    public static var isEnglish: Bool {
        resolved == .en
    }

    @inline(__always)
    public static func t(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }
}
