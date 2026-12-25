import Foundation
import Observation

/// App state for the UI: preferences, what is installed, and setup and play.
@MainActor @Observable
final class Library {
    let root: DataRoot
    /// Contents/Helpers of this app; tests point it at a built app's.
    let helpers: URL

    private(set) var preferences: Preferences
    private(set) var crossOver: CrossOver?
    /// A line describing setup or launch in progress; nil when idle.
    private(set) var activity: String?
    /// True while setup is changing files, so quitting should wait.
    private(set) var isSettingUp = false
    private(set) var running: GameID?
    /// The last failed start, shown as an alert.
    var problem: (game: GameID, message: String)?
    @ObservationIgnored private var recovery: Task<Void, Never>?
    /// Lets the app quit once setup ends if its window was closed meanwhile.
    var onSetupFinished: (() -> Void)?
    /// Here so the Game menu and a controller can open Setup too.
    var showingSetup = false

    init(root: DataRoot = .standard, helpers: URL = Bundle.main.bundleURL.appending(path: "Contents/Helpers")) {
        self.root = root
        self.helpers = helpers
        preferences = Preferences.load(from: root.preferences) ?? Preferences()
        crossOver = Self.findCrossOver(saved: preferences.crossOverPath)
    }

    /// Finishes or undoes any setup the last run was quit in the middle of. Setup and play wait for it.
    func recoverInterruptedSetup() {
        recovery = Task {
            for id in GameID.allCases { await Importer.removeLeftovers(in: paths(id)) }
            revision += 1
        }
    }

    /// The CrossOver the player chose, if it's still usable, or else one in Applications.
    private static func findCrossOver(saved: String?) -> CrossOver? {
        saved.map { CrossOver(app: URL(filePath: $0)) }.flatMap { $0.isUsable ? $0 : nil } ?? CrossOver.discover()
    }

    func paths(_ id: GameID) -> GamePaths { GamePaths(game: id, data: root) }

    // MARK: Choices

    var selected: GameID {
        get { preferences.selected }
        set { update { $0.selected = newValue } }
    }

    /// The stored state, falling back to Original where Remastered isn't available.
    func state(_ id: GameID) -> GameState {
        var state = preferences.state(id)
        if !available(state.edition, for: id) { state.edition = .original }
        return state
    }

    func available(_ edition: Edition, for id: GameID) -> Bool { edition != .remastered || remasteredApp(id) != nil }

    func setEdition(_ edition: Edition, for id: GameID) {
        guard available(edition, for: id) else { return }
        update { $0.games[id, default: GameState()].edition = edition }
    }

    func setCustomEngine(_ engine: CustomEngine?, for id: GameID) {
        update { $0.games[id, default: GameState()].customEngine = engine }
    }

    func useCrossOver(at app: URL) throws(CrossOver.Problem) {
        let candidate = CrossOver(app: app)
        _ = try candidate.support()
        crossOver = candidate
        update { $0.crossOverPath = app.path }
    }

    func remasteredApp(_ id: GameID) -> URL? {
        id.remasteredApp.map { helpers.appending(path: $0) }.flatMap { Files.exists($0) ? $0 : nil }
    }

    // MARK: What is installed

    /// Bumped whenever files may have changed. Disk checks are cached per revision to keep drawing fast.
    private var revision = 0
    private struct Installed { var record: InstallRecord?; var files = false; var graphics = false }
    @ObservationIgnored private var cache: [GameID: (revision: Int, value: Installed)] = [:]

    private func installed(_ id: GameID) -> Installed {
        if let cached = cache[id], cached.revision == revision { return cached.value }
        var value = Installed()
        value.record = (try? Data(contentsOf: paths(id).record)).flatMap { try? JSONDecoder.iso8601.decode(InstallRecord.self, from: $0) }
        value.files = value.record != nil && Files.exists(paths(id).install)
        value.graphics = value.files && Graphics.isInstalled(paths(id))
        cache[id] = (revision, value)
        return value
    }

    /// Called when the launcher becomes active, as files may have changed meanwhile.
    func refresh() {
        guard activity == nil else { return }
        revision += 1
        if crossOver?.isUsable != true { crossOver = Self.findCrossOver(saved: preferences.crossOverPath) }
    }

    func record(_ id: GameID) -> InstallRecord? { installed(id).record }
    func isInstalled(_ id: GameID) -> Bool { installed(id).files }
    func graphicsReady(_ id: GameID) -> Bool { installed(id).graphics }

    /// Remastered never runs the old program, so disc protection only matters for Original.
    func isReady(_ id: GameID) -> Bool {
        switch state(id).edition {
        case .original: crossOver != nil && isInstalled(id) && graphicsReady(id) && record(id)?.copyProtected == false
        case .remastered: isInstalled(id) && remasteredApp(id) != nil && id.remasteredProblem(with: record(id)) == nil
        case .custom: isInstalled(id) && state(id).customEngine?.exists == true
        }
    }

    /// Why the installed copy can't be played in the chosen edition, if it can't.
    func filesProblem(_ id: GameID) -> String? {
        guard let record = record(id) else { return nil }
        switch state(id).edition {
        case .original where record.copyProtected:
            let alternative = available(.remastered, for: id) ? "play Remastered" : "use Custom"
            return "This copy has disc copy protection, which CrossOver can’t run. Set up a copy without it, or \(alternative)."
        case .remastered: return id.remasteredProblem(with: record)
        default: return nil
        }
    }

