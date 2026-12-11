// The game's preferences: a registry in XML that the Feral layer reads at start.
// The launcher sets three values in it so that the Carbon options dialog and the
// specification alert do not show. Nothing else in the file is changed.
//
// The game replaces a file that it cannot read with its defaults, so the edit
// keeps the game's own layout line for line and does not write the file again
// through an XML library.

import Foundation

enum GamePreferences {
    struct Switch: Equatable {
        let key: [String]
        let name: String
        let value: Int
    }

    enum Failure: LocalizedError {
        case unreadable, unrecognized

        var errorDescription: String? {
            switch self {
            case .unreadable: "The game's preferences file is not text. It was not changed."
            case .unrecognized: "The game's preferences file has a layout the launcher does not know. It was not changed."
            }
        }
    }

    static let setup = ["HKEY_CURRENT_USER", "Software", "Square Enix Ltd.",
                        "Deus Ex Human Revolution - Directors Cut", "Setup"]

    static let switches = [
        Switch(key: setup, name: "GameOptionsDialogShouldShow", value: 0),
        Switch(key: setup, name: "GameOptionsDialogShown", value: 1),
        Switch(key: setup + ["SpecificationAlerts"], name: "SeenSpecificationAlertUUIDDocsAndControls", value: 1),
    ]

    static let roots = ["HKEY_CLASSES_ROOT", "HKEY_CURRENT_CONFIG", "HKEY_CURRENT_USER",
                        "HKEY_LOCAL_MACHINE", "HKEY_USERS"]

