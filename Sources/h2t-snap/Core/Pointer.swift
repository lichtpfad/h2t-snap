import CoreGraphics
import Foundation

/// The window found under a screen point.
public struct ScreenHit: Equatable {
    public let id: CGWindowID
    public let pid: pid_t
    public let name: String
}

/// The window that real input is meant for.
public struct PointerTarget {
    public let windowID: CGWindowID
    public let pid: pid_t
    /// The window's frame in screen points.
    public let frame: CGRect
}

/// The real mouse and what is on the screen. Tests replace it.
public protocol PointerIO {
    func cursor() -> CGPoint
    func window(at point: CGPoint) -> ScreenHit?
    /// Posts one mouse event; false if the event could not be created.
    func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton,
              clickState: Int64, delta: CGPoint, modifiers: CGEventFlags) -> Bool
    func warp(_ point: CGPoint)
    func sleep(ms: Int)
    /// Posts one event with no modifier flags, so no key stays down after the command.
    func releaseKeys()
}

public struct SystemPointer: PointerIO {
    public init() {}

    public func cursor() -> CGPoint { Interactor.cursorPosition() }

    public func window(at point: CGPoint) -> ScreenHit? { WindowManager.windowAt(point) }

    public func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton,
                     clickState: Int64, delta: CGPoint, modifiers: CGEventFlags) -> Bool {
        guard let e = CGEvent(mouseEventSource: nil, mouseType: type,
                              mouseCursorPosition: point, mouseButton: button) else { return false }
        e.setIntegerValueField(.mouseEventClickState, value: clickState)
        // Apps that hide the cursor while a knob turns read these fields, not the position.
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y))
        e.flags = e.flags.union(modifiers)
        e.post(tap: .cghidEventTap)
        return true
    }

    public func warp(_ point: CGPoint) { CGWarpMouseCursorPosition(point) }

    public func sleep(ms: Int) { usleep(useconds_t(ms * 1000)) }

    public func releaseKeys() {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: cursor(), mouseButton: .left) else { return }
        // A new event starts with the keys held now, the modifiers included: clear them.
        event.flags = []
        event.post(tap: .cghidEventTap)
    }
}
