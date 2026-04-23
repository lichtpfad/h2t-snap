---
title: "h2t-snap macOS Implementation Plan"
status: "draft"
date: "2026-03-30"
milestone: ""
---
# h2t-snap macOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port h2t-snap to macOS as a native Swift CLI binary (~2 MB) with identical CLI contract to the Windows version.

**Architecture:** Swift Package Manager executable using `CGWindowListCreateImage` for window capture (compatible with Xcode 14.3/Swift 5.8), `CGEvent` for mouse/keyboard interaction, and `swift-argument-parser` for CLI. All macOS code lives under `Sources/h2t-snap/` alongside the existing Python Windows code in `snap/`.

**Tech Stack:** Swift 5.8+, Swift Package Manager, CoreGraphics, AppKit, ApplicationServices, swift-argument-parser 1.3+

**Xcode constraint:** Current Xcode 14.3.1 (Swift 5.8) lacks macOS 14 SDK. Using `CGWindowListCreateImage` instead of `SCScreenshotManager`. Migration to ScreenCaptureKit possible after Xcode update.

---

## File Structure

```
h2t-snap/                          # existing repo root
├── Package.swift                   # NEW — Swift package definition
├── Sources/
│   └── h2t-snap/
│       ├── H2TSnap.swift           # NEW — @main entry, root command
│       ├── Commands/
│       │   ├── ListCommand.swift   # NEW — list subcommand
│       │   ├── CaptureCommand.swift # NEW — capture subcommand
│       │   ├── ClickCommand.swift  # NEW — click/dclick/rclick/mclick
│       │   ├── TypeCommand.swift   # NEW — type subcommand
│       │   └── HoverCommand.swift  # NEW — hover subcommand
│       ├── Core/
│       │   ├── WindowManager.swift # NEW — CGWindowListCopyWindowInfo
│       │   ├── Capturer.swift      # NEW — CGWindowListCreateImage
│       │   ├── Interactor.swift    # NEW — CGEvent mouse/keyboard
│       │   ├── Cleanup.swift       # NEW — TTL file cleanup
│       │   └── Permissions.swift   # NEW — Screen Recording + Accessibility
│       └── Models/
│           └── Types.swift         # NEW — WindowInfo, CaptureResult, SnapError
├── Tests/
│   └── H2TSnapTests/
│       ├── TypesTests.swift        # NEW
│       ├── WindowManagerTests.swift # NEW
│       └── CleanupTests.swift      # NEW
├── .gitignore                      # MODIFY — add .build/, .swiftpm/
├── snap/                           # existing Windows Python code (untouched)
├── tests/                          # existing Windows Python tests (untouched)
└── pyproject.toml                  # existing (untouched)
```

---

### Task 1: Project Scaffolding

**Files:**
- Create: `Package.swift`
- Create: `Sources/h2t-snap/H2TSnap.swift`
- Create: `Sources/h2t-snap/Models/Types.swift` (stub)
- Create: `Tests/H2TSnapTests/TypesTests.swift` (stub)
- Modify: `.gitignore`

- [ ] **Step 1: Update .gitignore for Swift**

Add to `.gitignore`:
```
# Swift
.build/
.swiftpm/
Package.resolved
```

- [ ] **Step 2: Create Package.swift**

```swift
// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "h2t-snap",
    platforms: [.macOS(.v13)],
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

Note: `.macOS(.v13)` as deployment target (Swift 5.8 limit). Runtime is macOS 26, so all APIs we need are available.

- [ ] **Step 3: Create minimal entry point**

`Sources/h2t-snap/H2TSnap.swift`:
```swift
import ArgumentParser
import Foundation

@main
struct H2TSnap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "h2t-snap",
        abstract: "Screenshot & interact utility for AI agents (macOS)",
        version: "0.1.0",
        subcommands: []
    )
}
```

- [ ] **Step 4: Create stub Types.swift**

`Sources/h2t-snap/Models/Types.swift`:
```swift
import Foundation
```

- [ ] **Step 5: Create stub test file**

`Tests/H2TSnapTests/TypesTests.swift`:
```swift
import XCTest

