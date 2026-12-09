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

    @Environment(\.theme) private var theme

    var body: some View {
        let _ = model.version
        let _ = model.prepare()
        let place = model.place
        let context = TranscriptRow.Context(store: model.store, agents: model.store.roster, theme: theme, accent: accent,
                                            columns: Int(place.visibleSize.width), rows: Int(place.visibleSize.height),
                                            now: model.now(), calendar: model.calendar, pictures: model.pictures,
                                            find: model.find)
        ZStack(alignment: .topLeading) {
            Viewport(model.shown(), id: \.id, top: \.top, offset: Int(place.contentOffset.y),
                     onMeasure: { model.measure($0, height: $1) },
                     onResize: { model.resize(to: (columns: $0.columns, rows: $0.rows)) },
                     onScroll: { model.scroll(by: $0) }) { shown in
                TranscriptRow(row: shown.row, context: context, isSelected: shown.isSelected, isExpanded: shown.isExpanded)
            }
            if let menu = model.menu() {
                ActionsMenu(menu: menu, context: context)
                    .padding(EdgeInsets(top: menu.top, leading: context.margin + context.avatarColumn, bottom: 0, trailing: 0))
            }
            if let arrived = model.arrivedBelow() {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LatestPill(arrived: arrived, theme: theme)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    /// On the transcript's last row while you're scrolled away from the newest message: how many arrived below, as in
    /// `↓ 3 new`, or `↓ Latest ⌃J`.
    private struct LatestPill: View {
        let arrived: Int
        let theme: Theme

        var body: some View {
            let words = arrived > 0
                ? Text(" \(Text("↓").foregroundStyle(theme.unread)) \(arrived) new ").bold()
                : Text(" \(Text("↓").foregroundStyle(theme.secondary)) Latest \(Text("⌃J").foregroundStyle(theme.secondary)) ")
            words.background(theme.raise)
        }
    }

    /// A row on screen, the row of the content it starts at, and how browsing marks it.
    struct Shown {
        let row: TranscriptListRow
        let top: Int
        let isSelected: Bool
        let isExpanded: Bool
        var id: String { row.id }
    }

    /// The actions open for the message you're on, the one Enter does, and the row of the band its top border is on.
    struct Menu {
        /// The rows its rounded border takes, above and below the actions.
        static let borders = 2

        let actions: [Action]
        let selected: Int
        let top: Int
    }

    /// Something you can do with the message you're on, and the key that does it.
    struct Action: Equatable {
        enum Kind: Equatable {
            case showAll
            case copy(String)
            case bookmark(Bool, Int)
            /// Sends a message that didn't send again, by its ID in the outbox.
            case sendAgain(UUID)
            /// Deletes a message that didn't send.
            case withdraw(UUID)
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
