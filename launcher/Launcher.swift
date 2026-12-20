// DXHR Launcher: starts Deus Ex: Human Revolution - Director's Cut (the 32-bit
// Mac version) with the mac32 runtime that is inside this application.
//
// The structure follows the launcher of the DiRT 3 project
// (PipeKnight/dirt3-apple-silicon-launcher, GPL-3.0), with fewer functions.

import AppKit
import CryptoKit
import UniformTypeIdentifiers

private let gameIdentifier = "com.feralinteractive.deusexhrdc"
private let gameName = "Deus Ex: Human Revolution"
private let gameFileName = "Deus Ex Human Revolution - Directors Cut.app"
private let steamGameDirectory = "Library/Application Support/Steam/steamapps/common/Deus Ex Human Revolution Director's Cut"
private let steamAppID = "238010"
private let steamIdentifier = "com.valvesoftware.steam"
private let runtimeIdentifier = "com.khesin.mac32"
private let runtimeLibraries = ["libmac32rt", "libmac32cxx", "libmac32cxx2", "libmac32ios"]
/// The executable of Steam build 235963, the build the runtime was made for.
private let testedExecutableSHA256 = "629e708756a66e0964ca988dcf587d3eafe02452743eb39d41f28fa24dfe6eca"
private let failureLogLines = 60
private let newIssueURL = "https://github.com/jaysonvirissimo/dxhr-mac-launcher/issues/new?template=bug-report.md"
/// The player's choice for Feral's performance overlay (frames per second).
private let performanceStatsDefault = "showPerformanceStats"
/// The player's choice for the game's tracking of shared fragment constants.
private let sharedConstantsDefault = "trackSharedConstants"

private var performanceStatsChosen: Bool { UserDefaults.standard.bool(forKey: performanceStatsDefault) }
private var sharedConstantsChosen: Bool { UserDefaults.standard.bool(forKey: sharedConstantsDefault) }

private enum LaunchError: LocalizedError {
    case wrongApp, missingSteam, startingSteam, missingRuntime, activeSession, logCreation

    var errorDescription: String? {
        switch self {
        case .wrongApp: "Choose the 32-bit Mac application of Deus Ex: Human Revolution - Director's Cut (.app)."
        case .missingSteam: "Steam is not installed. The game needs Steam for its ownership check."
        case .startingSteam: "Steam is starting. Sign in, then click Play again."
        case .missingRuntime: "The mac32 runtime is not in this application. Download the launcher again."
        case .activeSession: "A mac32 session is already running. Quit it before you start the game."
        case .logCreation: "The launcher could not make its session log."
        }
    }
}

// MARK: - The game and the runtime

private func verifiedGame(at candidate: URL) throws -> URL {
    let game = candidate.resolvingSymlinksInPath().standardizedFileURL
    guard game.pathExtension.lowercased() == "app",
          let bundle = Bundle(url: game), bundle.bundleIdentifier == gameIdentifier,
          bundle.executableArchitectures?.contains(NSNumber(value: NSBundleExecutableArchitectureI386)) == true,
          let executable = bundle.executableURL, FileManager.default.isReadableFile(atPath: executable.path) else {
        throw LaunchError.wrongApp
    }
    return game
}

private func isTestedBuild(_ game: URL) -> Bool {
    guard let executable = Bundle(url: game)?.executableURL,
          let data = try? Data(contentsOf: executable, options: .mappedIfSafe) else { return false }
    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == testedExecutableSHA256
}

private func defaultGameLocations() -> [URL] {
    let saved = UserDefaults.standard.string(forKey: "gamePath").map { URL(fileURLWithPath: $0) }
    let steam = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(steamGameDirectory).appendingPathComponent(gameFileName)
    let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: gameIdentifier)
    return [saved, steam, registered].compactMap { $0 }
}

private func foundGame() -> URL? {
    defaultGameLocations().lazy.compactMap { try? verifiedGame(at: $0) }.first
}

private var runtimeDirectory: URL {
    Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Mac32.app/Contents/MacOS", isDirectory: true)
}

private func runtimeEngine() throws -> URL {
    let engine = runtimeDirectory.appendingPathComponent("mac32")
    let manager = FileManager.default
    guard manager.isExecutableFile(atPath: engine.path), runtimeLibraries.allSatisfy({
        manager.isReadableFile(atPath: runtimeDirectory.appendingPathComponent("guest/\($0).dylib").path)
    }) else { throw LaunchError.missingRuntime }
    return engine
}

