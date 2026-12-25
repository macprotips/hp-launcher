import SwiftUI

struct MainView: View {
    @Environment(Library.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var library = library
        let game = library.selected
        GeometryReader { window in
            // The title block grows with the window, up to 1.5x, so it holds its place on large displays.
            let scale = min(max(window.size.height / 660, 1), 1.5)
            ZStack(alignment: .bottomLeading) {
                NightScene(game: game)
                    .id(game)
                    .transition(.opacity)
                Hero(game: game, scale: scale)
                    .id(game)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
                    .padding(.leading, 72 * scale)
                    .padding(.trailing, 64)
                    .padding(.bottom, 64 * scale)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: game)
        .foregroundStyle(Theme.ink)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Game", selection: $library.selected) {
                    ForEach(GameID.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings")
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .sheet(isPresented: $library.showingSetup) { SetupView(game: game) }
    }
}

/// Year, title, an optional status line, then Play and the edition.
private struct Hero: View {
    @Environment(Library.self) private var library
    let game: GameID
    var scale: CGFloat = 1

    var body: some View {
        let ready = library.isReady(game)
        let edition = library.state(game).edition
        let controls = min(scale, 1.25)   // the button and tabs grow less than the title

        VStack(alignment: .leading, spacing: 0) {
            Text("\(game.schoolYear) · \(String(game.year))".uppercased())
                .font(Theme.display(12 * scale))
                .tracking(3.4 * scale)
                .foregroundStyle(Theme.gold)
                .accessibilityLabel("Year \((GameID.allCases.firstIndex(of: game) ?? 0) + 1), \(String(game.year))")
            Text(game.title)
                .font(Theme.display(52 * scale))
                .accessibilityAddTraits(.isHeader)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 4)
                .padding(.top, 6)
            if let status {
                Text(status)
                    .font(.system(size: 14 * min(scale, 1.2)))
                    .foregroundStyle(Theme.secondaryInk)
                    .padding(.top, 6)
            }
            HStack(spacing: 28 * controls) {
                Button { library.playOrSetUp(game) } label: {
                    if ready { Label(library.canContinue(game) ? "Continue" : "Play", systemImage: "play.fill") } else { Text("Set Up") }
                }
                .buttonStyle(CandleButtonStyle(scale: controls))
                .keyboardShortcut(.defaultAction)
                .disabled(library.activity != nil || library.running != nil)
                .contextMenu {
                    if ready && library.canContinue(game) {
                        Button("Start a New Game") { library.start(game, newGame: true) }.disabled(library.activity != nil || library.running != nil)
                    }
                    if ready { Button("Set Up Again…") { library.showingSetup = true }.disabled(library.activity != nil) }
                }
                .accessibilityHint(!ready ? "Opens the setup steps for \(game.title)"
                                   : library.canContinue(game) ? "Continues your latest save" : "Starts \(game.title), \(edition.title)")
                EditionPicker(game: game, scale: controls)
            }
            .padding(.top, 26 * controls)
        }
        .alert("Couldn’t start \((library.problem?.game ?? game).title)", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
            Button("OK") {}
            if let failed = library.problem?.game, Files.exists(library.paths(failed).log) {
                Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([library.paths(failed).log]) }
            }
        } message: { Text(library.problem?.message ?? "") }
    }

    /// Shown only when it adds something the button doesn't say.
    private var status: String? {
        if let activity = library.activity { return activity }
        if library.running == game { return "Playing now." }
        if let other = library.running { return "\(other.title) is running." }
        if library.isInstalled(game), let problem = library.filesProblem(game) { return problem }
        if library.isReady(game), let last = library.state(game).lastPlayed { return "Last played \(last.formatted(.relative(presentation: .named)))." }
        return nil
    }
}
