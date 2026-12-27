import ArgumentParser
import AppKit
import Foundation

struct Type: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "type",
        abstract: "Type text into the focused element, or click a target first."
    )

    @Argument(help: "Text to type")
    var text: String

    @Option(name: .long, help: "Target element ID or label — clicks to focus first")
    var into: String?

    @Option(name: .long, help: "Snapshot ID")
    var snapshot: String?

    @Flag(name: .long, help: "Clear field first (Cmd+A, Delete)")
    var clear = false

    @Flag(name: .long, help: "Output JSON")
    var json = false

    func run() throws {
        try Permissions.requireAccessibility()
        if let into = into {
            let el = try ElementStore.resolve(into, snap: snapshot)
            guard ["textfield", "textarea", "searchfield", "combobox"].contains(el.role) else {
                throw ValidationError("Target is not an editable text control")
            }
            MouseControl.click(x: Double(el.centerX), y: Double(el.centerY))
            usleep(100_000) // 100ms for focus
        }
        guard let app = AppControl.frontmost(), let focused = AccessibilityTree.focusedElement(app: app),
              ["textfield", "textarea", "searchfield", "combobox"].contains(focused.role) else {
            throw ValidationError("No editable text control is focused; focus it and check with steer focus")
        }
        if clear {
            try Keyboard.hotkey("cmd+a")
            usleep(50_000)
            try Keyboard.hotkey("delete")
            usleep(50_000)
        }
        Keyboard.typeText(text)

        if json {
            print(try Output.string(["action": "type", "text": text, "ok": true]))
        } else {
            print("Typed \"\(text)\"\(into != nil ? " into \(into!)" : "")")
        }
    }
}
