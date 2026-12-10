import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// The open channel's transcript: the rows the Apple apps build, each where TranscriptKit's `Transcript` puts it,
/// so it lands where the channel opens, follows the newest message and holds the reader's place.
struct ChannelTranscript: View {
    let model: Model

    /// The server's accent, which marks the message you're on.
    let accent: Color
    /// Starts a reply to an agent, as the menu's Reply does.
    let reply: (ChannelAgent) -> Void
    /// Shows a message's picture at an index in the viewer, or nil where pictures are files.
    let view: ((ChannelMessage, Int) -> Void)?
    /// Sends the quick reply at an index as the answer to the waiting request.
    let answer: (ChannelMessage, Int) -> Void
    /// Opens a shared artifact in the reader.
    let read: (ChannelArtifact) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let _ = model.version
        let _ = model.prepare()
        let place = model.place
        let context = TranscriptRow.Context(store: model.store, agents: model.store.roster, theme: theme, accent: accent,
                                            columns: Int(place.visibleSize.width), rows: Int(place.visibleSize.height),
                                            now: model.now(), calendar: model.calendar, pictures: model.pictures,
                                            find: model.find, view: { view?($0, $1) }, open: { model.open($0) },
                                            read: { read($0) }, answer: { answer($0, $1) }, answering: model.answering,
                                            copies: model.copiedCode, reactors: model.reactors,
                                            showReactors: { model.showReactors($0) })
        ZStack(alignment: .topLeading) {
            Viewport(model.shown(), id: \.id, top: \.top, offset: Int(place.contentOffset.y),
                     onMeasure: { model.measure($0, height: $1) },
                     onResize: { model.resize(to: (columns: $0.columns, rows: $0.rows)) },
                     onScroll: { model.scroll(by: $0) }) { shown in
                TranscriptRow(row: shown.row, context: context, isSelected: shown.isSelected, isExpanded: shown.isExpanded,
                              expand: { model.expand(shown.row.id) })
            }
            if let menu = model.menu(views: view != nil) {
                // The menu hangs from a point on the message's edge, so a click anywhere outside the menu closes it.
                EmptyView()
                    .actionMenu(ActionMenu(actions: menu.actions.map { ($0.label, $0.title, $0.isDestructive) },
                                           selected: menu.selected, accent: context.accent, theme: context.theme,
                                           choose: { model.choose($0, reply: reply, view: view) },
                                           select: { model.selectAction($0) }, close: { model.closeMenu() }),
                                edge: menu.edge, leading: context.margin + context.avatarColumn)
                    .padding(.top, menu.row)
            }
        }
        .onChange(of: isFocused, initial: true) { model.look(isFocused) }
    }

    /// At the presence row's far end while you're scrolled away from the newest message, two columns after
    /// presence, as the Mac puts its Jump to Latest beside who's working: how many arrived below, as in `↓ 3 new`, or
    /// `↓ Latest ⌃J`, on the raise. A click goes to the newest message, as ⌃J does.
    struct LatestPill: View {
        let model: Model

        @Environment(\.theme) private var theme
        @Environment(\.capabilities) private var capabilities

        var body: some View {
            let _ = model.version
            if let arrived = model.arrivedBelow() {
                let words = arrived > 0
                    ? Text(" \(Text("↓").foregroundStyle(theme.unread)) \(arrived) new ").bold()
                    : Text(" \(Text("↓").foregroundStyle(theme.secondary)) Latest \(Text(Glyphs.key("⌃J", tmux: capabilities.tmux)).foregroundStyle(theme.secondary)) ")
                HStack(spacing: 0) {
                    Text("  ")
                    words.onTapGesture { model.scrollToEnd() }.background(theme.raise)
                }
            }
        }
    }

    /// The quick reply you chose for a request, by its message, and once your reply arrives, when, which the request's
    /// fade runs from.
    struct Answer: Equatable {
        let messageID: String
        let reply: Int
        var arrived: Date?
    }

    /// The reaction chip whose reactors are open, by its message and its kind.
    struct Reactors: Equatable {
        let messageID: String
        let reaction: String
    }

    /// A row on screen, the row of the content it starts at, and how browsing marks it.
    struct Shown {
        let row: TranscriptListRow
        let top: Int
        let isSelected: Bool
        let isExpanded: Bool
        var id: String { row.id }
    }

    /// The actions open for the message you're on, the one Enter does, and where the menu hangs from: the message's
    /// bottom or top edge, and that edge's row of the band.
    struct Menu {
        /// The rows its rounded border takes, above and below the actions.
        static let borders = 2

        let actions: [Action]
        let selected: Int
        let edge: VerticalEdge
        let row: Int
    }

    /// Something you can do with the message you're on, and the key that does it.
    struct Action: Equatable {
        enum Kind: Equatable {
            case showAll
            /// Starts the draft with the agent's mention, and gives the composer the keyboard.
            case reply(ChannelAgent)
            case copy(String)
            /// Copies a message's code blocks, as each block's Copy Code does.
            case copyCode([String])
            case bookmark(Bool, Int)
            /// Sends a message that didn't send again, by its ID in the outbox.
            case sendAgain(UUID)
            /// Deletes a message that didn't send.
            case withdraw(UUID)
            /// Shows the message's pictures in the viewer, from the first.
            case view(ChannelMessage)
            /// Opens an attachment: a picture in Preview, and any other file with Quick Look.
            case open(ChannelAttachment)
        }

        let key: Key
        /// The key as the menu writes it.
        let label: String
        let title: String
        let kind: Kind
        /// Whether it can't be undone, which the menu says in red.
        var isDestructive = false
    }
}
