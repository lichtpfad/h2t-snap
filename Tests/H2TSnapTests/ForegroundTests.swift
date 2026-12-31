import ArgumentParser
import XCTest
@testable import h2t_snap

/// `--foreground` exists for the Windows clicks; macOS accepts it on the same four commands.
final class ForegroundTests: XCTestCase {

    private let base = ["--window-id", "1", "--x", "10", "--y", "20"]

    func testClickAcceptsForeground() throws {
        let c = try ClickCommand.parse(base + ["--foreground"])
        XCTAssertTrue(c.foreground.foreground)
        XCTAssertEqual(c.options.x, 10)
    }

    func testDClickAcceptsForeground() throws {
        XCTAssertTrue(try DClickCommand.parse(base + ["--foreground"]).foreground.foreground)
    }

    func testRClickAcceptsForeground() throws {
        XCTAssertTrue(try RClickCommand.parse(base + ["--foreground"]).foreground.foreground)
    }

    func testMClickAcceptsForeground() throws {
        XCTAssertTrue(try MClickCommand.parse(base + ["--foreground"]).foreground.foreground)
    }

    func testForegroundIsOffByDefault() throws {
        XCTAssertFalse(try ClickCommand.parse(base).foreground.foreground)
    }

    /// On Windows --alt and --cmd need --foreground; macOS never asks for it.
    func testAltAndCmdNeedNoForegroundOnMacOS() throws {
        for cmd in [ClickCommand.self, DClickCommand.self, RClickCommand.self, MClickCommand.self] as [ParsableCommand.Type] {
            XCTAssertNoThrow(try cmd.parseAsRoot(base + ["--alt", "--cmd"]), "\(cmd)")
        }
    }

    func testForegroundDoesNotChangeTheModifiers() throws {
        let with = try ClickCommand.parse(base + ["--alt", "--foreground"])
        let without = try ClickCommand.parse(base + ["--alt"])
        XCTAssertEqual(with.options.modifiers, without.options.modifiers)
    }
}
