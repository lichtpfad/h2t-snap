import ApplicationServices
import CoreGraphics
import Foundation

public struct WindowManager {

    public static func list(filter: String? = nil) -> [WindowInfo] {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var results: [WindowInfo] = []
        for info in infoList {
            guard let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let ownerName = info[kCGWindowOwnerName as String] as? String else {
                continue
            }
            let windowName = info[kCGWindowName as String] as? String ?? ""
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            if !isAppLayer(layer) { continue }

            var bounds = CGRect.zero
            if let boundsDict = info[kCGWindowBounds as String] as? [String: Any] {
                CGRectMakeWithDictionaryRepresentation(boundsDict as CFDictionary, &bounds)
            }

            let win = WindowInfo(
                index: results.count,
                windowID: windowID,
                title: windowName,
                ownerName: ownerName,
                rect: [Int(bounds.origin.x), Int(bounds.origin.y),
                       Int(bounds.width), Int(bounds.height)]
            )
            results.append(win)
        }

        if let filter = filter?.lowercased() {
            return results
                .filter {
                    $0.title.lowercased().contains(filter) ||
                    $0.ownerName.lowercased().contains(filter)
                }
                .enumerated()
                .map { (i, w) in
                    WindowInfo(index: i, windowID: w.windowID, title: w.title,
                               ownerName: w.ownerName, rect: w.rect)
                }
        }
        return results
    }

    /// App windows sit below the Dock: normal (0), floating panels such as the TouchDesigner
    /// Textport (3), modal panels (8) and utility windows (19). The Dock, the menu bar, menu bar
    /// items and the cursor sit at the Dock level or above; desktop widgets sit below 0.
    static func isAppLayer(_ layer: Int) -> Bool {
        layer >= 0 && layer < Int(CGWindowLevelForKey(.dockWindow))
    }

    public static func find(title: String) throws -> WindowInfo {
        let matches = list(filter: title)
        if matches.isEmpty {
            throw SnapError.windowNotFound(title)
        }
        if matches.count > 1 {
            throw SnapError.multipleWindowsMatched(title, matches)
        }
        return matches[0]
    }

    public static func find(windowID: UInt32) throws -> WindowInfo {
        let all = list()
        guard let win = all.first(where: { $0.windowID == windowID }) else {
            throw SnapError.windowNotFound("window_id=\(windowID)")
        }
        return win
    }

    // MARK: - Drag checks

