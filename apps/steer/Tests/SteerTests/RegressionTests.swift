import XCTest
@testable import steer

final class RegressionTests: XCTestCase {
    func testJSONRoundTrip() throws {
        let text = "button \"quoted\"\nline\ttab\\path 🧪"
        let result = try Output.string(["text": text, "ok": true])
        let decoded = try JSONSerialization.jsonObject(with: Data(result.utf8)) as! [String: Any]
        XCTAssertEqual(decoded["text"] as? String, text)
    }

    func testRetinaWindowMapping() throws {
        let geometry = CaptureGeometry(originX: 160, originY: 273, widthPoints: 723,
            heightPoints: 666, pixelWidth: 1446, pixelHeight: 1332)
        let point = try geometry.point(x: 200, y: 100)
        XCTAssertEqual(point.x, 260); XCTAssertEqual(point.y, 323)
        let elements = OCR.toElements([OCRResult(text: "Storage", confidence: 1,
            x: 200, y: 100, width: 160, height: 32)], geometry: geometry)
        XCTAssertEqual(elements[0].centerX, 300); XCTAssertEqual(elements[0].centerY, 331)
        XCTAssertThrowsError(try geometry.point(x: 1446, y: 0))
        XCTAssertThrowsError(try geometry.point(x: .nan, y: 0))
    }

    func testNegativeDisplayOrigin() throws {
        let geometry = CaptureGeometry(originX: -1487, originY: -1440, widthPoints: 5120,
            heightPoints: 1440, pixelWidth: 5120, pixelHeight: 1440)
        let point = try geometry.point(x: 100, y: 100)
        XCTAssertEqual(point.x, -1387); XCTAssertEqual(point.y, -1340)
    }

    func testSnapshotSelectionAndEmptyInvalidation() throws {
        let original = ElementStore.dir
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        ElementStore.dir = temp
        defer { ElementStore.dir = original; try? FileManager.default.removeItem(at: temp) }
        let el = UIElement(id: "S1", role: "statictext", label: "internal.identifier", value: "General",
                           x: 0, y: 0, width: 100, height: 20, isEnabled: true, depth: 0)
        try ElementStore.save(id: "zzzz", elements: [el])
        XCTAssertEqual(try ElementStore.resolve("General").id, "S1")
        XCTAssertThrowsError(try ElementStore.resolve("S1", snap: "missing"))
        try ElementStore.save(id: "aaaa", elements: [])
        XCTAssertEqual(ElementStore.latest()?.0, "aaaa")
        XCTAssertThrowsError(try ElementStore.resolve("S1"))
        XCTAssertFalse(ElementStore.validID("../outside"))
    }

    func testAmbiguousLabelsFail() throws {
        let original = ElementStore.dir
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        ElementStore.dir = temp
        defer { ElementStore.dir = original; try? FileManager.default.removeItem(at: temp) }
        let elements = (1...2).map { UIElement(id: "B\($0)", role: "button", label: "Show Detail", value: nil,
            x: 0, y: 0, width: 20, height: 20, isEnabled: true, depth: 0) }
        try ElementStore.save(id: "test", elements: elements)
        XCTAssertThrowsError(try ElementStore.resolve("Show Detail"))
        XCTAssertEqual(try ElementStore.resolve("B2").id, "B2")
    }

    func testInvalidInputFailsBeforeEvents() throws {
        XCTAssertThrowsError(try Keyboard.hotkey("cmd+not-a-key"))
        XCTAssertThrowsError(try Keyboard.parseModifiers("cmd+bogus"))
        XCTAssertThrowsError(try Drag.parse(["--from-x", "0", "--from-y", "0", "--to-x", "1", "--to-y", "1", "--steps", "0"]))
        XCTAssertThrowsError(try Wait.parse(["--app", "Finder", "--interval", "0"]))
        XCTAssertThrowsError(try OcrCommand.parse(["--image", "/tmp/image.png", "--store"]))
        XCTAssertThrowsError(try See.parse(["--app", "Finder", "--screen", "0"]))
    }

    func testAsyncTimeoutSucceedsAndBoundsHangs() async throws {
        let value = try await ScreenCapture.withTimeout(seconds: 1.0, operation: "Fast op") {
            return 42
        }
        XCTAssertEqual(value, 42)

        do {
            _ = try await ScreenCapture.withTimeout(seconds: 0.1, operation: "Stalled op") {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                return 1
            }
            XCTFail("Expected timeout error")
        } catch let error as SteerError {
            XCTAssertTrue(error.localizedDescription.contains("timed out"))
        }
    }
}