final class TypesTests: XCTestCase {
    func testPlaceholder() {
        XCTAssertTrue(true)
    }
}
```

- [ ] **Step 6: Build and test to verify scaffolding**

Run: `cd /Users/stanislav_glazov/Projects/h2t-snap && swift build 2>&1`
Expected: BUILD SUCCEEDED (downloads swift-argument-parser, compiles)

Run: `swift test 2>&1`
Expected: Test Suite passed

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources/ Tests/H2TSnapTests/ .gitignore
git commit -m "feat(macos): scaffold Swift package with ArgumentParser"
```

---

### Task 2: Models — Types, Errors, JSON

**Files:**
- Modify: `Sources/h2t-snap/Models/Types.swift`
- Modify: `Tests/H2TSnapTests/TypesTests.swift`

- [ ] **Step 1: Write failing tests for types**

`Tests/H2TSnapTests/TypesTests.swift`:
```swift
import XCTest
@testable import h2t_snap

final class TypesTests: XCTestCase {

    // MARK: - WindowInfo JSON

    func testWindowInfoEncoding() throws {
        let win = WindowInfo(index: 0, windowID: 12345, title: "TouchDesigner", ownerName: "TouchDesigner", rect: [0, 0, 1920, 1080])
        let data = try JSONEncoder().encode(win)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(json["window_id"] as? UInt32, 12345)
        XCTAssertEqual(json["title"] as? String, "TouchDesigner")
        XCTAssertEqual(json["owner"] as? String, "TouchDesigner")
        XCTAssertEqual(json["rect"] as? [Int], [0, 0, 1920, 1080])
    }

    // MARK: - CaptureResult JSON

    func testCaptureResultEncoding() throws {
        let result = CaptureResult(path: "/tmp/snap.png", width: 1920, height: 1080, window: "Finder", timestamp: "2026-03-30T14:00:00")
        let data = try JSONEncoder().encode(result)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(json["path"] as? String, "/tmp/snap.png")
        XCTAssertEqual(json["width"] as? Int, 1920)
        XCTAssertEqual(json["window"] as? String, "Finder")
    }

    // MARK: - SnapError exit codes

    func testErrorExitCodes() {
        XCTAssertEqual(SnapError.windowNotFound("x").exitCode, 1)
        XCTAssertEqual(SnapError.captureFailed("x").exitCode, 2)
        XCTAssertEqual(SnapError.interactFailed("x").exitCode, 3)
        XCTAssertEqual(SnapError.multipleWindowsMatched("x", []).exitCode, 4)
        XCTAssertEqual(SnapError.permissionDenied("x").exitCode, 5)
    }

    // MARK: - SnapError descriptions

    func testErrorDescriptions() {
        let e1 = SnapError.windowNotFound("Houdini")
        XCTAssertTrue(e1.description.contains("Houdini"))

        let wins = [WindowInfo(index: 0, windowID: 1, title: "A", ownerName: "App", rect: [0,0,100,100])]
        let e2 = SnapError.multipleWindowsMatched("App", wins)
        XCTAssertTrue(e2.description.contains("multiple"))
        XCTAssertTrue(e2.description.contains("window_id=1"))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test 2>&1 | tail -20`
Expected: FAIL — `WindowInfo`, `CaptureResult`, `SnapError` not defined

- [ ] **Step 3: Implement Types.swift**

