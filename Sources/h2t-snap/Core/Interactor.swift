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

    private static func applyModifiers(_ event: CGEvent?, ctrl: Bool, shift: Bool) {
        guard let event = event else { return }
        var flags = event.flags
        if ctrl { flags.insert(.maskControl) }
        if shift { flags.insert(.maskShift) }
        event.flags = flags
    }
}
