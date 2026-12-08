import Foundation
import ToyBoxKit

/// Two servers' channels as design.md draws them: mac-studio's, with something of every kind, and its peer
/// mac-mini's. Every channel last moved more than a week before `now`, so its time is a date wherever the test runs.
enum Studio {
    static let now = try! Date("2026-12-08T20:00:00Z", strategy: .iso8601)

    static let studio = ChannelCatalog(
        lead: FakeServer.lead,
        channels: [
            channel("Launch site", "#6d4ee6", purpose: "Ship the landing page for 1.0", group: .pinned, waiting: true,
                    day: 27),
            channel("Recipe box", "#d9822b", purpose: "A tiny app for the family", day: 26),
            channel("Trip to Lisbon", "#2f9e8f", purpose: "Plan four days in Lisbon", waiting: true, day: 25),
            channel("Bug bash", "#d14d72", folder: "/Users/demo/Developer/api", finished: true, day: 24),
            channel("Weekly digest", "#3e63dd", purpose: "Summarize the week's work", unread: true, day: 23),
            channel("Docs refresh", "#7c8a99", folder: "/Users/demo/Developer/docs-site", day: 22),
            channel("Old launch", "#64748b", purpose: "The 0.9 launch", group: .archived, day: 2),
            channel("Q3 plans", "#64748b", purpose: "What we planned for the summer", group: .archived, day: 1),
        ],
        members: [
            agent("Ada", "#ea580c", in: "launch-site"), agent("Iris", "#0d9488", in: "launch-site"),
            agent("Kit", "#db2777", in: "recipe-box"),
        ],
        working: ["ada", "iris", "kit"]
    )

    static let mini = ChannelCatalog(
        lead: FakeServer.lead,
        channels: [
            channel("Trail Mix", "#c2410c", purpose: "My own mail client", unread: true, day: 21),
            channel("Holiday season", "#0e7490", purpose: "Plan the family holidays", day: 20),
        ],
        working: ["trail-mix"]
    )

    private static func channel(_ name: String, _ color: String, purpose: String? = nil, folder: String? = nil,
                                group: Channel.Group? = nil, waiting: Bool = false, finished: Bool = false,
                                unread: Bool = false, day: Int) -> Channel {
        Channel(id: name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, purpose: purpose,
                directory: folder, avatar: .mark(AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff")),
                model: ModelConfiguration(provider: "codex", name: "gpt-5.5"), latestSequence: unread || waiting || finished ? 9 : 8,
                seenThrough: 8, completedSequence: finished ? 9 : nil, requestSequence: waiting ? 9 : nil, group: group,
                updatedAt: String(format: "2026-11-%02dT12:00:00Z", day))
    }

    private static func agent(_ name: String, _ color: String, in channel: String) -> ChannelAgent {
        ChannelAgent(id: name.lowercased(), name: name, channelId: channel,
                     avatar: AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff"))
    }
}
