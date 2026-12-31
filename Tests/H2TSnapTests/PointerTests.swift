import CoreGraphics
import XCTest
@testable import h2t_snap

/// A screen and a mouse for the tests. Mouse events move the cursor, as on a real Mac.
final class FakePointer: PointerIO {
    var position: CGPoint
    var windowAt: (CGPoint) -> ScreenHit?
    /// Called after every posted event, with the events so far: lets a test change the screen.
    var afterPost: (FakePointer) -> Void = { _ in }
    var failRelease = false
    var failMove = false
    private(set) var events: [(type: CGEventType, at: CGPoint)] = []
    /// Releases, pauses and key releases in the order they happened.
    private(set) var log: [String] = []

    init(at position: CGPoint, windowAt: @escaping (CGPoint) -> ScreenHit?) {
        self.position = position
        self.windowAt = windowAt
    }

    func cursor() -> CGPoint { position }
    func window(at point: CGPoint) -> ScreenHit? { windowAt(point) }
    func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton,
              clickState: Int64, delta: CGPoint, modifiers: CGEventFlags) -> Bool {
        if failRelease && type == .leftMouseUp { return false }
        if failMove && type == .leftMouseDragged { return false }
        position = point
        events.append((type, point))
        if [.leftMouseUp, .rightMouseUp, .otherMouseUp].contains(type) { log.append("button up") }
        afterPost(self)
        return true
    }
    func warp(_ point: CGPoint) { position = point }
    private(set) var safePlace: CGPoint?
    private(set) var home: CGPoint?
    func noteForStop(home: CGPoint?, safePlace: CGPoint?) { self.home = home; self.safePlace = safePlace }
    func sleep(ms: Int) { log.append("sleep \(ms)") }
    func releaseKeys() { log.append("keys up") }
    private(set) var typed = ""
    var failKey = false
    /// The focused window; called before every character, so a test can move the focus.
    var focus: (FakePointer) -> FocusedWindow? = { _ in nil }
    func postKey(_ text: [UniChar], down: Bool) -> Bool {
        if failKey { return false }
        if down { typed += String(utf16CodeUnits: text, count: text.count) }
        return true
    }
    func focusedWindow() -> FocusedWindow? { focus(self) }
    /// The front window of the target's layer; the target (10) unless a test says otherwise.
    var front: (FakePointer) -> CGWindowID? = { _ in 10 }
    func frontWindow(onLayerOf windowID: CGWindowID) -> CGWindowID? { front(self) }

    func count(_ type: CGEventType) -> Int { events.filter { $0.type == type }.count }
    var presses: Int { events.filter { [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains($0.type) }.count }
    var release: CGPoint? { events.last(where: { $0.type == .leftMouseUp })?.at }
}

final class PointerTests: XCTestCase {

    let target = PointerTarget(windowID: 10, pid: 100, frame: CGRect(x: 0, y: 0, width: 400, height: 300))
    let targetHit = ScreenHit(id: 10, pid: 100, name: "Bitwig Studio")
    let otherApp = ScreenHit(id: 20, pid: 200, name: "Finder")
    let dragImage = ScreenHit(id: 11, pid: 100, name: "Bitwig Studio")

    /// The target fills its frame; nothing outside it.
    func screen() -> (CGPoint) -> ScreenHit? {
        { [target, targetHit] p in target.frame.contains(p) ? targetHit : nil }
    }

    private func message(_ error: Error) -> String {
        guard case .interactFailed(let m) = error as? SnapError else { return "\(error)" }
        return m
    }

    private func drag(_ fake: FakePointer, from: CGPoint = CGPoint(x: 50, y: 50),
                      to: CGPoint = CGPoint(x: 250, y: 150), steps: Int = 10) throws {
        try Interactor.drag(from: from, to: to, steps: steps, holdMs: 40,
                            target: target, io: fake, inFront: {})
    }

    // MARK: - Clicks: defect 1