private var runtimeCommit: String {
    let file = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/mac32-commit.txt")
    return (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown"
}

private var launcherVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
}

private func steamIsRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: steamIdentifier).isEmpty
}

/// The process that `mac32 run -v <app>` starts for an application bundle: the
/// engine with the bundle as its argument, in the folder that holds the bundle.
private func gameProcess(for game: URL) throws -> Process {
    let child = Process()
    child.executableURL = try runtimeEngine()
    child.arguments = ["-v", game.path]
    var environment = ProcessInfo.processInfo.environment
    environment["SteamAppId"] = steamAppID
    environment["SteamGameId"] = steamAppID
    child.environment = environment
    child.currentDirectoryURL = game.deletingLastPathComponent()
    return child
}

private func launchFailure(_ error: Error) -> String {
    let failure = error as NSError
    let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError
    if [failure, underlying].compactMap({ $0 }).contains(where: { $0.domain == NSPOSIXErrorDomain && $0.code == 86 }) {
        return "The game needs Rosetta 2. Install it in Terminal with: softwareupdate --install-rosetta"
    }
    return error.localizedDescription
}

// MARK: - Session logs

private func logsDirectory() throws -> URL {
    try FileManager.default.url(for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        .appendingPathComponent("Logs/DXHR Launcher", isDirectory: true)
}

private func latestSessionLog() -> URL? {
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
    guard let files = try? FileManager.default.contentsOfDirectory(
        at: logsDirectory(), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
    ) else { return nil }
    return files.compactMap { file -> (url: URL, modified: Date)? in
        guard file.pathExtension == "log", let values = try? file.resourceValues(forKeys: keys),
              values.isRegularFile == true, let modified = values.contentModificationDate else { return nil }
        return (file, modified)
    }.max { $0.modified < $1.modified }?.url
}

private func newSessionLog() throws -> URL {
    let directory = try logsDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let name = DateFormatter()
    name.locale = Locale(identifier: "en_US_POSIX")
    name.dateFormat = "yyyy-MM-dd HHmmss"
    let log = directory.appendingPathComponent("\(name.string(from: Date())).log")
    guard FileManager.default.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
        throw LaunchError.logCreation
    }
    return log
}

/// The last lines of a log. Only the end of the file is read.
private func lastLines(of log: URL, count: Int) -> String {
    guard let handle = try? FileHandle(forReadingFrom: log) else { return "" }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    let wanted: UInt64 = 256 * 1024
    try? handle.seek(toOffset: size > wanted ? size - wanted : 0)
    let text = String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    var lines = text.components(separatedBy: "\n")
    if lines.last == "" { lines.removeLast() }
    return lines.suffix(count).joined(separator: "\n")
}

/// A value of the system by its name, such as hw.model.
private func systemValue(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return "unknown" }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
}

/// What a bug report must say about the Mac, the launcher and the game.
private func reportFacts(game: URL?) -> [(name: String, value: String)] {
    let build = game.map { isTestedBuild($0) ? "the tested build (235963)" : "not the tested build" } ?? "no game selected"
    return [
        ("Launcher", "\(launcherVersion), mac32 \(runtimeCommit)"),
        ("macOS", ProcessInfo.processInfo.operatingSystemVersionString),
        ("Mac", "\(systemValue("hw.model")), \(systemValue("machdep.cpu.brand_string"))"),
        ("Game", build),
    ]
}

// MARK: - The application

