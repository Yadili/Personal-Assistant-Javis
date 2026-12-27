import AppKit

final class Delegate: NSObject, NSApplicationDelegate, NSTextFieldDelegate {
    var window: NSWindow!
    var status: NSTextField!
    var count = 0
    let report = URL(fileURLWithPath: "/tmp/steer-fixture-state.json")
    var field: NSTextField!
    var checkbox: NSButton!
    var scroll: NSScrollView!
    var savedClipboard: [[String: Data]] = []
    func applicationDidFinishLaunching(_ notification: Notification) {
        savedClipboard = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type.rawValue, $0) } })
        }
        window = NSWindow(contentRect: NSRect(x: 280, y: 280, width: 640, height: 480), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Steer capability test"
        window.isReleasedWhenClosed = false
        let content = window.contentView!
        let title = NSTextField(labelWithString: "Steer 0.3.0 — M4 capability test")
        title.frame = NSRect(x: 24, y: 424, width: 580, height: 30)
        title.font = NSFont.systemFont(ofSize: 22)
        content.addSubview(title)
        field = NSTextField(frame: NSRect(x: 24, y: 372, width: 580, height: 28))
        field.placeholderString = "Type test text here"
        field.setAccessibilityLabel("Test input")
        field.delegate = self
        content.addSubview(field)
        let button = NSButton(title: "Count click", target: self, action: #selector(clicked))
        button.frame = NSRect(x: 24, y: 318, width: 160, height: 32)
        content.addSubview(button)
        checkbox = NSButton(checkboxWithTitle: "Test checkbox", target: self, action: #selector(changed))
        checkbox.frame = NSRect(x: 220, y: 320, width: 200, height: 28)
        content.addSubview(checkbox)
        status = NSTextField(labelWithString: "Clicks: 0")
        status.frame = NSRect(x: 24, y: 278, width: 500, height: 24)
        content.addSubview(status)
        scroll = NSScrollView(frame: NSRect(x: 24, y: 24, width: 580, height: 240))
        scroll.hasVerticalScroller = true
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 560, height: 1500))
        text.isEditable = false
        text.string = (1...70).map { "Scroll row \($0) — visible test content" }.joined(separator: "\n")
        text.font = NSFont.systemFont(ofSize: 16)
        scroll.documentView = text
        content.addSubview(scroll)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        record()
    }
    func controlTextDidChange(_ notification: Notification) { record() }
    @objc func clicked() { count += 1; status.stringValue = "Clicks: \(count)"; record() }
    @objc func changed() { record() }
    func record() {
        let data: [String: Any] = ["text": field.stringValue, "clicks": count,
            "checked": checkbox.state == .on, "scrollY": scroll.contentView.bounds.origin.y]
        try? JSONSerialization.data(withJSONObject: data).write(to: report, options: .atomic)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let items = savedClipboard.map { values -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in values { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
            return item
        }
        pb.writeObjects(items)
    }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
