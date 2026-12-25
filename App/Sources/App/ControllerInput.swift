import GameController

/// Drives the main window from a controller. macOS sends input only while the launcher is in front.
@MainActor
final class ControllerInput {
    enum Action { case previousGame, nextGame, previousEdition, nextEdition, play }

    private let library: Library

    init(library: Library) {
        self.library = library
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.attachAll() }
        }
        attachAll()
    }

    private func attachAll() {
        for controller in GCController.controllers() {
            guard let pad = controller.extendedGamepad else { continue }
            controller.handlerQueue = .main
            bind(pad.dpad.left, to: .previousGame)
            bind(pad.dpad.right, to: .nextGame)
            bind(pad.leftThumbstick.left, to: .previousGame)
            bind(pad.leftThumbstick.right, to: .nextGame)
            bind(pad.leftShoulder, to: .previousEdition)
            bind(pad.rightShoulder, to: .nextEdition)
            bind(pad.buttonA, to: .play)
        }
    }

    private func bind(_ button: GCControllerButtonInput, to action: Action) {
        button.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            MainActor.assumeIsolated { self?.perform(action) }
        }
    }

    func perform(_ action: Action) {
        guard !library.showingSetup, library.problem == nil, library.activity == nil, library.running == nil else { return }
        let game = library.selected
        switch action {
        case .previousGame: library.selected = step(-1, from: game, in: GameID.allCases)
        case .nextGame: library.selected = step(1, from: game, in: GameID.allCases)
        case .previousEdition: library.setEdition(step(-1, from: library.state(game).edition, in: editions), for: game)
        case .nextEdition: library.setEdition(step(1, from: library.state(game).edition, in: editions), for: game)
        case .play: library.playOrSetUp(game)
        }
    }

    private var editions: [Edition] { Edition.allCases.filter { library.available($0, for: library.selected) } }

    private func step<T: Equatable>(_ offset: Int, from current: T, in all: [T]) -> T {
        guard let index = all.firstIndex(of: current) else { return current }
        return all[(index + offset + all.count) % all.count]
    }
}
