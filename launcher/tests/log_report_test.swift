// Tests for the cleaned session log (launcher/LogReport.swift).
// Run with launcher/test.sh. The player and the Steam ID here are made up.
// With log files as arguments it checks those for the current player instead,
// and prints counts only.

import Foundation

private let player = LogReport.Identity(home: "/Users/adam", account: "adam", fullName: "Adam Jensen")

@main
private enum LogReportTest {
    static func main() {
        let files = CommandLine.arguments.dropFirst()
        if files.isEmpty { madeUp() } else { real(Array(files)) }
    }

    static func madeUp() {
        var failures = 0
        func check(_ name: String, _ input: String, _ wanted: String) {
            let got = LogReport.cleaned(input, for: player)
            print("\(got == wanted ? "pass" : "FAIL")  \(name)")
            if got != wanted { failures += 1; print("      got: \(got)") }
        }
        check("the home folder", "loaded /Users/adam/Library/x.dylib", "loaded ~/Library/x.dylib")
        check("the home folder alone", "cwd /Users/adam", "cwd ~")
        check("a different home folder that starts the same", "/Users/adamant/x", "/Users/<user>/x")
        check("the shared folder stays", "/Users/Shared/x", "/Users/Shared/x")
        check("a path with colons", "dlopen(Macintosh HD:Users:adam:Library:x)", "dlopen(Macintosh HD:Users:<user>:Library:x)")
        check("the account name in other text", "user=Adam, temp adam_1", "user=<user>, temp <user>_1")
        check("a word that contains the account name", "adamantium madam", "adamantium madam")
        check("the full name", "Adam Jensen's Mac", "<user>'s Mac")
        check("a Steam ID", "id 76561197960265999.", "id <steam-id>.")
        check("its account number", "id 76561197960265999 userdata/271/x 2710 0x271", "id <steam-id> userdata/<steam-id>/x 2710 0x271")
        check("other long numbers", "1234567890123456789 765611979602659991", "1234567890123456789 765611979602659991")
        check("lines and game paths stay", "[mac32] calling main at 0x1000\nDeus Ex Human Revolution - Directors Cut.app\n",
              "[mac32] calling main at 0x1000\nDeus Ex Human Revolution - Directors Cut.app\n")
        let report = LogReport.text(facts: [("macOS", "26.0"), ("Game", "/Users/adam/Game.app")], log: "end\n", for: player)
        if report == "macOS: 26.0\nGame: ~/Game.app\n\nend\n" { print("pass  a report with its facts") } else { failures += 1; print("FAIL  a report with its facts") }
        print(failures == 0 ? "log report: all passed" : "log report: \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    static func real(_ files: [String]) {
        let identity = LogReport.Identity.current
        func personal(_ text: String) -> Int {
            let lower = text.lowercased()
            return lower.components(separatedBy: identity.account.lowercased()).count - 1
                + lower.components(separatedBy: identity.fullName.lowercased()).count - 1
                + text.components(separatedBy: "7656119").count - 1
        }
        var before = 0, after = 0, lines = 0
        for file in files {
            guard let data = FileManager.default.contents(atPath: file) else { print("cannot read a file"); exit(1) }
            let text = String(decoding: data, as: UTF8.self)
            let clean = LogReport.cleaned(text)
            before += personal(text)
            after += personal(clean)
            if text.components(separatedBy: "\n").count != clean.components(separatedBy: "\n").count { lines += 1 }
        }
        print("\(files.count) logs: personal items before \(before), after \(after); logs with a changed line count \(lines)")
        exit(after == 0 && lines == 0 ? 0 : 1)
    }
}
