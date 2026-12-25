import XCTest
@testable import HP_Launcher

@MainActor
final class LibraryTests: XCTestCase {
    func testPreferencesPersistAcrossLaunches() throws {
        let root = DataRoot(url: FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: root.url) }
        let first = Library(root: root)
        first.selected = .hp3
        first.setEdition(.remastered, for: .hp3)   // not offered for this year, so it must not stick
        let second = Library(root: root)
        XCTAssertEqual(second.selected, .hp3)
        XCTAssertEqual(second.state(.hp3).edition, .original)
        XCTAssertEqual(second.state(.hp1).edition, .original)
    }

    func testUnreadablePreferencesFallBackToDefaults() throws {
        let root = DataRoot(url: FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: root.url) }
        try FileManager.default.createDirectory(at: root.url, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: root.preferences)
        XCTAssertEqual(Library(root: root).selected, .hp1)
    }

    func testAControllerMovesThroughGamesAndOfferedEditions() {
        let root = DataRoot(url: FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: root.url) }
        let library = Library(root: root, helpers: root.url)   // no engines, so no Remastered
        let controller = ControllerInput(library: library)
        controller.perform(.previousGame)
        XCTAssertEqual(library.selected, .hp3)
        controller.perform(.nextEdition)
        XCTAssertEqual(library.state(.hp3).edition, .custom)
        controller.perform(.play)
        XCTAssertTrue(library.showingSetup)
        controller.perform(.nextGame)
        XCTAssertEqual(library.selected, .hp3, "Setup is open, so the window behind it stays put.")
    }

    func testOnlyAGameThatFailsAtOnceIsReported() {
        let library = Library(root: DataRoot(url: FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)")))
        library.finished(.hp2, status: 1, after: 600)
        library.finished(.hp2, status: 0, after: 1)
        library.finished(.hp2, status: nil, after: 1)
        XCTAssertNil(library.problem)
        library.finished(.hp2, status: 1, after: 1)
        XCTAssertEqual(library.problem?.game, .hp2)
    }
}
