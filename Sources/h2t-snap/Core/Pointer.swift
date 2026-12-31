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
    /// Posts one key event that types `text`; false if the event could not be created.
    func postKey(_ text: [UniChar], down: Bool) -> Bool
}

public struct SystemPointer: PointerIO {
    /// Real input starts here, so this is where a stop by a signal starts to be handled.
    public init() { HeldInput.arm() }

    public func cursor() -> CGPoint { Interactor.cursorPosition() }

    public func window(at point: CGPoint) -> ScreenHit? { WindowManager.windowAt(point) }

    public func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton,
                     clickState: Int64, delta: CGPoint, modifiers: CGEventFlags) -> Bool {
        HeldInput.posting(type, button: button, modifiers: modifiers) { postMouse(type, at: point, button: button,
                                                                                    clickState: clickState, delta: delta,
                                                                                    modifiers: modifiers) }
    }

    private func postMouse(_ type: CGEventType, at point: CGPoint, button: CGMouseButton,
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
        HeldInput.releasingKeys { HeldInput.postNoKeys() }
    }

    public func postKey(_ text: [UniChar], down: Bool) -> Bool {
        HeldInput.postingKey(down: down) {
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { return false }
            e.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text)
            e.post(tap: .cghidEventTap)
            return true
        }
    }
}

/// What the command holds down now: mouse buttons, a typed key, modifier flags. Ctrl+C,
/// SIGTERM (an agent's timeout) and SIGHUP end the process without running `defer`, so a
/// signal handler lets these go before the exit. SIGKILL cannot be handled: after it a button
/// or key may stay down.
enum HeldInput {
    private static let lock = NSLock()
    private static var buttons: [CGMouseButton: CGEventType] = [:]
    private static var key = false
    private static var flags = false
    private static var stopping = false
    private static var sources: [DispatchSourceSignal] = []

    private static let armed: Void = {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .global())
            source.setEventHandler {
                letGo()
                exit(128 + sig)
            }
            source.resume()
            sources.append(source)
        }
    }()

    static func arm() { _ = armed }

    /// Posts a mouse event and notes what it holds down. After a stop nothing is posted.
    static func posting(_ type: CGEventType, button: CGMouseButton, modifiers: CGEventFlags,
                        _ send: () -> Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !stopping, send() else { return false }
        switch type {
        case .leftMouseDown: buttons[.left] = .leftMouseUp
        case .rightMouseDown: buttons[.right] = .rightMouseUp
        case .otherMouseDown: buttons[button] = .otherMouseUp
        case .leftMouseUp, .rightMouseUp, .otherMouseUp: buttons[button] = nil
        default: break
        }
        if !modifiers.isEmpty { flags = true }
        return true
    }

    static func postingKey(down: Bool, _ send: () -> Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !stopping, send() else { return false }
        key = down
        return true
    }

    static func releasingKeys(_ send: () -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard !stopping else { return }
        send()
        flags = false
    }

    /// Releases what is held and blocks every later event. Same order as a normal end:
    /// key, button, then the modifier flags after the app has handled the release.
    static func letGo() {
        lock.lock(); defer { lock.unlock() }
        stopping = true
        let at = Interactor.cursorPosition()
        if key, let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
            e.post(tap: .cghidEventTap)
        }
        for (button, up) in buttons {
            CGEvent(mouseEventSource: nil, mouseType: up, mouseCursorPosition: at, mouseButton: button)?
                .post(tap: .cghidEventTap)
        }
        if flags {
            usleep(useconds_t(Interactor.keyReleaseDelayMs * 1000))
            postNoKeys()
        }
        buttons = [:]; key = false; flags = false
    }

    static func postNoKeys() {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: Interactor.cursorPosition(), mouseButton: .left) else { return }
        // A new event starts with the keys held now, the modifiers included: clear them.
        event.flags = []
        event.post(tap: .cghidEventTap)
    }
}