`Sources/h2t-snap/Models/Types.swift`:
```swift
import CoreGraphics
import Foundation

public struct WindowInfo: Codable {
    public let index: Int
    public let windowID: UInt32
    public let title: String
    public let ownerName: String
    public let rect: [Int]

    enum CodingKeys: String, CodingKey {
        case index
        case windowID = "window_id"
        case title
        case ownerName = "owner"
        case rect
    }
}

public struct CaptureResult: Codable {
    public let path: String
    public let width: Int
    public let height: Int
    public let window: String
    public let timestamp: String
}

public enum SnapError: Error, CustomStringConvertible {
    case windowNotFound(String)
    case multipleWindowsMatched(String, [WindowInfo])
    case captureFailed(String)
    case interactFailed(String)
    case permissionDenied(String)

    public var exitCode: Int32 {
        switch self {
        case .windowNotFound: return 1
        case .captureFailed: return 2
        case .interactFailed: return 3
        case .multipleWindowsMatched: return 4
        case .permissionDenied: return 5
        }
    }

    public var description: String {
        switch self {
        case .windowNotFound(let t):
            return "Error: no window matching '\(t)'"
        case .multipleWindowsMatched(let t, let wins):
            var msg = "Error: multiple windows matched '\(t)':\n"
            for w in wins {
                msg += "  [\(w.index)] window_id=\(w.windowID)  \(w.ownerName) — \(w.title)\n"
            }
            msg += "Use --window-id or a more specific --title"
            return msg
        case .captureFailed(let m):
            return "Error: capture failed — \(m)"
        case .interactFailed(let m):
            return "Error: interact failed — \(m)"
        case .permissionDenied(let m):
            return "Error: \(m)"
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test 2>&1 | tail -20`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/h2t-snap/Models/Types.swift Tests/H2TSnapTests/TypesTests.swift
git commit -m "feat(macos): add WindowInfo, CaptureResult, SnapError types with JSON"
```

---

### Task 3: WindowManager — list, find by title, find by ID

**Files:**
- Create: `Sources/h2t-snap/Core/WindowManager.swift`
- Create: `Tests/H2TSnapTests/WindowManagerTests.swift`

- [ ] **Step 1: Write failing tests**

`Tests/H2TSnapTests/WindowManagerTests.swift`:
```swift
import XCTest
@testable import h2t_snap

final class WindowManagerTests: XCTestCase {

    func testListReturnsWindows() {
        // On macOS there are always visible windows (Dock, Finder, etc.)
        let windows = WindowManager.list()
        XCTAssertFalse(windows.isEmpty, "Expected at least one visible window")
    }

    func testListFilterByTitle() {
        // Finder is always running on macOS
        let windows = WindowManager.list(filter: "Finder")
        // May or may not find Finder windows depending on state, but should not crash
        XCTAssertNotNil(windows)
    }

    func testFindByTitleNotFound() {
        XCTAssertThrowsError(try WindowManager.find(title: "NONEXISTENT_WINDOW_12345")) { error in
            guard let snapError = error as? SnapError else {
                XCTFail("Expected SnapError"); return
            }
            XCTAssertEqual(snapError.exitCode, 1)
        }
    }

    func testFindByWindowIDNotFound() {
        XCTAssertThrowsError(try WindowManager.find(windowID: 999999999)) { error in
            guard let snapError = error as? SnapError else {
                XCTFail("Expected SnapError"); return
            }
            XCTAssertEqual(snapError.exitCode, 1)
        }
    }

    func testWindowInfoHasValidRect() {
        let windows = WindowManager.list()
        guard let win = windows.first else { return }
        XCTAssertEqual(win.rect.count, 4)
    }

