import AppKit
import Foundation

enum AppControl {
    struct AppInfo: Codable {
        let name: String
        let pid: Int32
        let bundleId: String?
        let isActive: Bool
    }

    static func list() -> [AppInfo] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .map { AppInfo(
                name: $0.localizedName ?? "?",
                pid: $0.processIdentifier,
                bundleId: $0.bundleIdentifier,
                isActive: $0.isActive
            )}
    }

    static func find(_ name: String) -> NSRunningApplication? {
        let n = name.lowercased()
        return NSWorkspace.shared.runningApplications.first {
            $0.activationPolicy == .regular &&
            ($0.localizedName?.lowercased() == n || $0.bundleIdentifier?.lowercased() == n)
        }
    }

    static func activate(_ name: String) throws {
        guard let app = find(name) else { throw SteerError.appNotFound(name) }
        guard app.activate() else { throw SteerError.windowActionFailed("activate", name) }
    }

    @MainActor static func launch(_ name: String) async throws {
        if find(name) != nil { try activate(name); return }
        let fm = FileManager.default
        let roots = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                     NSHomeDirectory() + "/Applications"]
        let pathURL = roots.map { URL(fileURLWithPath: $0).appendingPathComponent(name.hasSuffix(".app") ? name : name + ".app") }
            .first { fm.fileExists(atPath: $0.path) }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) ?? pathURL else {
            throw SteerError.appNotFound(name)
        }
        _ = try await ScreenCapture.withTimeout(operation: "App launch (\(name))") {
            try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    static func frontmost() -> NSRunningApplication? {
        NSWorkspace.shared.frontmostApplication
    }
}
