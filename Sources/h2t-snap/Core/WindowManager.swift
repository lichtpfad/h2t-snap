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
            if layer != 0 { continue }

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
}
