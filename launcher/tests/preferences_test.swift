// Tests for the edit of the game's preferences (launcher/Preferences.swift).
// Run with launcher/test.sh. The registry here is made up; it has the layout of
// the game's file and none of its data.

import Foundation

private let setupValues = """
                        <value name="AllowPausing" type="integer">1</value>
                        <value name="CardVendorID" type="integer">4203</value>
                        <value name="CGScreenshotName" type="string">Screenshot</value>
                        <value name="FullScreen" type="integer">1</value>
                        <value name="GameOptionsDialogShouldShow" type="integer">SHOULD</value>
                        <value name="GameOptionsDialogShown" type="integer">SHOWN</value>
                        <value name="GameVersionString" type="string">1.0</value>
                        <value name="WindowPositionY" type="binary">00000000</value>
"""

private let alertsKey = """
                        <key name="SpecificationAlerts">
                            <value name="SeenSpecificationAlertUUIDDocsAndControls" type="integer">SEEN</value>
                        </key>
"""

private func registry(setup: String?) -> String {
    let setupKey = setup.map {
        "                    <key name=\"Setup\">\n\($0)\n                    </key>\n"
    } ?? ""
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <registry>
        <key name="HKEY_CLASSES_ROOT">
        </key>
        <key name="HKEY_CURRENT_USER">
            <key name="Software">
                <key name="Eidos">
                    <key name="Deus Ex: HRDC">
                        <value name="g_fov" type="binary">4b000000</value>
                        <key name="Graphics">
                            <value name="Fullscreen" type="integer">1</value>
                        </key>
                    </key>
                </key>
                <key name="Square Enix Ltd.">
                    <key name="Deus Ex Human Revolution - Directors Cut">
    \(setupKey)            </key>
                </key>
            </key>
        </key>
        <key name="HKEY_USERS">
        </key>
    </registry>

    """
}

private func full(should: Int, shown: Int, seen: Int) -> String {
    registry(setup: (setupValues + "\n" + alertsKey)
        .replacingOccurrences(of: "SHOULD", with: "\(should)")
        .replacingOccurrences(of: "SHOWN", with: "\(shown)")
        .replacingOccurrences(of: "SEEN", with: "\(seen)"))
}

private let good = full(should: 0, shown: 1, seen: 1)

nonisolated(unsafe) private var failures = 0

private func check(_ name: String, _ condition: () throws -> Bool) {
    let passed = (try? condition()) ?? false
    print("\(passed ? "ok  " : "FAIL") \(name)")
    if !passed { failures += 1 }
}

/// The value at a key path, read back through an XML parser.
private func value(_ name: String, at path: [String], in text: String) -> String? {
    guard let document = try? XMLDocument(xmlString: text) else { return nil }
    let keys = path.map { "key[@name=\"\($0)\"]" }.joined(separator: "/")
    let nodes = try? document.nodes(forXPath: "/registry/\(keys)/value[@name=\"\(name)\"][@type=\"integer\"]")
    guard let nodes, nodes.count == 1 else { return nil }
    return nodes[0].stringValue
}

private func switchesAreSet(in text: String) -> Bool {
    GamePreferences.switches.allSatisfy { value($0.name, at: $0.key, in: text) == "\($0.value)" }
}

private func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

@main
private enum PreferencesTest {
    static func main() {
        check("the made-up registry is well formed") { (try? XMLDocument(xmlString: good)) != nil }

        check("values that are right: no change") { try GamePreferences.patched(good) == nil }
        check("values that are right: nothing pending") { try GamePreferences.pending(good).isEmpty }

        let wrong = full(should: 1, shown: 0, seen: 0)
        check("wrong numbers: all three are pending") { try GamePreferences.pending(wrong) == GamePreferences.switches }
        check("wrong numbers: the result is the right file, byte for byte") {
            try GamePreferences.patched(wrong) == good
        }
        check("one wrong number: only that line changes") {
            let before = full(should: 0, shown: 0, seen: 1)
            guard let after = try GamePreferences.patched(before) else { return false }
            let pairs = zip(lines(before), lines(after)).filter { $0 != $1 }
            return lines(before).count == lines(after).count && pairs.count == 1 &&
                pairs[0].1.contains("GameOptionsDialogShown") && after == good
        }

        check("a value that is absent goes in at its place in the order") {
            let before = good.replacingOccurrences(
                of: "                        <value name=\"GameOptionsDialogShown\" type=\"integer\">1</value>\n", with: "")
            return try before != good && GamePreferences.patched(before) == good
        }
        check("the first value in the order goes in before the others") {
            let before = good.replacingOccurrences(
                of: "                        <value name=\"GameOptionsDialogShouldShow\" type=\"integer\">0</value>\n", with: "")
            return try before != good && GamePreferences.patched(before) == good
        }
        check("a value of another type becomes an integer") {
            let before = good.replacingOccurrences(
                of: "<value name=\"GameOptionsDialogShown\" type=\"integer\">1</value>",
                with: "<value name=\"GameOptionsDialogShown\" type=\"binary\">00000000</value>")
            return try before != good && GamePreferences.patched(before) == good
        }

        check("the SpecificationAlerts key is absent: it is made after the values") {
            let before = registry(setup: setupValues
                .replacingOccurrences(of: "SHOULD", with: "0").replacingOccurrences(of: "SHOWN", with: "1"))
            return try before != good && GamePreferences.patched(before) == good
        }
        check("the Setup key is empty: values first, then the key") {
            guard let after = try GamePreferences.patched(registry(setup: "")) else { return false }
            let body = lines(after).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let should = body.firstIndex(where: { $0.contains("GameOptionsDialogShouldShow") }),
                  let shown = body.firstIndex(where: { $0.contains("GameOptionsDialogShown") }),
                  let alerts = body.firstIndex(of: "<key name=\"SpecificationAlerts\">") else { return false }
            return should < shown && shown < alerts && switchesAreSet(in: after)
        }
        check("the Setup key is absent: it is made, the other keys stay") {
            let before = registry(setup: nil)
            guard let after = try GamePreferences.patched(before) else { return false }
            let kept = lines(before).allSatisfy { lines(after).contains($0) }
            let fullscreen = value("Fullscreen", at: ["HKEY_CURRENT_USER", "Software", "Eidos", "Deus Ex: HRDC", "Graphics"], in: after)
            return try kept && switchesAreSet(in: after) && fullscreen == "1"
                && GamePreferences.patched(after) == nil
        }
        check("a key is put in name order among the keys of its parent") {
            let before = """
            <?xml version="1.0" encoding="UTF-8"?>
            <registry>
                <key name="HKEY_CURRENT_USER">
                    <key name="Software">
                        <key name="Eidos">
                        </key>
                        <key name="Zebra">
                        </key>
                    </key>
                </key>
            </registry>

            """
            guard let after = try GamePreferences.patched(before) else { return false }
            let names = lines(after).filter { $0.hasPrefix("            <key name=") }
            return names == ["            <key name=\"Eidos\">", "            <key name=\"Square Enix Ltd.\">",
                             "            <key name=\"Zebra\">"] && switchesAreSet(in: after)
        }

        check("Windows line endings are kept") {
            let before = wrong.replacingOccurrences(of: "\n", with: "\r\n")
            return try GamePreferences.patched(before) == good.replacingOccurrences(of: "\n", with: "\r\n")
        }
        check("the file for a game that has never run is well formed and set") {
            let text = GamePreferences.minimal
            return try !text.isEmpty && switchesAreSet(in: text) && GamePreferences.patched(text) == nil &&
                GamePreferences.roots.allSatisfy { text.contains("    <key name=\"\($0)\">") }
        }

        check("text that is not a registry is refused") {
            do { _ = try GamePreferences.patched("hello\n"); return false } catch { return true }
        }
        check("a key that is not closed is refused") {
            let broken = good.replacingOccurrences(of: "    <key name=\"HKEY_USERS\">\n    </key>\n", with: "    <key name=\"HKEY_USERS\">\n")
            do { _ = try GamePreferences.patched(broken); return broken == good } catch { return true }
        }

        // The screen mode: set when it is not one of the display's.
        let display = GamePreferences.Display(
            current: .init(width: 1920, height: 1080, refresh: 144),
            modes: [.init(width: 1920, height: 1080, refresh: 60), .init(width: 1920, height: 1080, refresh: 144),
                    .init(width: 1024, height: 576, refresh: 144)])
func screen(_ w: Int, _ h: Int, _ r: Int, _ d: Int) -> String {
    let space = String(repeating: " ", count: 24)
    let values = [("ScreenD", d), ("ScreenH", h), ("ScreenR", r), ("ScreenW", w)]
        .map { "\(space)<value name=\"\($0.0)\" type=\"integer\">\($0.1)</value>\n" }.joined()
    let anchor = "\(space)<value name=\"WindowPositionY\""
    return good.replacingOccurrences(of: anchor, with: values + anchor)
}
        let fitting = screen(1920, 1080, 144 * 256, 32)
        check("a screen mode of the display: no change") { try GamePreferences.patched(fitting, display: display) == nil }
        check("another mode of the display: no change") {
            try GamePreferences.patched(screen(1024, 576, 144 * 256, 32), display: display) == nil
                && GamePreferences.patched(screen(1920, 1080, 60 * 256, 32), display: display) == nil
        }
        check("the game's first-run defaults (2048x1152, 16 bits, rate 0) become the current mode") {
            try GamePreferences.patched(screen(2048, 1152, 0, 16), display: display) == fitting
        }
        check("refresh rate 0 alone becomes the current rate; only that line changes") {
            try GamePreferences.pending(screen(1920, 1080, 0, 32), display: display).map(\.name) == ["ScreenR"]
                && GamePreferences.patched(screen(1920, 1080, 0, 32), display: display) == fitting
        }
        check("a rate within 0.4 Hz fits") {
            try GamePreferences.patched(screen(1920, 1080, 144 * 256 + 100, 32), display: display) == nil
        }
        check("no screen values: they go in at their place in the order") {
            try GamePreferences.patched(good, display: display) == fitting
        }
        check("without a display the screen values stay") {
            try GamePreferences.patched(screen(2048, 1152, 0, 16)) == nil
        }
        check("the first-run file has the current mode") {
            let text = GamePreferences.minimal(display: display)
            return try switchesAreSet(in: text) && GamePreferences.patched(text, display: display) == nil
                && value("ScreenR", at: GamePreferences.setup, in: text) == "\(144 * 256)"
                && value("ScreenW", at: GamePreferences.setup, in: text) == "1920"
        }

        // The performance overlay: Software\IndirectX\Direct3D\Config\ShowPerformanceStats.
        let config = GamePreferences.direct3DConfig
        let statsName = GamePreferences.performanceStats
        func withConfig(_ values: String) -> String {
            let config = """
                        <key name="IndirectX">
                            <key name="Direct3D">
                                <key name="Config">
            \(values)                    </key>
                            </key>
                        </key>

            """
            let anchor = "            <key name=\"Square Enix Ltd.\">"
            return good.replacingOccurrences(of: anchor, with: config + anchor)
        }
        let mtgl = "                        <value name=\"UseMTGL\" type=\"integer\">1</value>\n"
        func stats(_ v: Int) -> String {
            "                        <value name=\"ShowPerformanceStats\" type=\"integer\">\(v)</value>\n"
        }
        check("the made-up IndirectX key is well formed") { (try? XMLDocument(xmlString: withConfig(mtgl))) != nil }
        check("overlay off and no value: no change") { try GamePreferences.patched(withConfig(mtgl)) == nil }
        check("overlay on: the value goes in at its place in the order, nothing else changes") {
            try GamePreferences.pending(withConfig(mtgl), performanceStats: true).map(\.name) == [statsName]
                && GamePreferences.patched(withConfig(mtgl), performanceStats: true) == withConfig(stats(1) + mtgl)
        }
        check("overlay on and set: no change") {
            try GamePreferences.patched(withConfig(stats(1) + mtgl), performanceStats: true) == nil
        }
        check("overlay off and set: the value becomes 0") {
            try GamePreferences.patched(withConfig(stats(1) + mtgl)) == withConfig(stats(0) + mtgl)
        }
        check("overlay off and 0: no change") { try GamePreferences.patched(withConfig(stats(0) + mtgl)) == nil }
        check("overlay on without the IndirectX key: the key is made") {
            guard let after = try GamePreferences.patched(good, performanceStats: true) else { return false }
            return value(statsName, at: config, in: after) == "1" && switchesAreSet(in: after)
        }
        check("the first-run file with the overlay on has it set") {
            value(statsName, at: config, in: GamePreferences.minimal(display: nil, performanceStats: true)) == "1"
                && value(statsName, at: config, in: GamePreferences.minimal) == nil
        }

        // The tracking of shared fragment constants, in the same key.
        let sharedName = GamePreferences.sharedConstants
        let track = "                        <value name=\"TrackFragmentShaderConstState\" type=\"integer\">1</value>\n"
        func shared(_ v: Int) -> String {
            "                        <value name=\"TrackSharedFragmentShaderConstState\" type=\"integer\">\(v)</value>\n"
        }
        check("constants off and no value: no change") { try GamePreferences.patched(withConfig(track + mtgl)) == nil }
        check("constants on: the value goes in at its place in the order, nothing else changes") {
            try GamePreferences.pending(withConfig(track + mtgl), sharedConstants: true).map(\.name) == [sharedName]
                && GamePreferences.patched(withConfig(track + mtgl), sharedConstants: true) == withConfig(track + shared(1) + mtgl)
        }
        check("constants on and set: no change") {
            try GamePreferences.patched(withConfig(track + shared(1) + mtgl), sharedConstants: true) == nil
        }
        check("constants off and set: the value becomes 0") {
            try GamePreferences.patched(withConfig(track + shared(1) + mtgl)) == withConfig(track + shared(0) + mtgl)
        }
        check("both options on: both values are set") {
            try GamePreferences.patched(withConfig(track + mtgl), performanceStats: true, sharedConstants: true)
                == withConfig(stats(1) + track + shared(1) + mtgl)
        }
        check("one option on, the other turned off") {
            try GamePreferences.patched(withConfig(stats(1) + track + mtgl), sharedConstants: true)
                == withConfig(stats(0) + track + shared(1) + mtgl)
        }
        check("the first-run file with constants on has it set") {
            value(sharedName, at: config, in: GamePreferences.minimal(display: nil, sharedConstants: true)) == "1"
                && value(sharedName, at: config, in: GamePreferences.minimal) == nil
        }

        // The file on disk: backup, change, and no second change.
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("dxhr-launcher-test-\(UUID().uuidString)", isDirectory: true)
        let file = folder.appendingPathComponent("Preferences Data")
        let backup = folder.appendingPathComponent("Preferences Data.launcher-backup")
        defer { try? FileManager.default.removeItem(at: folder) }
        check("no file: one is made") {
            let names = try GamePreferences.apply(to: file, backup: backup)
            return try names.count == 3 && switchesAreSet(in: String(contentsOf: file, encoding: .utf8)) &&
                !FileManager.default.fileExists(atPath: backup.path)
        }
        check("a file to change: the backup holds the text from before") {
            try Data(wrong.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            let names = try GamePreferences.apply(to: file, backup: backup)
            let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
            return try names.count == 3 && String(contentsOf: file, encoding: .utf8) == good &&
                String(contentsOf: backup, encoding: .utf8) == wrong && mode == 0o600
        }
        check("a file that is right: not written, the backup stays") {
            let before = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
            let names = try GamePreferences.apply(to: file, backup: backup)
            let after = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
            return try names.isEmpty && before == after && String(contentsOf: backup, encoding: .utf8) == wrong
        }

        print(failures == 0 ? "preferences: all passed" : "preferences: \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
