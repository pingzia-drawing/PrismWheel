import AppKit
import Foundation
import PrismWheelCore

/// Lightweight in-memory clipboard history & dynamic recent-files provider for Dynamic Concentric Arcs.
@MainActor
final class DynamicGroupProvider {
    static let shared = DynamicGroupProvider()

    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    private var history: [String] = []
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let maxEntries = 10

    private init() {
        captureCurrentIfNeeded()
    }

    func startMonitoringClipboard() {
        guard timer == nil else { return }
        captureCurrentIfNeeded()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollClipboard()
            }
        }
    }

    func stopMonitoringClipboard() {
        timer?.invalidate()
        timer = nil
    }

    private func pollClipboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        captureCurrentIfNeeded()
    }

    private func captureCurrentIfNeeded() {
        let pb = NSPasteboard.general
        if let first = pb.pasteboardItems?.first {
            if first.types.contains(Self.transientType) || first.types.contains(Self.concealedType) {
                return
            }
        }
        guard let raw = pb.string(forType: .string) else { return }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 4000 else { return }

        history.removeAll { $0 == raw }
        history.insert(raw, at: 0)
        if history.count > maxEntries {
            history.removeLast(history.count - maxEntries)
        }
    }

    /// Resolves dynamic group payloads (`.recentFilesGroup`, `.clipboardHistoryGroup`) into live `WheelItem`s.
    func resolveItems(for payload: ActionPayload) -> [WheelItem] {
        switch payload {
        case .clipboardHistoryGroup(let limit):
            pollClipboard()
            let count = max(1, min(limit, 8))
            let items = history.prefix(count).map { text -> WheelItem in
                let compact = text
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let label = compact.count > 10 ? String(compact.prefix(9)) + "…" : compact
                let isHexColor = compact.hasPrefix("#") && compact.count == 7 && compact.dropFirst().allSatisfy(\.isHexDigit)
                let iconName: String
                if compact.hasPrefix("http://") || compact.hasPrefix("https://") {
                    iconName = "link"
                } else if isHexColor {
                    iconName = "circle.fill"
                } else {
                    iconName = "doc.on.clipboard"
                }
                return WheelItem(
                    title: label.isEmpty ? "空白文本" : label,
                    icon: .sfSymbol(iconName),
                    tintHex: isHexColor ? compact : nil,
                    action: .pasteSnippet(text: text, restoreClipboard: false)
                )
            }
            return items.isEmpty
                ? [WheelItem(title: "暂无复制", icon: .sfSymbol("tray"), action: .pasteSnippet(text: "", restoreClipboard: true))]
                : items

        case .recentFilesGroup(let folderPath, let limit):
            return scanRecentFiles(folderPath: folderPath, limit: max(1, min(limit, 8)))

        default:
            return []
        }
    }

    private func scanRecentFiles(folderPath: String, limit: Int) -> [WheelItem] {
        let expanded = (folderPath as NSString).expandingTildeInPath
        let dirURL = URL(fileURLWithPath: expanded, isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey, .isHiddenKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return [WheelItem(title: "打开目录", icon: .sfSymbol("folder"), action: .openPath(path: folderPath, withAppBundleID: nil))]
        }

        let sorted = urls
            .compactMap { url -> (URL, Date, Bool)? in
                let vals = try? url.resourceValues(forKeys: Set(keys))
                let date = vals?.contentModificationDate ?? .distantPast
                let isDir = vals?.isDirectory ?? false
                return (url, date, isDir)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)

        let items = sorted.map { (url, _, isDir) -> WheelItem in
            let name = url.deletingPathExtension().lastPathComponent
            let shortName = name.count > 10 ? String(name.prefix(9)) + "…" : name
            let ext = url.pathExtension.lowercased()
            let symbol: String
            if isDir {
                symbol = "folder.fill"
            } else if ["png", "jpg", "jpeg", "webp", "svg", "psd", "afdesign", "afphoto", "afpub", "fig"].contains(ext) {
                symbol = "photo"
            } else if ["pdf", "doc", "docx", "md", "txt"].contains(ext) {
                symbol = "doc.text"
            } else if ["zip", "dmg", "pkg", "tar", "gz"].contains(ext) {
                symbol = "archivebox"
            } else {
                symbol = "doc"
            }
            return WheelItem(
                title: shortName.isEmpty ? url.lastPathComponent : shortName,
                icon: .sfSymbol(symbol),
                action: .openPath(path: url.path, withAppBundleID: nil)
            )
        }

        return items.isEmpty
            ? [WheelItem(title: "空文件夹", icon: .sfSymbol("folder"), action: .openPath(path: folderPath, withAppBundleID: nil))]
            : items
    }
}