@MainActor
@main
private final class Launcher: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--check" { exit(check()) }
        let application = NSApplication.shared
        let launcher = Launcher()
        application.delegate = launcher
        application.setActivationPolicy(.regular)
        withExtendedLifetime(launcher) { application.run() }
    }

    /// Prints what Play would find. Starts nothing and changes no file.
    private static func check() -> Int32 {
        var ready = true
        print("launcher: \(launcherVersion), mac32 \(runtimeCommit)")
        if let game = foundGame() {
            print("game: \(game.path)")
            print("game build: \(isTestedBuild(game) ? "the tested build (SHA-256 agrees)" : "not the tested build")")
        } else {
            print("game: not found")
            ready = false
        }
        do {
            print("runtime: \(try runtimeEngine().path)")
        } catch {
            print("runtime: missing")
            ready = false
        }
        if NSRunningApplication.runningApplications(withBundleIdentifier: runtimeIdentifier).isEmpty {
            print("mac32 session: none")
        } else {
            print("mac32 session: one is running")
            ready = false
        }
        if steamIsRunning() {
            print("Steam: running")
        } else {
            print("Steam: not running (Play opens it)")
            ready = false
        }
        let preferences = GamePreferences.fileURL
        if let data = try? Data(contentsOf: preferences) {
            do {
                guard let text = String(data: data, encoding: .utf8) else { throw GamePreferences.Failure.unreadable }
                let pending = try GamePreferences.pending(text, display: .main, performanceStats: performanceStatsChosen,
                                                          sharedConstants: sharedConstantsChosen).map { "\($0.name) = \($0.value)" }
                print("preferences: \(pending.isEmpty ? "the switches are set" : "Play will set " + pending.joined(separator: ", "))")
            } catch {
                print("preferences: \(error.localizedDescription)")
                ready = false
            }
        } else {
            print("preferences: no file (Play makes one)")
        }
        print("frame rate overlay: \(performanceStatsChosen ? "on" : "off")")
        print("faster drawing: \(sharedConstantsChosen ? "on" : "off")")
        print(ready ? "ready: yes" : "ready: no")
        return ready ? 0 : 1
    }

    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 560, height: 240),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false
    )
    private let path = NSTextField(labelWithString: "")
    private let status = NSTextField(wrappingLabelWithString: "")
    private let play = NSButton(title: "Play", target: nil, action: nil)
    private let choose = NSButton(title: "Choose Game…", target: nil, action: nil)
    private let logs = NSButton(title: "Show Logs", target: nil, action: nil)
    private let frameRate = NSButton(checkboxWithTitle: "Show frame rate (slows the game)", target: nil, action: nil)
    private let fasterDrawing = NSButton(checkboxWithTitle: "Faster drawing (experimental)", target: nil, action: nil)
    private var game: URL?
    private var process: Process?
    private var lastLog: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMenu()
        window.title = "DXHR Launcher"
        window.isReleasedWhenClosed = false
        let title = NSTextField(labelWithString: "\(gameName) – Director's Cut")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let subtitle = NSTextField(labelWithString: "Play the installed Mac version on Apple silicon.")
        subtitle.textColor = .secondaryLabelColor
        path.lineBreakMode = .byTruncatingMiddle
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        path.isSelectable = true
        status.textColor = .secondaryLabelColor
        status.maximumNumberOfLines = 3
        status.isSelectable = true

        configure(play, #selector(startGame))
        configure(choose, #selector(chooseGame))
        configure(logs, #selector(showLogs))
        play.keyEquivalent = "\r"
        lastLog = latestSessionLog()
        logs.isEnabled = lastLog != nil
        frameRate.target = self
        frameRate.action = #selector(toggleFrameRate)
        frameRate.state = performanceStatsChosen ? .on : .off
        frameRate.toolTip = "Shows the game's own overlay with frames per second and frame time. Drawing it costs speed: a busy street ran about 19% faster without it. Takes effect at the next Play."
        fasterDrawing.target = self
        fasterDrawing.action = #selector(toggleFasterDrawing)
        fasterDrawing.state = sharedConstantsChosen ? .on : .off
        fasterDrawing.toolTip = "Uses a setting of the game that skips repeated drawing data. If colors, light or effects look wrong, turn it off. Takes effect at the next Play."
        let options = NSStackView(views: [frameRate, fasterDrawing])
        options.orientation = .horizontal
        options.spacing = 20
        let actions = NSStackView(views: [logs, NSView(), choose, play])
        actions.orientation = .horizontal
        actions.spacing = 8
        let fields = NSStackView(views: [title, subtitle, path, status, options, actions])
        fields.orientation = .vertical
        fields.alignment = .leading
        fields.spacing = 12
        fields.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(fields)
        window.contentView = content
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 560),
            fields.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            fields.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            fields.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            path.widthAnchor.constraint(equalTo: fields.widthAnchor),
            status.widthAnchor.constraint(equalTo: fields.widthAnchor),
            actions.widthAnchor.constraint(equalTo: fields.widthAnchor),
        ])
        if let found = foundGame() {
            select(found)
        } else {
            path.stringValue = "No copy of the game selected"
            status.stringValue = "Install the game with Steam, or choose its application."
            play.isEnabled = false
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func makeMenu() {
        let menu = NSMenu()
        let application = NSMenuItem()
        application.submenu = NSMenu()
        application.submenu?.addItem(withTitle: "Hide DXHR Launcher", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        application.submenu?.addItem(.separator())
        application.submenu?.addItem(withTitle: "Quit DXHR Launcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(application)
        let edit = NSMenuItem()
        edit.submenu = NSMenu(title: "Edit")
        edit.submenu?.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.submenu?.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(edit)
        let help = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        help.submenu = helpMenu
        for (title, action) in [("Save Log for Bug Report…", #selector(saveReport)), ("Report a Problem…", #selector(reportProblem))] {
            helpMenu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        menu.addItem(help)
        NSApp.helpMenu = helpMenu
        NSApp.mainMenu = menu
    }

    private func configure(_ button: NSButton, _ action: Selector) {
        button.target = self
        button.action = action
        button.bezelStyle = .rounded
        button.setContentHuggingPriority(.required, for: .horizontal)
    }

    private var readyText: String {
        guard let game else { return "" }
        return isTestedBuild(game)
            ? "Ready to play. Keep Steam open while you play."
            : "This is not the build the runtime was tested with (Steam build 235963). It may not start."
    }

    private func select(_ found: URL) {
        game = found
        UserDefaults.standard.set(found.path, forKey: "gamePath")
        path.stringValue = (found.path as NSString).abbreviatingWithTildeInPath
        path.toolTip = found.path
        status.stringValue = readyText
        play.isEnabled = true
        // The icon comes from the installed game. It is not part of this application.
        NSApp.applicationIconImage = NSWorkspace.shared.icon(forFile: found.path)
    }

    @objc private func chooseGame() {
        let picker = NSOpenPanel()
        picker.title = "Choose \(gameName)"
        picker.prompt = "Choose Game"
        picker.directoryURL = game?.deletingLastPathComponent()
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(steamGameDirectory)
        picker.allowedContentTypes = [.applicationBundle]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let candidate = picker.url else { return }
            do { self.select(try verifiedGame(at: candidate)) }
            catch { self.status.stringValue = error.localizedDescription }
        }
    }

    @objc private func toggleFrameRate() {
        UserDefaults.standard.set(frameRate.state == .on, forKey: performanceStatsDefault)
    }

    @objc private func toggleFasterDrawing() {
        UserDefaults.standard.set(fasterDrawing.state == .on, forKey: sharedConstantsDefault)
    }

    @objc private func showLogs() {
        if lastLog.map({ FileManager.default.isReadableFile(atPath: $0.path) }) != true {
            lastLog = latestSessionLog()
            logs.isEnabled = lastLog != nil
        }
        if let lastLog { NSWorkspace.shared.activateFileViewerSelecting([lastLog]) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(saveReport) || latestSessionLog() != nil
    }

    /// Saves a copy of the newest log without personal data, where the player chooses.
    @objc private func saveReport() {
        guard let log = latestSessionLog() else { return }
        let panel = NSSavePanel()
        panel.title = "Save Log for Bug Report"
        panel.message = "Your account name, home folder and Steam ID are removed from this copy. Read it before you share it."
        panel.nameFieldStringValue = "DXHR Launcher report \(log.deletingPathExtension().lastPathComponent).txt"
        panel.allowedContentTypes = [.plainText]
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let file = panel.url else { return }
            do {
                let text = String(decoding: try Data(contentsOf: log), as: UTF8.self)
                try LogReport.text(facts: reportFacts(game: self.game), log: text).write(to: file, atomically: true, encoding: .utf8)
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } catch {
                self.status.stringValue = "The report was not saved. \(error.localizedDescription)"
            }
        }
    }

    /// Opens the page for a new issue. Sends nothing.
    @objc private func reportProblem() {
        if let page = URL(string: newIssueURL) { NSWorkspace.shared.open(page) }
    }

    /// Opens Steam when it is not running. The player signs in and clicks Play again.
    private func requireSteam() throws {
        guard !steamIsRunning() else { return }
        guard let steam = NSWorkspace.shared.urlForApplication(withBundleIdentifier: steamIdentifier) else {
            throw LaunchError.missingSteam
        }
        NSWorkspace.shared.openApplication(at: steam, configuration: NSWorkspace.OpenConfiguration())
        throw LaunchError.startingSteam
    }

    @objc private func startGame() {
        guard let game, process == nil else { return }
        do {
            if let active = NSRunningApplication.runningApplications(withBundleIdentifier: runtimeIdentifier).first {
                active.activate()
                throw LaunchError.activeSession
            }
            let game = try verifiedGame(at: game)
            let child = try gameProcess(for: game)
            try requireSteam()
            let changed = try GamePreferences.apply(display: .main, performanceStats: performanceStatsChosen,
                                                    sharedConstants: sharedConstantsChosen)

            let log = try newSessionLog()
            lastLog = log
            logs.isEnabled = true
            let output = try FileHandle(forWritingTo: log)
            defer { try? output.close() }
            var header = "[launcher] DXHR Launcher \(launcherVersion), mac32 \(runtimeCommit)\n[launcher] game: \(game.path)\n"
            if !changed.isEmpty { header += "[launcher] preferences set: \(changed.joined(separator: ", "))\n" }
            header += "[launcher] frame rate overlay: \(performanceStatsChosen ? "on" : "off")\n"
            header += "[launcher] faster drawing: \(sharedConstantsChosen ? "on" : "off")\n"
            try output.write(contentsOf: Data(header.utf8))

            child.standardOutput = output
            child.standardError = output
            child.terminationHandler = { [weak self] child in
                let code = child.terminationStatus
                let signaled = child.terminationReason == .uncaughtSignal
                Task { @MainActor [weak self] in self?.didStop(code: code, signaled: signaled) }
            }
            try child.run()
            process = child
            play.isEnabled = false
            choose.isEnabled = false
            frameRate.isEnabled = false
            fasterDrawing.isEnabled = false
            status.stringValue = "The game is running."
        } catch {
            status.stringValue = launchFailure(error)
        }
    }

    private func didStop(code: Int32, signaled: Bool) {
        process = nil
        play.isEnabled = true
        choose.isEnabled = true
        frameRate.isEnabled = true
        fasterDrawing.isEnabled = true
        guard signaled || code != 0 else {
            status.stringValue = readyText
            return
        }
        let reason = signaled ? "The game stopped on signal \(code)." : "The game stopped with status \(code)."
        status.stringValue = "\(reason) See the session log."
        showFailure(reason)
    }

    /// The failure report: the last lines of the session log, without personal data.
    private func showFailure(_ reason: String) {
        guard let log = lastLog else { return }
        let report = LogReport.cleaned(lastLines(of: log, count: failureLogLines))
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 620, height: 280))
        text.isEditable = false
        text.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        text.string = report
        text.isHorizontallyResizable = true
        text.textContainer?.widthTracksTextView = false
        text.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        let scroll = NSScrollView(frame: text.frame)
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = text
        text.scrollToEndOfDocument(nil)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = reason
        alert.informativeText = "The last \(failureLogLines) lines of the session log:"
        alert.accessoryView = scroll
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Copy")
        alert.addButton(withTitle: "Show Log")
        NSApp.activate(ignoringOtherApps: true)
        alert.beginSheetModal(for: window) { response in
            switch response {
            case .alertSecondButtonReturn:
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(report, forType: .string)
            case .alertThirdButtonReturn:
                NSWorkspace.shared.activateFileViewerSelecting([log])
            default:
                break
            }
        }
    }
}

extension GamePreferences.Display {
    /// The main display and its modes, as the game lists them.
    static var main: Self? {
        let id = CGMainDisplayID()
        guard let current = CGDisplayCopyDisplayMode(id) else { return nil }
        let all = CGDisplayCopyAllDisplayModes(id, nil) as? [CGDisplayMode] ?? []
        func mode(_ m: CGDisplayMode) -> GamePreferences.DisplayMode {
            GamePreferences.DisplayMode(width: m.width, height: m.height, refresh: m.refreshRate)
        }
        return Self(current: mode(current), modes: all.map(mode))
    }
}
