import ArgumentParser
import Foundation

@main
struct H2TSnap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "h2t-snap",
        abstract: "Screenshot & interact utility for AI agents (macOS)",
        version: "0.1.0",
        subcommands: [
            ListCommand.self,
            CaptureCommand.self,
            ClickCommand.self,
            DClickCommand.self,
            RClickCommand.self,
            MClickCommand.self,
            TypeCommand.self,
            HoverCommand.self,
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
