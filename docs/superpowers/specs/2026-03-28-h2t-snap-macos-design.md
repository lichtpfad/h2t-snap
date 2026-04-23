---
title: "h2t-snap macOS — Native Swift Implementation"
status: "draft"
owner: "Stanislav Glazov"
date: "2026-03-28"
milestone: ""
---
# h2t-snap macOS — Native Swift Implementation

**Date:** 2026-03-28
**Status:** Approved
**Target:** macOS 14+ (Sonoma/Sequoia)
**Language:** Swift 5.9+
**Build:** Swift Package Manager → universal binary (~2 MB)

## Context

h2t-snap Windows version ships as a 17 MB PyInstaller exe using Win32 APIs (PrintWindow, PostMessage). macOS needs different APIs entirely:

| Capability | Windows | macOS |
|-----------|---------|-------|
| Window capture | PrintWindow API | ScreenCaptureKit (SCScreenshotManager) |
| Window listing | EnumWindows | CGWindowListCopyWindowInfo |
| Mouse click | PostMessage (background) | CGEvent (foreground, moves cursor) |
| Keyboard | WM_CHAR via SendMessage | CGEvent + keyboardSetUnicodeString |
| Build | PyInstaller → .exe | swiftc → unix binary |

Swift is the right choice because ScreenCaptureKit is async/await native, CGEvent is zero-overhead, and the binary is ~2 MB vs 20 MB with PyInstaller.

## CLI Contract — Identical to Windows

The CLI interface MUST be identical. Agents don't care about the OS — same commands, same JSON output, same exit codes.

```bash
h2t-snap list [--filter STR]
h2t-snap capture --window-id 12345 [--json] [--output path.png] [--ttl 30]
h2t-snap capture --title "App Name" [--json]
h2t-snap capture --screen [--display 1] [--json]
h2t-snap click --window-id 12345 --x 450 --y 320 [--ctrl] [--shift]
h2t-snap rclick --window-id 12345 --x 450 --y 320
h2t-snap mclick --window-id 12345 --x 450 --y 320
h2t-snap dclick --window-id 12345 --x 450 --y 320
h2t-snap type --window-id 12345 --x 450 --y 320 --text "hello"
h2t-snap hover --window-id 12345 --x 450 --y 320
```

### Differences from Windows

| Aspect | Windows | macOS |
|--------|---------|-------|
| Window identifier | `--hwnd` (handle) | `--window-id` (CGWindowID) |
| Background click | Yes (PostMessage) | **No** — CGEvent moves real cursor |
| Background capture | Yes (PrintWindow) | Yes (ScreenCaptureKit captures regardless of occlusion) |
| Permissions | None | Screen Recording + Accessibility |
| Type behavior | Foreground | Foreground (same) |

### JSON output — identical format

```json
{"path": "/tmp/h2t-snap/snap_20260328_143022.png", "width": 1920, "height": 1080, "window": "TouchDesigner", "timestamp": "2026-03-28T14:30:22"}
```

### Exit codes — identical

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Window not found |
| 2 | Capture failed |
| 3 | Interact failed |
| 4 | Ambiguous title |
| 5 | Permission denied (macOS only) |

## Architecture

```
h2t-snap/
├── Package.swift
├── Sources/
│   └── h2t-snap/
│       ├── H2TSnap.swift          # @main, ArgumentParser root command
│       ├── Commands/
│       │   ├── ListCommand.swift   # list subcommand
│       │   ├── CaptureCommand.swift # capture subcommand
│       │   ├── ClickCommand.swift  # click/dclick/rclick/mclick subcommands
│       │   ├── TypeCommand.swift   # type subcommand
│       │   └── HoverCommand.swift  # hover subcommand
│       ├── Core/
│       │   ├── WindowManager.swift # CGWindowListCopyWindowInfo wrapper
│       │   ├── Capturer.swift      # ScreenCaptureKit wrapper
│       │   ├── Interactor.swift    # CGEvent mouse/keyboard
│       │   ├── Cleanup.swift       # TTL-based file cleanup
│       │   └── Permissions.swift   # Screen Recording + Accessibility checks
│       └── Models/
│           └── Types.swift         # WindowInfo, CaptureResult, errors
├── Tests/
│   └── H2TSnapTests/
│       ├── WindowManagerTests.swift
│       ├── CleanupTests.swift
│       └── TypesTests.swift
└── README.md
```

