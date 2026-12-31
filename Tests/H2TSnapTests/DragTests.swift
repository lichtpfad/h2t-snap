import ArgumentParser
import XCTest
@testable import h2t_snap

final class DragTests: XCTestCase {

    // MARK: - parsePoint

    func testParsePoint() {
        XCTAssertEqual(parsePoint("120,840")?.x, 120)
        XCTAssertEqual(parsePoint("120,840")?.y, 840)
        XCTAssertEqual(parsePoint(" -5, 7 ")?.x, -5)
        XCTAssertEqual(parsePoint(" -5, 7 ")?.y, 7)
    }

    func testParsePointRejectsBadValues() {
        for bad in ["", "120", "120,", ",840", "1,2,3", "a,b", "1.5,2"] {
            XCTAssertNil(parsePoint(bad), bad)
            XCTAssertNil(DragPoint(argument: bad), bad)
        }
    }

    // MARK: - arguments

    func testDefaultsAndStepsValidation() throws {
        let cmd = try DragCommand.parse(["--title", "X", "--from", "1,2", "--to", "3,4"])
        XCTAssertEqual(cmd.steps, 20)
        XCTAssertEqual(cmd.holdMs, 100)
        XCTAssertThrowsError(try DragCommand.parse(["--title", "X", "--from", "1,2", "--to", "3,4", "--steps", "0"]))
        XCTAssertThrowsError(try DragCommand.parse(["--title", "X", "--from", "1,2", "--to", "3,4", "--hold-ms", "0"]))
        XCTAssertThrowsError(try DragCommand.parse(["--title", "X", "--from", "1;2", "--to", "3,4"]))
    }

    // MARK: - safe zone on both points

    func testSafeZoneChecksBothPoints() throws {
        // run() checks the zone before it looks for the window, so a missing window does not matter.
        for (from, to) in [("500,10", "10,10"), ("10,10", "500,10")] {
            let cmd = try DragCommand.parse(["--title", "no-such-window-h2t", "--from", from, "--to", to,
                                             "--safe-zone", "0,0,100,100"])
            XCTAssertThrowsError(try cmd.run()) { error in
                XCTAssertEqual((error as? ExitCode)?.rawValue, 3, "\(from) -> \(to)")
            }
        }
    }

    // MARK: - --dry-run output

    func testDryRunJSON() throws {
        let win = WindowInfo(index: 0, windowID: 42, title: "", ownerName: "Bitwig Studio", rect: [0, 0, 800, 600])
        let json = dragDryRunJSON(from: DragPoint(argument: "120,840")!, to: DragPoint(argument: "510,600")!,
                                  steps: 20, window: win)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(Set(obj.keys), ["dry_run", "action", "from", "to", "steps", "window", "window_id"])
        XCTAssertEqual(obj["dry_run"] as? Bool, true)
        XCTAssertEqual(obj["action"] as? String, "drag")
        XCTAssertEqual(obj["from"] as? [String: Int], ["x": 120, "y": 840])
        XCTAssertEqual(obj["to"] as? [String: Int], ["x": 510, "y": 600])
        XCTAssertEqual(obj["steps"] as? Int, 20)
        XCTAssertEqual(obj["window"] as? String, "Bitwig Studio")
        XCTAssertEqual(obj["window_id"] as? Int, 42)
    }
}
