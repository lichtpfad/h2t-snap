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
}
