import AppKit

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard (CGSessionCopyCurrentDictionary() as? [String:Any])?["CGSSessionScreenIsLocked"] as? Bool != true else {
    stop("Unlock the macOS desktop before starting.")
}
guard CGPreflightScreenCaptureAccess() else { stop("Grant Screen Recording permission.") }
if CommandLine.arguments.count == 1 { exit(0) }
let action = CommandLine.arguments[1]
guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] else {
    stop("Cannot enumerate windows.")
}
let visible = windows.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
if action == "windows" || action == "select" {
    for window in visible {
        guard let id = window[kCGWindowNumber as String] as? Int,
              let app = window[kCGWindowOwnerName as String] as? String,
              let bounds = window[kCGWindowBounds as String] as? [String:Any],
              let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int,
              width > 1, height > 1 else { continue }
        if action == "windows" {
            print("\(id)  \(app)  \(width)x\(height)  at (\(bounds["X"] ?? "?"), \(bounds["Y"] ?? "?"))")
        } else if CommandLine.arguments.count == 3 && String(id) == CommandLine.arguments[2] {
            print(id)
            exit(0)
        }
    }
    if action == "select" { stop("Window is unavailable. List windows again on the capture Mac.") }
    exit(0)
}
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").first,
      let window = visible.first(where: {
          ($0[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier
      }), let id = window[kCGWindowNumber as String] as? Int else { stop("Calculator is not visible.") }

if action == "window" {
    print(id)
    exit(0)
}
guard AXIsProcessTrusted() else { stop("Grant Accessibility permission for the demo.") }
guard CommandLine.arguments.count == 3, String(id) == CommandLine.arguments[2],
      app.isActive else { stop("Calculator focus or window changed. Stopping.") }
// Send only the demo's keys and only to Calculator.
let keys: [String: CGKeyCode] = [
    "clear": 53, "enter": 36, "+": 24, "-": 27, "*": 28,
    "0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23,
    "6": 22, "7": 26, "8": 28, "9": 25
]
guard let key = keys[action] else { stop("Unexpected Calculator key.") }
for down in [true, false] {
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else {
        stop("Cannot create key event.")
    }
    event.flags = ["+", "*"].contains(action) ? .maskShift : []
    event.postToPid(app.processIdentifier)
    usleep(40000)
}