## Dependencies

### Package.swift

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "h2t-snap",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
    ],
    targets: [
        .executableTarget(
            name: "h2t-snap",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
            ]
        ),
        .testTarget(
            name: "H2TSnapTests",
            dependencies: ["h2t-snap"]
        ),
    ]
)
```

Only one external dependency: Swift ArgumentParser. Everything else is Apple system frameworks.

## Core Modules

### Models/Types.swift

```swift
import CoreGraphics
import Foundation

struct WindowInfo: Codable {
    let index: Int
    let windowID: UInt32
    let title: String
    let ownerName: String
    let rect: [Int]  // [x, y, width, height]

    // JSON key mapping for compatibility with Windows version
    enum CodingKeys: String, CodingKey {
        case index
        case windowID = "window_id"
        case title
        case ownerName = "owner"
        case rect
    }
}

struct CaptureResult: Codable {
    let path: String
    let width: Int
    let height: Int
    let window: String
    let timestamp: String
}

enum SnapError: Error, CustomStringConvertible {
    case windowNotFound(String)
    case multipleWindowsMatched(String, [WindowInfo])
    case captureFailed(String)
    case interactFailed(String)
    case permissionDenied(String)

    var exitCode: Int32 {
        switch self {
        case .windowNotFound: return 1
        case .captureFailed: return 2
        case .interactFailed: return 3
        case .multipleWindowsMatched: return 4
        case .permissionDenied: return 5
        }
    }

    var description: String {
        switch self {
        case .windowNotFound(let t): return "Error: no window matching '\(t)'"
        case .multipleWindowsMatched(let t, let wins):
            var msg = "Error: multiple windows matched '\(t)':\n"
            for w in wins { msg += "  [\(w.index)] window_id=\(w.windowID)  \(w.ownerName) — \(w.title)\n" }
            msg += "Use --window-id or a more specific --title"
            return msg
        case .captureFailed(let m): return "Error: capture failed — \(m)"
        case .interactFailed(let m): return "Error: interact failed — \(m)"
        case .permissionDenied(let m): return "Error: \(m)"
        }
    }
}
```

### Core/WindowManager.swift

```swift
import CoreGraphics
import Foundation

struct WindowManager {
    /// List visible windows, optionally filtered by title/owner substring.
    static func list(filter: String? = nil) -> [WindowInfo] {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var results: [WindowInfo] = []
        for (i, info) in infoList.enumerated() {
            guard let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let ownerName = info[kCGWindowOwnerName as String] as? String else {
                continue
            }
            let windowName = info[kCGWindowName as String] as? String ?? ""
            // Skip windows with no name and no meaningful title
            if windowName.isEmpty && ownerName.isEmpty { continue }
            // Skip menu bar, dock, etc (layer != 0)
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            if layer != 0 { continue }

            var bounds = CGRect.zero
            if let boundsDict = info[kCGWindowBounds as String] as? [String: Any] {
                CGRectMakeWithDictionaryRepresentation(boundsDict as CFDictionary, &bounds)
            }

            let win = WindowInfo(
                index: results.count,
                windowID: windowID,
                title: windowName,
                ownerName: ownerName,
                rect: [Int(bounds.origin.x), Int(bounds.origin.y),
                       Int(bounds.width), Int(bounds.height)]
            )
            results.append(win)
        }

        if let filter = filter?.lowercased() {
            return results.filter {
                $0.title.lowercased().contains(filter) ||
                $0.ownerName.lowercased().contains(filter)
            }
        }
        return results
    }

