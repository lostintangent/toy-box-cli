import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// Who's working in the open channel on the row above the composer: the stack of their avatars, then who's working,
/// shimmering, and when one agent is, what it wrote it's doing after a `·`. Compact, it says only
/// who's working. It holds what it last knew through a quick reconnect, as the channel's store does, and says so while
/// the channel is unavailable.
struct Presence: View {
    let store: ChannelStore
    let isCompact: Bool
    /// The time and locale a waiting member's countdown reads in.
    let now: Date
    let locale: Locale
    /// Whether who's working is listed above the row, which the pointer resting on it lists.
    let showsWorking: Binding<Bool>

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let working = TranscriptWorkingNowAgents(roster: store.roster, presence: store.presence).working
        HStack(spacing: 0) {
            if store.phase.isUnavailable {
                Text("Status unavailable while disconnected").foregroundStyle(theme.secondary).lineLimit(1)
            } else if !working.isEmpty {
                HStack(spacing: 0) {
                    Stack(working.map { Tile($0, theme: theme) })
                    Text(" ")
                    Text(Self.who(working)).foregroundStyle(theme.secondary).lineLimit(1).shimmer().layoutPriority(1)
                    // One agent's status follows, if it wrote one, never the bare "Working" it reads as without.
                    if !isCompact, working.count == 1, let status = Self.status(store.presence[working[0].id]) {
                        Text(" · " + status).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                    }
                }
                // Each working agent whole, upward from the row, its left edge on the stack's.
                .popover(isPresented: showsWorking, arrowEdge: .top, presentsOnHover: true) {
                    MemberPopover(members: working.map { Overview.Member($0, in: store, now: now, locale: locale) },
                                  width: min(MemberPopover.widest, max(1, size.columns - 4)))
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
