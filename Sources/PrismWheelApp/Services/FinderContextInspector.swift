import AppKit
import ApplicationServices
import Foundation
import PrismWheelCore

/// Sub-millisecond Accessibility-based inspector that distinguishes:
/// 1. macOS Desktop (`com.apple.finder` with no focused `AXStandardWindow`) -> returns `false`
/// 2. Finder folder window with NO selected file/folder (or typing in search/rename) -> returns `false`
/// 3. Finder folder window (`AXStandardWindow`) with 1+ selected file/folder items -> returns `true`
///
/// Uses direct `AXUIElement` queries with a 50ms hard timeout — zero AppleScript lag,
/// zero extra Automation permission popups.
enum FinderContextInspector {
    static func inspectFrontmostContext() -> FrontmostAppContext {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              let bundleID = frontApp.bundleIdentifier
        else {
            return FrontmostAppContext(bundleID: nil, finderHasActiveWindowSelection: false)
        }

        guard bundleID.lowercased() == FrontmostAppContext.finderBundleID else {
            return FrontmostAppContext(bundleID: bundleID, finderHasActiveWindowSelection: false)
        }

        let hasSelection = hasSelectedFilesInFocusedFinderWindow(pid: frontApp.processIdentifier)
        return FrontmostAppContext(bundleID: bundleID, finderHasActiveWindowSelection: hasSelection)
    }

    // MARK: - Accessibility Tree Inspection

    private static func hasSelectedFilesInFocusedFinderWindow(pid: pid_t) -> Bool {
        // Without Accessibility permission we cannot verify a real Finder folder selection;
        // fail safe to `false` so Desktop invocations cleanly show the Global Default wheel.
        guard AXIsProcessTrusted() else { return false }

        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.05)

        // 1. Must have a real focused Finder standard folder window (excludes Desktop, Quick Look, Info panels)
        guard let focusedWindow = copyElement(appElement, attribute: kAXFocusedWindowAttribute as CFString) else {
            return false
        }

        let windowRole = copyString(focusedWindow, attribute: kAXRoleAttribute as CFString)
        let windowSubrole = copyString(focusedWindow, attribute: kAXSubroleAttribute as CFString)
        let isMinimized = copyBool(focusedWindow, attribute: kAXMinimizedAttribute as CFString) ?? false

        guard windowRole == (kAXWindowRole as String),
              windowSubrole == (kAXStandardWindowSubrole as String),
              !isMinimized
        else {
            return false
        }

        // 2. Check the focused UI element inside Finder first (fastest path: <1ms)
        if let focusedElement = copyElement(appElement, attribute: kAXFocusedUIElementAttribute as CFString) {
            let focusedRole = copyString(focusedElement, attribute: kAXRoleAttribute as CFString) ?? ""

            // If user is typing in Search bar, Rename field, or Go-To-Folder, don't hijack with Office wheel
            if ["AXTextField", "AXSearchField", "AXTextArea", "AXComboBox"].contains(focusedRole) {
                return false
            }

            // If user is clicking items inside Finder's Left Sidebar, that's folder navigation, not file selection
            if isSidebarOrDescendant(focusedElement, stopAt: focusedWindow) {
                return false
            }

            // Fast check: walk up to 3 levels from focusedElement for selected rows/children
            if hasFileSelectionWalkingUp(from: focusedElement, stopAt: focusedWindow) {
                return true
            }
        }

