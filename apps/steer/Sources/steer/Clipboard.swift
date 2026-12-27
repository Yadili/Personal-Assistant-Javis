import ArgumentParser
import Foundation

struct Clipboard: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Read or write the system clipboard."
    )

    @Argument(help: "Action: read | write")
    var action: String

    @Argument(help: "Text to write (for write action)")
    var text: String?

    @Option(name: .long, help: "Content type: text | image (default: text)")
    var type: String = "text"

    @Option(name: .long, help: "File path for image read/write")
    var file: String?

    @Flag(name: .long, help: "Output JSON")
    var json = false

    func run() throws {
        switch action.lowercased() {
        case "read":
            switch type.lowercased() {
            case "text":
                let content = ClipboardControl.readText()
                if json {
                    print(try Output.string(["action": "read", "type": "text", "content": content ?? "", "ok": true]))
                } else {
                    print(content ?? "(clipboard empty)")
                }
            case "image":
                let path = try ClipboardControl.readImage(saveTo: file)
                print(json ? try Output.string(["action": "read", "type": "image", "file": "\(path)", "ok": true]) : "Saved clipboard image to \(path)")
            default:
                throw ValidationError("Type must be: text, image")
            }
        case "write":
            switch type.lowercased() {
            case "text":
                guard let text = text else { throw ValidationError("Provide text to write") }
                ClipboardControl.writeText(text)
                if json {
                    print(try Output.string(["action": "write", "type": "text", "content": text, "ok": true]))
                } else {
                    print("Copied to clipboard: \"\(text.prefix(80))\(text.count > 80 ? "..." : "")\"")
                }
            case "image":
                guard let file = file else { throw ValidationError("Provide --file path for image write") }
                try ClipboardControl.writeImage(fromPath: file)
                print(json ? try Output.string(["action": "write", "type": "image", "file": "\(file)", "ok": true]) : "Copied image to clipboard from \(file)")
            default:
                throw ValidationError("Type must be: text, image")
            }
        default:
            throw ValidationError("Action must be: read, write")
        }
    }
}
