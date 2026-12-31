import CoreGraphics
import XCTest
@testable import h2t_snap

final class CapturerTests: XCTestCase {

    /// The image of a window is taken in points, so its size is the window size in points
    /// and an image pixel is a click point. `.bestResolution` would double it on Retina (#23).
    func testWindowImageIsInPoints() {
        XCTAssertTrue(Capturer.windowImageOptions.contains(.nominalResolution))
        XCTAssertFalse(Capturer.windowImageOptions.contains(.bestResolution))
        XCTAssertTrue(Capturer.windowImageOptions.contains(.boundsIgnoreFraming))
    }

    // MARK: - #57

    private func tinyImage() -> CGImage {
        let ctx = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    func testTwoCapturesInTheSameMillisecondGetTwoFiles() throws {
        // M21: the second one overwrote the first.
        let now = Date(timeIntervalSince1970: 1_000_000_000.123)
        let first = try Capturer.saveImage(tinyImage(), now: now)
        let second = try Capturer.saveImage(tinyImage(), now: now)
        defer { for p in [first, second] { try? FileManager.default.removeItem(atPath: p) } }
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(second.hasSuffix("_1.png"), second)
        XCTAssertTrue((second as NSString).lastPathComponent.hasPrefix("snap_"))
    }

    func testAFileThatCannotBeWrittenIsACaptureFailure() {
        // M8: it gave exit 1, the code of "window not found".
        XCTAssertThrowsError(try Capturer.saveImage(tinyImage(), output: "/System/h2t-snap-test.png")) { error in
            XCTAssertEqual((error as? SnapError)?.exitCode, 2)
        }
    }
}
