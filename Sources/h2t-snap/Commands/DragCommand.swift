import ArgumentParser
import CoreGraphics
import Foundation

/// Parse "x,y" into a point. Nil if the value is not two integers within `coordinateLimit`.
func parsePoint(_ value: String) -> (x: Int, y: Int)? {
    let parts = value.split(separator: ",", omittingEmptySubsequences: false)
        .map { Int($0.trimmingCharacters(in: .whitespaces)) }
    guard parts.count == 2, let x = parts[0], let y = parts[1],
          isAcceptedCoordinate(x), isAcceptedCoordinate(y) else { return nil }
    return (x, y)
}

struct DragPoint: ExpressibleByArgument {
    let x: Int
    let y: Int

    init?(argument: String) {
        guard let p = parsePoint(argument) else { return nil }
        x = p.x
        y = p.y
    }
}

/// The --dry-run output: same keys as on Windows, with window_id in place of hwnd.
func dragDryRunJSON(from: DragPoint, to: DragPoint, steps: Int, window: WindowInfo) -> String {
    let result = DragDryRunResult(
        dryRun: true, action: "drag",
        from: ["x": from.x, "y": from.y], to: ["x": to.x, "y": to.y],
        steps: steps,
        window: window.title.isEmpty ? window.ownerName : window.title,
        windowId: window.windowID
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return String(data: (try? encoder.encode(result)) ?? Data(), encoding: .utf8) ?? ""
}

struct DragCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "drag",
        abstract: "Drag with the left button (moves the real cursor, brings the window to the front)"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .customLong("from"), help: ArgumentHelp("Start point (window-relative)", valueName: "x,y"))
    var start: DragPoint

    @Option(name: .customLong("to"), help: ArgumentHelp("End point (window-relative)", valueName: "x,y"))
    var end: DragPoint

    @Option(name: .long, help: "Number of moves between press and release")
    var steps = 20

    @Option(name: .long, help: "Pause after the press, before the first move (ms)")
    var holdMs = 100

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

    @Option(name: .long, help: "Restrict both points to zone: x1,y1,x2,y2 (window-relative)")
    var safeZone: String?

    func validate() throws {
        try requireWindow(windowId: windowId, title: title)
        if steps < 1 { throw ValidationError("--steps must be 1 or more (got: \(steps))") }
        if holdMs < 1 { throw ValidationError("--hold-ms must be 1 or more (got: \(holdMs))") }
    }

    func run() throws {
        do {
            for p in [start, end] {
                try validateSafeZone(safeZone, x: p.x, y: p.y)
            }
            let win = try resolveWindow(windowId: windowId, title: title)
            if dryRun {
                print(dragDryRunJSON(from: start, to: end, steps: steps, window: win))
                return
            }
            try Permissions.requireAccessibility()

            let pid = try WindowManager.ownerPID(windowID: win.windowID)
            try WindowManager.bringToFront(pid: pid, rect: win.rect)
            usleep(200_000)
            // The window may have moved when it came to the front: read its place again.
            let current = try WindowManager.find(windowID: win.windowID)
            let rect = current.rect
            let from = Interactor.toScreenPoint(x: start.x, y: start.y, windowRect: rect)
            let to = Interactor.toScreenPoint(x: end.x, y: end.y, windowRect: rect)
            for (p, screen) in [(start, from), (end, to)] {
                guard let hit = WindowManager.windowAt(screen), hit.id == win.windowID else {
                    let what = WindowManager.windowAt(screen).map { "covered by \($0.name)" } ?? "outside the window"
                    throw SnapError.interactFailed("(\(p.x),\(p.y)) is \(what)")
                }
            }
            try Interactor.drag(from: from, to: to, steps: steps, holdMs: holdMs,
                                modifiers: Interactor.modifierFlags(ctrl: ctrl, shift: shift, alt: alt, cmd: cmd),
                                target: WindowManager.pointerTarget(current)) {
                // The app, for a floating window: its layer stays in front of other apps' normal
                // windows even when another app comes to the front.
                if WindowManager.frontmostAppPID() != pid {
                    throw SnapError.interactFailed("another app came to the front, drag stopped")
                }
                // The window, not the app: a second window of the same app must stop the drag too.
                if WindowManager.frontWindowID(onLayerOf: win.windowID) != win.windowID {
                    throw SnapError.interactFailed("another window is in front, drag stopped")
                }
            }
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }
    }
}