    /// Find a single window by title substring. Exits with code 1 (not found) or 4 (ambiguous).
    static func find(title: String) throws -> WindowInfo {
        let matches = list(filter: title)
        if matches.isEmpty {
            throw SnapError.windowNotFound(title)
        }
        if matches.count > 1 {
            throw SnapError.multipleWindowsMatched(title, matches)
        }
        return matches[0]
    }

    /// Find by exact window ID. Exits with code 1 if not found.
    static func find(windowID: UInt32) throws -> WindowInfo {
        let all = list()
        guard let win = all.first(where: { $0.windowID == windowID }) else {
            throw SnapError.windowNotFound("window_id=\(windowID)")
        }
        return win
    }
}
```

### Core/Capturer.swift

```swift
import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

struct Capturer {
    static let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("h2t-snap")

    /// Capture a specific window by ID using ScreenCaptureKit.
    static func captureWindow(windowID: CGWindowID) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true
        )
        guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
            throw SnapError.captureFailed("window \(windowID) not found in ScreenCaptureKit")
        }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width) * 2  // Retina
        config.height = Int(window.frame.height) * 2
        config.scalesToFit = false
        config.showsCursor = false

        return try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: config
        )
    }

    /// Capture full screen (primary or by display index).
    static func captureScreen(displayIndex: Int = 1) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true
        )
        let displays = content.displays
        let idx = displayIndex - 1  // 1-based to 0-based
        guard idx >= 0, idx < displays.count else {
            throw SnapError.captureFailed("display \(displayIndex) not found (have \(displays.count))")
        }
        let display = displays[idx]
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.width = Int(display.width) * 2
        config.height = Int(display.height) * 2
        return try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: config
        )
    }

    /// Save CGImage as PNG. Returns absolute path.
    static func saveImage(_ image: CGImage, output: String? = nil) throws -> String {
        let path: URL
        if let output = output {
            path = URL(fileURLWithPath: output)
        } else {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let ts = ISO8601DateFormatter.string(
                from: Date(), timeZone: .current,
                formatOptions: [.withYear, .withMonth, .withDay, .withTime,
                                .withDashSeparatorInDate, .withColonSeparatorInTime]
            ).replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
            path = tempDir.appendingPathComponent("snap_\(ts).png")
        }

        if let dir = path.deletingLastPathComponent() as URL? {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapError.captureFailed("PNG encoding failed")
        }
        try pngData.write(to: path)
        return path.path
    }
}
```

### Core/Interactor.swift

```swift
import CoreGraphics
import Foundation

struct Interactor {
    /// Left click at screen coordinates. Moves real cursor.
    static func click(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                           mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                         mouseCursorPosition: point, mouseButton: .left)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
    }

    /// Double click (two sequential clicks).
    static func doubleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        click(at: point, ctrl: ctrl, shift: shift)
        usleep(50_000)
        click(at: point, ctrl: ctrl, shift: shift)
    }

    /// Right click.
    static func rightClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown,
                           mouseCursorPosition: point, mouseButton: .right)
        let up = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp,
                         mouseCursorPosition: point, mouseButton: .right)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
    }

    /// Middle click.
    static func middleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        let down = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                           mouseCursorPosition: point, mouseButton: .center)
        let up = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp,
                         mouseCursorPosition: point, mouseButton: .center)
        applyModifiers(down, ctrl: ctrl, shift: shift)
        applyModifiers(up, ctrl: ctrl, shift: shift)
        down?.post(tap: .cghidEventTap)
        usleep(50_000)
        up?.post(tap: .cghidEventTap)
    }

    /// Hover (move mouse without clicking).
    static func hover(at point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    /// Type text at position. Clicks first, then types each character via Unicode.
    static func typeText(_ text: String, at point: CGPoint) {
        click(at: point)
        usleep(100_000)
        for char in text {
            let chars = Array(String(char).utf16)
            let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
            keyDown.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: chars)
            keyDown.post(tap: .cghidEventTap)

            let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)!
            keyUp.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: chars)
            keyUp.post(tap: .cghidEventTap)

            usleep(20_000)
        }
    }

    // MARK: - Private

    private static func applyModifiers(_ event: CGEvent?, ctrl: Bool, shift: Bool) {
        guard let event = event else { return }
        var flags = event.flags
        if ctrl { flags.insert(.maskControl) }
        if shift { flags.insert(.maskShift) }
        event.flags = flags
    }
}
```

### Core/Cleanup.swift

```swift
import Foundation

