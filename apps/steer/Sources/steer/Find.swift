import ArgumentParser
import Foundation

struct Find: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Search elements by text in the latest snapshot."
    )

    @Argument(help: "Text to search for (case-insensitive, partial match)")
    var query: String

    @Option(name: .long, help: "Snapshot ID to search in")
    var snapshot: String?

    @Flag(name: .long, help: "Exact match only")
    var exact = false

    @Flag(name: .long, help: "Output JSON")
    var json = false

    func run() throws {
        let (snapId, els) = try ElementStore.selected(snapshot)

        let lq = query.lowercased()
        let matches: [UIElement]
        if exact {
            matches = els.filter { $0.label.lowercased() == lq || ($0.value?.lowercased() == lq) }
        } else {
            matches = els.filter { $0.label.lowercased().contains(lq) || ($0.value?.lowercased().contains(lq) ?? false) }
        }

        if json {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let mJson = (try? String(data: enc.encode(matches), encoding: .utf8)) ?? "[]"
            print(try Output.string(["snapshot": "\(snapId)", "query": "\(query)", "count": matches.count, "matches": try JSONSerialization.jsonObject(with: Data(mJson.utf8))]))
        } else {
            print("snapshot: \(snapId)")
            print("query: \"\(query)\"")
            print("matches: \(matches.count)")
            print("")
            if matches.isEmpty {
                print("  (no matches)")
            } else {
                for el in matches {
                    let lbl = el.label.isEmpty ? (el.value ?? "") : el.label
                    let t = String(lbl.prefix(50))
                    print("  \(el.id.padding(toLength: 6, withPad: " ", startingAt: 0)) \(el.role.padding(toLength: 14, withPad: " ", startingAt: 0)) \"\(t)\"  (\(el.x),\(el.y) \(el.width)x\(el.height))")
                }
            }
        }
    }
}
