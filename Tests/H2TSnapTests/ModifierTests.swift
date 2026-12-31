import ArgumentParser
import CoreGraphics
import XCTest
@testable import h2t_snap

final class ModifierTests: XCTestCase {

    func testModifierFlags() {
        XCTAssertEqual(Interactor.modifierFlags(ctrl: false, shift: false, alt: false, cmd: false), [])
        XCTAssertEqual(Interactor.modifierFlags(ctrl: false, shift: false, alt: true, cmd: false), .maskAlternate)
        XCTAssertEqual(Interactor.modifierFlags(ctrl: false, shift: false, alt: false, cmd: true), .maskCommand)
        XCTAssertEqual(Interactor.modifierFlags(ctrl: true, shift: true, alt: true, cmd: true),
                       [.maskControl, .maskShift, .maskAlternate, .maskCommand])
    }

    func testClickParsesAllModifiers() throws {
        let cmd = try ClickCommand.parse(["--title", "X", "--x", "1", "--y", "2", "--alt", "--cmd"])
        XCTAssertEqual(cmd.options.modifiers, [.maskAlternate, .maskCommand])
        let plain = try ClickCommand.parse(["--title", "X", "--x", "1", "--y", "2"])
        XCTAssertEqual(plain.options.modifiers, [])
    }

    func testOtherClicksTakeTheNewFlags() throws {
        for args in [["--alt"], ["--cmd"]] {
            let base = ["--title", "X", "--x", "1", "--y", "2"] + args
            XCTAssertNoThrow(try DClickCommand.parse(base))
            XCTAssertNoThrow(try RClickCommand.parse(base))
            XCTAssertNoThrow(try MClickCommand.parse(base))
        }
    }

    func testDragParsesAllModifiers() throws {
        let cmd = try DragCommand.parse(["--title", "X", "--from", "1,2", "--to", "3,4",
                                         "--ctrl", "--shift", "--alt", "--cmd"])
        XCTAssertTrue(cmd.ctrl && cmd.shift && cmd.alt && cmd.cmd)
    }
}
