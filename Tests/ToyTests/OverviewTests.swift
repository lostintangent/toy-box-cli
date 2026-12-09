import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

/// What `FakeServer` doesn't answer, answered in-process ahead of it: Launch site's artifacts' files, the server's
/// models, and creating a channel, which it counts.
nonisolated final class LaunchSiteAnswers: URLProtocol {
    static let files = [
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

    /// Two models, the first the default, each with its reasoning and context.
    static let models = #"""
        {"models":[
          {"id":"claude-opus-5.5","name":"Claude Opus 5.5","provider":"copilot","providerName":"GitHub Copilot",
           "supportedReasoningEfforts":["low","medium","high","xhigh"],"defaultReasoningEffort":"high",
           "supportedContextTiers":[{"name":"default"},{"name":"long_context","tokenWindow":1000000}]},
          {"id":"claude-sonnet-5.5","name":"Claude Sonnet 5.5","provider":"copilot","providerName":"GitHub Copilot",
           "supportedReasoningEfforts":["low","medium","high"],"defaultReasoningEffort":"medium"}],
         "defaultModel":{"provider":"copilot","name":"claude-opus-5.5"}}
        """#

    /// How many channels have been created.
    nonisolated(unsafe) static var created = 0

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LaunchSiteAnswers.self, FakeServer.self]
        return URLSession(configuration: configuration)
    }()

    private static func answer(_ request: URLRequest) -> Data? {
        let path = request.url?.path ?? ""
        if let file = files[path] { return Data(file.utf8) }
        if path == "/api/v1/models" || path.hasSuffix("/models") && path.contains("/members/") { return Data(models.utf8) }
        if path == "/api/v1/channels", request.httpMethod == "POST" {
            let channel = Channel(id: "pricing-page", name: "Pricing page",
                                  model: ModelConfiguration(provider: "copilot", name: "claude-opus-5.5"),
                                  updatedAt: "2026-12-08T20:00:00Z")
            return try? JSONEncoder().encode(channel)
        }
        return nil
    }

    override class func canInit(with request: URLRequest) -> Bool { answer(request) != nil }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if request.httpMethod == "POST" { Self.created += 1 }
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                                                              headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client!.urlProtocol(self, didLoad: Self.answer(request) ?? Data())
        client!.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The overview of Launch site as design.md draws it, docked at 200 columns and as a drawer below that, in dark and
/// light, with its team, tasks, artifacts and routine, and how ⌃O, the keys and the drawers move between it and the
/// rest of `toy`.
@Suite(.timeLimit(.minutes(1)))
struct OverviewTests {
    nonisolated static let sizes = [Size(columns: 200, rows: 68), Size(columns: 140, rows: 68), Size(columns: 96, rows: 68),
                                    Size(columns: 58, rows: 68)]

    /// Docked at 200 it sits beside the transcript without the keyboard. Below that ⌃O slides it out with the cursor on
    /// the lead.
    @Test(arguments: sizes, [ColorScheme.dark, .light])
    func theOverviewInItsFrame(size: Size, colorScheme: ColorScheme) async throws {
        let app = try await Self.app()
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        if size.columns < 180 {
            host.press(Key("o", .control))
            host.advance(by: .milliseconds(200))
        }
        try expectSnapshot(host.svg(), named: "overview-\(size.columns)-\(colorScheme)")
    }

    @Test func controlOSlidesTheDrawerOutOnTheLeadAndEscGivesTheKeyboardBack() async throws {
        let app = try await Self.app()
        let host = TestHost(size: Size(columns: 96, rows: 40)) { app.body }
        #expect(!host.screen.contains("Team members"))
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        #expect(app.focus.current == .overview)
        #expect(app.overview.cursor == .agent("launch-site"))
        #expect(!app.channelList.isOpenAsDrawer)
        #expect(host.screen.contains("Team members"))
        host.press(Key(.escape))
        host.advance(by: .milliseconds(200))
        #expect(!host.screen.contains("Team members"))
        // The list had the keyboard, so its drawer comes back out with it.
        #expect(app.focus.current == .channelList)
        #expect(app.channelList.isOpenAsDrawer)
    }

    /// j and k pass over headings, blanks and tasks that do nothing, and Enter on a parent task folds its children
    /// away and brings them back.
    @Test func enterFoldsAParentTasksChildrenAway() async throws {
        let app = try await Self.app()
        let host = TestHost(size: Size(columns: 200, rows: 68)) { app.body }
        host.press(Key("o", .control))
        // Five agents and Add an agent, then the first task and the parent.
        for _ in 0..<7 { host.press(Key("j")) }
        #expect(app.overview.cursor == .task("build"))
        #expect(host.screen.contains("Waitlist signup"))
        host.press(Key(.enter))
        #expect(!host.screen.contains("Waitlist signup"))
        #expect(host.screen.contains("▸ 1/2"))
        host.press(Key(.enter))
        #expect(host.screen.contains("Waitlist signup"))
        // The parent's children, and Test on real phones and Ship it after Design the hero, have no artifact to open.
        host.press(Key("j"))
        #expect(app.overview.cursor == .task("design"))
        host.press(Key("j"))
        #expect(app.overview.cursor == .artifact("hero"))
        host.press(Key("k"))
        host.press(Key("k"))
        #expect(app.overview.cursor == .task("build"))
    }

    /// Page Down scrolls the overview a page, and until a channel has loaded, it says nothing of it rather than that it
    /// has no purpose, team or tasks.
    @Test func pageDownScrollsAndNothingShowsBeforeTheChannelLoads() async throws {
        let app = try await Self.app()
        // Held still, so a page lands at once.
        let host = TestHost(size: Size(columns: 200, rows: 30), reduceMotion: true) { app.body }
        host.press(Key("o", .control))
        #expect(!host.screen.contains("Daily standup"))
        host.press(Key(.pageDown))
        host.press(Key(.pageDown))
        #expect(host.screen.contains("Daily standup"))

        // mac-studio holds no history for Bug bash, so its channel never loads.
        app.open(try #require(app.servers.catalogs.first?.target("bug-bash")))
        host.update()
        #expect(!host.screen.contains("Team members"))
        #expect(!host.screen.contains("No purpose defined yet."))
    }

    @Test func onlyOneDrawerIsOutAtATime() async throws {
        let app = try await Self.app()
        let host = TestHost(size: Size(columns: 96, rows: 40)) { app.body }
        host.press(Key("o", .control))
        host.press(Key("b", .control))
        #expect(!app.overview.isOpenAsDrawer)
        #expect(app.channelList.isOpenAsDrawer)
        #expect(app.focus.current == .channelList)
        host.press(Key("f", .control))
        #expect(!app.channelList.isOpenAsDrawer)
    }

    /// Where it docks, ⌃O gives it the keyboard, and again hides it until ⌃O brings it back.
    @Test func controlOHidesTheDockedOverviewOnceItHasTheKeyboard() async throws {
        let app = try await Self.app()
        let host = TestHost(size: Size(columns: 200, rows: 40)) { app.body }
        #expect(host.screen.contains("Team members"))
        host.press(Key("o", .control))
        #expect(app.focus.current == .overview)
        host.press(Key("o", .control))
        #expect(!host.screen.contains("Team members"))
        #expect(app.focus.current == .channelList)
        host.press(Key("o", .control))
        #expect(host.screen.contains("Team members"))
    }
}

extension OverviewTests {
    /// mac-studio with Launch site open and its overview filled in: Lead waiting on your pick, Ada and Iris working,
    /// Kit idle with his role, Pixel stopped by an error, five tasks with a parent, two artifacts and a routine. The
    /// artifacts' files and the server's models answer through `LaunchSiteAnswers`.
    static func app() async throws -> ToyApp {
        var catalog = Studio.studio
        catalog.working = ["ada", "iris"]
        catalog.channels[0].purpose = launchSite.channel.purpose
        catalog.channels[0].directory = launchSite.channel.directory
        let studio = FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: catalog, channels: [launchSite])
        let folder = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let app = try ToyApp(address: studio, defaults: UserDefaults(suiteName: "/dev/null")!, saves: false,
                             outbox: ChannelOutbox(folder: folder, now: { Studio.now }), session: LaunchSiteAnswers.session,
                             now: { Studio.now }, calendar: Studio.calendar,
                             drafts: folder.appending(path: "Drafts", directoryHint: .isDirectory))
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

    nonisolated static let launchSite: ChannelState = {
        var state = Studio.launchSite
        func at(minutes: Int) -> String { Studio.now.addingTimeInterval(Double(minutes) * 60).formatted(.iso8601) }
        state.channel.purpose = "Ship the landing page for the 1.0 launch, with a waitlist signup that works on any phone."
        state.channel.directory = "/Users/ada/Developer/launch"
        state.channel.preview = ChannelPreview(kind: "url", url: "http://localhost:5173")
        state.lead.status = ChannelAgent.Status(state: "waiting", text: "your pick", wakeAt: at(minutes: 8))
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
                   status: ChannelAgent.Status(state: "working", text: "Testing signup on an iPhone")),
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
