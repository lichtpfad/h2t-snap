import ApplicationServices
import CoreGraphics
import Foundation

/// The window found under a screen point.
public struct ScreenHit: Equatable {
    public let id: CGWindowID
    public let pid: pid_t
    public let name: String
}

/// Where the keys go: the app, and its focused window if Accessibility tells it.
public struct FocusedWindow: Equatable {
    public let pid: pid_t
    /// The focused window's frame in screen points; nil if the app does not tell.
    public let frame: CGRect?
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
    /// Notes where a stop by a signal puts things: the cursor back home, a held button
    /// released at the last place over the target's app. Nil clears.
    func noteForStop(home: CGPoint?, safePlace: CGPoint?)
    /// The app that gets the keys now and its focused window; nil if not even the app is known.
    func focusedWindow() -> FocusedWindow?
    /// The front window on the layer of `windowID`.
    func frontWindow(onLayerOf windowID: CGWindowID) -> CGWindowID?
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

    public func noteForStop(home: CGPoint?, safePlace: CGPoint?) {
        HeldInput.note(home: home, safePlace: safePlace)
    }

    public func focusedWindow() -> FocusedWindow? {
        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        // The app first, then its focused window asked of the app itself: Bitwig answers that,
        // but not the system-wide question for the focused app.
        guard let pid = WindowManager.frontmostAppPID() else { return nil }
        let appRef = AXUIElementCreateApplication(pid)
        var origin = CGPoint.zero, size = CGSize.zero
        guard let windowRef = attribute(appRef, kAXFocusedWindowAttribute),
              let positionRef = attribute(windowRef as! AXUIElement, kAXPositionAttribute),
              let sizeRef = attribute(windowRef as! AXUIElement, kAXSizeAttribute),
              AXValueGetValue(positionRef as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else {
            return FocusedWindow(pid: pid, frame: nil)
        }
        return FocusedWindow(pid: pid, frame: CGRect(origin: origin, size: size))
    }

    public func frontWindow(onLayerOf windowID: CGWindowID) -> CGWindowID? {
        WindowManager.frontWindowID(onLayerOf: windowID)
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
    private static var home: CGPoint?
    private static var safePlace: CGPoint?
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

    /// Takes the lock. After a stop the caller waits here until the handler ends the process:
    /// it must neither post again nor end the process itself with another exit code.
    private static func enter() {
        lock.lock()
        if stopping {
            lock.unlock()
            while true { sleep(60) }
        }
    }

    static func note(home: CGPoint?, safePlace: CGPoint?) {
        enter(); defer { lock.unlock() }
        self.home = home
        self.safePlace = safePlace
    }

    /// Posts a mouse event and notes what it holds down. After a stop nothing is posted.
    static func posting(_ type: CGEventType, button: CGMouseButton, modifiers: CGEventFlags,
                        _ send: () -> Bool) -> Bool {
        enter(); defer { lock.unlock() }
        guard send() else { return false }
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
        enter(); defer { lock.unlock() }
        guard send() else { return false }
        key = down
        return true
    }

    static func releasingKeys(_ send: () -> Void) {
        enter(); defer { lock.unlock() }
        send()
        flags = false
    }

    /// Releases what is held and blocks every later event. Same order as a normal end:
    /// key, button, then the modifier flags after the app has handled the release. A held
    /// left button first goes back to the last place over the target's app, as a stopped drag
    /// does: a release over another app could drop something into it.
    static func letGo() {
        lock.lock(); defer { lock.unlock() }
        stopping = true
        if key, let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
            e.post(tap: .cghidEventTap)
        }
        if buttons[.left] != nil, let place = safePlace {
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: place,
                    mouseButton: .left)?.post(tap: .cghidEventTap)
            usleep(20_000)
        }
        let at = Interactor.cursorPosition()
        for (button, up) in buttons {
            CGEvent(mouseEventSource: nil, mouseType: up, mouseCursorPosition: at, mouseButton: button)?
                .post(tap: .cghidEventTap)
        }
        if flags {
            usleep(useconds_t(Interactor.keyReleaseDelayMs * 1000))
            postNoKeys()
        }
        if let home = home {
            usleep(50_000)
            CGWarpMouseCursorPosition(home)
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
