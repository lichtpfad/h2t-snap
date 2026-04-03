import XCTest
@testable import h2t_snap

final class CleanupTests: XCTestCase {

    var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("h2t-snap-test-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testCleanOldDeletesExpiredFiles() throws {
        let oldFile = tempDir.appendingPathComponent("old_snap.png")
        try Data([0x89, 0x50]).write(to: oldFile)
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        try FileManager.default.setAttributes(
            [.modificationDate: twoHoursAgo], ofItemAtPath: oldFile.path
        )

        let deleted = Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30)
        XCTAssertEqual(deleted, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFile.path))
    }

    func testCleanOldKeepsRecentFiles() throws {
        let recentFile = tempDir.appendingPathComponent("recent_snap.png")
        try Data([0x89, 0x50]).write(to: recentFile)

        let deleted = Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30)
        XCTAssertEqual(deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: recentFile.path))
    }

    func testCleanOldIgnoresNonImageFiles() throws {
        let txtFile = tempDir.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: txtFile)
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        try FileManager.default.setAttributes(
            [.modificationDate: twoHoursAgo], ofItemAtPath: txtFile.path
        )

        let deleted = Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30)
        XCTAssertEqual(deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: txtFile.path))
    }

    func testCleanOldZeroTTLSkips() throws {
        let oldFile = tempDir.appendingPathComponent("snap.png")
        try Data([0x89]).write(to: oldFile)
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        try FileManager.default.setAttributes(
            [.modificationDate: twoHoursAgo], ofItemAtPath: oldFile.path
        )

        let deleted = Cleanup.cleanOld(directory: tempDir, ttlMinutes: 0)
        XCTAssertEqual(deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldFile.path))
    }
}
