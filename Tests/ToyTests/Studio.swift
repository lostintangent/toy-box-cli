import Foundation
import ToyBoxKit

/// Two servers' channels as design.md draws them: mac-studio's, with something of every kind, and its peer
/// mac-mini's. Their times fall today, yesterday, earlier this week and before it, on a Tuesday at noon in
/// Cupertino, so the snapshots show every form a time takes.
enum Studio {
    static let now = try! Date("2026-12-08T20:00:00Z", strategy: .iso8601)
    static let timeZone = TimeZone(identifier: "America/Los_Angeles")!

    static let studio = ChannelCatalog(
        lead: FakeServer.lead,
        channels: [
            channel("Launch site", "#6d4ee6", purpose: "Ship the landing page for 1.0", group: .pinned, waiting: true,
                    at: "2026-12-08T19:30:00Z"),
            channel("Recipe box", "#d9822b", purpose: "A tiny app for the family", at: "2026-12-08T19:27:00Z"),
            channel("Trip to Lisbon", "#2f9e8f", purpose: "Plan four days in Lisbon", waiting: true,
                    at: "2026-12-08T19:18:00Z"),
            channel("Bug bash", "#d14d72", folder: "/Users/demo/Developer/api", finished: true, at: "2026-12-07T23:55:00Z"),
            channel("Weekly digest", "#3e63dd", purpose: "Summarize the week's work", unread: true,
                    at: "2026-12-04T18:10:00Z"),
            channel("Docs refresh", "#7c8a99", folder: "/Users/demo/Developer/docs-site", at: "2026-11-24T17:00:00Z"),
            channel("Old launch", "#64748b", purpose: "The 0.9 launch", group: .archived, at: "2026-11-02T17:00:00Z"),
            channel("Q3 plans", "#64748b", purpose: "What we planned for the summer", group: .archived,
                    at: "2026-11-01T17:00:00Z"),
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
            channel("Trail Mix", "#c2410c", purpose: "My own mail client", unread: true, at: "2026-12-08T01:02:00Z"),
            channel("Holiday season", "#0e7490", purpose: "Plan the family holidays", at: "2026-12-06T17:00:00Z"),
        ],
        working: ["trail-mix"]
    )

    private static func channel(_ name: String, _ color: String, purpose: String? = nil, folder: String? = nil,
                                group: Channel.Group? = nil, waiting: Bool = false, finished: Bool = false,
                                unread: Bool = false, at time: String) -> Channel {
        Channel(id: name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, purpose: purpose,
                directory: folder, avatar: .mark(AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff")),
                model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                latestSequence: unread || waiting || finished ? 9 : 8, seenThrough: 8,
                completedSequence: finished ? 9 : nil, requestSequence: waiting ? 9 : nil, group: group, updatedAt: time)
    }

    private static func agent(_ name: String, _ color: String, in channel: String) -> ChannelAgent {
        ChannelAgent(id: name.lowercased(), name: name, channelId: channel,
                     avatar: AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff"))
    }
}
