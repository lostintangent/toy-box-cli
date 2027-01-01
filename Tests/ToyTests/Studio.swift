import CoreGraphics
import Foundation
import ImageIO
import Starling
import StarlingTesting
import Testing
import UniformTypeIdentifiers
import ToyBoxKit
@testable import Toy

/// Two servers' channels as design.md draws them: mac-studio's, with something of every kind, and its peer
/// mac-mini's. Their times fall today, yesterday, earlier this week and before it, on a Tuesday at noon in
/// Cupertino, so the snapshots show every form a time takes.
nonisolated enum Studio {
    static let now = try! Date("2026-12-08T20:00:00Z", strategy: .iso8601)
    /// Cupertino's days, time zone and US English, which every fixture's times are written in wherever the tests run.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    static let studio = ChannelCatalog(
        lead: FakeServer.lead,
        channels: [
            channel("Launch site", "#6d4ee6", purpose: "Ship the landing page for 1.0", folder: "/Users/demo/Developer/launch",
                    group: .pinned, at: "2026-12-08T19:30:00Z", inbox: [launchSiteRequest]),
            channel("Recipe box", "#d9822b", purpose: "A tiny app for the family", folder: "/Users/demo/Developer/recipe-box",
                    at: "2026-12-08T19:27:00Z"),
            channel("Trip to Lisbon", "#2f9e8f", purpose: "Plan four days in Lisbon", at: "2026-12-08T19:18:00Z", inbox: [
                message(9, "2026-12-08T19:02:00Z", .agent("kit-lisbon"), .text(
                    "I found two windows that work for the flights. Lead has the details.")),
                message(10, "2026-12-08T19:18:00Z", .agent("trip-to-lisbon"), .text(
                    "I've narrowed it to two windows. **May 8–11** has the cheaper flights and the Santo António festival. **May 15–18** is quieter, and the Alfama apartment is free. Which should I book?"),
                    attachments: [ChannelAttachment(name: "may-8-11.png", mimeType: "image/png", base64: picture(of: [.a])),
                                  ChannelAttachment(name: "may-15-18.png", mimeType: "image/png", base64: picture(of: [.b]))],
                    request: true, replies: ["May 8–11", "May 15–18", "Hold both for a day"]),
            ]),
            channel("Bug bash", "#d14d72", folder: "/Users/demo/Developer/api", finished: true, at: "2026-12-07T23:55:00Z"),
            channel("Weekly digest", "#3e63dd", purpose: "Summarize the week's work", at: "2026-12-04T18:10:00Z", inbox: [
                message(9, "2026-12-04T17:48:00Z", .agent("weekly-digest"), .text(
                    "This week's digest is drafted: four launches, two fixes and the hiring update.")),
                message(10, "2026-12-04T18:10:00Z", .agent("kit-digest"), .text(
                    "I tightened the intro and moved the hiring note to the end. It reads in under two minutes now.")),
            ]),
            channel("Docs refresh", "#7c8a99", folder: "/Users/demo/Developer/docs-site", at: "2026-11-24T17:00:00Z"),
            channel("Old launch", "#64748b", purpose: "The 0.9 launch", group: .archived, at: "2026-11-02T17:00:00Z"),
            channel("Q3 plans", "#64748b", purpose: "What we planned for the summer", group: .archived,
                    at: "2026-11-01T17:00:00Z"),
            channel("Gallery", "#64748b", purpose: "Every row", group: .archived, at: "2026-10-30T17:00:00Z"),
        ],
        members: [
            agent("Ada", "#ea580c", in: "launch-site"), agent("Iris", "#0d9488", in: "launch-site"),
            agent("Kit", "#db2777", in: "recipe-box"),
            // Each channel's agents are its own, so Kit in Trip to Lisbon and in Weekly digest isn't the one working.
            agent("Kit", "#db2777", in: "trip-to-lisbon", id: "kit-lisbon"),
            agent("Kit", "#db2777", in: "weekly-digest", id: "kit-digest"),
        ],
        working: ["ada", "iris", "kit"]
    )

    static let mini = ChannelCatalog(
        lead: FakeServer.lead,
        channels: [
            channel("Trail Mix", "#c2410c", purpose: "My own mail client", folder: "/Users/demo/Developer/trail-mix",
                    at: "2026-12-08T01:02:00Z", inbox: [
                        message(9, "2026-12-08T01:02:00Z", .agent("trail-mix"), .text(
                            "The trail list is sorted by distance. Want elevation next to each one?")),
                    ]),
            channel("Holiday season", "#0e7490", purpose: "Plan the family holidays", at: "2026-12-06T17:00:00Z"),
        ],
        working: ["trail-mix"]
    )

    /// Lead's request in Launch site, which its inbox holds until you answer it.
    static let launchSiteRequest = message(9, "2026-12-08T19:30:00Z", .agent("launch-site"), .text(
        "Which hero should we ship, A or B? Ada can build either one tonight, and Kit's copy fits both."),
                                           request: true, replies: ["Ship A", "Ship B", "Show me both on a phone"])

    /// Holiday season before anyone's written in it.
    static let holidaySeason: ChannelState = {
        let channel = mini.channels[1]
        return ChannelState(revision: 1, channel: channel, lead: .lead(id: channel.id, profile: FakeServer.lead),
                            members: [], messages: [])
    }()

    /// Launch site as it opens: yesterday's start, today's work, and Pixel's directions and Lead's request since you
    /// last read it.
    static let launchSite: ChannelState = {
        var channel = studio.channels[0]
        channel.seenThrough = 6
        let lead = ChannelAgent.lead(id: channel.id, profile: FakeServer.lead)
        func working(_ agent: ChannelAgent, on text: String) -> ChannelAgent {
            var agent = agent
            agent.status = ChannelAgent.Status(state: "working", text: text)
            return agent
        }
        let members = [working(agent("Ada", "#ea580c", in: channel.id), on: "Wiring the waitlist form"),
                       working(agent("Iris", "#0d9488", in: channel.id), on: "Testing signup on a small phone"),
                       agent("Kit", "#db2777", in: channel.id), agent("Pixel", "#2563eb", in: channel.id)]
        func joined(_ name: String, _ sequence: Int) -> ChannelMessage {
            let member = members.first { $0.name == name }
            return message(sequence, "2026-12-08T03:30:00Z", .system,
                           .system(ChannelSystemContent(type: "member_joined", member: member)))
        }
        return ChannelState(revision: 9, channel: channel, lead: lead, members: members, messages: [
            message(1, "2026-12-08T03:27:00Z", .user, .text(
                "Let's get the 1.0 launch page live by Friday. Short, friendly and fast on a phone.")),
            joined("Ada", 2), joined("Iris", 3), joined("Kit", 4),
            message(5, "2026-12-08T03:31:00Z", .agent(lead.id), .text(
                "Here's the plan:\n\n- **Ada** builds the page and the waitlist\n- **Pixel** brings two hero directions tonight\n- **Kit** writes the copy\n\nI'll keep the task list current.")),
            message(6, "2026-12-08T17:08:00Z", .agent("ada"), .text(
                "@iris Signup works end to end, confirmation email included. The form posts to `/api/waitlist`:\n\n```ts\nawait fetch(\"/api/waitlist\", { method: \"POST\", body })\n```")),
            ChannelMessage(id: "message-7", sequence: 7, timestamp: "2026-12-08T19:25:00Z", sender: .agent("pixel"),
                           content: .text("@lead Two hero directions. A leads with the headline, B with the app itself. I lean B."),
                           attachments: [ChannelAttachment(name: "hero-directions.png", mimeType: "image/png",
                                                           base64: picture(of: [.a, .b]))],
                           reactions: [ChannelReaction(agentId: "kit", reaction: "love"),
                                       ChannelReaction(agentId: "ada", reaction: "agree"),
                                       ChannelReaction(agentId: "launch-site", reaction: "agree")]),
            message(8, "2026-12-08T19:26:00Z", .agent("ada"), .text(
                "@kit the confirmation email needs its subject and a first line. I've stubbed them as \"You're on the list\" and \"We'll write when toy ships\". The template lives in `emails/waitlist.tsx`. It renders the name if we have one and falls back to \"there\". The footer has the unsubscribe link Postmark wants, and I'd keep the preview prop under 90 characters so Gmail doesn't cut it. Ping me when it's in and I'll send a test to Iris's phone.")),
            launchSiteRequest,
        ])
    }()

    /// Every row the demo channel doesn't have, as the mock's Gallery draws them: older history that can't load, a
    /// removed agent, each kind of system line, a coordination message long enough to collapse, files and pictures, your
    /// messages with reactions, and finished tasks, across yesterday and today.
    static let gallery: ChannelState = {
        let channel = Channel(id: "gallery", name: "Gallery", purpose: "Every row", model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                              latestSequence: 36, seenThrough: 36, updatedAt: "2026-12-08T19:00:00Z")
        let lead = ChannelAgent.lead(id: channel.id, profile: FakeServer.lead)
        let members = [agent("Ada", "#ea580c", in: channel.id), agent("Iris", "#0d9488", in: channel.id),
                       agent("Kit", "#db2777", in: channel.id)]
        let nova = ChannelAgent(id: "nova", name: "Nova", channelId: channel.id)
        func system(_ sequence: Int, _ content: ChannelSystemContent) -> ChannelMessage {
            message(sequence, "2026-12-08T17:0\(sequence % 10):00Z", .system, .system(content))
        }
        let artifact = ChannelArtifact(file: WorkspaceFile(kind: "machine", path: "/Users/demo/launch/copy.md"),
                                       title: "Launch copy")
        return ChannelState(revision: 36, channel: channel, lead: lead, members: members, messages: [
            message(21, "2026-12-07T23:10:00Z", .user, .text("Let's tidy the channel before the launch.")),
            message(22, "2026-12-08T17:02:00Z", .agent("nova"), .text(
                "@lead Handing the API notes over before I go. They're in `notes/api.md`.")),
            system(23, ChannelSystemContent(type: "member_left", actor: .user, member: nova)),
            system(24, ChannelSystemContent(type: "channel_renamed", actor: .user, name: "Launch site")),
            system(25, ChannelSystemContent(type: "channel_purpose_changed", actor: .user,
                                          purpose: "Ship the landing page for the 1.0 launch, with a waitlist signup that works on any phone.")),
            system(26, ChannelSystemContent(type: "channel_directory_changed", actor: .user, directory: "/Users/ada/Developer/launch")),
            system(27, ChannelSystemContent(type: "preview_changed", actor: .user, preview: ChannelPreview(kind: "url", url: "http://localhost:5173"))),
            system(28, ChannelSystemContent(type: "routine_scheduled", actor: .user,
                                          routine: ChannelRoutine(id: "standup", title: "Daily standup", schedule: "0 9 * * *", prompt: "Standup"))),
            system(29, ChannelSystemContent(type: "artifact_shared", actor: .agent("kit"), artifact: artifact)),
            message(30, "2026-12-08T17:40:00Z", .agent("ada"), .text(
                "@iris Here are both signup states, and the checklist for your pass. The empty state leads with the field and a short line about the launch. The done state thanks them and says when we'll write. Both keep the button in reach of a thumb. The checklist covers the copy, the email, the error states, slow networks, and how it reads with the largest text size. I've left notes beside each item where I wasn't sure. Ping me with anything that looks off and I'll fix it before lunch, then we can send it to Lead for a last look.")),
            ChannelMessage(id: "message-31", sequence: 31, timestamp: "2026-12-08T17:41:00Z", sender: .agent("ada"),
                           content: .text("@iris The confirmation email goes out within a minute. If it doesn't, check the queue first."),
                           attachments: [ChannelAttachment(name: "signup-empty.png", mimeType: "image/png", base64: picture(of: [.a])),
                                         ChannelAttachment(name: "signup-done.png", mimeType: "image/png", base64: picture(of: [.b])),
                                         ChannelAttachment(name: "qa-checklist.pdf", url: "/files/q.pdf", mimeType: "application/pdf")]),
            ChannelMessage(id: "message-32", sequence: 32, timestamp: "2026-12-08T17:45:00Z", sender: .user,
                           content: .text("Ship B, and keep the copy short."),
                           reactions: [ChannelReaction(agentId: lead.id, reaction: "looking"),
                                       ChannelReaction(agentId: "ada", reaction: "agree"),
                                       ChannelReaction(agentId: "iris", reaction: "agree")]),
            system(33, ChannelSystemContent(type: "tasks_completed", actor: .user)),
            message(34, "2026-12-08T17:50:00Z", .agent(lead.id), .text("Done. The page is live, and the waitlist is open.")),
        ], bookmarks: [31, 32])
    }()

    /// A page the mock's pictures draw: a headline's bars on navy, or the app under a light header.
    enum Page { case a, b }

    /// A PNG of `pages` side by side on the mock's paper, base64 as a server sends it inline.
    static func picture(of pages: [Page]) -> String {
        let width = 180 * pages.count, height = 160
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        func fill(_ hex: UInt32, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            context.setFillColor(red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                                 blue: CGFloat(hex & 0xff) / 255, alpha: 1)
            // Drawn from the top, as the mock measures.
            context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
        }
        fill(0xede8df, 0, 0, width, height)
        for (index, page) in pages.enumerated() {
            let x = index * 180
            switch page {
            case .a:
                fill(0x13254a, x + 14, 16, 156, 128)
                fill(0xfacc15, x + 28, 44, 110, 12)
                fill(0xfacc15, x + 28, 66, 74, 8)
                fill(0xf8fafc, x + 28, 104, 46, 16)
            case .b:
                fill(0x1f2937, x + 10, 16, 156, 128)
                fill(0xf8fafc, x + 10, 16, 156, 34)
                fill(0x1f2937, x + 46, 28, 84, 10)
                fill(0x60a5fa, x + 24, 70, 40, 10)
                fill(0xf97316, x + 72, 70, 60, 10)
                fill(0x34d399, x + 24, 92, 120, 6)
            }
        }
        let png = NSMutableData()
        let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return (png as Data).base64EncodedString()
    }

    static func message(_ sequence: Int, _ time: String, _ sender: ChannelMessageSender,
                                _ content: ChannelMessageContent, attachments: [ChannelAttachment]? = nil,
                                request: Bool? = nil, replies: [String]? = nil) -> ChannelMessage {
        ChannelMessage(id: "message-\(sequence)", sequence: sequence, timestamp: time, sender: sender, content: content,
                       request: request, attachments: attachments, replies: replies)
    }

    /// A channel read through its 8th message, whose `inbox` holds what's for you since, as its server keeps it.
    private static func channel(_ name: String, _ color: String, purpose: String? = nil, folder: String? = nil,
                                group: Channel.Group? = nil, finished: Bool = false, at time: String,
                                inbox: [ChannelMessage] = []) -> Channel {
        Channel(id: name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, purpose: purpose,
                directory: folder, avatar: .mark(AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff")),
                model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                latestSequence: inbox.last?.sequence ?? (finished ? 9 : 8), seenThrough: 8,
                completedSequence: finished ? 9 : nil, requestSequence: inbox.last { $0.request == true }?.sequence,
                inbox: inbox, group: group, updatedAt: time)
    }

    private static func agent(_ name: String, _ color: String, in channel: String, id: String? = nil) -> ChannelAgent {
        ChannelAgent(id: id ?? name.lowercased(), name: name, channelId: channel,
                     avatar: AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff"))
    }
}

extension Studio {
    /// mac-studio with its peer mac-mini, live, with Launch site open and the list's cursor on Trip to Lisbon. Times
    /// read in Cupertino's time zone wherever the tests run, and mac-studio's older history fails to load. The app
    /// keeps its drafts and outbox in `folder`.
    static func app(folder: URL = .temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)",
                                                                directoryHint: .isDirectory)) async throws -> ToyApp {
        let mini = FakeServer.host(FakeServer.server(named: "mac-mini"), catalog: Studio.mini, channels: [Studio.holidaySeason])
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio", peers: [mini]), catalog: Studio.studio,
                                     channels: [Studio.launchSite, Studio.gallery], historyFails: true)
        let app = try ToyApp.scratch(studio, now: Studio.now, folder: folder)
        let servers = app.servers
        for await isLive in Observations({ servers.shown.count == 2 && servers.shown.allSatisfy { $0.connection == .connected } })
        where isLive { break }
        let launchSite = try #require(app.servers.catalogs.first?.target("launch-site"))
        app.open(launchSite)
        let transcript = try #require(app.transcript)
        for await knows in Observations({ transcript.knowsLanding }) where knows { break }
        app.channelList.show(try #require(app.servers.catalogs.first?.target("trip-to-lisbon")))
        return app
    }
}

