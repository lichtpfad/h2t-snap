import XCTest
@testable import h2t_snap

final class WindowManagerTests: XCTestCase {

    func testListReturnsWindows() throws {
        let windows = WindowManager.list()
        // GitHub's macOS runners have no desktop session, so no windows are listed there.
        try XCTSkipIf(windows.isEmpty && ProcessInfo.processInfo.environment["CI"] != nil,
                      "No windows on a CI runner")
        XCTAssertFalse(windows.isEmpty, "Expected at least one visible window")
    }

    func testListFilterByTitle() {
        let windows = WindowManager.list(filter: "Finder")
        XCTAssertNotNil(windows)
    }

    func testFindByTitleNotFound() {
        XCTAssertThrowsError(try WindowManager.find(title: "NONEXISTENT_WINDOW_12345")) { error in
            guard let snapError = error as? SnapError else {
                XCTFail("Expected SnapError"); return
            }
            XCTAssertEqual(snapError.exitCode, 1)
        }
    }

    func testFindByWindowIDNotFound() {
        XCTAssertThrowsError(try WindowManager.find(windowID: 999999999)) { error in
            guard let snapError = error as? SnapError else {
                XCTFail("Expected SnapError"); return
            }
            XCTAssertEqual(snapError.exitCode, 1)
        }
    }

    func testWindowInfoHasValidRect() {
        let windows = WindowManager.list()
        guard let win = windows.first else { return }
        XCTAssertEqual(win.rect.count, 4)
    }

    func testWindowInfoIndexIsSequential() {
        let windows = WindowManager.list()
        for (i, win) in windows.enumerated() {
            XCTAssertEqual(win.index, i)
        }
    }
}
