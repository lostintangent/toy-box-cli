import Starling
import ToyBoxClient
import ToyBoxKit

/// The top bar: the open channel's tile, name and purpose, then what needs you and who's working across every
/// server. While the transcript shows only your messages, "⇄ Your Messages" takes the purpose's place. Under 70
/// columns the purpose goes and the totals keep only their numbers. Under 25 rows the status bar takes the totals.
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
                Tile(channel, picture: app.openCatalog.flatMap { Tile.Picture(channel, api: $0.api) })
                Text(" ")
                Text(channel.name).bold().lineLimit(1).truncationMode(.tail).layoutPriority(1)
                if app.transcript?.filter == .yours {
                    Text("  \(Text("⇄").foregroundStyle(theme.secondary)) Your Messages").lineLimit(1).truncationMode(.tail)
                } else if !isCompact, let purpose = channel.purposePreview {
                    Text("  ")
                    Text(purpose).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: 2)
            Totals(app.servers, open: app.openChannel).drawn(isCompact: isCompact).layoutPriority(2)
            Text(" ")
        }
        .background(theme.panel)
    }
}

extension TopBar {
    /// What needs you and who's working, across every server. Archived channels keep working and asking, but the
    /// totals leave them out, as every summary of the list does.
    struct Totals: Equatable {
        /// The channels waiting for your reply. One whose reply is on its way no longer counts.
        let waiting: Int
        /// The agents working now.
        let working: Int

        init(_ servers: ChannelServers, open: ChannelTarget?) {
            var waiting = 0
            var working = 0
            for catalog in servers.shown {
                let openChannelIDs = catalog.openChannelIDs(open)
                waiting += catalog.waitingRequests(openChannelIDs: openChannelIDs).count { $0.channel.group != .archived }
                guard !catalog.working.isEmpty else { continue }
                let listing = ChannelListing(catalog: catalog, openChannelIDs: openChannelIDs)
                for channel in catalog.channels where channel.group != .archived {
                    working += listing.working(channel, agents: listing.agents(channel)).count
                }
            }
            self.waiting = waiting
            self.working = working
        }

        /// The columns the totals take as `drawn(isCompact:)` draws them.
        func columns(isCompact: Bool) -> Int {
            let parts = parts(isCompact: isCompact)
            let waiting = parts.waiting.map { ColumnWidth.of($0.number + $0.words) } ?? 0
            return waiting + (parts.working.map { (parts.waiting == nil ? 0 : 2) + 1 + ColumnWidth.of($0) } ?? 0)
        }

        /// The totals in a bar: `? 2 need you` in amber with its number in bold, then a spinner and `4 working` in the
        /// secondary ink two columns after it, or only their numbers when compact, as under 70 columns and in the
        /// status bar. A total of zero leaves its part out, so a quiet day shows nothing.
        func drawn(isCompact: Bool) -> some View { Drawn(parts: parts(isCompact: isCompact)) }

        private func parts(isCompact: Bool) -> Parts {
            (waiting > 0 ? ("? \(waiting)", isCompact ? "" : waiting == 1 ? " needs you" : " need you") : nil,
             working > 0 ? " \(working)" + (isCompact ? "" : " working") : nil)
        }

        private typealias Parts = (waiting: (number: String, words: String)?, working: String?)

        private struct Drawn: View {
            let parts: Parts

            @Environment(\.theme) private var theme

            var body: some View {
                HStack(spacing: 0) {
                    if let waiting = parts.waiting {
                        Text("\(Text(waiting.number).bold())\(waiting.words)").foregroundStyle(theme.waiting).lineLimit(1)
                    }
                    if let working = parts.working {
                        Text(parts.waiting == nil ? "" : "  ")
                        ProgressView().foregroundStyle(theme.secondary)
                        Text(working).foregroundStyle(theme.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}
