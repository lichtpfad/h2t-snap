import CoreGraphics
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

    func testAppLayersAreKept() {
        for layer in [0, 3, 8, 19] {
            XCTAssertTrue(WindowManager.isAppLayer(layer), "layer \(layer)")
        }
    }

    func testSystemLayersAreLeftOut() {
        // Dock 20, menu bar 24, menu bar items 25, cursor, desktop widgets below 0
        let cursor = Int(CGWindowLevelForKey(.cursorWindow))
        for layer in [20, 24, 25, cursor, -2147483601] {
            XCTAssertFalse(WindowManager.isAppLayer(layer), "layer \(layer)")
        }
    }

    func testFramesThatDifferByRoundingAreTheSame() {
        XCTAssertTrue(WindowManager.isSameFrame(CGRect(x: 10, y: 20, width: 300, height: 200),
                                                CGRect(x: 10.5, y: 19, width: 301, height: 200)))
        XCTAssertFalse(WindowManager.isSameFrame(CGRect(x: 10, y: 20, width: 300, height: 200),
                                                 CGRect(x: 12, y: 20, width: 300, height: 200)))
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

    func testTheDockAndNotificationsDoNotCoverThePoint() {
        // A shown notification put a transparent Notification Centre window over the whole
        // display, and every click there stopped with "covered by Notification Centre".
        XCTAssertTrue(WindowManager.isSeeThroughOverlay(bundleID: "com.apple.dock"))
        XCTAssertTrue(WindowManager.isSeeThroughOverlay(bundleID: "com.apple.notificationcenterui"))
        XCTAssertFalse(WindowManager.isSeeThroughOverlay(bundleID: "com.bitwig.BitwigStudio"))
        XCTAssertFalse(WindowManager.isSeeThroughOverlay(bundleID: nil))
    }
}