    private static func onScreen() -> [[String: Any]] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                   kCGNullWindowID) as? [[String: Any]] ?? []
    }

    private static func bounds(_ info: [String: Any]) -> CGRect {
        var rect = CGRect.zero
        if let dict = info[kCGWindowBounds as String] as? [String: Any] {
            CGRectMakeWithDictionaryRepresentation(dict as CFDictionary, &rect)
        }
        return rect
    }

    /// Process id of the app that owns the window.
    public static func ownerPID(windowID: UInt32) throws -> pid_t {
        guard let info = onScreen().first(where: { $0[kCGWindowNumber as String] as? CGWindowID == windowID }),
              let pid = info[kCGWindowOwnerPID as String] as? pid_t else {
            throw SnapError.windowNotFound("window_id=\(windowID)")
        }
        return pid
    }

    /// The topmost visible window at a screen point, on any layer: a window that stays
    /// on top covers the point too. Nil if nothing is there.
    public static func windowAt(_ point: CGPoint) -> ScreenHit? {
        // Skipped: the cursor, listed as a small window on the cursor layer, and the Dock,
        // which keeps a transparent window over the whole screen. A visible Dock over the
        // point is therefore not caught.
        let cursorLayer = Int(CGWindowLevelForKey(.cursorWindow))
        for info in onScreen() {
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            let owner = info[kCGWindowOwnerName as String] as? String
            guard alpha > 0, layer < cursorLayer, owner != "Dock", bounds(info).contains(point),
                  let id = info[kCGWindowNumber as String] as? CGWindowID else { continue }
            let name = owner ?? "?"
            let title = info[kCGWindowName as String] as? String ?? ""
            let pid = info[kCGWindowOwnerPID as String] as? pid_t ?? 0
            return ScreenHit(id: id, pid: pid, name: title.isEmpty ? name : "\(name) — \(title)")
        }
        return nil
    }

    /// The window as a target for real input: its id, its app and its frame on the screen.
    public static func pointerTarget(_ win: WindowInfo) throws -> PointerTarget {
        PointerTarget(windowID: win.windowID, pid: try ownerPID(windowID: win.windowID),
                      frame: CGRect(x: win.rect[0], y: win.rect[1], width: win.rect[2], height: win.rect[3]))
    }

    /// Id of the front window on the layer of `windowID`. A floating panel such as the
    /// TouchDesigner Textport (layer 3) is the front of its own layer, and a normal window is
    /// not behind a floating panel of its app in this sense: covering is checked by point.
    public static func frontWindowID(onLayerOf windowID: CGWindowID) -> CGWindowID? {
        let windows = onScreen()
        guard let layer = windows.first(where: { $0[kCGWindowNumber as String] as? CGWindowID == windowID })?[
            kCGWindowLayer as String] as? Int else { return nil }
        return windows.first(where: { $0[kCGWindowLayer as String] as? Int == layer })?[kCGWindowNumber as String]
            as? CGWindowID
    }

    /// Pid of the app that gets the keys. Through Accessibility first: NSWorkspace needs a run
    /// loop to notice a change, and a command line tool has none. Bitwig gives no answer to the
    /// system-wide question, so then the owner of the front visible app window decides.
    public static func frontmostAppPID() -> pid_t? {
        var app: CFTypeRef?
        if AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString,
                                         &app) == .success, let app = app {
            var pid: pid_t = 0
            if AXUIElementGetPid(app as! AXUIElement, &pid) == .success { return pid }
        }
        return onScreen().first(where: {
            isAppLayer($0[kCGWindowLayer as String] as? Int ?? 0) && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0
        })?[kCGWindowOwnerPID as String] as? pid_t
    }

    /// Frames from Accessibility and from the window list may differ by rounding.
    static func isSameFrame(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
            && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    /// Id of the front window on the layer of `windowID`. A floating panel such as the
    /// TouchDesigner Textport (layer 3) is the front of its own layer, and a normal window is
    /// not behind a floating panel of its app in this sense: covering is checked by point.
    public static func frontWindowID(onLayerOf windowID: CGWindowID) -> CGWindowID? {
        let windows = onScreen()
        guard let layer = windows.first(where: { $0[kCGWindowNumber as String] as? CGWindowID == windowID })?[
            kCGWindowLayer as String] as? Int else { return nil }
        return windows.first(where: { $0[kCGWindowLayer as String] as? Int == layer })?[kCGWindowNumber as String]
            as? CGWindowID
    }

    /// Pid of the app that gets the keys. Through Accessibility first: NSWorkspace needs a run
    /// loop to notice a change, and a command line tool has none. Bitwig gives no answer to the
    /// system-wide question, so then the owner of the front visible app window decides.
    public static func frontmostAppPID() -> pid_t? {
        var app: CFTypeRef?
        if AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString,
                                         &app) == .success, let app = app {
            var pid: pid_t = 0
            if AXUIElementGetPid(app as! AXUIElement, &pid) == .success { return pid }
        }
        return onScreen().first(where: {
            isAppLayer($0[kCGWindowLayer as String] as? Int ?? 0) && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0
        })?[kCGWindowOwnerPID as String] as? pid_t
    }

    /// Frames from Accessibility and from the window list may differ by rounding.
    static func isSameFrame(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
            && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    /// Bring the window to the front through Accessibility: the app, then the window itself,
    /// found by its place on screen. Raising only the app brings its main window, which may be
    /// another one. A background process may be refused by NSRunningApplication.activate()
    /// on macOS 14 and later.
    public static func bringToFront(pid: pid_t, rect: [Int]) throws {
        let app = AXUIElementCreateApplication(pid)
        let err = AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if err != .success {
            throw SnapError.interactFailed("cannot bring the window to the front (AXError \(err.rawValue))")
        }
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        for window in (value as? [AXUIElement]) ?? [] {
            var pos: CFTypeRef?, size: CFTypeRef?
            var p = CGPoint.zero, s = CGSize.zero
            guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &pos) == .success,
                  AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
                  AXValueGetValue(pos as! AXValue, .cgPoint, &p),
                  AXValueGetValue(size as! AXValue, .cgSize, &s) else { continue }
            if [Int(p.x), Int(p.y), Int(s.width), Int(s.height)] == rect {
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                return
            }
        }
    }
}
