import Foundation

enum ElementStore {
    static var dir = FileManager.default.temporaryDirectory.appendingPathComponent("steer")

    static func save(id: String, elements: [UIElement], geometry: CaptureGeometry? = nil) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder().encode(elements).write(to: dir.appendingPathComponent("\(id).json"), options: .atomic)
        if let geometry {
            try JSONEncoder().encode(geometry).write(to: dir.appendingPathComponent("\(id).geometry"), options: .atomic)
        }
        // Empty observations must invalidate older targets too.
        try Data(id.utf8).write(to: dir.appendingPathComponent("latest"), options: .atomic)
    }

    static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    static func load(id: String) -> [UIElement]? {
        guard validID(id), let data = try? Data(contentsOf: dir.appendingPathComponent("\(id).json")) else { return nil }
        return try? JSONDecoder().decode([UIElement].self, from: data)
    }

    static func geometry(id: String) -> CaptureGeometry? {
        guard validID(id), let data = try? Data(contentsOf: dir.appendingPathComponent("\(id).geometry")) else { return nil }
        return try? JSONDecoder().decode(CaptureGeometry.self, from: data)
    }

    static func latest() -> (String, [UIElement])? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("latest")),
              let id = String(data: data, encoding: .utf8), let elements = load(id: id) else { return nil }
        return (id, elements)
    }

    static func selected(_ id: String?) throws -> (String, [UIElement]) {
        if let id {
            guard let elements = load(id: id) else { throw SteerError.elementNotFound("Snapshot \(id); capture again") }
            return (id, elements)
        }
        guard let latest = latest() else { throw SteerError.noSnapshot }
        return latest
    }

    static func matches(_ element: UIElement, query: String, exact: Bool) -> Bool {
        let q = query.lowercased()
        let fields = [element.label, element.value ?? ""].map { $0.lowercased() }
        return exact ? fields.contains(q) : fields.contains { $0.contains(q) }
    }

    static func resolve(_ query: String, snap: String? = nil) throws -> UIElement {
        guard !query.isEmpty else { throw SteerError.elementNotFound("empty query") }
        let elements = try selected(snap).1
        let idMatches = elements.filter { $0.id.lowercased() == query.lowercased() }
        let exact = elements.filter { matches($0, query: query, exact: true) }
        let partial = elements.filter { matches($0, query: query, exact: false) }
        let found = !idMatches.isEmpty ? idMatches : (!exact.isEmpty ? exact : partial)
        guard found.count == 1, let element = found.first else {
            throw SteerError.elementNotFound(found.isEmpty ? query : "Ambiguous '\(query)'; use a snapshot element ID")
        }
        guard element.isEnabled else { throw SteerError.elementNotFound("Disabled element \(query)") }
        return element
    }
}
