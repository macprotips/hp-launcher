import Foundation

extension Importer {
    /// Finds the folder holding this game, up to eight levels down, and explains a wrong game or a duplicate.
    static func findGame(_ game: GameID, in root: URL) throws -> URL {
        var queue: [(URL, Int)] = [(root, 0)]
        var matches: [URL] = []
        var otherGame: GameID?
        var visited = 0
        while !queue.isEmpty {
            let (folder, depth) = queue.removeFirst()
            visited += 1
            guard visited < 20_000 else { break }
            if Files.resolve("Maps", in: folder) != nil, Files.resolve("System", in: folder) != nil {
                if game.identityFiles.allSatisfy({ Files.resolve($0, in: folder) != nil }) { matches.append(folder); continue }
                otherGame = otherGame ?? GameID.allCases.first { other in other.identityFiles.allSatisfy { Files.resolve($0, in: folder) != nil } }
            }
            guard depth < 8, let children = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles) else { continue }
            for child in children where Files.isDirectory(child) && !Files.isSymlink(child) { queue.append((child, depth + 1)) }
        }
        if matches.count == 1 { return matches[0] }
        try require(matches.isEmpty, "These files contain more than one copy of \(game.title). Choose the folder of just one copy.")
        if let otherGame { throw LauncherError("These are the files for \(otherGame.title), not \(game.title).") }
        if holdsInstaller(root) {
            throw LauncherError("This disc keeps \(game.title) packed inside its installer, which HP Launcher can’t open yet. Install the game on a Windows PC, then choose the installed game folder.")
        }
        throw LauncherError("\(game.title) wasn’t found in what you chose. Choose the disc image, ZIP or game folder of your PC copy.")
    }

    /// A disc whose game is still packed in InstallShield cabinets.
    private static func holdsInstaller(_ root: URL) -> Bool {
        let fm = FileManager.default
        let top = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let inner = top.filter(Files.isDirectory).prefix(40).flatMap { (try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
        return (top + inner).contains { file in
            let name = file.lastPathComponent.lowercased()
            return name.hasSuffix(".cab") || name == "setup.exe" || name == "data1.hdr"
        }
    }
}
