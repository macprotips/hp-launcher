import SwiftUI
import UniformTypeIdentifiers

/// The steps to make a game playable in the chosen edition, each marked done or not.
struct SetupView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let game: GameID
    /// One open panel for every step: SwiftUI handles only one file importer per view reliably.
    private enum Choice { case crossOver, files, graphics, engine }
    @State private var choosing = false
    @State private var target = Choice.files   // separate from `choosing`, which resets before the result arrives
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            let edition = library.state(game).edition
            let original = edition == .original
            VStack(alignment: .leading, spacing: 6) {
                Text(edition.title.uppercased()).font(Theme.display(11)).tracking(2.2).foregroundStyle(Theme.gold)
                Text("Set Up \(game.title)").font(Theme.display(26))
            }
            VStack(spacing: 0) {
                if original {
                    Step(number: 1, title: "CrossOver", detail: crossOverDetail, done: library.crossOver != nil,
                         action: library.crossOver == nil ? "Choose…" : "Change…") { choose(.crossOver) }
                    Divider().padding(.leading, 58)
                }
                Step(number: original ? 2 : 1, title: "Your game files", detail: filesDetail,
                     done: library.isInstalled(game) && library.filesProblem(game) == nil,
                     warning: library.filesProblem(game) != nil,
                     action: library.isInstalled(game) ? "Replace…" : "Choose…",
                     enabled: library.activity == nil) { choose(.files) }
                if original {
                    Divider().padding(.leading, 58)
                    Step(number: 3, title: "Graphics support", detail: graphicsDetail,
                         done: library.graphicsReady(game), action: library.graphicsReady(game) ? "Replace…" : "Choose…",
                         enabled: library.isInstalled(game) && library.activity == nil) { choose(.graphics) }
                }
                if edition == .custom {
                    let engine = library.state(game).customEngine
                    Divider().padding(.leading, 58)
                    Step(number: 2, title: "Engine", detail: engineDetail(engine), done: engine?.exists == true,
                         action: engine == nil ? "Choose…" : "Change…") { choose(.engine) }
                    if let engine {
                        ArgumentsField(engine: engine) { library.setCustomEngine($0, for: game) }
                    }
                }
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let activity = library.activity {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).font(.system(size: 13)).foregroundStyle(.secondary) }
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13)).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if Files.exists(library.paths(game).log) {
                    Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([library.paths(game).log]) }.controlSize(.large)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).controlSize(.large)
                    .disabled(library.activity != nil)
            }
        }
        .padding(32)
        .frame(width: 580)
        .onExitCommand { if library.activity == nil { dismiss() } }
        .interactiveDismissDisabled(library.activity != nil)
        .fileImporter(isPresented: $choosing, allowedContentTypes: allowedTypes) { result in
            if case .success(let url) = result { use(url) }
        }
        .fileDialogDefaultDirectory(target == .crossOver ? URL(filePath: "/Applications") : target == .graphics ? .downloadsDirectory : nil)
    }

    private func choose(_ choice: Choice) {
        target = choice
        choosing = true
    }

    private func use(_ url: URL) {
        problem = nil
        Task {
            do {
                switch target {
                case .crossOver: try library.useCrossOver(at: url)
                case .files: try await library.importGame(game, from: url)
                case .graphics: try await library.installGraphics(game, from: url)
                case .engine:
                    let engine = CustomEngine(path: url.path, arguments: library.state(game).customEngine?.arguments ?? "")
                    try require(engine.exists, "That isn’t an app or a program HP Launcher can start.")
                    library.setCustomEngine(engine, for: game)
                }
            } catch { problem = error.localizedDescription }
        }
    }

    private var allowedTypes: [UTType] {
        switch target {
        case .crossOver: [.applicationBundle]
        case .graphics: [.zip]
        case .engine: [.application, .unixExecutable]
        case .files: [.folder, .zip, .diskImage, UTType(filenameExtension: "iso") ?? .data]
        }
    }

    private func engineDetail(_ engine: CustomEngine?) -> String {
        guard let engine else {
            return game == .hp1
                ? "Another developer’s engine, such as OpenHP1: choose its openhp1-game program, and HP Launcher sets it up."
                : "Another developer’s engine for \(game.title), such as a decompilation or recompilation. A Mac app or a command-line program."
        }
        guard engine.exists else { return "\(engine.name) isn’t where it was. Choose it again." }
        let ready = if engine.isOpenHP1 { "OpenHP1, set up to use your game files." }
            else if engine.isApp { "\(engine.name). Add {game} to its arguments if it needs the game folder." }
            else { "\(engine.name). It starts in the game folder." }
        guard engine.needsApproval else { return ready }
        return ready + " The first time, macOS will say it can’t open it, because it came from the internet. Click Done, then in System Settings > Privacy & Security, click Open Anyway and press Play again."
    }

    private var filesDetail: String {
        guard let record = library.record(game) else { return "The folder your PC copy of \(game.title) is installed in, or a ZIP or disc image of it." }
        if let problem = library.filesProblem(game) { return problem }
        return "Installed: \(record.fileCount) files, \(ByteCountFormatter.string(fromByteCount: record.bytes, countStyle: .file))."
    }

    private var graphicsDetail: String {
        guard Graphics.isInstalled(library.paths(game)) else {
            return "The free dgVoodoo 2.79.3. [Download the ZIP](\(Graphics.download)), then choose it here. Newer releases crash these games."
        }
        return "dgVoodoo \(Graphics.supportedVersion) is ready."
    }

    private var crossOverDetail: String {
        guard let crossOver = library.crossOver else {
            return "Runs the original Windows games. Get CrossOver 26 or newer, or CrossOver Preview, from [codeweavers.com](https://www.codeweavers.com/crossover), then choose it here."
        }
        return "\(crossOver.name) is ready."
    }
}

/// Extra command-line arguments for a custom engine, saved as the player types.
private struct ArgumentsField: View {
    let engine: CustomEngine
    let save: (CustomEngine) -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Arguments (optional)", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13, design: .monospaced))
                .onSubmit(commit)
            Text("Only if the engine needs them. {game} stands for the game folder.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(.leading, 58)
        .padding(.trailing, 18)
        .padding(.bottom, 16)
        .onAppear { text = engine.arguments }
        .onChange(of: text) { commit() }
    }

    private func commit() {
        var updated = engine
        updated.arguments = text
        if updated != engine { save(updated) }
    }
}

private struct Step: View {
    let number: Int
    let title: String
    let detail: String
    let done: Bool
    var warning = false
    let action: String
    var enabled = true
    let perform: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Group {
                if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                else if warning { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                else { Image(systemName: "\(number).circle").foregroundStyle(.secondary) }
            }
            .accessibilityLabel(done ? "Done" : warning ? "Needs attention" : "Step \(number)")
            .font(.system(size: 20))
            .frame(width: 24)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(LocalizedStringKey(detail)).font(.system(size: 13)).foregroundStyle(warning ? .primary : .secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button(action, action: perform).disabled(!enabled)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .opacity(enabled || done ? 1 : 0.5)
    }
}
