import AppKit
import ApplicationServices

enum Permissions {
    static func requireAccessibility() throws {
        guard AXIsProcessTrusted() else {
            throw SteerError.permissionDenied("Accessibility; run steer doctor --request --json on the target Mac")
        }
    }

    static func requireScreenRecording() throws {
        guard CGPreflightScreenCaptureAccess() else {
            throw SteerError.permissionDenied("Screen Recording; run steer doctor --request --json on the target Mac")
        }
    }
}
