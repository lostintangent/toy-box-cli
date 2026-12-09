import Starling
import ToyBoxClient
import ToyBoxKit

/// Who's working in the open channel, and on what, on the row above the composer: a spinner in each working agent's
/// color, then one agent's name and status, or how many are working and each status after a `·`, shimmering, until
/// the row runs out. Compact, it says who's working but not on what. It holds what it last knew through a quick
/// reconnect, as the channel's store does, and says so while the channel is unavailable.
struct Presence: View {
    let store: ChannelStore
    let isCompact: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        let working = TranscriptWorkingNowAgents(roster: store.roster, presence: store.presence).working
        HStack(spacing: 0) {
            if store.phase.isUnavailable {
                Text("Status unavailable while disconnected").foregroundStyle(theme.secondary).lineLimit(1)
            } else if !working.isEmpty {
                ForEach(working) { agent in
                    ProgressView().foregroundStyle(theme.mark(agent.avatar?.color ?? Tile.channelFill))
                }
                Text(" ")
                Text(Self.who(working)).bold(working.count == 1).lineLimit(1).layoutPriority(1)
                if !isCompact {
                    let statuses = working.map { TranscriptWorkingNowAgents.status(store.presence[$0.id]) }
                    Text(verbatim: " · " + statuses.joined(separator: " · ")).foregroundStyle(theme.secondary)
                        .lineLimit(1).truncationMode(.tail).shimmer()
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// One agent's name, or how many are working, as the Apple apps say it.
    static func who(_ working: [ChannelAgent]) -> String {
        switch working.count {
        case 1: working[0].name
        case 2: "\(working[0].name) and \(working[1].name) are working"
        default: "\(working.count) agents are working"
        }
    }
}
