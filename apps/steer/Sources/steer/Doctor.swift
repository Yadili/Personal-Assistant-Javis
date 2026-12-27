import ArgumentParser
import AppKit
import ApplicationServices

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Report device identity, permissions, capture backend, and session readiness.")
    @Flag(help: "Ask macOS for missing Accessibility and Screen Recording permissions") var request = false
    @Flag(help: "Output JSON") var json = false

    func run() throws {
        if request {
            if !AXIsProcessTrusted() { AccessibilityTree.requestAccess() }
            if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        }
        let ax = AXIsProcessTrusted()
        let capture = CGPreflightScreenCaptureAccess()
        let screens = ScreenCapture.listScreens()
        let result: [String: Any] = [
            "version": Steer.version, "host": ProcessInfo.processInfo.hostName,
            "modelIdentifier": sysctlString("hw.model"), "chip": sysctlString("machdep.cpu.brand_string"),
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "executable": Bundle.main.executablePath ?? CommandLine.arguments[0],
            "sshSession": ProcessInfo.processInfo.environment["SSH_CONNECTION"] != nil,
            "permissions": ["accessibility": ax, "screenRecording": capture],
            "captureBackend": "ScreenCaptureKit/SCScreenshotManager",
            "screens": try Output.object(screens), "ready": ax && capture && !screens.isEmpty,
            "guidance": "Grant missing permissions in System Settings > Privacy & Security on this host. Over SSH, macOS may list sshd-keygen-wrapper. Retry from a new process after granting; do not edit TCC databases."
        ]
        if json { try Output.json(result) }
        else { print(try Output.string(result)) }
    }

    private func sysctlString(_ key: String) -> String {
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &bytes, &size, nil, 0) == 0 else { return "unknown" }
        return String(cString: bytes)
    }
}
