import Starling
import ToyBoxClient
import ToyBoxKit

/// The top bar: the open channel's tile, name and purpose, then what needs you across every server. While the
/// transcript shows only your messages, "⇄ Your Messages" takes the purpose's place. Under 70 columns the purpose goes
/// and the total keeps only its number. Under 25 rows the status bar takes the total. A click on the channel's tile or
/// name opens the overview, as ⌃O does.
struct TopBar: View {
    let app: ToyApp

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let channel = app.openListedChannel
        let isCompact = Panes.isCompact(columns: size.columns)
        HStack(spacing: 0) {
            Text(" ")
            if let channel {
                HStack(spacing: 0) {
                    Tile(channel, picture: app.openCatalog.flatMap { Tile.Picture(channel, api: $0.api) })
                    Text(" ")
                    Text(channel.name).bold().lineLimit(1).truncationMode(.tail)
                }
                .layoutPriority(1)
                .onTapGesture { app.overview.toggle(isDocked: Panes(columns: size.columns).isOverviewDocked, app: app) }
                if app.transcript?.filter == .yours {
                    Text("  \(Text("⇄").foregroundStyle(theme.secondary)) Your Messages").lineLimit(1).truncationMode(.tail)
                } else if !isCompact, let purpose = channel.purposePreview {
                    Text("  ")
                    Text(purpose).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: 2)
            Total(app.servers, open: app.openChannel).drawn(isCompact: isCompact).layoutPriority(2)
            Text(" ")
        }
        .background(theme.panel)
    }
}

extension TopBar {
    /// What needs you across every server: the channels waiting for your reply. Archived channels keep asking, but the
    /// total leaves them out, as every summary of the list does. Who's working is presence's to say.
    struct Total: Equatable {
        /// The channels waiting for your reply. One whose reply is on its way no longer counts.
        let waiting: Int

        init(_ servers: ChannelServers, open: ChannelTarget?) {
            waiting = servers.shown.reduce(0) { total, catalog in
                total + catalog.waitingRequests(openChannelIDs: catalog.openChannelIDs(open))
                    .count { $0.channel.group != .archived }
            }
        }

        /// The columns the total takes as `drawn(isCompact:)` draws it.
        func columns(isCompact: Bool) -> Int {
            waiting > 0 ? ColumnWidth.of("? \(waiting)\(words(isCompact: isCompact))") : 0
        }

        /// The total in a bar: `? 2 need you` in amber with its number in bold, or only `? 2` when compact, as under 70
        /// columns and in the status bar. With nothing waiting it shows nothing.
        func drawn(isCompact: Bool) -> some View { Drawn(waiting: waiting, words: words(isCompact: isCompact)) }

        private func words(isCompact: Bool) -> String {
            isCompact ? "" : waiting == 1 ? " needs you" : " need you"
        }

        private struct Drawn: View {
            let waiting: Int
            let words: String

            @Environment(\.theme) private var theme

            var body: some View {
                if waiting > 0 {
                    Text("\(Text("? \(waiting)").bold())\(words)").foregroundStyle(theme.waiting).lineLimit(1)
                }
            }
        }
    }
}
