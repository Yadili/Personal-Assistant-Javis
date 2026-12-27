import ArgumentParser
import AppKit
import Foundation

struct OcrCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "ocr", abstract: "Recognize screenshot text; stored live targets map to global screen points.")
    @Option(help: "Existing PNG; offline OCR cannot create live click targets") var image: String?
    @Option(help: "Target app (default: frontmost)") var app: String?
    @Option(help: "Display index") var screen: Int?
    @Option(help: "Minimum confidence, 0 through 1") var confidence: Float = 0.5
    @Flag(help: "Store live OCR as clickable snapshot elements") var store = false
    @Flag(help: "Output JSON") var json = false

    func validate() throws {
        if [image != nil, app != nil, screen != nil].filter({ $0 }).count > 1 {
            throw ValidationError("Choose one of --image, --app, or --screen")
        }
        if image != nil && store { throw ValidationError("Offline --image has no live coordinate mapping; omit --store") }
        if !confidence.isFinite || !(0...1).contains(confidence) { throw ValidationError("Confidence must be between 0 and 1") }
    }

    @MainActor func run() async throws {
        let captured: CapturedImage?
        let cgImage: CGImage
        let appName: String
        if let image {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: image) as CFURL, nil),
                  let loaded = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw SteerError.captureFailure("Cannot load \(image)")
            }
            cgImage = loaded; captured = nil; appName = "offline-image"
        } else if let screen {
            let shot = try await ScreenCapture.captureScreen(index: screen)
            captured = shot; cgImage = shot.image; appName = "screen-\(screen)"
        } else {
            guard let target = app.flatMap({ AppControl.find($0) }) ?? (app == nil ? AppControl.frontmost() : nil) else {
                throw SteerError.appNotFound(app ?? "(no frontmost)")
            }
            let shot = try await ScreenCapture.captureApp(target)
            captured = shot; cgImage = shot.image; appName = target.localizedName ?? "?"
        }
        let results = try OCR.recognize(image: cgImage, minimumConfidence: confidence)
        let id = String(UUID().uuidString.prefix(8).lowercased())
        try FileManager.default.createDirectory(at: ElementStore.dir, withIntermediateDirectories: true)
        let path = ElementStore.dir.appendingPathComponent("\(id).png")
        try ScreenCapture.savePNG(cgImage, to: path)
        let elements = captured.map { OCR.toElements(results, geometry: $0.geometry) } ?? []
        if store { try ElementStore.save(id: id, elements: elements, geometry: captured?.geometry) }
        let result: [String: Any] = ["app": appName, "count": results.count,
            "snapshot": store ? id : NSNull(), "screenshot": path.path,
            "resultCoordinateSpace": "screenshot-pixels", "elementCoordinateSpace": "global-screen-points",
            "geometry": try captured.map { try Output.object($0.geometry) } ?? NSNull(),
            "results": try Output.object(results), "elements": try Output.object(store ? elements : [])]
        if json { try Output.json(result) }
        else { for r in results { print("\(r.text) (\(r.x),\(r.y))") }; print("screenshot: \(path.path)") }
    }
}