/// Checks an SVG of the cells against its recorded snapshot in `Snapshots`, or records it with `TOY_RECORD_SNAPSHOTS` set.
func expectSnapshot(_ svg: String, named name: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Snapshots/\(name).svg")
    if ProcessInfo.processInfo.environment["TOY_RECORD_SNAPSHOTS"] != nil {
        try svg.write(to: file, atomically: true, encoding: .utf8)
        return
    }
    let recorded = try String(contentsOf: file, encoding: .utf8)
    #expect(svg == recorded, "\(name) differs from its snapshot. Record it again with TOY_RECORD_SNAPSHOTS=1.",
            sourceLocation: sourceLocation)
}

extension Studio {
    /// mac-studio with Launch site open and busy: Lead waiting on your pick, Ada and Iris working, Kit idle with his
    /// role, Pixel stopped by an error, five tasks with a parent, two artifacts and a routine. The server serves the
    /// artifacts' files and its models.
    static func busyApp() async throws -> ToyApp {
        var catalog = Studio.studio
        catalog.working = ["ada", "iris"]
        catalog.channels[0].purpose = busyLaunchSite.channel.purpose
        catalog.channels[0].directory = busyLaunchSite.channel.directory
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: catalog, channels: [busyLaunchSite],
                                     files: busyFiles)
        let app = try ToyApp.scratch(studio, now: Studio.now)
        let servers = app.servers
        // Live, and named, so the bars never show the server's address in its name's place.
        for await isLive in Observations({ servers.shown.first?.connection == .connected && servers.shown.first?.name == "mac-studio" })
        where isLive { break }
        app.open(try #require(app.servers.catalogs.first?.target("launch-site")))
        let transcript = try #require(app.transcript)
        for await knows in Observations({ transcript.knowsLanding }) where knows { break }
        let store = transcript.store
        for await count in Observations({ store.routines.count }) where count == 1 { break }
        return app
    }

