import ArgumentParser
import CoreGraphics
import Foundation

struct CaptureCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "capture", abstract: "Capture a window or screen screenshot"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Flag(name: .long, help: "Capture full screen")
    var screen = false

    // --monitor as on Windows; --display is the older macOS name, kept for existing callers.
    @Option(name: [.customLong("monitor"), .customLong("display")], help: "Screen index (1-based)")
    var display: Int = 1

    @Option(name: [.short, .long], help: "Output file path")
    var output: String?

    @Flag(name: .long, help: "JSON output")
    var json = false

    @Option(name: .long, help: "TTL in minutes (0=off)")
    var ttl: Int = 30

    func validate() throws {
        // A window and --screen together used to capture the whole screen: more than was asked.
        if screen && (windowId != nil || title != nil) {
            throw ValidationError("--screen captures the whole screen: give it without --window-id and --title")
        }
        if !screen { try requireWindow(windowId: windowId, title: title) }
    }

    func run() async throws {
        do {
            try Permissions.requireScreenRecording()
        } catch let e as SnapError {
            throw ExitCode(snapError: e)
        }

        Cleanup.cleanOld(directory: Capturer.tempDir, ttlMinutes: ttl)

        do {
            let image: CGImage
            var windowTitle: String

            if screen {
                image = try Capturer.captureScreen(displayIndex: display)
                windowTitle = "screen:\(display)"
            } else if let wid = windowId {
                let win = try WindowManager.find(windowID: wid)
                image = try Capturer.captureWindow(windowID: CGWindowID(wid))
                windowTitle = win.title.isEmpty ? win.ownerName : win.title
            } else if let t = title {
                let win = try WindowManager.find(title: t)
                image = try Capturer.captureWindow(windowID: CGWindowID(win.windowID))
                windowTitle = win.title.isEmpty ? win.ownerName : win.title
            } else {
                print("Error: --title, --window-id, or --screen required", to: &standardError)
                throw ExitCode(failure: 1)
            }

            let path = try Capturer.saveImage(image, output: output)

            if json {
                let result = CaptureResult(
                    path: path,
                    width: image.width,
                    height: image.height,
                    window: windowTitle,
                    timestamp: ISO8601DateFormatter().string(from: Date())
                )
                let data = try JSONEncoder().encode(result)
                print(String(data: data, encoding: .utf8)!)
            } else {
                print(path)
            }
        } catch let e as SnapError {
            if case .windowNotFound = e, Restorer.hasMinimizedWindow(title: title, windowID: windowId) {
                throw ExitCode(snapError: .captureFailed(
                    "window is minimized, nothing to capture. Run: h2t-snap restore"
                ))
            }
            throw ExitCode(snapError: e)
        }
    }
}
