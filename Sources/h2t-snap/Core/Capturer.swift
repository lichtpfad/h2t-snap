import AppKit
import CoreGraphics
import Foundation

public struct Capturer {
    public static let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("h2t-snap")

    /// One image pixel is one window point, on Retina too, so a position read from the image
    /// is the position to click (as on Windows). Retina detail is given up for that.
    static let windowImageOptions: CGWindowImageOption = [.boundsIgnoreFraming, .nominalResolution]

    /// Capture a specific window by CGWindowID.
    public static func captureWindow(windowID: CGWindowID) throws -> CGImage {
        guard let image = CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            windowID,
            windowImageOptions
        ) else {
            throw SnapError.captureFailed("CGWindowListCreateImage returned nil for window \(windowID)")
        }
        return image
    }

    /// Capture full screen (primary or by 1-based display index).
    public static func captureScreen(displayIndex: Int = 1) throws -> CGImage {
        let displays = availableDisplays()
        let idx = displayIndex - 1
        guard idx >= 0, idx < displays.count else {
            throw SnapError.captureFailed("display \(displayIndex) not found (have \(displays.count))")
        }
        let displayID = displays[idx]
        guard let image = CGDisplayCreateImage(displayID) else {
            throw SnapError.captureFailed("CGDisplayCreateImage returned nil for display \(displayIndex)")
        }
        return image
    }

    /// Save CGImage as PNG. Returns absolute path.
    public static func saveImage(_ image: CGImage, output: String? = nil) throws -> String {
        let path: URL
        if let output = output {
            path = URL(fileURLWithPath: output)
        } else {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
            let ts = formatter.string(from: Date())
            path = tempDir.appendingPathComponent("snap_\(ts).png")
        }

        let dir = path.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapError.captureFailed("PNG encoding failed")
        }
        try pngData.write(to: path)
        return path.path
    }

    private static func availableDisplays() -> [CGDirectDisplayID] {
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(UInt32(displayIDs.count), &displayIDs, &displayCount)
        return Array(displayIDs.prefix(Int(displayCount)))
    }
}
