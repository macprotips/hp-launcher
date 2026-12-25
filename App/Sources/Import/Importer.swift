import Foundation

/// installation.json: what the importer found in the copy it installed.
struct InstallRecord: Codable, Equatable, Sendable {
    var format = 1
    var game: GameID
    var executableSHA256: String
    var copyProtected: Bool
    var fileCount: Int
    var bytes: Int64
    var importedAt: Date
}

/// Copies a game from the player's folder, ZIP or disc image into Games/HPx/Game. The player's own
/// files are only read.
struct Importer: Sendable {
    let paths: GamePaths
    var progress: @Sendable (String) -> Void = { _ in }

    static let maxFiles = 50_000
    static let maxFileBytes: Int64 = 2 << 30
    static let maxTotalBytes: Int64 = 16 << 30

    func run(from source: URL) async throws -> InstallRecord {
        try require(Files.freeSpace(at: paths.root) > 3 << 30, "Setting up needs about 3 GB of free space. Free some space and try again.")
        await Self.removeLeftovers(in: paths)
        let work = paths.root.appending(path: ".Import-\(UUID().uuidString)")
        try Files.makeDirectory(work)
        do {
            let record = try await importFiles(from: source, work: work)
            await cleanUp(work)
            return record
        } catch {
            // If the old copy couldn't be put back, its folder stays for removeLeftovers to try again.
            if !Files.exists(work.appending(path: "Previous")) { await cleanUp(work) }
            throw error
        }
    }

    private func cleanUp(_ work: URL) async {
        let disc = work.appending(path: "Disc")
        if Files.exists(disc) { await Self.unmount(disc) }
        try? FileManager.default.removeItem(at: work)
    }

    private func importFiles(from source: URL, work: URL) async throws -> InstallRecord {
        let game = paths.game
        progress("Reading your files…")
        let folder = try Self.findGame(game, in: try await open(source, work: work))
        for file in game.requiredFiles {
            try require(Files.resolve(file, in: folder) != nil, "Your copy is missing \(file). Choose a complete copy of \(game.title).")
        }

        progress("Copying game files…")
        let staging = work.appending(path: "Game")
        let copied = try copyGame(from: folder, to: staging)
        guard let executable = Files.resolve("\(game.systemFolder)/\(game.executable)", in: staging) else {
            throw LauncherError("Your copy is missing \(game.executable). Choose a complete copy of \(game.title).")
        }
        try require(GameSettings.shallowestDefaultINI(in: staging.appending(path: game.systemFolder)) != nil,
                    "Your copy is missing its Default.ini settings file. Choose a complete copy of \(game.title).")

        let record = InstallRecord(game: game, executableSHA256: try Files.sha256(executable),
                                   copyProtected: try Executable.isCopyProtected(executable),
                                   fileCount: copied.files, bytes: copied.bytes, importedAt: .now)
        progress("Installing…")
        try install(staging, record: record, work: work)
        return record
    }

    // MARK: Opening the source

