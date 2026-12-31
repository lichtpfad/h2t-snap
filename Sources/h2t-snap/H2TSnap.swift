import ArgumentParser
import Foundation

@main
struct H2TSnap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "h2t-snap",
        abstract: "Screenshot & interact utility for AI agents (macOS)",
        version: "0.2.1",
        subcommands: [
            ListCommand.self,
            CaptureCommand.self,
            ClickCommand.self,
            DClickCommand.self,
            RClickCommand.self,
            MClickCommand.self,
            TypeCommand.self,
            HoverCommand.self,
            RestoreCommand.self,
            DragCommand.self,
        ]
    )
}

var standardError = FileHandle.standardError

extension FileHandle: TextOutputStream {
    public func write(_ string: String) {
        write(Data(string.utf8))
    }
}

func resolveWindow(windowId: UInt32?, title: String?) throws -> WindowInfo {
    if let wid = windowId {
        return try WindowManager.find(windowID: wid)
    } else if let t = title {
        return try WindowManager.find(title: t)
    } else {
        print("Error: --title or --window-id required", to: &standardError)
        throw ExitCode(failure: 1)
    }
}

extension ExitCode {
    init(failure code: Int32) {
        self.init(code)
    }

    init(snapError: SnapError) {
        print(snapError.description, to: &standardError)
        self.init(snapError.exitCode)
    }
}

/// Parse "x1,y1,x2,y2" into (x1, y1, x2, y2) rect.
func parseSafeZone(_ value: String) throws -> (Int, Int, Int, Int) {
    let parts = value.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    guard parts.count == 4 else {
        throw SnapError.interactFailed("--safe-zone must be x1,y1,x2,y2 (got: \(value))")
    }
    return (parts[0], parts[1], parts[2], parts[3])
}

/// Validate that (x, y) is within the safe zone. Coordinates are window-relative.
func validateSafeZone(_ zone: String?, x: Int, y: Int) throws {
    guard let zone = zone else { return }
    let (x1, y1, x2, y2) = try parseSafeZone(zone)
    if x < x1 || x > x2 || y < y1 || y > y2 {
        throw SnapError.interactFailed(
            "click (\(x),\(y)) outside safe zone (\(x1),\(y1))-(\(x2),\(y2))"
        )
    }
}

/// Print dry-run info as JSON and return true if dry-run mode.
func handleDryRun(_ dryRun: Bool, action: String, x: Int, y: Int, window: WindowInfo, screenPoint: CGPoint) -> Bool {
    guard dryRun else { return false }
    let result = DryRunResult(
        dryRun: true,
        action: action,
        windowRelative: ["x": x, "y": y],
        screenAbsolute: ["x": Int(screenPoint.x), "y": Int(screenPoint.y)],
        window: window.title.isEmpty ? window.ownerName : window.title,
        windowId: window.windowID
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? encoder.encode(result),
       let str = String(data: data, encoding: .utf8) {
        print(str)
    }
    return true
}
