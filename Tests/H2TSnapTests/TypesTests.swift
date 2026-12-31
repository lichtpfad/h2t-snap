import XCTest
@testable import h2t_snap

final class TypesTests: XCTestCase {

    // MARK: - WindowInfo JSON

    func testWindowInfoEncoding() throws {
        let win = WindowInfo(index: 0, windowID: 12345, title: "TouchDesigner", ownerName: "TouchDesigner", rect: [0, 0, 1920, 1080])
        let data = try JSONEncoder().encode(win)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(json["window_id"] as? UInt32, 12345)
        XCTAssertEqual(json["title"] as? String, "TouchDesigner")
        XCTAssertEqual(json["owner"] as? String, "TouchDesigner")
        XCTAssertEqual(json["rect"] as? [Int], [0, 0, 1920, 1080])
    }

    // MARK: - CaptureResult JSON

    func testCaptureResultEncoding() throws {
        let result = CaptureResult(path: "/tmp/snap.png", width: 1920, height: 1080, window: "Finder", timestamp: "2026-03-30T14:00:00")
        let data = try JSONEncoder().encode(result)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(json["path"] as? String, "/tmp/snap.png")
        XCTAssertEqual(json["width"] as? Int, 1920)
        XCTAssertEqual(json["window"] as? String, "Finder")
    }

    // MARK: - SnapError exit codes

    func testErrorExitCodes() {
        XCTAssertEqual(SnapError.windowNotFound("x").exitCode, 1)
        XCTAssertEqual(SnapError.captureFailed("x").exitCode, 2)
        XCTAssertEqual(SnapError.interactFailed("x").exitCode, 3)
        XCTAssertEqual(SnapError.multipleWindowsMatched("x", []).exitCode, 4)
        XCTAssertEqual(SnapError.permissionDenied("x").exitCode, 5)
    }

    // MARK: - SnapError descriptions

    func testErrorDescriptions() {
        let e1 = SnapError.windowNotFound("Houdini")
        XCTAssertTrue(e1.description.contains("Houdini"))

        let wins = [WindowInfo(index: 0, windowID: 1, title: "A", ownerName: "App", rect: [0,0,100,100])]
        let e2 = SnapError.multipleWindowsMatched("App", wins)
        XCTAssertTrue(e2.description.contains("multiple"))
        XCTAssertTrue(e2.description.contains("window_id=1"))
    }

    // MARK: - Titles from other programs on stderr (#52, M11)

    func testControlCharactersInTitlesAreShownNotSent() {
        let win = WindowInfo(index: 0, windowID: 1, title: "a\u{1B}[31mred\u{7}\nb", ownerName: "x\u{202E}y", rect: [0, 0, 1, 1])
        let text = SnapError.multipleWindowsMatched("t\u{1B}", [win]).description
        XCTAssertFalse(text.unicodeScalars.contains { $0.value == 0x1B || $0.value == 0x07 || $0.value == 0x202E })
        XCTAssertTrue(text.contains("a\\u{1B}[31mred\\u{7}\\u{A}b"), text)
        XCTAssertTrue(text.contains("x\\u{202E}y"), text)
    }

    func testOrdinaryTitlesStayAsTheyAre() {
        XCTAssertEqual(SnapError.printable("Bitwig Studio — Проект ✓"), "Bitwig Studio — Проект ✓")
    }
}