    func testWindowInfoIndexIsSequential() {
        let windows = WindowManager.list()
        for (i, win) in windows.enumerated() {
            XCTAssertEqual(win.index, i)
        }
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter WindowManagerTests 2>&1 | tail -20`
Expected: FAIL — `WindowManager` not defined

- [ ] **Step 3: Implement WindowManager.swift**

`Sources/h2t-snap/Core/WindowManager.swift`:
```swift
import CoreGraphics
import Foundation

public struct WindowManager {

    public static func list(filter: String? = nil) -> [WindowInfo] {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var results: [WindowInfo] = []
        for info in infoList {
            guard let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let ownerName = info[kCGWindowOwnerName as String] as? String else {
                continue
            }
            let windowName = info[kCGWindowName as String] as? String ?? ""
            // Skip windows with layer != 0 (menu bar, dock, overlays)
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
            return results
                .filter {
                    $0.title.lowercased().contains(filter) ||
                    $0.ownerName.lowercased().contains(filter)
                }
                .enumerated()
                .map { (i, w) in
                    WindowInfo(index: i, windowID: w.windowID, title: w.title,
                               ownerName: w.ownerName, rect: w.rect)
                }
        }
        return results
    }

    public static func find(title: String) throws -> WindowInfo {
        let matches = list(filter: title)
        if matches.isEmpty {
            throw SnapError.windowNotFound(title)
        }
        if matches.count > 1 {
            throw SnapError.multipleWindowsMatched(title, matches)
        }
        return matches[0]
    }

    public static func find(windowID: UInt32) throws -> WindowInfo {
        let all = list()
        guard let win = all.first(where: { $0.windowID == windowID }) else {
            throw SnapError.windowNotFound("window_id=\(windowID)")
        }
        return win
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter WindowManagerTests 2>&1 | tail -20`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/h2t-snap/Core/WindowManager.swift Tests/H2TSnapTests/WindowManagerTests.swift
git commit -m "feat(macos): add WindowManager — list, find by title/ID"
```

---

### Task 4: Cleanup — TTL-based file deletion

**Files:**
- Create: `Sources/h2t-snap/Core/Cleanup.swift`
- Create: `Tests/H2TSnapTests/CleanupTests.swift`

- [ ] **Step 1: Write failing tests**

`Tests/H2TSnapTests/CleanupTests.swift`:
```swift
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
        // Create a "old" png file with modification date 2 hours ago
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter CleanupTests 2>&1 | tail -20`
Expected: FAIL — `Cleanup` not defined

- [ ] **Step 3: Implement Cleanup.swift**

`Sources/h2t-snap/Core/Cleanup.swift`:
```swift
import Foundation

public struct Cleanup {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "bmp"]

    @discardableResult
    public static func cleanOld(directory: URL, ttlMinutes: Int) -> Int {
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

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter CleanupTests 2>&1 | tail -20`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/h2t-snap/Core/Cleanup.swift Tests/H2TSnapTests/CleanupTests.swift
git commit -m "feat(macos): add Cleanup — TTL-based screenshot garbage collector"
```

---

### Task 5: Permissions — Screen Recording + Accessibility checks

**Files:**
- Create: `Sources/h2t-snap/Core/Permissions.swift`

No unit tests — permission checks interact with system state and prompt dialogs.

- [ ] **Step 1: Implement Permissions.swift**

`Sources/h2t-snap/Core/Permissions.swift`:
```swift
import CoreGraphics
import ApplicationServices
import Foundation

public struct Permissions {

    public static func hasScreenRecording() -> Bool {
        return CGPreflightScreenCaptureAccess()
    }

    public static func requestScreenRecording() {
        CGRequestScreenCaptureAccess()
    }

    public static func hasAccessibility() -> Bool {
        return AXIsProcessTrusted()
    }

    public static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    public static func requireScreenRecording() throws {
        if !hasScreenRecording() {
            requestScreenRecording()
            throw SnapError.permissionDenied(
                "Screen Recording permission required. Grant in System Settings > Privacy & Security > Screen Recording, then re-run."
            )
        }
    }

    public static func requireAccessibility() throws {
        if !hasAccessibility() {
            requestAccessibility()
            throw SnapError.permissionDenied(
                "Accessibility permission required. Grant in System Settings > Privacy & Security > Accessibility, then re-run."
            )
        }
    }
}
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/h2t-snap/Core/Permissions.swift
git commit -m "feat(macos): add Permissions — Screen Recording + Accessibility checks"
```

---

### Task 6: Capturer — CGWindowListCreateImage + screen capture

**Files:**
- Create: `Sources/h2t-snap/Core/Capturer.swift`

No unit tests for capture (requires screen/windows). Tested manually via CLI in Task 9.

- [ ] **Step 1: Implement Capturer.swift**

`Sources/h2t-snap/Core/Capturer.swift`:
```swift
import AppKit
import CoreGraphics
import Foundation

public struct Capturer {
    public static let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("h2t-snap")

    /// Capture a specific window by CGWindowID.
    public static func captureWindow(windowID: CGWindowID) throws -> CGImage {
        // CGWindowListCreateImage captures even partially occluded windows
        guard let image = CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            windowID,
            [.boundsIgnoreFraming, .bestResolution]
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
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let ts = formatter.string(from: Date())
            path = tempDir.appendingPathComponent("snap_\(ts).png")
        }

        // Ensure parent directory exists
        let dir = path.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapError.captureFailed("PNG encoding failed")
        }
        try pngData.write(to: path)
        return path.path
    }

    // MARK: - Private

    private static func availableDisplays() -> [CGDirectDisplayID] {
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(UInt32(displayIDs.count), &displayIDs, &displayCount)
        return Array(displayIDs.prefix(Int(displayCount)))
    }
}
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/h2t-snap/Core/Capturer.swift
git commit -m "feat(macos): add Capturer — CGWindowListCreateImage + screen capture"
```

---

### Task 7: Interactor — CGEvent mouse + keyboard

**Files:**
- Create: `Sources/h2t-snap/Core/Interactor.swift`

No unit tests (CGEvent moves real cursor, types real keys).

- [ ] **Step 1: Implement Interactor.swift**

`Sources/h2t-snap/Core/Interactor.swift`:
```swift
import CoreGraphics
import Foundation

public struct Interactor {

    /// Convert window-relative coords to screen-absolute using window rect.
    public static func toScreenPoint(x: Int, y: Int, windowRect: [Int]) -> CGPoint {
        return CGPoint(x: windowRect[0] + x, y: windowRect[1] + y)
    }

    public static func click(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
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

    public static func doubleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
        // First click
        let down1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(down1, ctrl: ctrl, shift: shift)
        down1?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up1?.setIntegerValueField(.mouseEventClickState, value: 1)
        applyModifiers(up1, ctrl: ctrl, shift: shift)
        up1?.post(tap: .cghidEventTap)
        usleep(50_000)

        // Second click with clickState=2
        let down2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                            mouseCursorPosition: point, mouseButton: .left)
        down2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(down2, ctrl: ctrl, shift: shift)
        down2?.post(tap: .cghidEventTap)
        usleep(50_000)

        let up2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                          mouseCursorPosition: point, mouseButton: .left)
        up2?.setIntegerValueField(.mouseEventClickState, value: 2)
        applyModifiers(up2, ctrl: ctrl, shift: shift)
        up2?.post(tap: .cghidEventTap)
    }

