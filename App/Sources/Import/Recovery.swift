import Foundation

/// Makes replacing a game safe to interrupt. The old copy waits in the import's work folder as
/// "Previous", its record as "Previous.json", until the new copy is complete.
extension Importer {
    /// Finishes or undoes imports that were cut short. A folder that can't be made safe is kept.
    static func removeLeftovers(in paths: GamePaths) async {
        let fm = FileManager.default
        for work in (try? fm.contentsOfDirectory(at: paths.root, includingPropertiesForKeys: nil)) ?? []
        where work.lastPathComponent.hasPrefix(".Import-") || work.lastPathComponent.hasPrefix(".Graphics-") {
            let disc = work.appending(path: "Disc")
            if Files.exists(disc) { await unmount(disc) }
            if (try? recover(work, into: paths)) != nil { try? fm.removeItem(at: work) }
        }
    }

    private static func recover(_ work: URL, into paths: GamePaths) throws {
        let fm = FileManager.default
        let previous = work.appending(path: "Previous"), previousRecord = work.appending(path: "Previous.json")
        let newRecord = work.appending(path: "installation.json")
        let installed = Files.exists(paths.install)

        if Files.exists(previous), !installed {
            try fm.moveItem(at: previous, to: paths.install)
            if Files.exists(previousRecord) { try fm.moveItem(at: previousRecord, to: paths.record) }
        } else if Files.exists(previous) {
            // The new record moves last, so without one here the import had finished.
            guard Files.exists(newRecord) else { return }
            try keepPlayerFiles(paths.game, from: previous, into: paths.install)
            try? fm.removeItem(at: paths.record)
            try fm.moveItem(at: newRecord, to: paths.record)
        } else if installed, !Files.exists(paths.record) {
            // Only a record had moved: the old copy's, or a first import's whose files are already in place.
            let filesMoved = !Files.exists(work.appending(path: "Game"))
            if Files.exists(previousRecord) { try fm.moveItem(at: previousRecord, to: paths.record) }
            else if filesMoved, Files.exists(newRecord) { try fm.moveItem(at: newRecord, to: paths.record) }
        }
    }

    /// HP1 keeps saves and settings inside the game folder, so they move to the new copy. Each is
    /// checked against its original before the old folder can go.
    static func keepPlayerFiles(_ game: GameID, from previous: URL, into install: URL) throws {
        guard game == .hp1 else { return }
        var pairs: [(original: URL, copy: URL)] = []
        if let saves = Files.resolve("Save", in: previous) {
            let target = Files.resolve("Save", in: install) ?? install.appending(path: "Save")
            for path in try FileManager.default.subpathsOfDirectory(atPath: saves.path) {
                let file = saves.appending(path: path)
                if Files.isDirectory(file) || file.pathExtension.lowercased() == "bmp" { continue }   // thumbnails come with the game
                pairs.append((file, target.appending(path: path)))
            }
        }
        let system = Files.resolve(game.systemFolder, in: install) ?? install.appending(path: game.systemFolder)
        for name in [game.settingsFile, "User.ini"] {
            guard let file = Files.resolve("\(game.systemFolder)/\(name)", in: previous) else { continue }
            pairs.append((file, Files.resolve(name, in: system) ?? system.appending(path: name)))
        }
        for (original, copy) in pairs {
            try Files.makeDirectory(copy.deletingLastPathComponent())
            if !Files.exists(copy) { try FileManager.default.copyItem(at: original, to: copy) }
            try require(try Files.sha256(original) == Files.sha256(copy),
                        "Your saved games couldn’t be carried over safely, so nothing was changed. Try again.")
        }
    }

    static func unmount(_ disc: URL) async {
        _ = try? await Command.run(URL(filePath: "/usr/bin/hdiutil"), ["detach", disc.path, "-force"], timeout: 60)
    }
}
