import AppKit

/// Another developer's engine, such as a decompilation or recompilation, chosen by the player for one game.
struct CustomEngine: Codable, Equatable, Sendable {
    /// A Mac app or a command-line program.
    var path: String
    /// Optional; `{game}` stands for the game folder.
    var arguments = ""

    var url: URL { URL(filePath: path) }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var isApp: Bool { url.pathExtension == "app" }
    var exists: Bool { isApp ? Files.isDirectory(url) : FileManager.default.isExecutableFile(atPath: path) }

    /// github.com/SplittyDev/openhp1. It takes the game's location from OpenHP1.ini, not the folder it starts in.
    var isOpenHP1: Bool { url.lastPathComponent == "openhp1-game" }

    /// True for a download macOS will block until the player clicks Open Anyway. Quarantine flag 0x40 means approved.
    var needsApproval: Bool {
        var value = [UInt8](repeating: 0, count: 128)
        let length = getxattr(path, "com.apple.quarantine", &value, value.count, 0, 0)
        guard length > 0, let flags = UInt32(String(decoding: value.prefix(length).prefix(4), as: UTF8.self), radix: 16) else { return false }
        return flags & 0x40 == 0
    }

    /// Splits on spaces, keeping "quoted text" together, then fills in `{game}`.
    func argumentList(game: URL) -> [String] {
        var parts: [String] = [], current = "", quoted = false, started = false
        for char in arguments {
            if char == "\"" { quoted.toggle(); started = true }
            else if char == " " && !quoted { if started { parts.append(current) }; current = ""; started = false }
            else { current.append(char); started = true }
        }
        if started { parts.append(current) }
        return parts.map { $0.replacingOccurrences(of: "{game}", with: game.path) }
    }
}

/// Starts a custom engine. A program runs in the game folder. An app opens through Launch Services,
/// which sets no working folder but lets macOS ask the player to approve a downloaded app.
struct CustomLaunch {
    let paths: GamePaths
    let engine: CustomEngine

    struct Running: Sendable {
        /// Returns once the engine quits, with its exit status where macOS reports one.
        let wait: @Sendable () async -> Int32?
        let stop: @Sendable () -> Void
    }

    func start() async throws -> Running {
        try require(engine.exists, "\(engine.name) isn’t where it was. Choose it again in Setup.")
        let arguments = engine.argumentList(game: paths.install)
        if engine.isApp {
            Log.append("", to: paths.log, command: ([engine.name] + arguments).joined(separator: " "))
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = arguments
            configuration.createsNewApplicationInstance = true
            let app = try await NSWorkspace.shared.openApplication(at: engine.url, configuration: configuration)
            return Running(wait: { while !app.isTerminated { try? await Task.sleep(for: .seconds(2)) }; return nil }, stop: { app.terminate() })
        }
        let process = try Command.launch(engine.url, arguments, environment: engine.isOpenHP1 ? try openHP1Environment() : nil,
                                         directory: paths.install, log: paths.log)
        return Running(wait: { process.waitUntilExit(); return process.terminationStatus }, stop: { process.terminate() })
    }

    /// Points OpenHP1 at the imported copy. Its settings and saves stay apart from any standalone OpenHP1.
    private func openHP1Environment() throws -> [String: String] {
        let settings = paths.root.appending(path: "Custom/OpenHP1")
        try Files.makeDirectory(settings)
        let ini = settings.appending(path: "OpenHP1.ini")
        let text = Files.exists(ini) ? try INI.read(ini) : ""
        try INI.update(text, section: "OpenHP1.GameData", values: ["Root": paths.install.path]).write(to: ini, atomically: true, encoding: .utf8)
        return ProcessInfo.processInfo.environment.merging(["OPENHP1_SETTINGS_DIR": settings.path]) { $1 }
    }
}
