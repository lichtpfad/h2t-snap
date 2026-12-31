import XCTest
@testable import h2t_snap

final class CaptureOptionsTests: XCTestCase {

    func testMonitorAndDisplayAreOneOption() throws {
        XCTAssertEqual(try CaptureCommand.parse(["--screen", "--monitor", "2"]).display, 2)
        XCTAssertEqual(try CaptureCommand.parse(["--screen", "--display", "2"]).display, 2)
        XCTAssertEqual(try CaptureCommand.parse(["--screen"]).display, 1)
    }
}
