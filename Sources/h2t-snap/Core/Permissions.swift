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