struct Cleanup {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "bmp"]

    /// Delete image files older than ttlMinutes. Returns count deleted.
    static func cleanOld(directory: URL, ttlMinutes: Int) -> Int {
        guard ttlMinutes > 0 else { return 0 }
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return 0 }

        let cutoff = Date().addingTimeInterval(-Double(ttlMinutes) * 60)
        var deleted = 0

        for file in files {
            guard imageExtensions.contains(file.pathExtension.lowercased()) else { continue }
            guard let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey]),
                  let modified = attrs.contentModificationDate,
                  modified < cutoff else { continue }
            try? fm.removeItem(at: file)
            deleted += 1
        }
        return deleted
    }
}
```

### Core/Permissions.swift

```swift
import CoreGraphics
import ApplicationServices

struct Permissions {
    /// Check Screen Recording permission (needed for capture).
    static func hasScreenRecording() -> Bool {
        return CGPreflightScreenCaptureAccess()
    }

    /// Request Screen Recording permission (shows system dialog).
    static func requestScreenRecording() {
        CGRequestScreenCaptureAccess()
    }

    /// Check Accessibility permission (needed for CGEvent click/type).
    static func hasAccessibility() -> Bool {
        return AXIsProcessTrusted()
    }

    /// Request Accessibility permission (opens Settings pane).
    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// Check and exit with code 5 if permission missing.
    static func requireScreenRecording() throws {
        if !hasScreenRecording() {
            requestScreenRecording()
            throw SnapError.permissionDenied(
                "Screen Recording permission required. Grant it in System Settings > Privacy & Security > Screen Recording, then re-run."
            )
        }
    }

    static func requireAccessibility() throws {
        if !hasAccessibility() {
            requestAccessibility()
            throw SnapError.permissionDenied(
                "Accessibility permission required. Grant it in System Settings > Privacy & Security > Accessibility, then re-run."
            )
        }
    }
}
```

### H2TSnap.swift — Main entry point

```swift
import ArgumentParser
import Foundation

@main
struct H2TSnap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "h2t-snap",
        abstract: "Screenshot & interact utility for AI agents (macOS)",
        version: "0.1.0",
        subcommands: [
            ListCommand.self,
            CaptureCommand.self,
            ClickCommand.self,
            DClickCommand.self,
            RClickCommand.self,
            MClickCommand.self,
            TypeCommand.self,
            HoverCommand.self,
        ]
    )
}
```

### Commands — abbreviated (full pattern shown for Capture, others follow same structure)

```swift
// Commands/CaptureCommand.swift
import ArgumentParser
import Foundation