        // 3. Fallback scan inside focusedWindow's main file content area (handles Icon / List / Column / Gallery
        //    even if focus briefly landed on the window frame or split view, while strictly excluding Sidebar)
        return findFileSelectionInContentArea(of: focusedWindow, depth: 0, maxDepth: 6)
    }

    private static func hasFileSelectionWalkingUp(from element: AXUIElement, stopAt window: AXUIElement) -> Bool {
        var current: AXUIElement? = element
        for _ in 0..<4 {
            guard let node = current else { break }
            if CFEqual(node, window) { break }
            if isSidebarElement(node) { return false }

            if hasNonEmptyFileSelection(on: node) {
                return true
            }
            current = copyElement(node, attribute: kAXParentAttribute as CFString)
        }
        return false
    }

    private static func findFileSelectionInContentArea(
        of element: AXUIElement,
        depth: Int,
        maxDepth: Int
    ) -> Bool {
        guard depth <= maxDepth else { return false }
        if isSidebarElement(element) { return false }

        let role = copyString(element, attribute: kAXRoleAttribute as CFString) ?? ""

        // Skip toolbar / menu / titlebar subtrees
        if ["AXToolbar", "AXMenuBar", "AXSheet", "AXTabGroup"].contains(role) {
            return false
        }

        if ["AXOutline", "AXList", "AXBrowser", "AXIcon", "AXGroup"].contains(role),
           hasNonEmptyFileSelection(on: element)
        {
            return true
        }

        guard let children = copyElements(element, attribute: kAXChildrenAttribute as CFString),
              !children.isEmpty
        else {
            return false
        }

        // Cap breadth per container so huge directories never slow down inspection
        let limit = min(children.count, 16)
        for i in 0..<limit {
            if findFileSelectionInContentArea(of: children[i], depth: depth + 1, maxDepth: maxDepth) {
                return true
            }
        }
        return false
    }

    private static func hasNonEmptyFileSelection(on container: AXUIElement) -> Bool {
        let role = copyString(container, attribute: kAXRoleAttribute as CFString) ?? ""

        // List View & Outline View: AXSelectedRows
        if let rows = copyElements(container, attribute: kAXSelectedRowsAttribute as CFString),
           !rows.isEmpty
        {
            return rows.contains(where: { isLikelyFileItem($0) })
        }

        // Icon View, Column View, Gallery View: AXSelectedChildren
        if let selected = copyElements(container, attribute: kAXSelectedChildrenAttribute as CFString),
           !selected.isEmpty
        {
            // Ignore tab bar / segmented control selections
            if ["AXTabGroup", "AXRadioGroup", "AXToolbar"].contains(role) {
                return false
            }
            return selected.contains(where: { isLikelyFileItem($0) })
        }

        return false
    }

    /// Distinguishes real Finder file/folder rows & icons from sidebar items, headers, or UI buttons.
    private static func isLikelyFileItem(_ element: AXUIElement) -> Bool {
        if isSidebarElement(element) { return false }

        // Direct file URL or filename attribute (present on Finder icon items & many list/column cells)
        if copyAttribute(element, attribute: kAXURLAttribute as CFString) != nil {
            return true
        }
        if let filename = copyString(element, attribute: kAXFilenameAttribute as CFString), !filename.isEmpty {
            return true
        }

        let role = copyString(element, attribute: kAXRoleAttribute as CFString) ?? ""
        if ["AXRow", "AXGroup", "AXCell", "AXIcon"].contains(role) {
            // Check immediate children for a file URL or filename (common in List View AXRow -> AXCell -> AXTextField)
            if let children = copyElements(element, attribute: kAXChildrenAttribute as CFString) {
                for child in children.prefix(4) {
                    if copyAttribute(child, attribute: kAXURLAttribute as CFString) != nil {
                        return true
                    }
                    if let fn = copyString(child, attribute: kAXFilenameAttribute as CFString), !fn.isEmpty {
                        return true
                    }
                }
            }
            // Standard Finder AXOutlineRow / AXRow inside main file list (sidebar already excluded above)
            let subrole = copyString(element, attribute: kAXSubroleAttribute as CFString) ?? ""
            if role == "AXRow" || subrole == "AXOutlineRow" || subrole == "AXBrowserColumn" {
                return true
            }
        }

        return false
    }

    private static func isSidebarOrDescendant(_ element: AXUIElement, stopAt window: AXUIElement) -> Bool {
        var current: AXUIElement? = element
        for _ in 0..<6 {
            guard let node = current else { break }
            if CFEqual(node, window) { break }
            if isSidebarElement(node) { return true }
            current = copyElement(node, attribute: kAXParentAttribute as CFString)
        }
        return false
    }

    private static func isSidebarElement(_ element: AXUIElement) -> Bool {
        let identifier = (copyString(element, attribute: kAXIdentifierAttribute as CFString) ?? "").lowercased()
        if identifier.contains("sidebar") || identifier.contains("sourcelist") {
            return true
        }
        let desc = (copyString(element, attribute: kAXDescriptionAttribute as CFString) ?? "").lowercased()
        if desc.contains("sidebar") || desc.contains("边栏") || desc.contains("侧边栏") {
            return true
        }
        let subrole = copyString(element, attribute: kAXSubroleAttribute as CFString) ?? ""
        if subrole == "AXOutlineRow" {
            // Finder sidebar rows live directly under an AXOutline whose identifier/desc is sidebar
            if let parent = copyElement(element, attribute: kAXParentAttribute as CFString) {
                let pID = (copyString(parent, attribute: kAXIdentifierAttribute as CFString) ?? "").lowercased()
                let pDesc = (copyString(parent, attribute: kAXDescriptionAttribute as CFString) ?? "").lowercased()
                if pID.contains("sidebar") || pID.contains("sourcelist") || pDesc.contains("sidebar") || pDesc.contains("边栏") {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Safe AX Attribute Helpers

    private static func copyAttribute(_ element: AXUIElement, attribute: CFString) -> AnyObject? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard err == .success else { return nil }
        return value
    }

    private static func copyElement(_ element: AXUIElement, attribute: CFString) -> AXUIElement? {
        guard let raw = copyAttribute(element, attribute: attribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID()
        else {
            return nil
        }
        return (raw as! AXUIElement)
    }

    private static func copyElements(_ element: AXUIElement, attribute: CFString) -> [AXUIElement]? {
        guard let raw = copyAttribute(element, attribute: attribute) as? [AnyObject] else {
            return nil
        }
        let elements = raw.compactMap { item -> AXUIElement? in
            guard CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
            return (item as! AXUIElement)
        }
        return elements
    }

    private static func copyString(_ element: AXUIElement, attribute: CFString) -> String? {
        copyAttribute(element, attribute: attribute) as? String
    }

    private static func copyBool(_ element: AXUIElement, attribute: CFString) -> Bool? {
        copyAttribute(element, attribute: attribute) as? Bool
    }
}
