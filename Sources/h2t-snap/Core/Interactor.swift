import CoreGraphics
import Foundation

public struct Interactor {

    public static func toScreenPoint(x: Int, y: Int, windowRect: [Int]) -> CGPoint {
        return CGPoint(x: windowRect[0] + x, y: windowRect[1] + y)
    }

    public static func click(at point: CGPoint, modifiers: CGEventFlags = []) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                           mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                         mouseCursorPosition: point, mouseButton: .left)
        applyModifiers(down, modifiers)
        applyModifiers(up, modifiers)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
        releaseModifiers(modifiers)
    }

    public static func doubleClick(at point: CGPoint, modifiers: CGEventFlags = []) {
        let down1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(down1, modifiers)
        down1?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(up1, modifiers)
        up1?.post(tap: .cghidEventTap)
        usleep(50_000)

        let down2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(down2, modifiers)
        down2?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(up2, modifiers)
        up2?.post(tap: .cghidEventTap)
        releaseModifiers(modifiers)
    }

    public static func rightClick(at point: CGPoint, modifiers: CGEventFlags = []) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown,
                           mouseCursorPosition: point, mouseButton: .right)
        let up = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp,
                         mouseCursorPosition: point, mouseButton: .right)
        applyModifiers(down, modifiers)
        applyModifiers(up, modifiers)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
        releaseModifiers(modifiers)
    }

    public static func middleClick(at point: CGPoint, modifiers: CGEventFlags = []) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                           mouseCursorPosition: point, mouseButton: .center)
        let up = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp,
                         mouseCursorPosition: point, mouseButton: .center)
        applyModifiers(down, modifiers)
        applyModifiers(up, modifiers)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
        releaseModifiers(modifiers)
    }

    public static func hover(at point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    public static func typeText(_ text: String, at point: CGPoint) {
        click(at: point)
        usleep(100_000)
        for char in text {
            let chars = Array(String(char).utf16)
            guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                  let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
            else { continue }
            keyDown.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: chars)
            keyDown.post(tap: .cghidEventTap)

            keyUp.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: chars)
            keyUp.post(tap: .cghidEventTap)

            usleep(20_000)
        }
    }

    /// Current cursor position in screen coordinates (top-left origin).
    public static func cursorPosition() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// Left drag from `from` to `to` (screen points). Moves the real cursor and puts it back.
    /// `inFront` is called before the press, during the hold and before every step; when it
    /// throws, the button is released and the error goes up.
    public static func drag(from: CGPoint, to: CGPoint, steps: Int, holdMs: Int,
                            modifiers: CGEventFlags = [],
                            inFront: () throws -> Void) throws {
        let log = ProcessInfo.processInfo.environment["H2T_SNAP_DRAG_LOG"] == "1"
        let cursor = cursorPosition()
        defer {
            usleep(50_000)
            CGWarpMouseCursorPosition(cursor)
        }
        hover(at: from)
        usleep(50_000)
        try inFront()

        func post(_ type: CGEventType, at point: CGPoint, dx: Double = 0, dy: Double = 0) {
            guard let e = CGEvent(mouseEventSource: nil, mouseType: type,
                                  mouseCursorPosition: point, mouseButton: .left) else { return }
            e.setIntegerValueField(.mouseEventClickState, value: 1)
            // Apps that hide the cursor while a knob turns read these fields, not the position.
            e.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
            e.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
            applyModifiers(e, modifiers)
            e.post(tap: .cghidEventTap)
        }

        post(.leftMouseDown, at: from)
        defer {
            post(.leftMouseUp, at: cursorPosition())
            releaseModifiers(modifiers)
        }
        var waited = 0
        while waited < holdMs {
            try inFront()
            let chunk = min(20, holdMs - waited)
            usleep(useconds_t(chunk * 1000))
            waited += chunk
        }
        var done = CGPoint.zero
        for i in 1...steps {
            try inFront()
            let next = CGPoint(x: ((to.x - from.x) * Double(i) / Double(steps)).rounded(),
                               y: ((to.y - from.y) * Double(i) / Double(steps)).rounded())
            let dx = next.x - done.x, dy = next.y - done.y
            // Step from the current position: some apps (Bitwig knobs on Windows) pull the
            // cursor back after every move, and absolute positions would then add up.
            let current = cursorPosition()
            post(.leftMouseDragged, at: CGPoint(x: current.x + dx, y: current.y + dy), dx: dx, dy: dy)
            done = next
            usleep(20_000)
            if log {
                let p = cursorPosition()
                print("step \(i): cursor \(Int(p.x)),\(Int(p.y))", to: &standardError)
            }
        }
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

    private static func applyModifiers(_ event: CGEvent?, _ modifiers: CGEventFlags) {
        guard let event = event else { return }
        event.flags = event.flags.union(modifiers)
    }

    /// macOS takes the flags of a posted event as the keys held down, until the next event.
    /// Post one plain event, so no modifier stays down after the command.
    private static func releaseModifiers(_ modifiers: CGEventFlags) {
        guard !modifiers.isEmpty,
              let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: cursorPosition(), mouseButton: .left)
        else { return }
        // A new event starts with the keys held now, the modifiers included: clear them.
        event.flags = []
        event.post(tap: .cghidEventTap)
    }
}