    func testClickIsNotSentWhenAWindowCoversThePoint() {
        let fake = FakePointer(at: .zero) { [otherApp] _ in otherApp }
        for press in [Interactor.click, Interactor.doubleClick, Interactor.rightClick, Interactor.middleClick] {
            XCTAssertThrowsError(try press(CGPoint(x: 50, y: 50), [], target, fake)) { error in
                XCTAssertTrue(message(error).contains("covered by Finder"), message(error))
            }
        }
        XCTAssertTrue(fake.events.isEmpty)
    }

    func testTypeIsNotSentWhenAWindowCoversThePoint() {
        let fake = FakePointer(at: .zero) { [otherApp] _ in otherApp }
        // The click comes first, so a stop there also means no key was typed.
        XCTAssertThrowsError(try Interactor.typeText("hello", at: CGPoint(x: 50, y: 50), target: target, io: fake)) {
            XCTAssertTrue(message($0).contains("covered by Finder"), message($0))
        }
        XCTAssertTrue(fake.events.isEmpty)
    }

    func testSecondPressOfADoubleClickIsCheckedToo() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        // The first click opens a popup of another app over the point.
        fake.afterPost = { [otherApp] f in
            if f.count(.leftMouseUp) == 1 { f.windowAt = { _ in otherApp } }
        }
        XCTAssertThrowsError(try Interactor.doubleClick(at: CGPoint(x: 50, y: 50), target: target, io: fake))
        XCTAssertEqual(fake.presses, 1)
        XCTAssertEqual(fake.count(.leftMouseUp), 1)
    }

    func testClickOnTheTargetIsSent() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        try Interactor.doubleClick(at: CGPoint(x: 50, y: 50), target: target, io: fake)
        XCTAssertEqual(fake.presses, 2)
        XCTAssertEqual(fake.count(.leftMouseUp), 2)
    }

    // MARK: - Drag: defects 1, 2, 3

    func testDragIsNotPressedWhenTheMouseMovedBeforeThePress() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.afterPost = { f in
            if f.events.last?.type == .mouseMoved { f.position = CGPoint(x: 120, y: 90) }
        }
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("mouse was moved")) }
        XCTAssertEqual(fake.presses, 0)
    }

    func testDragIsNotPressedWhenAWindowCoversTheStartAfterTheCheck() {
        let fake = FakePointer(at: .zero) { [otherApp] _ in otherApp }
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("another window")) }
        XCTAssertEqual(fake.presses, 0)
    }

    func testDragStopsWhenTheUserMovesTheMouseOutOfTheWindow() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.afterPost = { f in
            if f.count(.leftMouseDragged) == 3 && f.events.last?.type == .leftMouseDragged {
                f.position = CGPoint(x: 395, y: 295)  // the user pulls the mouse to the corner
            }
        }
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("left the window")) }
        XCTAssertNotNil(fake.release)
        XCTAssertTrue(target.frame.contains(fake.release ?? .zero), "released outside: \(String(describing: fake.release))")
    }

    func testDragIsReleasedInASafePlaceWhenAnotherAppCoversTheEnd() {
        let cover = CGRect(x: 200, y: 100, width: 100, height: 100)
        let fake = FakePointer(at: .zero) { [target, targetHit, otherApp] p in
            cover.contains(p) ? otherApp : (target.frame.contains(p) ? targetHit : nil)
        }
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("another app")) }
        let release = fake.release ?? .zero
        XCTAssertFalse(cover.contains(release), "released over the other app at \(release)")
        XCTAssertTrue(target.frame.contains(release))
    }

    func testDragImageOfTheSameAppDoesNotStopTheDrag() throws {
        let image = CGRect(x: 240, y: 140, width: 30, height: 30)
        let fake = FakePointer(at: .zero) { [target, targetHit, dragImage] p in
            image.contains(p) ? dragImage : (target.frame.contains(p) ? targetHit : nil)
        }
        try drag(fake)
        XCTAssertEqual(fake.release, CGPoint(x: 250, y: 150))
    }

    func testDragPutsTheCursorBack() throws {
        let fake = FakePointer(at: CGPoint(x: 7, y: 8), windowAt: screen())
        try drag(fake)
        XCTAssertEqual(fake.position, CGPoint(x: 7, y: 8))
    }

    // MARK: - Keys stay down until the app has handled the release (#41)

    func testDragLetsTheKeysGoOnlyAfterAPauseAfterTheRelease() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        try Interactor.drag(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 250, y: 150), steps: 10, holdMs: 40,
                            modifiers: .maskAlternate, target: target, io: fake, inFront: {})
        let up = try XCTUnwrap(fake.log.lastIndex(of: "button up"))
        XCTAssertEqual(Array(fake.log[up...].prefix(3)), ["button up", "sleep \(Interactor.keyReleaseDelayMs)", "keys up"])
        XCTAssertGreaterThanOrEqual(Interactor.keyReleaseDelayMs, 50)
    }

    func testClickLetsTheKeysGoOnlyAfterAPauseAfterTheRelease() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        try Interactor.click(at: CGPoint(x: 50, y: 50), modifiers: .maskCommand, target: target, io: fake)
        let up = try XCTUnwrap(fake.log.lastIndex(of: "button up"))
        XCTAssertEqual(Array(fake.log[up...].prefix(3)), ["button up", "sleep \(Interactor.keyReleaseDelayMs)", "keys up"])
    }

    func testDragThatStopsBeforeThePressLetsTheKeysGo() {
        // #49 (M15): the first move carries the modifiers; a stop before the press must clear them.
        let fake = FakePointer(at: .zero, windowAt: screen())
        struct NotInFront: Error {}
        XCTAssertThrowsError(try Interactor.drag(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 250, y: 150),
                                                 steps: 10, holdMs: 40, modifiers: .maskAlternate,
                                                 target: target, io: fake, inFront: { throw NotInFront() }))
        XCTAssertEqual(fake.presses, 0)
        XCTAssertEqual(fake.log.last(where: { $0 == "keys up" }), "keys up")
    }

    func testDragNotesTheLastSafePlaceForAStopBySignal() throws {
        // A signal ends the process without defer; the handler releases at the noted place.
        let fake = FakePointer(at: CGPoint(x: 7, y: 8), windowAt: screen())
        var noted: [CGPoint] = []
        fake.afterPost = { f in if f.count(.leftMouseDragged) == 5, let p = f.safePlace { noted.append(p) } }
        try drag(fake)
        let place = try XCTUnwrap(noted.first)
        XCTAssertTrue(target.frame.contains(place))
        XCTAssertNil(fake.safePlace, "cleared after the drag")
        XCTAssertNil(fake.home)
    }

    func testTypeSendsItsKeysThroughThePointer() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = { [target] _ in FocusedWindow(pid: target.pid, frame: target.frame) }
        try Interactor.typeText("hé✓", at: CGPoint(x: 50, y: 50), target: target, io: fake)
        XCTAssertEqual(fake.typed, "hé✓")
    }

    // MARK: - type stops when the focus moves (#48)

    /// The target has the focus until `after` characters are typed, then `then` has it.
    private func focusMoves(after: Int, to then: FocusedWindow) -> (FakePointer) -> FocusedWindow? {
        { [target] fake in fake.typed.count < after ? FocusedWindow(pid: target.pid, frame: target.frame) : then }
    }

    func testTypeStopsWhenAnotherAppTakesTheFocus() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = focusMoves(after: 3, to: FocusedWindow(pid: 200, frame: CGRect(x: 500, y: 0, width: 300, height: 200)))
        XCTAssertThrowsError(try Interactor.typeText("abcdefgh", at: CGPoint(x: 50, y: 50), target: target, io: fake)) {
            XCTAssertTrue(message($0).contains("another app has the focus after 3 of 8"), message($0))
        }
        XCTAssertEqual(fake.typed, "abc")
    }

    func testTypeStopsWhenAnotherWindowOfTheSameAppTakesTheFocus() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = focusMoves(after: 2, to: FocusedWindow(pid: target.pid, frame: CGRect(x: 420, y: 0, width: 400, height: 300)))
        XCTAssertThrowsError(try Interactor.typeText("abcdefgh", at: CGPoint(x: 50, y: 50), target: target, io: fake))
        XCTAssertEqual(fake.typed, "ab")
    }

    func testTypeStopsWhenTheFocusIsUnknown() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        XCTAssertThrowsError(try Interactor.typeText("ab", at: CGPoint(x: 50, y: 50), target: target, io: fake)) {
            XCTAssertTrue(message($0).contains("app with the focus is unknown"), message($0))
        }
        XCTAssertEqual(fake.typed, "")
    }

    func testTypeReportsAKeyThatWasNotSent() {
        // M9: a key event that was not created used to be skipped with exit 0.
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = { [target] _ in FocusedWindow(pid: target.pid, frame: target.frame) }
        fake.failKey = true
        XCTAssertThrowsError(try Interactor.typeText("ab", at: CGPoint(x: 50, y: 50), target: target, io: fake)) {
            XCTAssertTrue(message($0).contains("key event was not created"), message($0))
        }
    }

    func testTypeStopsWhenAWindowWithTheSameFrameComesToTheFront() {
        // Two maximized windows of one app share a frame: the id of the front window decides.
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = { [target] _ in FocusedWindow(pid: target.pid, frame: target.frame) }
        fake.front = { f in f.typed.count < 4 ? 10 : 12 }
        XCTAssertThrowsError(try Interactor.typeText("abcdefgh", at: CGPoint(x: 50, y: 50), target: target, io: fake)) {
            XCTAssertTrue(message($0).contains("another window is in front after 4 of 8"), message($0))
        }
        XCTAssertEqual(fake.typed, "abcd")
    }

    func testTypeWorksWhenTheAppDoesNotTellItsFocusedWindow() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.focus = { [target] _ in FocusedWindow(pid: target.pid, frame: nil) }
        try Interactor.typeText("abc", at: CGPoint(x: 50, y: 50), target: target, io: fake)
        XCTAssertEqual(fake.typed, "abc")
    }

    // MARK: - #57

    func testDragStopsWhenAMoveEventWasNotCreated() {
        // M20: a move that was not created was ignored, and the drag went on.
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.failMove = true
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("move event was not created"), message($0)) }
        XCTAssertEqual(fake.count(.leftMouseUp), 1)
    }

    func testDragSaysSoWhenNoSafePlaceIsLeft() {
        // Another app covers everything after the press: the release goes to the start point,
        // and the error says that it was over another app.
        let fake = FakePointer(at: .zero, windowAt: screen())
        var pressed = false
        fake.windowAt = { [targetHit, otherApp] _ in pressed ? otherApp : targetHit }
        fake.afterPost = { f in if f.count(.leftMouseDown) > 0 { pressed = true } }
        XCTAssertThrowsError(try drag(fake)) {
            XCTAssertTrue(message($0).contains("released at the start point over Finder"), message($0))
        }
        XCTAssertEqual(fake.release, CGPoint(x: 50, y: 50))
    }

    func testNoKeyEventWithoutModifiers() throws {
        let fake = FakePointer(at: .zero, windowAt: screen())
        try Interactor.click(at: CGPoint(x: 50, y: 50), target: target, io: fake)
        XCTAssertFalse(fake.log.contains("keys up"))
    }

    // MARK: - Defect 4

    func testDragReportsAReleaseThatWasNotSent() {
        let fake = FakePointer(at: .zero, windowAt: screen())
        fake.failRelease = true
        XCTAssertThrowsError(try drag(fake)) { XCTAssertTrue(message($0).contains("release event")) }
    }
}
