// The game's preferences: a registry in XML that the Feral layer reads at start.
// The launcher sets three values in it so that the Carbon options dialog and the
// specification alert do not show. Nothing else in the file is changed, except the
// screen mode (see `Display`) and, at the player's choice, Feral's performance
// overlay (see `performanceStats`) and its tracking of shader constants (see
// `sharedConstants`).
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

    /// Feral's IndirectX settings. The game reads `ShowPerformanceStats` here when
    /// it makes its renderer (0xa796f0): when it is not 0, an overlay shows the
    /// frames per second and the frame time (0xb73110). Other values in the key
    /// (`PerformanceStatsCorner` 0 to 5, `...Color`, `...Font`, `...FontSize`) set
    /// where and how it is drawn; the launcher leaves them alone.
    static let direct3DConfig = ["HKEY_CURRENT_USER", "Software", "IndirectX", "Direct3D", "Config"]
    static let performanceStats = "ShowPerformanceStats"
    /// In the same key. When it is 1, the game does not send the shared fragment
    /// shader constants to OpenGL again while they have not changed. The game's
    /// default is off. About 7% more frames per second in Detroit (findings.md).
    static let sharedConstants = "TrackSharedFragmentShaderConstState"

    static let screenDepth = 32
    
    /// A mode of the display, in points, with its refresh rate in Hz (0 when the
    /// display gives none).
    struct DisplayMode: Equatable {
        let width: Int
        let height: Int
        let refresh: Double
    }
    
    /// The display the game starts on. The options dialog that the launcher turns
    /// off is where a player picks the screen mode on a first start. Without it the
    /// game takes its own defaults (2048x1152, 16 bits, refresh 0 on this machine),
    /// and in fullscreen it finds no such mode: "Failed to initialize Direct3D with
    /// current settings". So when `ScreenW`, `ScreenH`, `ScreenR` and `ScreenD` do
    /// not name a mode of this display, they are set to its current mode.
    struct Display {
        let current: DisplayMode
        let modes: [DisplayMode]
    
        /// The game keeps a mode whose rate is within 0.4 Hz; `ScreenR` is Hz x 256.
        func has(width: Int, height: Int, rate: Int, depth: Int) -> Bool {
            depth == GamePreferences.screenDepth && (modes + [current]).contains {
                $0.width == width && $0.height == height && abs($0.refresh * 256 - Double(rate)) <= 0.4 * 256
            }
        }
    
        var switches: [Switch] {
            [Switch(key: GamePreferences.setup, name: "ScreenD", value: GamePreferences.screenDepth),
             Switch(key: GamePreferences.setup, name: "ScreenH", value: current.height),
             Switch(key: GamePreferences.setup, name: "ScreenR", value: Int((current.refresh * 256).rounded())),
             Switch(key: GamePreferences.setup, name: "ScreenW", value: current.width)]
        }
    }
    

    static let roots = ["HKEY_CLASSES_ROOT", "HKEY_CURRENT_CONFIG", "HKEY_CURRENT_USER",
                        "HKEY_LOCAL_MACHINE", "HKEY_USERS"]

    static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Feral Interactive/Deus Ex Human Revolution - Directors Cut/Preferences Data")
    }

    static var backupURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("Preferences Data.launcher-backup")
    }

    /// A registry with only the root keys.
    private static var empty: String {
        var lines = ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<registry>"]
        for root in roots {
            lines += ["    <key name=\"\(root)\">", "    </key>"]
        }
        lines += ["</registry>", ""]
        return lines.joined(separator: "\n")
    }

    /// The file for a game that has never run: the root keys and the switches.
    static var minimal: String { minimal(display: nil) }

    static func minimal(display: Display?, performanceStats: Bool = false, sharedConstants: Bool = false) -> String {
        // The switches are known to fit this text.
        (try? edit(empty, display: display, performanceStats: performanceStats, sharedConstants: sharedConstants).text) ?? ""
    }

    /// The text with the switches set, or nil when they are set already.
    static func patched(_ text: String, display: Display? = nil, performanceStats: Bool = false, sharedConstants: Bool = false) throws -> String? {
        let result = try edit(text, display: display, performanceStats: performanceStats, sharedConstants: sharedConstants)
        return result.changed.isEmpty ? nil : result.text
    }

    /// The switches that are not yet set in the text.
    static func pending(_ text: String, display: Display? = nil, performanceStats: Bool = false, sharedConstants: Bool = false) throws -> [Switch] {
        try edit(text, display: display, performanceStats: performanceStats, sharedConstants: sharedConstants).changed
    }

    /// Sets the switches in the game's file. Gives the names of the values it
    /// changed. Before a change, the file is copied to `backupURL`. With a display,
    /// the screen mode is set too when it is not one of the display's. The
    /// performance overlay and the tracking of constants are turned on or off as asked.
    @discardableResult
    static func apply(to file: URL = fileURL, backup: URL = backupURL, display: Display? = nil,
                      performanceStats: Bool = false, sharedConstants: Bool = false) throws -> [String] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else {
            let result = try edit(empty, display: display, performanceStats: performanceStats, sharedConstants: sharedConstants)
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(result.text.utf8).write(to: file, options: .atomic)
            return result.changed.map(\.name)
        }
        guard let text = String(data: try Data(contentsOf: file), encoding: .utf8) else {
            throw Failure.unreadable
        }
        let result = try edit(text, display: display, performanceStats: performanceStats, sharedConstants: sharedConstants)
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

    /// An integer value directly in the key at `path`, if there is one.
    private static func integer(_ name: String, in path: [String], lines: [String]) throws -> Int? {
        guard let key = try span(of: path, in: lines) else { return nil }
        for child in try children(of: key, in: lines) {
            guard case .value(let other) = child.line, other == name else { continue }
            let line = lines[child.index]
            guard line.contains("type=\"integer\">"),
                  let start = line.range(of: "\">", options: .backwards),
                  let end = line.range(of: "</value>") else { return nil }
            return Int(line[start.upperBound..<end.lowerBound])
        }
        return nil
    }

    /// Whether the screen mode in the file is one of the display's.
    private static func screenFits(_ display: Display, lines: [String]) throws -> Bool {
        let names = ["ScreenW", "ScreenH", "ScreenR", "ScreenD"]
        let values = try names.compactMap { try integer($0, in: setup, lines: lines) }
        return values.count == 4 && display.has(width: values[0], height: values[1], rate: values[2], depth: values[3])
    }

    private static func edit(_ text: String, display: Display? = nil,
                             performanceStats: Bool = false, sharedConstants: Bool = false) throws -> (text: String, changed: [Switch]) {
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
        var items = switches
        if let display, try !screenFits(display, lines: lines) {
            items += display.switches
        }
        // On: the value is 1. Off: a value that is there becomes 0; none is added.
        for (name, on) in [(GamePreferences.performanceStats, performanceStats),
                           (GamePreferences.sharedConstants, sharedConstants)] {
            let item = Switch(key: direct3DConfig, name: name, value: on ? 1 : 0)
            if on {
                items.append(item)
            } else if let current = try integer(name, in: direct3DConfig, lines: lines), current != 0 {
                items.append(item)
            }
        }
        for item in items where try set(item, in: &lines) {
            changed.append(item)
        }
        return (lines.joined(separator: ending), changed)
    }
}
