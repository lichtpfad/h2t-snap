import ArgumentParser
import XCTest
@testable import h2t_snap

/// Wrong arguments and arguments that would have no effect are refused (#53).
final class ArgumentTests: XCTestCase {

    private let base = ["--window-id", "1", "--x", "10", "--y", "20"]

    func testSafeZoneWithAPartThatIsNotANumberIsRefused() {
        // M5: used to be read as 0,0,800,600.
        XCTAssertThrowsError(try parseSafeZone("0,0,x,800,600"))
        XCTAssertThrowsError(try parseSafeZone("0,0,800,"))
        XCTAssertThrowsError(try parseSafeZone("0,,800,600"))
    }

    func testTypeAndHoverRefuseKeys() {
        // M6: the keys were accepted and ignored.
        for key in ["--ctrl", "--shift", "--alt", "--cmd"] {
            XCTAssertThrowsError(try TypeCommand.parseAsRoot(base + ["--text", "s", key]), key)
            XCTAssertThrowsError(try HoverCommand.parseAsRoot(base + [key]), key)
        }
        XCTAssertNoThrow(try TypeCommand.parseAsRoot(base + ["--text", "s"]))
        XCTAssertNoThrow(try HoverCommand.parseAsRoot(base))
    }

    func testClicksStillAcceptKeys() {
        XCTAssertNoThrow(try ClickCommand.parseAsRoot(base + ["--ctrl", "--shift", "--alt", "--cmd"]))
    }

    func testHugeCoordinatesAreRefused() {
        // M12: 9223372036854775807 overflowed and crashed.
        let huge = "9223372036854775807"
        XCTAssertThrowsError(try ClickCommand.parseAsRoot(["--window-id", "1", "--x", huge, "--y", "1"]))
        XCTAssertThrowsError(try ClickCommand.parseAsRoot(["--window-id", "1", "--x", "1", "--y", "-\(coordinateLimit + 1)"]))
        XCTAssertNoThrow(try ClickCommand.parseAsRoot(["--window-id", "1", "--x", "\(coordinateLimit)", "--y", "1"]))
        XCTAssertNil(parsePoint("\(huge),1"))
        // abs(Int.min) would trap: the smallest Int must be refused, not crash.
        XCTAssertFalse(isAcceptedCoordinate(Int.min))
        XCTAssertNil(parsePoint("\(Int.min),1"))
        XCTAssertNotNil(parsePoint("\(coordinateLimit),-\(coordinateLimit)"))
    }

    func testScreenWithAWindowIsRefused() {
        // M17: the window was ignored and the whole screen captured.
        XCTAssertThrowsError(try CaptureCommand.parseAsRoot(["--screen", "--window-id", "1"]))
        XCTAssertThrowsError(try CaptureCommand.parseAsRoot(["--screen", "--title", "x"]))
        XCTAssertNoThrow(try CaptureCommand.parseAsRoot(["--screen"]))
        XCTAssertNoThrow(try CaptureCommand.parseAsRoot(["--window-id", "1"]))
    }

    func testACommandWithoutAWindowIsAUsageError() {
        // Exit 64 on macOS, the usage code; Windows gives its usage code 2.
        XCTAssertThrowsError(try ClickCommand.parseAsRoot(["--x", "1", "--y", "1"]))
        XCTAssertThrowsError(try TypeCommand.parseAsRoot(["--x", "1", "--y", "1", "--text", "a"]))
        XCTAssertThrowsError(try DragCommand.parseAsRoot(["--from", "1,1", "--to", "2,2"]))
        XCTAssertThrowsError(try CaptureCommand.parseAsRoot([]))
        XCTAssertThrowsError(try RestoreCommand.parseAsRoot([]))
    }
}
