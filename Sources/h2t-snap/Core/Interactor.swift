import CoreGraphics
import Foundation

public struct Interactor {

    public static func toScreenPoint(x: Int, y: Int, windowRect: [Int]) -> CGPoint {
        return CGPoint(x: windowRect[0] + x, y: windowRect[1] + y)
    }

    public static func click(at point: CGPoint, modifiers: CGEventFlags = [],
                             target: PointerTarget? = nil, io: PointerIO = SystemPointer()) throws {
        try press(.left, count: 1, at: point, modifiers: modifiers, target: target, io: io)
    }

    public static func doubleClick(at point: CGPoint, modifiers: CGEventFlags = [],
                                   target: PointerTarget? = nil, io: PointerIO = SystemPointer()) throws {
        try press(.left, count: 2, at: point, modifiers: modifiers, target: target, io: io)
    }

    public static func rightClick(at point: CGPoint, modifiers: CGEventFlags = [],
                                  target: PointerTarget? = nil, io: PointerIO = SystemPointer()) throws {
        try press(.right, count: 1, at: point, modifiers: modifiers, target: target, io: io)
    }

    public static func middleClick(at point: CGPoint, modifiers: CGEventFlags = [],
                                   target: PointerTarget? = nil, io: PointerIO = SystemPointer()) throws {
        try press(.center, count: 1, at: point, modifiers: modifiers, target: target, io: io)
    }

    /// Clicks `count` times. With a target, every press is checked just before it is sent:
    /// real input goes to whatever window is at the point, not to the target.
    static func press(_ button: CGMouseButton, count: Int, at point: CGPoint,
                      modifiers: CGEventFlags, target: PointerTarget?, io: PointerIO) throws {
        let down: CGEventType, up: CGEventType
        switch button {
        case .left: (down, up) = (.leftMouseDown, .leftMouseUp)
        case .right: (down, up) = (.rightMouseDown, .rightMouseUp)
        default: (down, up) = (.otherMouseDown, .otherMouseUp)
        }
        defer { releaseModifiers(modifiers, io) }
        for n in 1...count {
            if let target = target {
                // The second press too: the first one may have opened a popup over the point.
                let hit = io.window(at: point)
                guard hit?.id == target.windowID else {
                    throw SnapError.interactFailed(
                        "the point is \(hit.map { "covered by \($0.name)" } ?? "outside the window"), click stopped")
                }
            }
            guard io.post(down, at: point, button: button, clickState: Int64(n),
                          delta: .zero, modifiers: modifiers) else {
                throw SnapError.interactFailed("the press event was not created")
            }
            io.sleep(ms: 50)
            guard io.post(up, at: point, button: button, clickState: Int64(n),
                          delta: .zero, modifiers: modifiers) else {
                throw SnapError.interactFailed("the release event was not created, the button may be held")
            }
            if n < count { io.sleep(ms: 50) }
        }
    }

