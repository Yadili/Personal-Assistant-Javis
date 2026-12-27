import ArgumentParser
import AppKit
import Foundation

struct See: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Capture screenshot and Accessibility tree with explicit coordinate metadata.")
    @Option(help: "Target app (default: frontmost)") var app: String?
    @Option(help: "Display index; cannot combine with --app") var screen: Int?
    @Flag(help: "Add Vision OCR elements to the Accessibility tree") var ocr = false
    @Flag(help: "Read Accessibility only, without a screenshot") var axOnly = false
    @Option(help: "Filter displayed elements by role") var role: String?
    @Flag(help: "Output JSON") var json = false

    func validate() throws {
        if screen != nil && app != nil { throw ValidationError("Use --app or --screen, not both") }
        if axOnly && (screen != nil || ocr) { throw ValidationError("--ax-only requires an app and cannot use --screen or --ocr") }
    }

    @MainActor func run() async throws {
        let capture: CapturedImage?
        let appName: String
        var elements: [UIElement] = []
        var windows: [ScreenCapture.WindowBounds] = []
        if let screen {
            capture = try await ScreenCapture.captureScreen(index: screen)
            appName = "screen-\(screen)"
        } else {
            guard let target = app.flatMap({ AppControl.find($0) }) ?? (app == nil ? AppControl.frontmost() : nil) else {
                throw SteerError.appNotFound(app ?? "(no frontmost)")
            }
            appName = target.localizedName ?? "?"
            if axOnly { try Permissions.requireAccessibility() }
            capture = axOnly ? nil : try await ScreenCapture.captureApp(target)
            if AccessibilityTree.isAccessibilityGranted() { elements = AccessibilityTree.walk(app: target) }
            windows = ScreenCapture.windowBounds(for: target)
        }
        if ocr, let capture {
            elements += OCR.toElements(try OCR.recognize(image: capture.image), geometry: capture.geometry)
        }
        let id = String(UUID().uuidString.prefix(8).lowercased())
        try FileManager.default.createDirectory(at: ElementStore.dir, withIntermediateDirectories: true)
        var path: String?
        if let capture {
            let url = ElementStore.dir.appendingPathComponent("\(id).png")
            try ScreenCapture.savePNG(capture.image, to: url)
            path = url.path
        }
        try ElementStore.save(id: id, elements: elements, geometry: capture?.geometry)
        let displayed = role.map { wanted in elements.filter { $0.role.localizedCaseInsensitiveContains(wanted) } } ?? elements
        let result: [String: Any] = [
            "snapshot": id, "app": appName, "screenshot": path as Any? ?? NSNull(),
            "evidence": axOnly ? "accessibility" : (ocr ? "screenshot+accessibility+ocr" : "screenshot+accessibility"),
            "captureBackend": capture == nil ? NSNull() : "ScreenCaptureKit/SCScreenshotManager",
            "geometry": try capture.map { try Output.object($0.geometry) } ?? NSNull(),
            "elementCoordinateSpace": "global-screen-points", "count": displayed.count,
            "accessibilityGranted": AccessibilityTree.isAccessibilityGranted(),
            "windows": try Output.object(windows), "elements": try Output.object(displayed)
        ]
        if json { try Output.json(result) }
        else {
            print("snapshot: \(id)\napp: \(appName)\nscreenshot: \(path ?? "none (Accessibility only)")")
            for el in displayed { print("  \(el.id) \(el.role) \(el.label.isEmpty ? (el.value ?? "") : el.label) (\(el.x),\(el.y))") }
        }
    }
}
