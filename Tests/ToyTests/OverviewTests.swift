import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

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
        let app = try await Studio.busyApp()
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        if size.columns < 180 {
            host.press(Key("o", .control))
            host.advance(by: .milliseconds(200))
        }
        try expectSnapshot(host.svg(), named: "overview-\(size.columns)-\(colorScheme)")
    }

    /// The pointer resting on a team member shows them whole beside the overview. Once one shows, the overview's cursor
    /// moves it from member to member at once, and moving off the team closes it.
    @Test func aMemberRestedOnShowsThemWholeAndFollowsTheCursor() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 52), playing: .dark) { app.body }
        host.moveToTheOverview()
        let overview = 200 - Panes(columns: 200, widths: app.widths).overview
        host.move(to: try #require(host.points(of: "Iris").first { $0.column > overview }))
        host.advance(by: .milliseconds(500))
        #expect(app.overview.member == "iris")
        #expect(host.screen.contains("with Reduce Motion on"))
        try expectSnapshot(host.svg(), named: "member-200-dark")

        host.press(Key("j"))
        #expect(app.overview.member == "ada")
        host.press(Key("k"))
        #expect(app.overview.cursor == .agent("launch-site"))
        #expect(app.overview.member == "launch-site")
        host.press(Key("k"))
        #expect(app.overview.member == nil)
    }

    /// The overview's cursor resting half a second on a member shows them, as the pointer resting does, and one that
    /// moves on before then shows nothing.
    @Test func theCursorRestingOnAMemberShowsThem() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 52), playing: .dark) { app.body }
        host.moveToTheOverview()
        await host.wait(for: .milliseconds(300))
        host.press(Key("j"))
        await host.wait(for: .milliseconds(300))
        #expect(app.overview.member == nil)
        await host.wait(for: .milliseconds(200))
        #expect(app.overview.member == "ada")
        #expect(host.screen.contains("Wiring the waitlist form"))
    }

    /// In the drawer, where there's no room beside the overview, a member shows under their row, and a wait shows each
    /// of its parts: the message, when they check again, and the command they wait on.
    @Test func aWaitShowsEachOfItsPartsUnderTheRow() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 58, rows: 40), playing: .light) { app.body }
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        let lead = try #require(host.point(of: "your pick"))
        host.move(to: lead)
        host.advance(by: .milliseconds(500))
        #expect(app.overview.member == "launch-site")
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let command = try #require(rows.firstIndex { $0.contains("$ gh run watch") })
        #expect(command > lead.row)
        #expect(rows[command - 1].contains("◷ 8m"))
        try expectSnapshot(host.svg(), named: "member-58-light")
    }

    /// The pointer resting on who's working above the composer lists each of them whole, upward from the row.
    @Test func whosWorkingListsEachOfThemWhole() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 58, rows: 40), playing: .dark) { app.body }
        let presence = try #require(host.point(of: "Ada and Iris are working"))
        host.move(to: presence)
        host.advance(by: .milliseconds(500))
        #expect(app.transcript?.showsWorking == true)
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let ada = try #require(rows.firstIndex { $0.contains("Wiring the waitlist form") })
        let iris = try #require(rows.firstIndex { $0.contains("Testing signup on an iPhone") })
        #expect(ada < iris && iris < presence.row)
        try expectSnapshot(host.svg(), named: "working-58-dark")
    }

    @Test func controlOSlidesTheDrawerOutOnTheLeadAndEscGivesTheKeyboardBack() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 96, rows: 40), reduceMotion: true) { app.body }
        #expect(!host.screen.contains("Team members"))
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        #expect(app.focus.current == .overview)
        #expect(app.overview.cursor == .agent("launch-site"))
        #expect(app.drawer != .channelList)
        #expect(host.screen.contains("Team members"))
        host.press(Key(.escape))
        host.advance(by: .milliseconds(200))
        #expect(!host.screen.contains("Team members"))
        // The list had the keyboard, so its drawer comes back out with it.
        #expect(app.focus.current == .channelList)
        #expect(app.drawer == .channelList)
    }

    /// j and k stop on headings and pass over blanks and tasks that do nothing, and Enter on a parent task folds its
    /// children away and brings them back.
    @Test func enterFoldsAParentTasksChildrenAway() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 68), reduceMotion: true) { app.body }
        host.moveToTheOverview()
        // Five agents and Add an agent, then the Task list's heading, the first task and the parent.
        for _ in 0..<8 { host.press(Key("j")) }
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
        #expect(app.overview.cursor == .heading(.artifacts))
        host.press(Key("j"))
        #expect(app.overview.cursor == .artifact("hero"))
        for _ in 0..<3 { host.press(Key("k")) }
        #expect(app.overview.cursor == .task("build"))
    }

    /// Each section's heading ends with `▾`, and Enter or a click collapses it to its heading, with `▸`, so `j` and `k`
    /// pass over its rows. Collapsed sections stay so in another channel, and the palette opens one to show its row.
    @Test func headingsCollapseTheirSections() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 68), reduceMotion: true) { app.body }
        func heading(_ title: String) throws -> (row: Int, text: Substring) {
            let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
            let row = try #require(rows.firstIndex { $0.contains(title) })
            return (row, rows[row])
        }
        #expect(try heading("Team members").text.hasSuffix("▾"))
        host.moveToTheOverview()
        host.press(Key("k"))
        #expect(app.overview.cursor == .heading(.team))
        #expect(host.statusBar.contains("⏎ hide"))
        host.press(Key(.enter))
        #expect(try heading("Team members").text.hasSuffix("▸"))
        #expect(!host.screen.contains("Add an agent"))
        #expect(host.statusBar.contains("⏎ show"))
        host.press(Key("j"))
        #expect(app.overview.cursor == .heading(.tasks))

        let artifacts = try heading("Artifacts")
        host.click(at: Point(column: artifacts.text.count - 6, row: artifacts.row))
        #expect(app.overview.collapsed == [.team, .artifacts])
        #expect(try heading("Artifacts").text.hasSuffix("▸"))

        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        #expect(app.overview.collapsed == [.team, .artifacts])
        app.overview.show(.agent("ada"), isDocked: true, app: app)
        #expect(app.overview.collapsed == [.artifacts])
    }

    /// Page Down scrolls the overview a page, and until a channel has loaded, it says nothing of it rather than that it
    /// has no purpose, team or tasks.
    @Test func pageDownScrollsAndNothingShowsBeforeTheChannelLoads() async throws {
        let app = try await Studio.busyApp()
        // Held still, so a page lands at once.
        let host = TestHost(size: Size(columns: 200, rows: 30), reduceMotion: true) { app.body }
        host.moveToTheOverview()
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

    /// In the drawer, where the cursor resting on the lead shows them whole, a click on another member still moves the
    /// cursor there and opens their actions, and a right-click opens them at the pointer, closing the lead's panel.
    @Test(arguments: [TestHost.MouseButton.left, .right])
    func aMemberInTheDrawerTakesAClickWhileTheLeadShows(button: TestHost.MouseButton) async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42), reduceMotion: true) { app.body }
        host.press(Key("o", .control))
        await host.wait(for: .milliseconds(600))
        #expect(app.drawer == .overview && app.overview.member == "launch-site")
        let iris = try #require(host.points(of: "Iris").max { $0.column < $1.column })
        host.click(at: iris, button: button)
        #expect(app.overview.menu == .agent("iris"))
        #expect(app.overview.member == nil)
        #expect(host.screen.contains("Reply to Iris"))
        #expect(app.overview.cursor == (button == .left ? .agent("iris") : .agent("launch-site")))
    }

    /// A right-click on a member opens their actions at the pointer, set apart before Edit Agent…, without moving the
    /// overview's cursor or showing them whole while it's open.
    @Test func aRightClickOnAMemberOffersTheirActions() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 50), reduceMotion: true) { app.body }
        // Iris's row in the overview, at the screen's right.
        let iris = try #require(host.points(of: "Iris").max { $0.column < $1.column })
        host.click(at: iris, button: .right)
        #expect(host.screen.contains("Reply to Iris"))
        #expect(host.screen.contains("Remove Agent…"))
        #expect(app.overview.cursor != .agent("iris"))
        host.move(to: iris)
        host.advance(by: .seconds(1))
        #expect(app.overview.member == nil)
        host.press(Key(.escape))
        #expect(!host.screen.contains("Reply to Iris"))
    }

    /// A click on an action in an open menu does it, and a click outside closes it and does nothing more, in the
    /// overview's menus and the transcript's alike. A right-click on another row opens its menu instead.
    @Test func aClickChoosesAnActionAndAClickOutsideOnlyCloses() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 50), reduceMotion: true) { app.body }
        /// Clicks the first of `words` on screen, or with `beside`, the blank two columns past them.
        func click(_ words: String, beside: Bool = false) throws {
            let point = try #require(host.point(of: words), "\(words) isn't on screen")
            host.click(at: Point(column: point.column + (beside ? ColumnWidth.of(words) + 2 : 0), row: point.row))
        }
        host.moveToTheOverview()
        app.overview.select(.artifact("hero"))
        host.press(Key(.enter))
        try click("Copy Link")
        #expect(host.copied.last?.hasSuffix("/artifacts/hero.svg") == true)
        #expect(!host.screen.contains("Copy Link"))
        // A click on a message only closes it, leaving the keyboard where it was.
        host.press(Key(.enter))
        try click("Two hero directions")
        #expect(!host.screen.contains("Copy Link"))
        #expect(app.focus.current == .overview)
        // A click on another row with actions only closes it too, and a right-click opens that row's menu instead.
        host.press(Key(.enter))
        try click("Writes the launch copy", beside: true)
        #expect(!host.screen.contains("Copy Link"))
        #expect(!host.screen.contains("Reply to Kit"))
        host.press(Key(.enter))
        host.click(at: try #require(host.point(of: "Writes the launch copy")), button: .right)
        #expect(!host.screen.contains("Copy Link"))
        #expect(host.screen.contains("Reply to Kit"))
        host.press(Key(.escape))

        host.press(Key(.escape))
        host.press(Key(.escape))
        host.press(Key(.escape))
        #expect(app.focus.current == .transcript)
        host.press(Key(.enter))
        try click("Copy Message")
        #expect(host.copied.count == 2)
        #expect(!host.screen.contains("Copy Message"))
        // A click on a heading only closes it too, without folding the heading's section.
        host.press(Key(.enter))
        try click("Team members")
        #expect(!host.screen.contains("Copy Message"))
        #expect(app.overview.collapsed.isEmpty)
        #expect(app.focus.current == .transcript)
    }

    /// A click on the status bar's channel, or on the overview's toggle at its far end, does what ⌃O does, and the
    /// toggle pictures whether the overview shows.
    @Test func theStatusBarOpensTheOverview() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        func bar() -> Substring { host.screen.split(separator: "\n", omittingEmptySubsequences: false)[39] }
        #expect(bar().hasSuffix("⌃O □"))
        host.click(at: try #require(host.points(of: "Launch site").last { $0.row == 39 }))
        #expect(app.drawer == .overview)
        #expect(app.focus.current == .overview)
        #expect(bar().hasSuffix("⌃O ◨"))
        host.click(at: Point(column: 138, row: 39))
        host.advance(by: .milliseconds(200))
        #expect(app.drawer != .overview)
        #expect(bar().hasSuffix("⌃O □"))
    }

    @Test func onlyOneDrawerIsOutAtATime() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 96, rows: 40), reduceMotion: true) { app.body }
        host.press(Key("o", .control))
        host.press(Key("b", .control))
        #expect(app.drawer != .overview)
        #expect(app.drawer == .channelList)
        #expect(app.focus.current == .channelList)
        host.press(Key("f", .control))
        #expect(app.drawer != .channelList)
    }

    /// Where it docks, ⌃O only hides the overview and shows it again, leaving the keyboard where it was, and hiding it
    /// while it has the keyboard gives the keyboard to the composer.
    @Test func controlOOnlyShowsAndHidesTheDockedOverview() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        host.press(Key("o", .control))
        #expect(!host.screen.contains("Team members"))
        #expect(app.focus.current == .composer)
        host.press(Key("o", .control))
        #expect(host.screen.contains("Team members"))
        #expect(app.focus.current == .composer)
        host.press(.escape)
        host.press(Key(.right))
        #expect(app.focus.current == .overview)
        host.press(Key("o", .control))
        #expect(!host.screen.contains("Team members"))
        #expect(app.focus.current == .composer)
    }
}
