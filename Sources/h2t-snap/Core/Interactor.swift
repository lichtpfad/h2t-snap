import CoreGraphics
import Foundation

public struct Interactor {

    public static func toScreenPoint(x: Int, y: Int, windowRect: [Int]) -> CGPoint {
        return CGPoint(x: windowRect[0] + x, y: windowRect[1] + y)
    }

    public static func click(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                           mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                         mouseCursorPosition: point, mouseButton: .left)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
    }

    public static func doubleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(down1, ctrl: ctrl, shift: shift)
        down1?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(up1, ctrl: ctrl, shift: shift)
        up1?.post(tap: .cghidEventTap)
        usleep(50_000)

        let down2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(down2, ctrl: ctrl, shift: shift)
        down2?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(up2, ctrl: ctrl, shift: shift)
        up2?.post(tap: .cghidEventTap)
    }

    public static func rightClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown,
                           mouseCursorPosition: point, mouseButton: .right)
        let up = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp,
                         mouseCursorPosition: point, mouseButton: .right)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
    }

    public static func middleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                           mouseCursorPosition: point, mouseButton: .center)
        let up = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp,
                         mouseCursorPosition: point, mouseButton: .center)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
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
                            ctrl: Bool = false, shift: Bool = false,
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
            applyModifiers(e, ctrl: ctrl, shift: shift)
            e.post(tap: .cghidEventTap)
        }

        post(.leftMouseDown, at: from)
        defer { post(.leftMouseUp, at: cursorPosition()) }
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

    private static func applyModifiers(_ event: CGEvent?, ctrl: Bool, shift: Bool) {
        guard let event = event else { return }
        var flags = event.flags
        if ctrl { flags.insert(.maskControl) }
        if shift { flags.insert(.maskShift) }
        event.flags = flags
    }
}