struct CaptureCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "capture", abstract: "Capture a window or screen screenshot"
    )

    @Option(name: .long, help: "Window ID") var windowId: UInt32?
    @Option(name: [.short, .long], help: "Window title substring") var title: String?
    @Flag(name: .long, help: "Capture full screen") var screen = false
    @Option(name: .long, help: "Display index (1-based)") var display: Int = 1
    @Option(name: [.short, .long], help: "Output file path") var output: String?
    @Flag(name: .long, help: "JSON output") var json = false
    @Option(name: .long, help: "TTL in minutes (0=off)") var ttl: Int = 30

    func run() async throws {
        try Permissions.requireScreenRecording()

        // TTL cleanup
        _ = Cleanup.cleanOld(directory: Capturer.tempDir, ttlMinutes: ttl)

        let image: CGImage
        var windowTitle: String

        if screen {
            image = try await Capturer.captureScreen(displayIndex: display)
            windowTitle = "screen:\(display)"
        } else if let wid = windowId {
            let win = try WindowManager.find(windowID: wid)
            image = try await Capturer.captureWindow(windowID: CGWindowID(wid))
            windowTitle = win.title.isEmpty ? win.ownerName : win.title
        } else if let t = title {
            let win = try WindowManager.find(title: t)
            image = try await Capturer.captureWindow(windowID: CGWindowID(win.windowID))
            windowTitle = win.title.isEmpty ? win.ownerName : win.title
        } else {
            print("Error: --title, --window-id, or --screen required", to: &standardError)
            throw ExitCode(1)
        }

        let path = try Capturer.saveImage(image, output: output)

        if json {
            let result = CaptureResult(
                path: path, width: CGImageGetWidth(image) , height: CGImageGetHeight(image),
                window: windowTitle,
                timestamp: ISO8601DateFormatter().string(from: Date())
            )
            let data = try JSONEncoder().encode(result)
            print(String(data: data, encoding: .utf8)!)
        } else {
            print(path)
        }
    }
}

var standardError = FileHandle.standardError
extension FileHandle: @retroactive TextOutputStream {
    public func write(_ string: String) {
        write(Data(string.utf8))
    }
}
```

## Permissions Model

First run of `capture` → system dialog for Screen Recording.
First run of `click/type/hover` → system dialog for Accessibility.

If denied, h2t-snap exits with code 5 and a human-readable message pointing to System Settings.

Agent handles this: if exit code 5, inform user to grant permission manually.

## Key Differences from Windows — Agent Must Know

| Behavior | Windows | macOS |
|----------|---------|-------|
| Click moves cursor? | No (PostMessage) | **Yes** (CGEvent) |
| Window ID flag | `--hwnd` | `--window-id` |
| Coordinates | Window-relative | **Screen-absolute** |
| First-run permissions | None | Screen Recording + Accessibility dialogs |
| Exit code 5 | N/A | Permission denied |

**Coordinate system:** On macOS, CGEvent uses screen coordinates. The agent must convert: `window.rect[0] + x, window.rect[1] + y` to get screen position from window-relative coordinates.

This conversion should happen inside the CLI — agent passes `--x` and `--y` as window-relative, h2t-snap adds window origin internally.

## Build & Distribution

```bash
# Development
swift build

# Release (universal binary — arm64 + x86_64)
swift build -c release --arch arm64 --arch x86_64
# Output: .build/apple/Products/Release/h2t-snap (~2 MB)

# Install
cp .build/apple/Products/Release/h2t-snap /usr/local/bin/
```

GitHub Release: same repo `lichtpfad/h2t-snap`, macOS binary as additional asset alongside Windows .exe.

## Testing

```bash
swift test
```

Unit tests for:
- WindowManager: list/filter/find (mocking CGWindowListCopyWindowInfo is hard — test with live windows)
- Cleanup: TTL logic (temp files)
- Types: JSON encoding, error messages, exit codes

Integration tests (manual):
```bash
swift run h2t-snap list
swift run h2t-snap capture --screen --json
swift run h2t-snap capture --title "Finder" --json
swift run h2t-snap click --title "Finder" --x 100 --y 100
```

## Not in Scope

- Background click (CGEvent always moves cursor — macOS limitation)
- Alt/Option modifier (add later if needed)
- Drag action
- Video capture (ScreenCaptureKit supports it but not needed for v0.1)
- Retina resolution toggle (always captures at 2x, agent doesn't need to know)
