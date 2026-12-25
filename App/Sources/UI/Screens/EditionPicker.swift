import SwiftUI

/// The editions as small caps, a gold rule under the chosen one, then ⓘ.
struct EditionPicker: View {
    @Environment(Library.self) private var library
    let game: GameID
    var scale: CGFloat = 1
    @State private var showingInfo = false
    @Namespace private var rule

    var body: some View {
        HStack(spacing: 14 * scale) {
            HStack(spacing: 22 * scale) {
                ForEach(Edition.allCases, id: \.self, content: tab)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Edition")
            info
        }
    }

    private func tab(_ edition: Edition) -> some View {
        let selected = edition == library.state(game).edition
        let offered = library.available(edition, for: game)
        let beta = edition == .remastered && offered && game.remasteredIsBeta
        return Button { withAnimation(.snappy(duration: 0.25)) { library.setEdition(edition, for: game) } } label: {
            HStack(alignment: .top, spacing: 6 * scale) {
                VStack(spacing: 7 * scale) {
                    Text(edition.title.uppercased())
                        .font(Theme.display(13 * scale))
                        .tracking(2.4 * scale)
                        .foregroundStyle(selected ? Theme.ink : Theme.secondaryInk.opacity(offered ? 0.75 : 0.6))
                    ZStack {
                        Capsule().fill(.clear).frame(height: 1.5)
                        if selected { Capsule().fill(Theme.gold).frame(height: 1.5).matchedGeometryEffect(id: "rule", in: rule) }
                    }
                }
                if beta { betaTag }
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!offered)
        .help(offered ? edition.summary(for: game) : "Remastered isn’t available for \(game.title) yet.")
        .accessibilityLabel(beta ? "\(edition.title), beta" : edition.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var betaTag: some View {
        Text("BETA")
            .font(.system(size: 9.5 * scale, weight: .semibold))
            .tracking(0.9 * scale)
            .foregroundStyle(Theme.gold)
            .padding(.horizontal, 5 * scale)
            .padding(.vertical, 1.5 * scale)
            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.65), lineWidth: 0.75))
            .offset(y: -1)
    }

    private var info: some View {
        Button { showingInfo.toggle() } label: {
            Image(systemName: "info.circle").font(.system(size: 14 * scale)).foregroundStyle(Theme.secondaryInk)
                .frame(width: 22 * scale, height: 22 * scale).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("About the editions")
        .accessibilityLabel("About the editions of \(game.title)")
        .popover(isPresented: $showingInfo, arrowEdge: .bottom) {
            EditionInfo(game: game, remasteredAvailable: library.available(.remastered, for: game))
        }
        .padding(.bottom, 8 * scale)   // level with the names, which sit above their rule
    }
}
