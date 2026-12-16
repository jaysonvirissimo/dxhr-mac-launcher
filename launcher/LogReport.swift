// The session log as a player can attach it to a public bug report: without the
// account name, the home folder and the Steam ID. The log itself is not changed.

import Foundation

enum LogReport {
    /// What identifies the player on this Mac.
    struct Identity {
        var home: String
        var account: String
        var fullName: String

        static var current: Self {
            Self(home: FileManager.default.homeDirectoryForCurrentUser.path, account: NSUserName(), fullName: NSFullUserName())
        }
    }

    /// The Steam ID of account 0. A Steam ID is this number plus the account number.
    private static let firstSteamID: UInt64 = 76_561_197_960_265_728

    static func cleaned(_ text: String, for identity: Identity = .current) -> String {
        var result = text
        // A Steam ID can also be in the log as its account number alone.
        let steamIDs = Set(matches(of: steamIDPattern, in: text))
        result = replace(steamIDPattern, in: result, with: "<steam-id>")
        for id in steamIDs {
            guard let number = UInt64(id), number > firstSteamID else { continue }
            result = replace("(?<![0-9A-Za-z])\(number - firstSteamID)(?![0-9A-Za-z])", in: result, with: "<steam-id>")
        }
        if identity.home.count > 1 {
            result = replace(NSRegularExpression.escapedPattern(for: identity.home) + "(?![0-9A-Za-z._-])", in: result, with: "~")
        }
        // Other home folders, also in the old form "Macintosh HD:Users:name:".
        result = replace("(?<=/Users/)(?!Shared/)[^/\\s\"']+", in: result, with: "<user>")
        result = replace("(?<=:Users:)(?!Shared:)[^:\\n\"']+", in: result, with: "<user>")
        for name in [identity.fullName, identity.account] where !name.isEmpty {
            result = replace("(?<![0-9A-Za-z])" + NSRegularExpression.escapedPattern(for: name) + "(?![0-9A-Za-z])",
                             in: result, with: "<user>", options: .caseInsensitive)
        }
        return result
    }

    /// A report: the facts in order, then the cleaned log.
    static func text(facts: [(name: String, value: String)], log: String, for identity: Identity = .current) -> String {
        let header = facts.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
        return cleaned(header + "\n\n" + log, for: identity)
    }

    private static let steamIDPattern = "(?<![0-9])7656119[0-9]{10}(?![0-9])"

    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let whole = text as NSString
        return expression.matches(in: text, range: NSRange(location: 0, length: whole.length)).map { whole.substring(with: $0.range) }
    }

    private static func replace(_ pattern: String, in text: String, with replacement: String,
                                options: NSRegularExpression.Options = []) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        return expression.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: (text as NSString).length),
            withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }
}
