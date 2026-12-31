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
        let oldFile = tempDir.appendingPathComponent("snap_20261231_100000_000.png")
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
        let recentFile = tempDir.appendingPathComponent("snap_20261231_110000_000.png")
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
        let oldFile = tempDir.appendingPathComponent("snap_20261231_120000_000.png")
        try Data([0x89]).write(to: oldFile)
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        try FileManager.default.setAttributes(
            [.modificationDate: twoHoursAgo], ofItemAtPath: oldFile.path
        )

        let deleted = Cleanup.cleanOld(directory: tempDir, ttlMinutes: 0)
        XCTAssertEqual(deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldFile.path))
    }

    // MARK: - Only own files (#50, M7)

    private func old(_ url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-7200)],
                                              ofItemAtPath: url.path)
    }

    func testCleanOldKeepsImagesThatAreNotOwnScreenshots() throws {
        let photo = tempDir.appendingPathComponent("user-photo.png")
        let jpeg = tempDir.appendingPathComponent("snap_x.jpg")
        for f in [photo, jpeg] { try Data([0x89]).write(to: f); try old(f) }
        XCTAssertEqual(Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: photo.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: jpeg.path))
    }

    func testCleanOldKeepsAFolderNamedLikeAScreenshot() throws {
        let folder = tempDir.appendingPathComponent("snap_folder.png")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let inside = folder.appendingPathComponent("inside.txt")
        try Data("x".utf8).write(to: inside)
        try old(folder)
        XCTAssertEqual(Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: inside.path))
    }

    func testCleanOldKeepsALinkNamedLikeAScreenshot() throws {
        let elsewhere = tempDir.appendingPathComponent("precious.png")
        try Data([0x89]).write(to: elsewhere)
        try old(elsewhere)
        let link = tempDir.appendingPathComponent("snap_link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: elsewhere)
        XCTAssertEqual(Cleanup.cleanOld(directory: tempDir, ttlMinutes: 30), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: elsewhere.path))
    }
}