    public static func hover(at point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    /// Clicks at the point, then types. With a target, a covered point stops before the click:
    /// the click would focus the other window, and the text would go there. Key events go to
    /// the focused window, not to the target, so with a target the focus is checked before every
    /// character: another app or another window of the same app stops the typing (#48). Limit:
    /// the focus can still change between the check and the key, a few microseconds.
    public static func typeText(_ text: String, at point: CGPoint,
                                target: PointerTarget? = nil, io: PointerIO = SystemPointer()) throws {
        try click(at: point, target: target, io: io)
        io.sleep(ms: 100)
        var typed = 0
        func stop(_ reason: String) -> SnapError {
            .interactFailed("\(reason) after \(typed) of \(text.count) characters, typing stopped")
        }
        for char in text {
            if let target = target {
                guard let focused = io.focusedWindow() else { throw stop("the app with the focus is unknown") }
                guard focused.pid == target.pid else { throw stop("another app has the focus") }
                // Some apps do not tell their focused window: then the app and the front window
                // decide. Two windows with the same frame (both maximized) are told apart by id.
                if let frame = focused.frame, !WindowManager.isSameFrame(frame, target.frame) {
                    throw stop("another window has the focus")
                }
                guard io.frontWindow(onLayerOf: target.windowID) == target.windowID else {
                    throw stop("another window is in front")
                }
            }
            let chars = Array(String(char).utf16)
            guard io.postKey(chars, down: true) else { throw stop("a key event was not created") }
            guard io.postKey(chars, down: false) else {
                throw stop("a key release was not created, the key may be held")
            }
            typed += 1
            io.sleep(ms: 20)
        }
    }


    /// Current cursor position in screen coordinates (top-left origin).
    public static func cursorPosition() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// How far the cursor may be from the start point before the press, in points.
    static let cursorTolerance: CGFloat = 2

    /// Left drag from `from` to `to` (screen points). Moves the real cursor and puts it back.
    ///
    /// Before the press the cursor must be on `from` with the target window under it. Before
    /// every step the next point must be inside the target's frame. Before the release the
    /// window under the cursor must belong to the target's app: Bitwig's drag image is another
    /// window of the same app and must not stop the drag. `inFront` is called before the press,
    /// during the hold and before every step. On a stop the button is released in the last
    /// place that was over the app, and the error goes up (exit 3).
    public static func drag(from: CGPoint, to: CGPoint, steps: Int, holdMs: Int,
                            modifiers: CGEventFlags = [], target: PointerTarget,
                            io: PointerIO = SystemPointer(),
                            inFront: () throws -> Void) throws {
        let log = ProcessInfo.processInfo.environment["H2T_SNAP_DRAG_LOG"] == "1"
        let cursor = io.cursor()
        io.noteForStop(home: cursor, safePlace: nil)
        defer {
            io.sleep(ms: 50)
            io.warp(cursor)
            io.noteForStop(home: nil, safePlace: nil)
        }
        // The first move already carries the modifiers: let them go on every exit, a stop
        // before the press included.
        defer { releaseModifiers(modifiers, io) }
        func stop(_ reason: String) -> SnapError { .interactFailed("\(reason), drag stopped") }
        func post(_ type: CGEventType, at point: CGPoint, delta: CGPoint = .zero) -> Bool {
            io.post(type, at: point, button: .left, clickState: 1, delta: delta, modifiers: modifiers)
        }

        _ = post(.mouseMoved, at: from)
        io.sleep(ms: 50)
        try inFront()
        let start = io.cursor()
        if max(abs(start.x - from.x), abs(start.y - from.y)) > cursorTolerance {
            throw stop("the mouse was moved")
        }
        guard io.window(at: start)?.id == target.windowID else {
            throw stop("another window is under the cursor")
        }
        var places = [start]
        io.noteForStop(home: cursor, safePlace: start)
        func isSafe(_ p: CGPoint) -> Bool { io.window(at: p)?.pid == target.pid }
        func overApp() -> Bool {
            let p = io.cursor()
            guard isSafe(p) else { return false }
            places.append(p)
            io.noteForStop(home: cursor, safePlace: p)
            return true
        }

        guard post(.leftMouseDown, at: start) else { throw stop("the press event was not created") }
        var failure: Error?
        do {
            var waited = 0
            while waited < holdMs {
                try inFront()
                let chunk = min(20, holdMs - waited)
                io.sleep(ms: chunk)
                waited += chunk
            }
            var done = CGPoint.zero
            for i in 1...steps {
                try inFront()
                _ = overApp()
                let next = CGPoint(x: ((to.x - from.x) * Double(i) / Double(steps)).rounded(),
                                   y: ((to.y - from.y) * Double(i) / Double(steps)).rounded())
                let delta = CGPoint(x: next.x - done.x, y: next.y - done.y)
                // Step from the current position: some apps (Bitwig knobs on Windows) pull the
                // cursor back after every move, and absolute positions would then add up.
                let current = io.cursor()
                let point = CGPoint(x: current.x + delta.x, y: current.y + delta.y)
                guard target.frame.contains(point) else { throw stop("the cursor left the window") }
                guard post(.leftMouseDragged, at: point, delta: delta) else {
                    throw stop("a move event was not created")
                }
                done = next
                io.sleep(ms: 20)
                if log {
                    let p = io.cursor()
                    print("step \(i): cursor \(Int(p.x)),\(Int(p.y))", to: &standardError)
                }
            }
            try inFront()
            if !overApp() { throw stop("another app is under the cursor") }
        } catch {
            failure = error
        }
        if !overApp() {
            // A release over another app could drop something into it.
            if let safe = places.last(where: isSafe) {
                _ = post(.leftMouseDragged, at: safe)
            } else {
                // Every place is covered now. The start point is the least harm: a drop there
                // goes back where it came from, if it lands in the target at all. Say so.
                _ = post(.leftMouseDragged, at: places[0])
                let over = io.window(at: places[0])?.name ?? "no window"
                var reason = ""
                if case .interactFailed(let m)? = failure as? SnapError { reason = "\(m); " }
                failure = SnapError.interactFailed(
                    "\(reason)no place over the app was left, the button was released at the start point over \(over)")
            }
            io.sleep(ms: 20)
        }
        let released = post(.leftMouseUp, at: io.cursor())
        if let failure = failure { throw failure }
        if !released { throw stop("the release event was not created, the button may be held") }
    }

    /// Event flags for the modifier flags of the CLI.
    public static func modifierFlags(ctrl: Bool, shift: Bool, alt: Bool, cmd: Bool) -> CGEventFlags {
        var flags: CGEventFlags = []
        if ctrl { flags.insert(.maskControl) }
        if shift { flags.insert(.maskShift) }
        if alt { flags.insert(.maskAlternate) }
        if cmd { flags.insert(.maskCommand) }
        return flags
    }

    /// How long the keys stay down after the button is released, in ms. Bitwig reads the keys
    /// when it handles the release: without the pause a drag with Option moved the clip in 5 of
    /// 5 runs, with 50 ms it copied it in 5 of 5 (#41).
    static let keyReleaseDelayMs = 50

    /// macOS takes the flags of a posted event as the keys held down, until the next event.
    /// Wait until the app has handled the release, then let the keys go.
    private static func releaseModifiers(_ modifiers: CGEventFlags, _ io: PointerIO) {
        guard !modifiers.isEmpty else { return }
        io.sleep(ms: keyReleaseDelayMs)
        io.releaseKeys()
    }
}
