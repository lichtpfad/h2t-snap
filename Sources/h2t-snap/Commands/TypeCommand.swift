import ArgumentParser
import Foundation

struct TypeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "type", abstract: "Type text at position"
    )

    @OptionGroup var options: InteractOptions

    @Option(name: .long, help: "Text to type")
    var text: String

    func validate() throws {
        try options.refuseModifiers("type")
    }

    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "type", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            try Interactor.typeText(text, at: point, target: WindowManager.pointerTarget(win))
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
