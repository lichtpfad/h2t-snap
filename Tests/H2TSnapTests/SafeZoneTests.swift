import XCTest
@testable import h2t_snap

final class SafeZoneTests: XCTestCase {

    // MARK: - parseSafeZone

    func testParseSafeZoneValid() throws {
        let (x1, y1, x2, y2) = try parseSafeZone("0,50,800,600")
        XCTAssertEqual(x1, 0)
        XCTAssertEqual(y1, 50)
        XCTAssertEqual(x2, 800)
        XCTAssertEqual(y2, 600)
    }

    func testParseSafeZoneWithWhitespace() throws {
        let (x1, y1, x2, y2) = try parseSafeZone("0, 50, 800, 600")
        XCTAssertEqual(x1, 0)
        XCTAssertEqual(y1, 50)
        XCTAssertEqual(x2, 800)
        XCTAssertEqual(y2, 600)
    }

    func testParseSafeZoneTooFewParts() {
        XCTAssertThrowsError(try parseSafeZone("0,50,800")) { error in
            XCTAssertTrue(error is SnapError)
        }
    }

    func testParseSafeZoneNonNumeric() {
        XCTAssertThrowsError(try parseSafeZone("a,b,c,d")) { error in
            XCTAssertTrue(error is SnapError)
        }
    }

    func testParseSafeZoneEmpty() {
        XCTAssertThrowsError(try parseSafeZone("")) { error in
            XCTAssertTrue(error is SnapError)
        }
    }

    // MARK: - validateSafeZone

    func testValidateSafeZoneInsideZone() throws {
        XCTAssertNoThrow(try validateSafeZone("0,0,200,200", x: 100, y: 100))
    }

    func testValidateSafeZoneOnEdge() throws {
        XCTAssertNoThrow(try validateSafeZone("0,0,200,200", x: 0, y: 0))
        XCTAssertNoThrow(try validateSafeZone("0,0,200,200", x: 200, y: 200))
    }

    func testValidateSafeZoneOutsideX() {
        XCTAssertThrowsError(try validateSafeZone("0,0,200,200", x: 300, y: 100)) { error in
            XCTAssertTrue(error is SnapError)
        }
    }

    func testValidateSafeZoneOutsideY() {
        XCTAssertThrowsError(try validateSafeZone("0,0,200,200", x: 100, y: 300)) { error in
            XCTAssertTrue(error is SnapError)
        }
    }

    func testValidateSafeZoneNilPassthrough() throws {
        XCTAssertNoThrow(try validateSafeZone(nil, x: 9999, y: 9999))
    }
}
