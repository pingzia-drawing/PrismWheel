import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics
import Foundation

/// Magic UserData tag attached to all synthetic events emitted by PrismWheel so `CGEventTap`
/// passes them through with zero risk of self-interception loops (Task Book 3.5).
enum SyntheticEventTag {
    static let value: Int64 = 0x5052_5748_5359_4E43 // "PRWHSYNC"
}

/// Safe Clipboard Transaction engine (Task Book 3.4):
/// 1. Tries zero-intrusion `AXUIElement` selected-text extraction first.
/// 2. Falls back to snapshotting `NSPasteboard`, issuing tagged `Cmd+C`, and restoring original contents.
/// 3. Marks temporary writes with `org.nspasteboard.TransientType` & `ConcealedType` so clipboard managers ignore them.
@MainActor
final class ClipboardTransaction {
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    struct Snapshot {
        let items: [[(NSPasteboard.PasteboardType, Data)]]
    }

    func captureSnapshot() -> Snapshot {
        let pb = NSPasteboard.general
        let saved: [[(NSPasteboard.PasteboardType, Data)]] = (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in
                guard let data = item.data(forType: type) else { return nil }
                return (type, data)
            }
        }
        return Snapshot(items: saved)
    }

    func restore(_ snapshot: Snapshot) {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard !snapshot.items.isEmpty else { return }
        let restoredItems: [NSPasteboardItem] = snapshot.items.map { pairs in
            let item = NSPasteboardItem()
            for (type, data) in pairs {
                item.setData(data, forType: type)
            }
            return item
        }
        pb.writeObjects(restoredItems)
    }

    func writeTemporaryText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: Self.transientType)
        item.setData(Data(), forType: Self.concealedType)
        pb.writeObjects([item])
    }

    func currentClipboardString() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    /// Reads the currently selected text in the frontmost application without permanently mutating the clipboard.
    func readSelectedText(postKeystroke: (UInt16, CGEventFlags) -> Void) async -> String? {
        if let axText = readSelectedTextViaAccessibility(), !axText.isEmpty {
            return axText
        }

        // Fallback: snapshot -> tagged Cmd+C -> wait up to 120ms -> read -> restore snapshot
        let snapshot = captureSnapshot()
        let pb = NSPasteboard.general
        let initialChangeCount = pb.changeCount

        postKeystroke(8, .maskCommand) // Cmd+C (virtual key 8 = 'c')

        let deadline = DispatchTime.now().uptimeNanoseconds + 120_000_000
        while pb.changeCount == initialChangeCount && DispatchTime.now().uptimeNanoseconds < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let extracted: String?
        if pb.changeCount != initialChangeCount {
            extracted = pb.string(forType: .string)
            restore(snapshot)
        } else {
            extracted = nil
        }
        return extracted
    }

    private func readSelectedTextViaAccessibility() -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObj) == .success,
              let focusedRef = focusedObj
        else {
            return nil
        }

        let focusedElement = focusedRef as! AXUIElement
        var selectedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedElement, kAXSelectedTextAttribute as CFString, &selectedObj) == .success,
              let text = selectedObj as? String
        else {
            return nil
        }
        return text
    }
}
