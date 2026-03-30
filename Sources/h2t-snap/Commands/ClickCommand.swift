import ArgumentParser
import Foundation

struct InteractOptions: ParsableArguments {
    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .long, help: "X coordinate (window-relative)")
    var x: Int

    @Option(name: .long, help: "Y coordinate (window-relative)")
    var y: Int

    @Flag(name: .long, help: "Hold Ctrl")
    var ctrl = false

    @Flag(name: .long, help: "Hold Shift")
    var shift = false
}

struct ClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "click", abstract: "Left click at position"
    )
    @OptionGroup var options: InteractOptions
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            Interactor.click(at: point, ctrl: options.ctrl, shift: options.shift)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}

struct DClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dclick", abstract: "Double click at position"
    )
    @OptionGroup var options: InteractOptions
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            Interactor.doubleClick(at: point, ctrl: options.ctrl, shift: options.shift)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}

struct RClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rclick", abstract: "Right click at position"
    )
    @OptionGroup var options: InteractOptions
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            Interactor.rightClick(at: point, ctrl: options.ctrl, shift: options.shift)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}

struct MClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mclick", abstract: "Middle click at position"
    )
    @OptionGroup var options: InteractOptions
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            Interactor.middleClick(at: point, ctrl: options.ctrl, shift: options.shift)
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
