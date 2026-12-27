import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit
import UniformTypeIdentifiers

struct CaptureGeometry: Codable {
    let originX: Double
    let originY: Double
    let widthPoints: Double
    let heightPoints: Double
    let pixelWidth: Int
    let pixelHeight: Int
    var coordinateSpace = "global-screen-points"

    func point(x: Double, y: Double) throws -> CGPoint {
        guard x.isFinite, y.isFinite, x >= 0, y >= 0,
              x < Double(pixelWidth), y < Double(pixelHeight),
              pixelWidth > 0, pixelHeight > 0 else {
            throw SteerError.captureFailure("Pixel coordinates are outside the original screenshot")
        }
        return CGPoint(x: originX + x * widthPoints / Double(pixelWidth),
                       y: originY + y * heightPoints / Double(pixelHeight))
    }
}

struct CapturedImage {
    let image: CGImage
    let geometry: CaptureGeometry
}

private final class TimeoutGate<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private let continuation: CheckedContinuation<T, Error>

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func complete(_ result: Result<T, Error>) {
        lock.lock()
        let shouldResume = !finished
        finished = true
        lock.unlock()
        if shouldResume {
            continuation.resume(with: result)
        }
    }
}

enum ScreenCapture {
    static let defaultTimeoutSeconds: Double = 15

    static func withTimeout<T>(
        seconds: Double = defaultTimeoutSeconds,
        operation: String,
        _ work: @escaping @MainActor () async throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let gate = TimeoutGate(continuation)
            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
            timer.schedule(deadline: .now() + seconds)
            timer.setEventHandler {
                timer.cancel()
                gate.complete(.failure(SteerError.captureFailure("\(operation) timed out after \(Int(ceil(seconds)))s (replayd/ScreenCaptureKit unresponsive)")))
            }
            timer.resume()

            Task { @MainActor in
                do {
                    let value = try await work()
                    timer.cancel()
                    gate.complete(.success(value))
                } catch {
                    timer.cancel()
                    gate.complete(.failure(error))
                }
            }
        }
    }

    @MainActor static func captureApp(_ app: NSRunningApplication) async throws -> CapturedImage {
        try Permissions.requireScreenRecording()
        let appName = app.localizedName ?? "unknown"
        return try await withTimeout(operation: "App capture (\(appName))") {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let ordered = windowBounds(for: app)
            guard let selected = ordered.first(where: { $0.windowHeight > 40 && $0.windowWidth > 40 }),
                  let window = content.windows.first(where: { $0.windowID == selected.windowID }) else {
                throw SteerError.windowNotFound(appName)
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            return try await capture(filter: filter, bounds: window.frame)
        }
    }

    @MainActor static func captureScreen(index: Int) async throws -> CapturedImage {
        try Permissions.requireScreenRecording()
        let screens = NSScreen.screens
        guard screens.indices.contains(index) else {
            throw SteerError.screenNotFound(index, available: screens.count)
        }
        let id = screens[index].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
        return try await withTimeout(operation: "Screen capture (screen \(index))") {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == id }) else {
                throw SteerError.screenNotFound(index, available: content.displays.count)
            }
            return try await capture(filter: SCContentFilter(display: display, excludingWindows: []),
                                     bounds: CGDisplayBounds(id))
        }
    }

    @MainActor private static func capture(filter: SCContentFilter, bounds: CGRect) async throws -> CapturedImage {
        let config = SCStreamConfiguration()
        let scale = Double(filter.pointPixelScale)
        config.width = max(1, Int((bounds.width * scale).rounded()))
        config.height = max(1, Int((bounds.height * scale).rounded()))
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return CapturedImage(image: image, geometry: CaptureGeometry(
            originX: bounds.minX, originY: bounds.minY,
            widthPoints: bounds.width, heightPoints: bounds.height,
            pixelWidth: image.width, pixelHeight: image.height))
    }

    static func listScreens() -> [ScreenInfo] {
        NSScreen.screens.enumerated().map { i, screen in
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
            let bounds = CGDisplayBounds(id)
            return ScreenInfo(index: i, name: screen.localizedName,
                              width: Int(bounds.width), height: Int(bounds.height),
                              originX: Int(bounds.minX), originY: Int(bounds.minY),
                              isMain: id == CGMainDisplayID(), scaleFactor: screen.backingScaleFactor)
        }
    }

    static func screenInfo(index: Int) -> ScreenInfo? {
        listScreens().first { $0.index == index }
    }

    static func coordinate(x: Double, y: Double, screen: Int?, snapshot: String?) throws -> CGPoint {
        guard x.isFinite, y.isFinite else { throw SteerError.captureFailure("Coordinates must be finite") }
        if let snapshot {
            guard screen == nil else { throw SteerError.captureFailure("Use either --screen or --snapshot for pixels") }
            guard let geometry = ElementStore.geometry(id: snapshot) else {
                throw SteerError.captureFailure("Snapshot has no screenshot geometry: \(snapshot)")
            }
            return try geometry.point(x: x, y: y)
        }
        if let screen {
            guard let info = screenInfo(index: screen) else {
                throw SteerError.screenNotFound(screen, available: listScreens().count)
            }
            let geometry = CaptureGeometry(originX: Double(info.originX), originY: Double(info.originY),
                widthPoints: Double(info.width), heightPoints: Double(info.height),
                pixelWidth: Int(Double(info.width) * info.scaleFactor), pixelHeight: Int(Double(info.height) * info.scaleFactor))
            return try geometry.point(x: x, y: y)
        }
        return CGPoint(x: x, y: y)
    }

    struct WindowBounds: Codable {
        let windowX: Int
        let windowY: Int
        let windowWidth: Int
        let windowHeight: Int
        let windowTitle: String?
        let windowID: UInt32
    }

    static func windowBounds(for app: NSRunningApplication) -> [WindowBounds] {
        let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] ?? []
        return list.compactMap { win -> WindowBounds? in
            guard (win[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier,
                  let bounds = win[kCGWindowBounds as String] as? [String: CGFloat],
                  let wid = win[kCGWindowNumber as String] as? CGWindowID else { return nil }
            let w = bounds["Width"] ?? 0
            let h = bounds["Height"] ?? 0
            guard w > 1 && h > 1, (win[kCGWindowLayer as String] as? Int) == 0 else { return nil }
            return WindowBounds(
                windowX: Int(bounds["X"] ?? 0), windowY: Int(bounds["Y"] ?? 0),
                windowWidth: Int(w), windowHeight: Int(h),
                windowTitle: win[kCGWindowName as String] as? String,
                windowID: wid
            )
        }
    }

    static func savePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil
        ) else { throw SteerError.captureFailure("Cannot create image dest") }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw SteerError.captureFailure("Failed to write PNG")
        }
    }
}
