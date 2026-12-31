import ArgumentParser
import Foundation

struct HoverCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "hover", abstract: "Hover mouse at position"
    )

    @OptionGroup var options: InteractOptions

    func validate() throws {
        try options.refuseModifiers("hover")
    }

    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "hover", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            Interactor.hover(at: point)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