    /// Launch site's artifacts' files.
    private static let artifactFiles = [
        "/artifacts/copy.md": """
            # Launch copy

            **toy** is Toy Box in your terminal. It's the channels you already use, drawn in your terminal's own colors.

            ## Headline

            Your team, one keystroke away.

            ## Why it's different

            - It opens on what needs you, across every server.
            - It answers a request in one key.
            - It's fast enough that you'll forget it's there.

            > Short, friendly and fast on a phone.

            | Width | What docks |
            | --- | --- |
            | 200 | The channel list and the overview |
            | 140 | The channel list |
            | 96 | Nothing |
            """,
        "/artifacts/hero.svg": #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2 1"/>"#,
    ]

    private static let models = #"""
        {"models":[
          {"id":"claude-opus-5.5","name":"Claude Opus 5.5","provider":"copilot","providerName":"GitHub Copilot",
           "supportedReasoningEfforts":["low","medium","high","xhigh"],"defaultReasoningEffort":"high",
           "supportedContextTiers":[{"name":"default"},{"name":"long_context","tokenWindow":1000000}]},
          {"id":"claude-sonnet-5.5","name":"Claude Sonnet 5.5","provider":"copilot","providerName":"GitHub Copilot",
           "supportedReasoningEfforts":["low","medium","high"],"defaultReasoningEffort":"medium"},
          {"id":"claude-opus-5.5","name":"Claude Opus 5.5","provider":"claude","providerName":"Claude Code"}],
         "defaultModel":{"provider":"copilot","name":"claude-opus-5.5"}}
        """#

    /// What the busy Launch site's server serves beside its channels: its artifacts' files, and its models and each
    /// agent's.
    static let busyFiles: [String: Data] = {
        var files = artifactFiles.mapValues { Data($0.utf8) }
        files["/api/v1/models"] = Data(models.utf8)
        for agent in ["ada", "iris", "kit", "pixel"] {
            files["/api/v1/channels/launch-site/members/\(agent)/models"] = Data(models.utf8)
        }
        return files
    }()

    nonisolated static let busyLaunchSite: ChannelState = {
        var state = Studio.launchSite
        func at(minutes: Int) -> String { Studio.now.addingTimeInterval(Double(minutes) * 60).formatted(.iso8601) }
        state.channel.purpose = "Ship the landing page for the 1.0 launch, with a waitlist signup that works on any phone."
        state.channel.directory = "/Users/ada/Developer/launch"
        state.channel.preview = ChannelPreview(kind: "url", url: "http://localhost:5173")
        state.lead.status = ChannelAgent.Status(state: "waiting", text: "your pick", wakeAt: at(minutes: 8),
                                                wakeCommand: "gh run watch")
        func member(_ id: String, role: String, color: String, status: ChannelAgent.Status? = nil) -> ChannelAgent {
            var agent = state.members.first { $0.id == id }!
            agent.role = role
            agent.avatar = AgentAvatar(mark: "M4 4h16", color: color, ink: "#ffffff")
            agent.status = status
            return agent
        }
        state.members = [
            member("ada", role: "Builds the page", color: "#ea580c",
                   status: ChannelAgent.Status(state: "working", text: "Wiring the waitlist form")),
            member("iris", role: "Tests on phones", color: "#0d9488",
                   status: ChannelAgent.Status(state: "working",
                                               text: "Testing signup on an iPhone SE and a Pixel 4a, then in Safari with Reduce Motion on")),
            member("kit", role: "Writes the launch copy", color: "#db2777"),
            member("pixel", role: "Draws the hero directions", color: "#2563eb",
                   status: ChannelAgent.Status(state: "error", text: "Hit the image service's rate limit")),
        ]
        let copy = ChannelArtifact(id: "copy", file: WorkspaceFile(kind: "machine", path: "/Users/ada/Developer/launch/copy.md"),
                                   title: "Launch copy", sharedAt: at(minutes: -8), url: "/artifacts/copy.md")
        let hero = ChannelArtifact(id: "hero", file: WorkspaceFile(kind: "machine", path: "/Users/ada/Developer/launch/hero.svg"),
                                   title: "Hero directions", sharedAt: at(minutes: -5), url: "/artifacts/hero.svg")
        state.artifacts = [copy, hero]
        func shared(_ artifact: ChannelArtifact, by agent: String, _ sequence: Int) -> ChannelMessage {
            ChannelMessage(id: "message-\(sequence)", sequence: sequence, timestamp: artifact.sharedAt!, sender: .system,
                           content: .system(ChannelSystemContent(type: "artifact_shared", actor: .agent(agent),
                                                                 artifact: artifact)))
        }
        state.messages += [shared(copy, by: "kit", 10), shared(hero, by: "pixel", 11)]
        state.revision = 11
        state.channel.latestSequence = 11
        state.channel.tasks = [
            ChannelTask(id: "copy", title: "Write the launch copy", status: "done", owner: .agent("kit"), artifactId: "copy",
                        diff: DiffStats(added: 86, removed: 12)),
            ChannelTask(id: "build", title: "Build the landing page", status: "in_progress", owner: .agent("ada"),
                        diff: DiffStats(added: 412, removed: 38), children: [
                            ChannelTask(id: "waitlist", title: "Waitlist signup", status: "done", owner: .agent("ada"),
                                        diff: DiffStats(added: 188, removed: 9)),
                            ChannelTask(id: "hero-section", title: "Hero section", status: "blocked", owner: .agent("ada")),
                        ], startedAt: at(minutes: -42), checkInAt: at(minutes: 18)),
            ChannelTask(id: "design", title: "Design the hero", status: "in_progress", owner: .agent("pixel"),
                        artifactId: "hero", startedAt: at(minutes: -65)),
            ChannelTask(id: "test", title: "Test on real phones", status: "in_progress", owner: .agent("iris"),
                        startedAt: at(minutes: -12)),
            ChannelTask(id: "ship", title: "Ship it", owner: .agent("launch-site")),
        ]
        state.routines = [ChannelRoutine(id: "standup", title: "Daily standup", schedule: "0 9 * * 1-5",
                                         prompt: "Post the standup")]
        return state
    }()
}

extension TestHost {
    /// A host for Ghostty's default dark, or Terminal.app's light, in truecolor, whose wall clock starts at `wallClock`.
    /// It holds motion still, as every test does unless motion is what it checks.
    convenience init<Content: View>(size: Size, playing colorScheme: ColorScheme, reduceMotion: Bool = true,
                                    capabilities: Capabilities = Capabilities(colorDepth: .truecolor),
                                    wallClock: Date = Date(timeIntervalSince1970: 0),
                                    @ViewBuilder content: @escaping @MainActor () -> Content) {
        let (background, foreground): (UInt32, UInt32) = colorScheme == .dark ? (0x282C34, 0xFFFFFF) : (0xFFFFFF, 0x000000)
        self.init(size: size, colorScheme: colorScheme, foreground: Color(hex: foreground),
                  background: Color(hex: background), reduceMotion: reduceMotion, capabilities: capabilities,
                  wallClock: wallClock, content: content)
    }
}

extension TestHost {
    /// From the channel list, → twice over to the overview, as a person moves the keyboard there.
    func moveToTheOverview() {
        press(Key(.right))
        press(Key(.right))
    }
}
