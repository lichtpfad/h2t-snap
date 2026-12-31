import XCTest
@testable import h2t_snap

final class RestorerTests: XCTestCase {

    private func window(_ id: UInt32, pid: pid_t, _ rect: CGRect) -> Restorer.ScreenWindow {
        return Restorer.ScreenWindow(windowID: id, pid: pid, name: "", bounds: rect)
    }

    func testFilterMatchesTitleOrOwner() {
        XCTAssertTrue(Restorer.matchesFilter(title: "show.toe", owner: "TouchDesigner", needle: "touch"))
        XCTAssertTrue(Restorer.matchesFilter(title: "Show.toe", owner: "TouchDesigner", needle: "show"))
        XCTAssertFalse(Restorer.matchesFilter(title: "show.toe", owner: "TouchDesigner", needle: "finder"))
    }

    func testFrontWindowIsTheFirstThatContainsThePoint() {
        let windows = [
            window(1, pid: 10, CGRect(x: 500, y: 500, width: 100, height: 100)),
            window(2, pid: 20, CGRect(x: 0, y: 0, width: 400, height: 400)),
            window(3, pid: 30, CGRect(x: 0, y: 0, width: 800, height: 800)),
        ]
        XCTAssertEqual(Restorer.frontWindow(at: CGPoint(x: 100, y: 100), in: windows)?.windowID, 2)
        XCTAssertEqual(Restorer.frontWindow(at: CGPoint(x: 450, y: 100), in: windows)?.windowID, 3)
        XCTAssertNil(Restorer.frontWindow(at: CGPoint(x: 900, y: 900), in: windows))
    }

    func testResultUsesTheSameJsonKeysAsWindows() throws {
        let result = RestoreResult(window: "a", wasMinimized: true, minimized: false, onTop: true)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as? [String: Any]
        XCTAssertEqual(Set(json?.keys.map { $0 } ?? []), ["window", "was_minimized", "minimized", "on_top"])
    }
}
