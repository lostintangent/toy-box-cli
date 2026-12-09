import Starling
import ToyBoxClient
import ToyBoxKit

/// Who's working in the open channel on the row above the composer: a spinner in each working agent's color, then
/// who's working, shimmering, and when one agent is, what it wrote it's doing after a `·`. Compact, it says only
/// who's working. It holds what it last knew through a quick reconnect, as the channel's store does, and says so while
/// the channel is unavailable.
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
                Text(Self.who(working)).foregroundStyle(theme.secondary).lineLimit(1).shimmer().layoutPriority(1)
                // One agent's status follows, if it wrote one, never the bare "Working" it reads as without.
                if !isCompact, working.count == 1, let status = Self.status(store.presence[working[0].id]) {
                    Text(" · " + status).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Who's working, in the iPhone app's words.
    static func who(_ working: [ChannelAgent]) -> String {
        switch working.count {
        case 1: "\(working[0].name) is working"
        case 2: "\(working[0].name) and \(working[1].name) are working"
        default: "\(working[0].name) and \(working.count - 1) others are working"
        }
    }

    /// What a working agent wrote it's doing, if anything.
    static func status(_ presence: ChannelAgent.Status?) -> String? {
        guard let text = presence?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