    public static func rightClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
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

    public static func middleClick(at point: CGPoint, ctrl: Bool = false, shift: Bool = false) {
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

    public static func hover(at point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    public static func typeText(_ text: String, at point: CGPoint) {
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

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/h2t-snap/Core/Interactor.swift
git commit -m "feat(macos): add Interactor — CGEvent mouse clicks + keyboard typing"
```

---

### Task 8: CLI Commands — all subcommands + stderr helper

**Files:**
- Create: `Sources/h2t-snap/Commands/ListCommand.swift`
- Create: `Sources/h2t-snap/Commands/CaptureCommand.swift`
- Create: `Sources/h2t-snap/Commands/ClickCommand.swift`
- Create: `Sources/h2t-snap/Commands/TypeCommand.swift`
- Create: `Sources/h2t-snap/Commands/HoverCommand.swift`
- Modify: `Sources/h2t-snap/H2TSnap.swift` (register subcommands)

- [ ] **Step 1: Create stderr helper in H2TSnap.swift and register subcommands**

`Sources/h2t-snap/H2TSnap.swift`:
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

// stderr output helper
var standardError = FileHandle.standardError

extension FileHandle: @retroactive TextOutputStream {
    public func write(_ string: String) {
        write(Data(string.utf8))
    }
}

/// Resolve a window by --window-id or --title. Exits with proper error codes.
func resolveWindow(windowId: UInt32?, title: String?) throws -> WindowInfo {
    if let wid = windowId {
        return try WindowManager.find(windowID: wid)
    } else if let t = title {
        return try WindowManager.find(title: t)
    } else {
        print("Error: --title or --window-id required", to: &standardError)
        throw ExitCode(failure: 1)
    }
}

extension ExitCode {
    init(failure code: Int32) {
        self.init(code)
    }

    init(snapError: SnapError) {
        print(snapError.description, to: &standardError)
        self.init(snapError.exitCode)
    }
}
```

- [ ] **Step 2: Create ListCommand.swift**

`Sources/h2t-snap/Commands/ListCommand.swift`:
```swift
import ArgumentParser
import Foundation

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list", abstract: "List visible windows"
    )

    @Option(name: .long, help: "Filter by title/owner substring")
    var filter: String?

    func run() throws {
        let windows = WindowManager.list(filter: filter)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(windows)
        print(String(data: data, encoding: .utf8)!)
    }
}
```

- [ ] **Step 3: Create CaptureCommand.swift**

`Sources/h2t-snap/Commands/CaptureCommand.swift`:
```swift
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

    @Option(name: .long, help: "Display index (1-based)")
    var display: Int = 1

    @Option(name: [.short, .long], help: "Output file path")
    var output: String?

    @Flag(name: .long, help: "JSON output")
    var json = false

    @Option(name: .long, help: "TTL in minutes (0=off)")
    var ttl: Int = 30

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
            throw ExitCode(snapError: e)
        }
    }
}
```

- [ ] **Step 4: Create ClickCommand.swift (click + dclick + rclick + mclick)**

`Sources/h2t-snap/Commands/ClickCommand.swift`:
```swift
import ArgumentParser
import Foundation

// Shared options for all interaction commands
struct InteractOptions: ParsableArguments {
    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .long, help: "X coordinate (window-relative)")
    var x: Int

    @Option(name: .long, help: "Y coordinate (window-relative)")
    var y: Int

    @Flag(name: .long, help: "Hold Ctrl")
    var ctrl = false

    @Flag(name: .long, help: "Hold Shift")
    var shift = false
}

struct ClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "click", abstract: "Left click at position"
    )

    @OptionGroup var options: InteractOptions

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: options.windowId, title: options.title)
        let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
        Interactor.click(at: point, ctrl: options.ctrl, shift: options.shift)
    }
}

struct DClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dclick", abstract: "Double click at position"
    )

    @OptionGroup var options: InteractOptions

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: options.windowId, title: options.title)
        let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
        Interactor.doubleClick(at: point, ctrl: options.ctrl, shift: options.shift)
    }
}

struct RClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rclick", abstract: "Right click at position"
    )

    @OptionGroup var options: InteractOptions

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: options.windowId, title: options.title)
        let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
        Interactor.rightClick(at: point, ctrl: options.ctrl, shift: options.shift)
    }
}

struct MClickCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mclick", abstract: "Middle click at position"
    )

    @OptionGroup var options: InteractOptions

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: options.windowId, title: options.title)
        let point = Interactor.toScreenPoint(x: options.x, y: options.y, windowRect: win.rect)
        Interactor.middleClick(at: point, ctrl: options.ctrl, shift: options.shift)
    }
}
```

- [ ] **Step 5: Create TypeCommand.swift**

`Sources/h2t-snap/Commands/TypeCommand.swift`:
```swift
import ArgumentParser
import Foundation

struct TypeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "type", abstract: "Type text at position"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .long, help: "X coordinate (window-relative)")
    var x: Int

    @Option(name: .long, help: "Y coordinate (window-relative)")
    var y: Int

    @Option(name: .long, help: "Text to type")
    var text: String

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: windowId, title: title)
        let point = Interactor.toScreenPoint(x: x, y: y, windowRect: win.rect)
        Interactor.typeText(text, at: point)
    }
}
```

- [ ] **Step 6: Create HoverCommand.swift**

`Sources/h2t-snap/Commands/HoverCommand.swift`:
```swift
import ArgumentParser
import Foundation

struct HoverCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "hover", abstract: "Hover mouse at position"
    )

    @Option(name: .long, help: "Window ID")
    var windowId: UInt32?

    @Option(name: [.short, .long], help: "Window title substring")
    var title: String?

    @Option(name: .long, help: "X coordinate (window-relative)")
    var x: Int

    @Option(name: .long, help: "Y coordinate (window-relative)")
    var y: Int

    func run() throws {
        try Permissions.requireAccessibility()
        let win = try resolveWindow(windowId: windowId, title: title)
        let point = Interactor.toScreenPoint(x: x, y: y, windowRect: win.rect)
        Interactor.hover(at: point)
    }
}
```

- [ ] **Step 7: Build to verify all commands compile**

Run: `swift build 2>&1 | tail -10`
Expected: BUILD SUCCEEDED

- [ ] **Step 8: Run all tests**

Run: `swift test 2>&1 | tail -20`
Expected: All tests PASS (Types + WindowManager + Cleanup)

- [ ] **Step 9: Commit**

```bash
git add Sources/h2t-snap/Commands/ Sources/h2t-snap/H2TSnap.swift
git commit -m "feat(macos): add all CLI commands — list, capture, click, type, hover"
```

---

### Task 9: Integration Test + Build Verification

**Files:** None created — manual testing only.

- [ ] **Step 1: Test list command**

Run: `swift run h2t-snap list 2>&1 | head -20`
Expected: JSON array of visible windows with `window_id`, `title`, `owner`, `rect` fields.

Run: `swift run h2t-snap list --filter "Finder" 2>&1`
Expected: Filtered list (may be empty if no Finder windows visible).

- [ ] **Step 2: Test capture screen**

Run: `swift run h2t-snap capture --screen --json 2>&1`
Expected: JSON with `path`, `width`, `height`, `window: "screen:1"`, `timestamp`. Verify the PNG file exists and is valid.

- [ ] **Step 3: Test capture window (use a window ID from list)**

Run: `swift run h2t-snap capture --title "Finder" --json 2>&1` (or use an actual visible window)
Expected: JSON output with captured screenshot path. If permission denied → exit code 5.

- [ ] **Step 4: Test help output**

Run: `swift run h2t-snap --help 2>&1`
Expected: Shows all subcommands (list, capture, click, dclick, rclick, mclick, type, hover).

Run: `swift run h2t-snap capture --help 2>&1`
Expected: Shows capture options.

- [ ] **Step 5: Test error handling**

Run: `swift run h2t-snap capture --title "NONEXISTENT_WINDOW_99999" 2>&1; echo "exit: $?"`
Expected: Error message on stderr, exit code 1.

- [ ] **Step 6: Build release binary**

Run: `swift build -c release 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

Run: `ls -lh .build/release/h2t-snap 2>&1`
Expected: Binary exists, ~2-4 MB.

- [ ] **Step 7: Test release binary**

Run: `.build/release/h2t-snap list 2>&1 | head -5`
Expected: Same JSON output as debug build.

- [ ] **Step 8: Commit any fixes if needed, then final commit**

```bash
git add -A
git commit -m "feat(macos): integration verified — list, capture, click, type, hover working"
```

---

### Task 10: Install + Update gitignore/README

**Files:**
- Modify: `README.md` (add macOS section)

- [ ] **Step 1: Install binary to /usr/local/bin**

Run: `cp .build/release/h2t-snap /usr/local/bin/h2t-snap && h2t-snap --version`
Expected: `0.1.0`

- [ ] **Step 2: Verify installed binary**

Run: `h2t-snap list 2>&1 | head -5`
Expected: JSON output from system-installed binary.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: add macOS build/install instructions to README"
```
