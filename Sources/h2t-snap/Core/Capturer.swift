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
    /// A file that cannot be written is a capture failure (exit 2), not "window not found"
    /// (exit 1). Two captures in the same millisecond get two files: `snap_<time>_1.png`.
    public static func saveImage(_ image: CGImage, output: String? = nil, now: Date = Date()) throws -> String {
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapError.captureFailed("PNG encoding failed")
        }
        if let output = output {
            let path = URL(fileURLWithPath: output)
            try writing(path) {
                try FileManager.default.createDirectory(at: path.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try pngData.write(to: path)
            }
            return path.path
        }
        try writing(tempDir) {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
        let ts = formatter.string(from: now)
        for n in 0..<100 {
            let path = tempDir.appendingPathComponent(n == 0 ? "snap_\(ts).png" : "snap_\(ts)_\(n).png")
            do {
                try pngData.write(to: path, options: .withoutOverwriting)
                return path.path
            } catch CocoaError.fileWriteFileExists {
                continue
            } catch {
                throw SnapError.captureFailed("cannot write \(path.path): \(error.localizedDescription)")
            }
        }
        throw SnapError.captureFailed("cannot find a free file name for snap_\(ts).png")
    }

    private static func writing(_ path: URL, _ body: () throws -> Void) throws {
        do { try body() } catch {
            throw SnapError.captureFailed("cannot write \(path.path): \(error.localizedDescription)")
        }
    }

    private static func availableDisplays() -> [CGDirectDisplayID] {
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(UInt32(displayIDs.count), &displayIDs, &displayCount)
        return Array(displayIDs.prefix(Int(displayCount)))
    }
}
