import Foundation
import Observation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct ViewerTests {
    /// `v` on a message with a picture shows it large over the dimmed frame, under who sent it, its name and when,
    /// with the viewer's keys in the bright status bar, and Esc puts everything back, browsing on the same message.
    @Test(arguments: [(Size(columns: 140, rows: 40), ColorScheme.dark), (Size(columns: 58, rows: 30), .light)])
    func vShowsAPictureLargeAndEscPutsItBack(size: Size, scheme: ColorScheme) async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: size, playing: scheme) { app.body }
        browse(to: "message-7", in: host, app: app)
        // Keys drop from the end of a narrow bar.
        #expect(host.statusBar.contains("v view") || size.columns < 100)
        host.press(Key("v"))
        #expect(app.focus.current == .viewer)
        #expect(host.screen.contains("hero-directions.png"))
        #expect(host.statusBar.contains("o open"))
        #expect(!host.statusBar.contains("pictures"))
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try expectSnapshot(host.svg(), named: "viewer-\(size.columns)-\(scheme)")
        host.press(Key(.escape))
        #expect(app.viewer.shown == nil)
        #expect(app.focus.current == .transcript)
        #expect(transcript.selected == "message-7")
    }

    /// ← and → move between a message's pictures, stopping at either end, `o` opens the one on show in Preview, and
    /// `v` closes the viewer.
    @Test func arrowsMoveBetweenAMessagesPictures() async throws {
        let app = try await gallery()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        let opened = TranscriptTests.Opened()
        transcript.opens = { file, isPicture in opened.files.append((file.lastPathComponent, isPicture)) }
        browse(to: "message-31", in: host, app: app)
        host.press(Key("v"))
        #expect(host.screen.contains("signup-empty.png · "))
        #expect(host.screen.contains(" · 1 of 2"))
        #expect(host.statusBar.contains("←→ pictures"))
        host.press(Key(.left))
        #expect(host.screen.contains(" · 1 of 2"))
        host.press(Key(.right))
        host.press(Key(.right))
        #expect(host.screen.contains("signup-done.png · "))
        #expect(host.screen.contains(" · 2 of 2"))
        host.press(Key("o"))
        for await count in Observations({ opened.files.count }) where count == 1 { break }
        #expect(opened.files.first?.0 == "signup-done.png")
        host.press(Key("v"))
        #expect(app.viewer.shown == nil)
        #expect(transcript.selected == "message-31")
    }

    /// Where the header runs short, the time goes before which picture it is, since at 58 columns the status bar has
    /// no room for `←→ pictures`.
    @Test func aNarrowHeaderKeepsWhichPictureItIs() async throws {
        let app = try await gallery()
        let host = TestHost(size: Size(columns: 58, rows: 30), reduceMotion: true) { app.body }
        browse(to: "message-31", in: host, app: app)
        host.press(Key("v"))
        let header = try #require(host.screen.split(separator: "\n").first { $0.contains("signup-empty.png") })
        #expect(header.contains("Ada  signup-empty.png · 1 of 2"))
        #expect(header.contains("⎋ close"))
        #expect(!header.contains("Today"))
    }

    /// A click on a picture shows that one in the viewer, and a click outside the viewer closes it.
    @Test func aClickOnAPictureShowsItAndAClickOutsideCloses() async throws {
        let app = try await gallery()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        browse(to: "message-31", in: host, app: app)
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let caption = try #require(rows.firstIndex { $0.contains("The confirmation email goes out") })
        let pictures = rows[caption + 1]
        // The second picture starts after the first's half blocks and the gap between them.
        let first = try #require(pictures.firstIndex(of: "▀"))
        let gap = try #require(pictures[first...].firstIndex(of: " "))
        let second = try #require(pictures[gap...].firstIndex(of: "▀"))
        host.click(at: Point(column: pictures.distance(from: pictures.startIndex, to: second), row: caption + 1))
        #expect(app.viewer.shown?.index == 1)
        #expect(host.screen.contains("signup-done.png · "))
        host.click(at: Point(column: 0, row: 0))
        #expect(app.viewer.shown == nil)
    }

    /// With 16 colors, pictures are files, so there are none to view, and a click on a picture's file opens it in
    /// Preview.
    @Test func with16ColorsAPicturesFileOpensInPreview() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark,
                            capabilities: Capabilities(colorDepth: .ansi)) { app.body }
        let opened = TranscriptTests.Opened()
        transcript.opens = { file, isPicture in opened.files.append((file.lastPathComponent, isPicture)) }
        browse(to: "message-7", in: host, app: app)
        #expect(!host.statusBar.contains("v view"))
        host.press(Key("v"))
        #expect(app.viewer.shown == nil)
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let chip = try #require(rows.firstIndex { $0.contains("hero-directions.png") })
        let column = try #require(rows[chip].range(of: "hero-directions.png")).lowerBound
        host.click(at: Point(column: rows[chip].distance(from: rows[chip].startIndex, to: column), row: chip))
        for await count in Observations({ opened.files.count }) where count == 1 { break }
        #expect(opened.files.first?.0 == "hero-directions.png")
        #expect(opened.files.first?.1 == true)
    }

    /// The studio with the Gallery open, where Ada's message carries two pictures and a file.
    private func gallery() async throws -> ToyApp {
        let app = try await Studio.app()
        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        let transcript = try #require(app.transcript)
        for await knows in Observations({ transcript.knowsLanding }) where knows { break }
        app.drawer = nil
        return app
    }

    /// Browses from the composer up to the message `id`.
    private func browse(to id: String, in host: TestHost, app: ToyApp) {
        let transcript = app.transcript!
        app.focus.current = .composer
        host.press(Key(.escape))
        for _ in 0..<20 where transcript.selected != id { host.press(Key("k")) }
        #expect(transcript.selected == id)
    }
}

extension TestHost {
    /// The status bar, the last row.
    var statusBar: String { String(screen.split(separator: "\n", omittingEmptySubsequences: false).last ?? "") }
}
