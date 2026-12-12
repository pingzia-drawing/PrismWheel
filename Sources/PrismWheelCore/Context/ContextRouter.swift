import Foundation

/// Captures the active frontmost macOS application context at wheel invocation time.
public struct FrontmostAppContext: Sendable, Equatable {
    public static let finderBundleID = "com.apple.finder"

    public let bundleID: String?
    /// True ONLY when Finder (`com.apple.finder`) has a focused standard folder window
    /// AND at least one file/folder item is actively selected inside it.
    /// When on the macOS Desktop or inside a Finder window with no file selection,
    /// this is `false` so `ContextRouter` cleanly falls back to the Global Default wheel.
    public let finderHasActiveWindowSelection: Bool

    public init(bundleID: String?, finderHasActiveWindowSelection: Bool = false) {
        self.bundleID = bundleID
        self.finderHasActiveWindowSelection = finderHasActiveWindowSelection
    }
}

public enum ContextRouter {
    /// Selects the highest-priority profile matching the active frontmost app context,
    /// intelligently distinguishing macOS Desktop / empty Finder windows from active
    /// Finder file selections, and falling back to the global default profile.
    public static func resolveProfile(
        for context: FrontmostAppContext,
        in profiles: [WheelProfile]
    ) -> WheelProfile? {
        guard !profiles.isEmpty else { return nil }

        if let bundleID = context.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundleID.isEmpty
        {
            let lowered = bundleID.lowercased()

            // macOS Desktop itself reports `com.apple.finder` as the frontmost app.
            // Only activate a Finder-bound wheel when the user has an actual Finder
            // folder window open with file(s) selected; otherwise fall back to Global Default.
            if lowered == FrontmostAppContext.finderBundleID && !context.finderHasActiveWindowSelection {
                return profiles.first(where: { $0.isGlobalDefault }) ?? profiles.first
            }

            if let specific = profiles.first(where: { profile in
                !profile.isGlobalDefault && profile.targetBundleIDs.contains { $0.lowercased() == lowered }
            }) {
                return specific
            }
        }

        return profiles.first(where: { $0.isGlobalDefault }) ?? profiles.first
    }

    /// Convenience overload when only a bundle ID is available.
    public static func resolveProfile(
        for frontmostBundleID: String?,
        in profiles: [WheelProfile]
    ) -> WheelProfile? {
        resolveProfile(
            for: FrontmostAppContext(
                bundleID: frontmostBundleID,
                finderHasActiveWindowSelection: true
            ),
            in: profiles
        )
    }
}
