import ArgumentParser
import Foundation

struct HoverCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "hover", abstract: "Hover mouse at position"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .long, help: "X coordinate (window-relative)")
    var x: Int

    @Option(name: .long, help: "Y coordinate (window-relative)")
    var y: Int

    func run() throws {
        do {
            try Permissions.requireAccessibility()
            let win = try resolveWindow(windowId: windowId, title: title)
            let point = Interactor.toScreenPoint(x: x, y: y, windowRect: win.rect)
            Interactor.hover(at: point)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
