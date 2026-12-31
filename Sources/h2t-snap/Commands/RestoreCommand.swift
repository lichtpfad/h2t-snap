import ArgumentParser
import Foundation

struct RestoreCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore", abstract: "Un-minimize a window and raise it, focus stays (JSON)"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    func validate() throws {
        try requireWindow(windowId: windowId, title: title)
    }

    func run() throws {
        do {
            let target: Restorer.Target
            if let wid = windowId {
                try Permissions.requireAccessibility()
                target = try Restorer.find(windowID: wid)
            } else if let t = title {
                try Permissions.requireAccessibility()
                target = try Restorer.find(title: t)
            } else {
                print("Error: --title or --window-id required", to: &standardError)
                throw ExitCode(failure: 1)
            }
            let data = try JSONEncoder().encode(Restorer.restore(target))
            print(String(data: data, encoding: .utf8)!)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
