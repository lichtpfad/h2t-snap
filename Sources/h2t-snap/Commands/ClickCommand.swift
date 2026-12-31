import ArgumentParser
import CoreGraphics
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

    @Flag(name: .long, help: "Hold Option")
    var alt = false

    @Flag(name: .long, help: "Hold Command")
    var cmd = false

    @Flag(name: .long, help: "Print action without executing")
    var dryRun = false

    @Option(name: .long, help: "Restrict clicks to zone: x1,y1,x2,y2 (window-relative)")
    var safeZone: String?

    var modifiers: CGEventFlags {
        Interactor.modifierFlags(ctrl: ctrl, shift: shift, alt: alt, cmd: cmd)
    }

    func validate() throws {
        try requireWindow(windowId: windowId, title: title)
        for (name, value) in [("--x", x), ("--y", y)] where !isAcceptedCoordinate(value) {
            throw ValidationError("\(name) must be between -\(coordinateLimit) and \(coordinateLimit) (got: \(value))")
        }
    }

    /// For commands that hold no keys: refuse the key flags instead of ignoring them.
    func refuseModifiers(_ command: String) throws {
        let given = [("--ctrl", ctrl), ("--shift", shift), ("--alt", alt), ("--cmd", cmd)].filter { $0.1 }.map { $0.0 }
        if !given.isEmpty {
            throw ValidationError("\(command) does not hold keys: remove \(given.joined(separator: " "))")
        }
    }
}

/// `--foreground` of the Windows clicks. On macOS the clicks always use the real mouse,
/// so the flag is accepted and changes nothing: the same command line runs on both.
struct ForegroundOption: ParsableArguments {
    @Flag(name: .long, help: "Windows: bring the window to the front and use the real mouse; agents ask the user first, it takes over the mouse. macOS: no effect, clicks always use the real mouse")
    var foreground = false
}

struct ClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "click", abstract: "Left click at position"
    )
    @OptionGroup var options: InteractOptions
    @OptionGroup var foreground: ForegroundOption
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "click", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            try Interactor.click(at: point, modifiers: options.modifiers,
                               target: WindowManager.pointerTarget(win))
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
    @OptionGroup var foreground: ForegroundOption
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "dclick", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            try Interactor.doubleClick(at: point, modifiers: options.modifiers,
                               target: WindowManager.pointerTarget(win))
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
    @OptionGroup var foreground: ForegroundOption
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "rclick", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            try Interactor.rightClick(at: point, modifiers: options.modifiers,
                               target: WindowManager.pointerTarget(win))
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
    @OptionGroup var foreground: ForegroundOption
    func run() throws {
        do {
            try Permissions.requireAccessibility()
            try validateSafeZone(options.safeZone, x: options.x, y: options.y)
            let win = try resolveWindow(windowId: options.windowId, title: options.title)
            let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
            if handleDryRun(options.dryRun, action: "mclick", x: options.x, y: options.y, window: win, screenPoint: point) { return }
            try Interactor.middleClick(at: point, modifiers: options.modifiers,
                               target: WindowManager.pointerTarget(win))
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
