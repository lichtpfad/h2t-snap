import CoreGraphics
import Foundation

public struct WindowInfo: Codable {
    public let index: Int
    public let windowID: UInt32
    public let title: String
    public let ownerName: String
    public let rect: [Int]

    enum CodingKeys: String, CodingKey {
        case index
        case windowID = "window_id"
        case title
        case ownerName = "owner"
        case rect
    }
}

public struct CaptureResult: Codable {
    public let path: String
    public let width: Int
    public let height: Int
    public let window: String
    public let timestamp: String
}

public enum SnapError: Error, CustomStringConvertible {
    case windowNotFound(String)
    case multipleWindowsMatched(String, [WindowInfo])
    case captureFailed(String)
    case interactFailed(String)
    case permissionDenied(String)

    public var exitCode: Int32 {
        switch self {
        case .windowNotFound: return 1
        case .captureFailed: return 2
        case .interactFailed: return 3
        case .multipleWindowsMatched: return 4
        case .permissionDenied: return 5
        }
    }

    public var description: String {
        switch self {
        case .windowNotFound(let t):
            return "Error: no window matching '\(t)'"
        case .multipleWindowsMatched(let t, let wins):
            var msg = "Error: multiple windows matched '\(t)':\n"
            for w in wins {
                msg += "  [\(w.index)] window_id=\(w.windowID)  \(w.ownerName) — \(w.title)\n"
            }
            msg += "Use --window-id or a more specific --title"
            return msg
        case .captureFailed(let m):
            return "Error: capture failed — \(m)"
        case .interactFailed(let m):
            return "Error: interact failed — \(m)"
        case .permissionDenied(let m):
            return "Error: \(m)"
        }
    }
}