    /// The folder to search: the player's own, or a mounted disc or expanded ZIP inside `work`.
    private func open(_ source: URL, work: URL) async throws -> URL {
        let size = Int64((try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        switch source.pathExtension.lowercased() {
        case "iso", "dmg", "cdr":
            try require(size > 0 && size <= Self.maxTotalBytes, "That doesn’t look like a disc image of \(paths.game.title).")
            try require(Files.freeSpace(at: paths.root) > size + 3 << 30,
                        "Setting up from this disc image needs more free space. Free some space and try again.")
            // Mount a private copy: hdiutil hangs, then fails, on an image the launcher opens straight from Downloads.
            let image = work.appending(path: "Image." + source.pathExtension), disc = work.appending(path: "Disc")
            progress("Reading your disc image…")
            try FileManager.default.copyItem(at: source, to: image)
            progress("Opening the disc…")
            try Files.makeDirectory(disc)
            try await Command.check(URL(filePath: "/usr/bin/hdiutil"),
                                    ["attach", image.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", disc.path],
                                    log: paths.log, timeout: 90, failure: "That disc image couldn’t be opened. Check that it isn’t damaged.")
            return disc
        case "zip":
            try require(Files.freeSpace(at: paths.root) > size * 3 + 3 << 30, "Setting up from this ZIP needs more free space. Free some space and try again.")
            let expanded = work.appending(path: "Extracted")
            do {
                try await Command.check(URL(filePath: "/usr/bin/ditto"), ["-x", "-k", source.path, expanded.path],
                                        log: paths.log, timeout: 900, failure: "That ZIP couldn’t be opened. Check that it isn’t damaged.")
            } catch {
                try require(Files.freeSpace(at: paths.root) > 1 << 30, "The disk filled up while opening the ZIP. Free some space and try again.")
                throw error
            }
            return expanded
        default:
            try require(Files.isDirectory(source), "Choose a disc image, ZIP or folder with your copy of \(paths.game.title).")
            return source
        }
    }

    // MARK: Copying

    private static let skippedExtensions: Set<String> = ["log", "sys", "tmp", "original"]
    private static let skippedNames: Set<String> = ["hp.ini", "user.ini", "game.ini", "hppoa.ini", "running.ini"]

    private func copyGame(from folder: URL, to staging: URL) throws -> (files: Int, bytes: Int64) {
        let game = paths.game
        var files = 0, bytes: Int64 = 0
        let topLevel = game.requiredFolders.map { ($0, true) } + game.optionalFolders.map { ($0, false) }
        for (name, required) in topLevel {
            guard let source = Files.resolve(name, in: folder) else {
                try require(!required, "Your copy is missing its \(name) folder. Choose a complete copy of \(game.title).")
                continue
            }
            let target = staging.appending(path: name == "System" ? game.systemFolder : name)
            let walker = FileManager.default.enumerator(at: source, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
                                                        options: .skipsHiddenFiles)
            while let file = walker?.nextObject() as? URL {
                let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                try require(values.isSymbolicLink != true, "Your copy contains a linked file, which isn’t supported. Choose a regular copy of the game.")
                guard values.isRegularFile == true else { continue }
                let lower = file.lastPathComponent.lowercased(), ext = file.pathExtension.lowercased()
                if Self.skippedExtensions.contains(ext) || Self.skippedNames.contains(lower) { continue }
                if name == "save" && ext != "bmp" { continue }   // level thumbnails only, never saves
                if ext == "exe" && lower != game.executable.lowercased() { continue }

                let size = Int64(values.fileSize ?? 0)
                try require(files < Self.maxFiles && size <= Self.maxFileBytes && bytes + size <= Self.maxTotalBytes,
                            "Your copy is larger than any version of \(game.title). Choose just the game’s own files.")
                // By depth, not by trimming the source path: the walker resolves links such as /tmp in the URLs it returns.
                let destination = target.appending(path: file.pathComponents.suffix(walker?.level ?? 1).joined(separator: "/"))
                try Files.makeDirectory(destination.deletingLastPathComponent())
                try FileManager.default.copyItem(at: file, to: destination)
                if ["exe", "dll"].contains(ext) {
                    try require(Executable.isWindows32(destination), "\(file.lastPathComponent) isn’t a valid Windows program.")
                }
                files += 1
                bytes += size
            }
        }
        return (files, bytes)
    }

    // MARK: Installing

    /// Swaps the new copy in. See Recovery.swift for what happens if this is interrupted.
    private func install(_ staging: URL, record: InstallRecord, work: URL) throws {
        let fm = FileManager.default
        let previous = work.appending(path: "Previous"), previousRecord = work.appending(path: "Previous.json")
        let newRecord = work.appending(path: "installation.json")
        try JSONEncoder.pretty.encode(record).write(to: newRecord, options: .atomic)

        if Files.exists(paths.record) { try fm.moveItem(at: paths.record, to: previousRecord) }
        do {
            if Files.exists(paths.install) { try fm.moveItem(at: paths.install, to: previous) }
            try fm.moveItem(at: staging, to: paths.install)
            if Files.exists(previous) { try Self.keepPlayerFiles(paths.game, from: previous, into: paths.install) }
        } catch {
            if Files.exists(previous) {
                try? fm.removeItem(at: paths.install)
                try? fm.moveItem(at: previous, to: paths.install)
            }
            if Files.exists(previousRecord), !Files.exists(previous) { try? fm.moveItem(at: previousRecord, to: paths.record) }
            throw error
        }
        try fm.moveItem(at: newRecord, to: paths.record)
        try? fm.removeItem(at: paths.root.appending(path: "imported-files.json"))   // left by 1.0.0
    }
}
