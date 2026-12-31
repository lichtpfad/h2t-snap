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

public struct RestoreResult: Codable {
    public let window: String
    public let wasMinimized: Bool
    public let minimized: Bool
    public let onTop: Bool

    enum CodingKeys: String, CodingKey {
        case window
        case wasMinimized = "was_minimized"
        case minimized
        case onTop = "on_top"
    }
}

public struct DryRunResult: Codable {
    public let dryRun: Bool
    public let action: String
    public let windowRelative: [String: Int]
    public let screenAbsolute: [String: Int]
    public let window: String
    public let windowId: UInt32

    enum CodingKeys: String, CodingKey {
        case dryRun = "dry_run"
        case action
        case windowRelative = "window_relative"
        case screenAbsolute = "screen_absolute"
        case window
        case windowId = "window_id"
    }
}

public struct DragDryRunResult: Codable {
    public let dryRun: Bool
    public let action: String
    public let from: [String: Int]
    public let to: [String: Int]
    public let steps: Int
    public let window: String
    public let windowId: UInt32

    enum CodingKeys: String, CodingKey {
        case dryRun = "dry_run"
        case action, from, to, steps, window
        case windowId = "window_id"
    }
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
            return "Error: no window matching '\(Self.printable(t))'"
        case .multipleWindowsMatched(let t, let wins):
            var msg = "Error: multiple windows matched '\(Self.printable(t))':\n"
            for w in wins {
                msg += "  [\(w.index)] window_id=\(w.windowID)  \(Self.printable(w.ownerName)) — \(Self.printable(w.title))\n"
            }
            msg += "Use --window-id or a more specific --title"
            return msg
        case .captureFailed(let m):
            return "Error: capture failed — \(Self.printable(m))"
        case .interactFailed(let m):
            return "Error: interact failed — \(Self.printable(m))"
        case .permissionDenied(let m):
            return "Error: \(Self.printable(m))"
        }
    }

    /// Window titles and app names come from other programs and reach the terminal here.
    /// Control characters (escape sequences, line breaks, bell) and the characters that
    /// reverse the text direction are shown as `\u{1B}` instead of being sent.
    static func printable(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            let v = scalar.value
            let hidden = v < 0x20 || (0x7F...0x9F).contains(v) || (0x202A...0x202E).contains(v)
                || (0x2066...0x2069).contains(v) || v == 0x2028 || v == 0x2029
            out += hidden ? "\\u{\(String(v, radix: 16, uppercase: true))}" : String(scalar)
        }
        return out
    }
}
