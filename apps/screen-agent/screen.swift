// Stream the main display, or one window, as JPEG frames on stdout until stdout closes.
//
//     screen [window id]
//
// Each record is a 4 byte big endian length, then that many bytes of JPEG. A length of 0
// means the screen has not changed. One stream stays open for the whole session, so it runs
// next to a QuickTime recording. Starting `screencapture` for every frame did not: each start
// looks the display up again, and macOS gives up on that after one second.
//
// Exit code 2 means trying again will not help. Any other exit can be retried.
import AppKit
import CoreImage
import ScreenCaptureKit

func stop(_ message: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

func locked() -> Bool {
    (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
}

func send(_ data: Data) {
    var size = UInt32(data.count).bigEndian
    let record = Data(bytes: &size, count: 4) + data
    record.withUnsafeBytes { bytes in
        var sent = 0
        while sent < bytes.count {
            let count = write(1, bytes.baseAddress! + sent, bytes.count - sent)
            if count <= 0 { exit(0) }
            sent += count
        }
    }
}

final class Output: NSObject, SCStreamOutput, SCStreamDelegate {
    let context = CIContext()
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let quality = [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.9]

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if locked() { stop("The screen is locked.", 2) }
        let info = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
        guard let raw = info?.first?[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else { return }
        if status == .idle { return send(Data()) }
        guard status == .complete, let pixels = buffer.imageBuffer,
              let jpeg = context.jpegRepresentation(of: CIImage(cvPixelBuffer: pixels), colorSpace: space, options: quality)
        else { return }
        send(jpeg)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let stopped = (error as NSError).code == SCStreamError.Code.userStopped.rawValue
        stop(stopped ? "Screen sharing was stopped from the menu bar." : "Screen stream stopped: \(error.localizedDescription)", stopped ? 2 : 1)
    }
}

signal(SIGPIPE, SIG_DFL)
_ = NSApplication.shared  // connects to the window server, which ScreenCaptureKit needs
if locked() { stop("Unlock the macOS desktop before starting.", 2) }
guard CGPreflightScreenCaptureAccess() else { stop("Grant Screen Recording permission.", 2) }
let output = Output()
var running: SCStream?

Task {
    do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let filter: SCContentFilter
        if CommandLine.arguments.count > 1 {
            guard let window = content.windows.first(where: { String($0.windowID) == CommandLine.arguments[1] })
            else { stop("Window is unavailable. List windows again on the capture Mac.", 2) }
            filter = SCContentFilter(desktopIndependentWindow: window)
        } else {
            guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
            else { stop("The main display was not found.", 1) }
            filter = SCContentFilter(display: display, excludingWindows: [])
        }
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        config.minimumFrameInterval = CMTime(value: 1, timescale: 4)  // the highest --fps
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let stream = SCStream(filter: filter, configuration: config, delegate: output)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: DispatchQueue(label: "frames"))
        try await stream.startCapture()
        running = stream
    } catch {
        stop("Screen stream did not start: \(error.localizedDescription)", 1)
    }
}
RunLoop.main.run()