    /// HP2 Original only: the launcher, not the game, offers Continue and New Game.
    func offersNewGame(_ id: GameID) -> Bool { id == .hp2 && state(id).edition == .original }

    func canContinue(_ id: GameID) -> Bool {
        _ = revision
        return offersNewGame(id) && SaveSlots(paths: paths(id)).latest != nil
    }

    // MARK: Setup

    func importGame(_ id: GameID, from source: URL) async throws {
        try require(running != id, "Quit \(id.title) before replacing its files.")
        try await perform("Reading your files…", settingUp: true) { [self] in
            let importer = Importer(paths: paths(id)) { message in
                // Ignored if it arrives after setup has ended.
                Task { @MainActor in if self.isSettingUp { self.activity = message } }
            }
            _ = try await withSecurityScope(source) { try await importer.run(from: source) }
            // Players add dgVoodoo once; later games reuse the copy kept by the first.
            if !Graphics.isInstalled(paths(id)), let kept = GameID.allCases.map({ paths($0).graphicsArchive }).first(where: Files.exists) {
                try? await Graphics.install(from: kept, into: paths(id))
            }
        }
    }

    func installGraphics(_ id: GameID, from archive: URL) async throws {
        try require(running != id, "Quit \(id.title) before changing its graphics support.")
        try await perform("Installing graphics support…", settingUp: true) { [self] in
            try await withSecurityScope(archive) { try await Graphics.install(from: archive, into: paths(id)) }
        }
    }

    // MARK: Play

    /// What the main button does.
    func playOrSetUp(_ id: GameID) {
        if isReady(id) { start(id) } else { showingSetup = true }
    }

    /// Starts a game, reporting failure through `problem`.
    func start(_ id: GameID, newGame: Bool = false) {
        Task {
            do { try await play(id, newGame: newGame) } catch { problem = (id, error.localizedDescription) }
        }
    }

    func play(_ id: GameID, newGame: Bool = false) async throws {
        try require(running == nil, "A game is already running. Quit it first.")
        try await perform("Starting \(id.title)…") { [self] in
            let waitForExit: @Sendable () async -> Int32?
            switch state(id).edition {
            case .original:
                guard let crossOver else { throw LauncherError("Choose CrossOver in Setup first.") }
                var launch = GameLaunch(paths: paths(id), crossOver: crossOver)
                if id == .hp2 { (launch.slot, launch.newGame) = try SaveSlots(paths: paths(id)).choose(newGame: newGame) }
                let process = try await launch.start(record: record(id))
                waitForExit = { process.waitUntilExit(); return process.terminationStatus }
            case .remastered:
                guard let app = remasteredApp(id) else { throw LauncherError("Remastered isn’t available for \(id.title) yet.") }
                guard isInstalled(id) else { throw LauncherError("Set up \(id.title) first.") }
                if let problem = id.remasteredProblem(with: record(id)) { throw LauncherError(problem) }
                let process = try RemasteredLaunch(paths: paths(id), app: app).start()
                waitForExit = { process.waitUntilExit(); return process.terminationStatus }
            case .custom:
                guard let engine = state(id).customEngine else { throw LauncherError("Choose an engine in Setup first.") }
                guard isInstalled(id) else { throw LauncherError("Set up \(id.title) first.") }
                waitForExit = try await CustomLaunch(paths: paths(id), engine: engine).start().wait
            }
            running = id
            let started = Date.now
            update { $0.games[id, default: GameState()].lastPlayed = started }
            Task.detached { [weak self] in
                let status = await waitForExit()
                await self?.finished(id, status: status, after: Date.now.timeIntervalSince(started))
            }
        }
    }

    /// Reports a game that failed within seconds, before it could show anything itself.
    func finished(_ id: GameID, status: Int32?, after seconds: TimeInterval) {
        running = nil
        revision += 1
        guard let status, status != 0, seconds < 10 else { return }
        let state = state(id)
        if state.edition == .custom, let engine = state.customEngine, engine.needsApproval {
            problem = (id, "macOS may have blocked \(engine.name). In System Settings > Privacy & Security, click Open Anyway, then press Play again.")
        } else {
            problem = (id, "It closed right after starting. Click Show Log for details.")
        }
    }

    // MARK: Helpers

    private func perform(_ start: String, settingUp: Bool = false, _ work: () async throws -> Void) async throws {
        try require(activity == nil, "HP Launcher is still busy. Try again in a moment.")
        activity = start
        isSettingUp = settingUp
        defer {
            activity = nil
            isSettingUp = false
            revision += 1
            if settingUp { onSetupFinished?() }
        }
        await recovery?.value
        try await work()
    }

    /// Files chosen in an open panel are readable only inside this scope.
    private func withSecurityScope<T>(_ url: URL, _ work: () async throws -> T) async throws -> T {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try await work()
    }

    private func update(_ change: (inout Preferences) -> Void) {
        var next = preferences
        change(&next)
        guard next != preferences else { return }
        preferences = next
        next.save(to: root.preferences)
    }
}