    static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Feral Interactive/Deus Ex Human Revolution - Directors Cut/Preferences Data")
    }

    static var backupURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("Preferences Data.launcher-backup")
    }

    /// The file for a game that has never run: the root keys and the switches.
    static var minimal: String {
        var lines = ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<registry>"]
        for root in roots {
            lines += ["    <key name=\"\(root)\">", "    </key>"]
        }
        lines += ["</registry>", ""]
        // The switches are known to fit this text.
        return (try? edit(lines.joined(separator: "\n")).text) ?? ""
    }

    /// The text with the switches set, or nil when they are set already.
    static func patched(_ text: String) throws -> String? {
        let result = try edit(text)
        return result.changed.isEmpty ? nil : result.text
    }

    /// The switches that are not yet set in the text.
    static func pending(_ text: String) throws -> [Switch] {
        try edit(text).changed
    }

    /// Sets the switches in the game's file. Gives the names of the values it
    /// changed. Before a change, the file is copied to `backupURL`.
    @discardableResult
    static func apply(to file: URL = fileURL, backup: URL = backupURL) throws -> [String] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(minimal.utf8).write(to: file, options: .atomic)
            return switches.map(\.name)
        }
        guard let text = String(data: try Data(contentsOf: file), encoding: .utf8) else {
            throw Failure.unreadable
        }
        let result = try edit(text)
        guard !result.changed.isEmpty else { return [] }
        let permissions = try manager.attributesOfItem(atPath: file.path)[.posixPermissions]
        if manager.fileExists(atPath: backup.path) { try manager.removeItem(at: backup) }
        try manager.copyItem(at: file, to: backup)
        try Data(result.text.utf8).write(to: file, options: .atomic)
        if let permissions {
            try manager.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
        }
        return result.changed.map(\.name)
    }

    // MARK: - The edit

    private enum Line {
        case open(String), close, value(String), other
    }

    private static func kind(_ line: String) throws -> Line {
        let body = line.trimmingCharacters(in: .whitespaces)
        if body == "</key>" { return .close }
        if body.hasPrefix("<key name=\"") {
            // A key on one line (`<key name="x"/>`) is not something the game writes.
            guard body.hasSuffix("\">"), !body.hasSuffix("/>") else { throw Failure.unrecognized }
            return .open(String(body.dropFirst(11).dropLast(2)))
        }
        if body.hasPrefix("<value name=\"") {
            let rest = body.dropFirst(13)
            guard let end = rest.firstIndex(of: "\"") else { throw Failure.unrecognized }
            return .value(String(rest[..<end]))
        }
        return .other
    }

    private static func indent(of line: String) -> String {
        String(line.prefix { $0 == " " || $0 == "\t" })
    }

    /// The lines that open and close the key at `path`. An empty path is the registry.
    private static func span(of path: [String], in lines: [String]) throws -> (open: Int, close: Int)? {
        if path.isEmpty {
            guard let open = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "<registry>" }),
                  let close = lines.lastIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "</registry>" }),
                  open < close else { throw Failure.unrecognized }
            return (open, close)
        }
        var stack: [String] = []
        var open: Int?
        for (index, line) in lines.enumerated() {
            switch try kind(line) {
            case .open(let name):
                stack.append(name)
                if open == nil, stack == path { open = index }
            case .close:
                guard !stack.isEmpty else { throw Failure.unrecognized }
                if let open, stack == path { return (open, index) }
                stack.removeLast()
            case .value, .other:
                break
            }
        }
        guard stack.isEmpty, open == nil else { throw Failure.unrecognized }
        return nil
    }

    /// The lines directly in a key (not those of the keys in it).
    private static func children(of span: (open: Int, close: Int), in lines: [String]) throws -> [(index: Int, line: Line)] {
        var depth = 0
        var found: [(Int, Line)] = []
        guard span.open + 1 < span.close else { return [] }
        for index in (span.open + 1)..<span.close {
            let line = try kind(lines[index])
            switch line {
            case .open:
                if depth == 0 { found.append((index, line)) }
                depth += 1
            case .close:
                depth -= 1
            case .value:
                if depth == 0 { found.append((index, line)) }
            case .other:
                break
            }
        }
        return found
    }

    // The game writes names in this order: "CardVendorID" comes before "CGScreenshotName".
    private static func precedes(_ a: String, _ b: String) -> Bool {
        a.lowercased() < b.lowercased()
    }

    private static func childIndent(of span: (open: Int, close: Int), path: [String], in lines: [String]) -> String {
        path.isEmpty ? "    " : indent(of: lines[span.open]) + "    "
    }

    private static func ensureKey(_ path: [String], in lines: inout [String]) throws {
        for depth in 1...path.count {
            let prefix = Array(path.prefix(depth))
            if try span(of: prefix, in: lines) != nil { continue }
            let parentPath = Array(prefix.dropLast())
            guard let parent = try span(of: parentPath, in: lines) else { throw Failure.unrecognized }
            let name = prefix[depth - 1]
            // Keys come after the values of their parent, in name order.
            var position = parent.close
            for child in try children(of: parent, in: lines) {
                if case .open(let other) = child.line, precedes(name, other) {
                    position = child.index
                    break
                }
            }
            let space = childIndent(of: parent, path: parentPath, in: lines)
            lines.insert(contentsOf: ["\(space)<key name=\"\(name)\">", "\(space)</key>"], at: position)
        }
    }

    private static func set(_ item: Switch, in lines: inout [String]) throws -> Bool {
        try ensureKey(item.key, in: &lines)
        guard let key = try span(of: item.key, in: lines) else { throw Failure.unrecognized }
        let space = childIndent(of: key, path: item.key, in: lines)
        let body = "<value name=\"\(item.name)\" type=\"integer\">\(item.value)</value>"
        var position = key.open + 1
        for child in try children(of: key, in: lines) {
            switch child.line {
            case .value(let name) where name == item.name:
                if lines[child.index].trimmingCharacters(in: .whitespaces) == body { return false }
                lines[child.index] = indent(of: lines[child.index]) + body
                return true
            case .value(let name):
                if precedes(name, item.name) { position = child.index + 1 }
            default:
                break
            }
        }
        lines.insert(space + body, at: position)
        return true
    }

    private static func edit(_ text: String) throws -> (text: String, changed: [Switch]) {
        let ending = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.components(separatedBy: ending)
        // Each key must be closed, also when no value needs a change.
        var depth = 0
        for line in lines {
            switch try kind(line) {
            case .open: depth += 1
            case .close: depth -= 1
            case .value, .other: break
            }
            guard depth >= 0 else { throw Failure.unrecognized }
        }
        guard depth == 0 else { throw Failure.unrecognized }
        var changed: [Switch] = []
        for item in switches where try set(item, in: &lines) {
            changed.append(item)
        }
        return (lines.joined(separator: ending), changed)
    }
}
