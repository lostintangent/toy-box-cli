import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Overview {
    /// A team member as the overview shows them: their status, whether a quiet one means they're idle, and while they
    /// wait, when they check again and the command whose exit wakes them. Their row sums it up on one line, and the
    /// member popover shows it whole, so the two read one value and never drift apart.
    struct Member: Equatable {
        let agent: ChannelAgent
        let status: ChannelAgent.StatusLine
        /// Whether a quiet status means they're idle, rather than that nothing's known.
        let isIdle: Bool
        /// How long until they check again, as `8m`.
        let countdown: String?
        /// The command whose exit wakes them, as the Mac shows it.
        let command: String?

        /// A waiting member's countdown reads at `now`, and with none, as for those working, there's none.
        init(_ agent: ChannelAgent, in store: ChannelStore, now: Date? = nil, locale: Locale = .current) {
            let isAvailable = !store.phase.isUnavailable
            let presence = store.presence[agent.id]
            self.agent = agent
            status = ChannelAgent.StatusLine(presence: presence, isAvailable: isAvailable)
            isIdle = isAvailable && presence != nil
            countdown = now.flatMap { now in
                ChannelAgent.Countdown.wake(for: presence, isAvailable: isAvailable).map {
                    ChannelAgent.Countdown(wake: $0, now: now, locale: locale).text
                }
            }
            command = isAvailable ? presence?.wakeCommand : nil
        }

        /// What their status says, or an idle member's role while it has nothing to say.
        var words: String {
            let role = agent.role?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return status.cue == .none && isIdle && !role.isEmpty ? role : status.text
        }
    }
}

/// Members shown whole, since a long status is cut short in a row: a team member beside the overview, or everyone
/// working above the presence row. It's a raised panel with a blank row and a column inside each edge, and each
/// member is their avatar, their name in bold and their status wrapped under it, with a wait's parts each on their
/// own lines, a blank row between members. It holds nothing to click, and its rows don't light.
struct MemberPopover: View {
    let members: [Overview.Member]
    /// Its width, its border included.
    let width: Int

    @Environment(\.theme) private var theme

    /// The widest it gets.
    static let widest = 40

    var body: some View {
        Panel(width: width) {
            Text(" ")
            ForEach(members.indices, id: \.self) { index in
                if index > 0 { Text(" ") }
                row(members[index]).padding(.horizontal, 1)
            }
            Text(" ")
        }
        .hoverEffectDisabled()
    }

    private func row(_ member: Overview.Member) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Tile(member.agent, theme: theme, rows: 2)
            Text(" ")
            VStack(alignment: .leading, spacing: 0) {
                Text(member.agent.name).bold()
                status(member)
            }
        }
    }

    /// The status as the row's, unclipped: working with its spinner and shimmer, waiting in amber with when it checks
    /// again and the command it waits on, an error with `!` in red, and quiet in the secondary ink.
    @ViewBuilder private func status(_ member: Overview.Member) -> some View {
        let status = member.status
        switch status.cue {
        case .working:
            HStack(alignment: .top, spacing: 0) {
                let fill = member.agent.avatar?.color ?? Tile.channelFill
                ProgressView().foregroundStyle(theme.mark(fill, on: theme.raise))
                Text(" ")
                Text(status.text).foregroundStyle(theme.secondary).shimmer()
            }
        case .waiting:
            Text(status.text).foregroundStyle(theme.waiting)
            if let countdown = member.countdown { Text("◷ \(countdown)").foregroundStyle(theme.secondary) }
            if let command = member.command {
                HStack(alignment: .top, spacing: 0) {
                    Symbol(name: .terminal, ink: theme.secondary, fallback: Glyphs.command)
                    Text(" ")
                    Text(command)
                }
            }
        case .error:
            HStack(alignment: .top, spacing: 0) {
                Text("! ").bold().foregroundStyle(theme.error)
                Text(status.text).foregroundStyle(theme.error)
            }
        case .none:
            Text(member.words).foregroundStyle(theme.secondary)
        }
    }
}
