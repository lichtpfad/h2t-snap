import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Brings a minimized or hidden window back and gives the focus back to the previous app.
/// The Accessibility API is used because CGWindowList does not tell whether a window is minimized.
public struct Restorer {

    struct Target {
        let app: NSRunningApplication
        let element: AXUIElement
        let title: String
    }

    struct ScreenWindow {
        let windowID: UInt32
        let pid: pid_t
        let name: String
        let bounds: CGRect
    }

    static let timeout: TimeInterval = 2.0

    // MARK: - Find

    static func find(title: String) throws -> Target {
        let needle = title.lowercased()
        let matches = targets().filter {
            matchesFilter(title: $0.title, owner: $0.app.localizedName ?? "", needle: needle)
        }
        if matches.isEmpty { throw SnapError.windowNotFound(title) }
        if matches.count > 1 { throw SnapError.multipleWindowsMatched(title, describe(matches)) }
        return matches[0]
    }

    static func find(windowID: UInt32) throws -> Target {
        let notFound = SnapError.windowNotFound("window_id=\(windowID)")
        guard let win = screenWindows(onScreenOnly: false).first(where: { $0.windowID == windowID }) else {
            throw notFound
        }
        // The window with the same frame; an untitled one too. Taking the app's only titled
        // window restored another window when the id was of an untitled one (M16).
        let candidates = targets(includingUntitled: true).filter { $0.app.processIdentifier == win.pid }
        // Same frame, and not a known different title: two maximized windows share a frame.
        let framed = candidates.filter { candidate in
            guard let f = frame(of: candidate.element), WindowManager.isSameFrame(f, win.bounds) else { return false }
            return win.name.isEmpty || candidate.title.isEmpty || candidate.title == win.name
        }
        if framed.count == 1 { return framed[0] }
        let named = (framed.isEmpty ? candidates : framed).filter { !win.name.isEmpty && $0.title == win.name }
        guard named.count == 1 else { throw notFound }
        return named[0]
    }

    static func matchesFilter(title: String, owner: String, needle: String) -> Bool {
        return title.lowercased().contains(needle) || owner.lowercased().contains(needle)
    }

    // MARK: - Restore

    static func restore(_ target: Target) throws -> RestoreResult {
        let wasMinimized = isMinimized(target.element) || target.app.isHidden
        let previous = NSWorkspace.shared.frontmostApplication

        if target.app.isHidden { target.app.unhide() }
        if isMinimized(target.element) {
            AXUIElementSetAttributeValue(target.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            let deadline = Date().addingTimeInterval(timeout)
            while isMinimized(target.element) {
                if Date() > deadline {
                    throw SnapError.interactFailed("window is still minimized after restore")
                }
                wait(0.05)
            }
        }

        AXUIElementPerformAction(target.element, kAXRaiseAction as CFString)
        if let previous = previous, previous.processIdentifier != target.app.processIdentifier {
            // Through Accessibility: on macOS 14 and later NSRunningApplication.activate()
            // from a background process may be refused, and the focus stayed on the target.
            setFrontmost(target.app.processIdentifier)
            wait(0.2)
            setFrontmost(previous.processIdentifier)
            wait(0.2)
        }

        return RestoreResult(
            window: target.title.isEmpty ? (target.app.localizedName ?? "") : target.title,
            wasMinimized: wasMinimized,
            minimized: isMinimized(target.element),
            onTop: isOnTop(target)
        )
    }

    /// True if the window is what the user sees at its center: the front window there has
    /// its app and its frame, so another window of the same app on top counts as covering.
    static func isOnTop(_ target: Target) -> Bool {
        guard let frame = frame(of: target.element) else { return false }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard let front = frontWindow(at: center, in: screenWindows(onScreenOnly: true)) else { return false }
        return front.pid == target.app.processIdentifier && WindowManager.isSameFrame(front.bounds, frame)
    }

    /// `windows` must be ordered front to back, as CGWindowList returns them.
    static func frontWindow(at point: CGPoint, in windows: [ScreenWindow]) -> ScreenWindow? {
        return windows.first { $0.bounds.contains(point) }
    }

    /// Does not ask for permission: without Accessibility the answer is false.
    static func hasMinimizedWindow(title: String?, windowID: UInt32?) -> Bool {
        guard Permissions.hasAccessibility() else { return false }
        let target: Target?
        if let windowID = windowID {
            target = try? find(windowID: windowID)
        } else if let title = title {
            target = try? find(title: title)
        } else {
            target = nil
        }
        guard let found = target else { return false }
        return isMinimized(found.element) || found.app.isHidden
    }

    // MARK: - System access

    private static func targets(includingUntitled: Bool = false) -> [Target] {
        var result: [Target] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, Float(timeout))
            guard let windows = attribute(element, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            for window in windows {
                let title = attribute(window, kAXTitleAttribute) as? String ?? ""
                if title.isEmpty && !includingUntitled { continue }
                result.append(Target(app: app, element: window, title: title))
            }
        }
        return result
    }

    private static func describe(_ targets: [Target]) -> [WindowInfo] {
        let windows = screenWindows(onScreenOnly: false)
        return targets.enumerated().map { index, target in
            let match = windows.first {
                $0.pid == target.app.processIdentifier && $0.name == target.title
            }
            return WindowInfo(
                index: index,
                windowID: match?.windowID ?? 0,
                title: target.title,
                ownerName: target.app.localizedName ?? "",
                rect: [0, 0, 0, 0]
            )
        }
    }

    private static func screenWindows(onScreenOnly: Bool) -> [ScreenWindow] {
        let scope: CGWindowListOption = onScreenOnly ? .optionOnScreenOnly : .optionAll
        guard let infoList = CGWindowListCopyWindowInfo(
            [scope, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return [] }

        return infoList.compactMap { info in
            guard let windowID = info[kCGWindowNumber as String] as? UInt32,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  WindowManager.isAppLayer(info[kCGWindowLayer as String] as? Int ?? 0),
                  // An invisible overlay is not what the user sees, as in WindowManager.windowAt.
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            var bounds = CGRect.zero
            if let dict = info[kCGWindowBounds as String] as? [String: Any] {
                CGRectMakeWithDictionaryRepresentation(dict as CFDictionary, &bounds)
            }
            let name = info[kCGWindowName as String] as? String ?? ""
            return ScreenWindow(windowID: windowID, pid: pid, name: name, bounds: bounds)
        }
    }

    private static func isMinimized(_ window: AXUIElement) -> Bool {
        return attribute(window, kAXMinimizedAttribute) as? Bool ?? false
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = attribute(window, kAXPositionAttribute),
              let size = attribute(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func setFrontmost(_ pid: pid_t) {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid),
                                     kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// Runs the run loop so that NSRunningApplication sees the new state.
    private static func wait(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
