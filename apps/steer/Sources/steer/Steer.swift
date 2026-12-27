import ArgumentParser
import Darwin
import Foundation

@main
struct Steer: AsyncParsableCommand {
    static let version = "0.3.0"
    static let configuration = CommandConfiguration(
        commandName: "steer",
        abstract: "macOS automation CLI for AI agents. Eyes and hands on your Mac.",
        version: version,
        subcommands: [See.self, Click.self, Type.self, Hotkey.self, Scroll.self, Drag.self,
                      Apps.self, Screens.self, Window.self, OcrCommand.self, Focus.self,
                      Find.self, Clipboard.self, Wait.self, Doctor.self]
    )

    static func main() async {
        do {
            var command = try parseAsRoot()
            if var asyncCommand = command as? AsyncParsableCommand {
                try await asyncCommand.run()
            } else { try command.run() }
            fflush(stdout)
            fflush(stderr)
            Foundation.exit(EXIT_SUCCESS)
        } catch {
            if CommandLine.arguments.contains("--json"), exitCode(for: error) != .success {
                try? Output.json(["ok": false, "error": message(for: error)])
            }
            fflush(stdout)
            fflush(stderr)
            exit(withError: error)
        }
    }
}
