import Foundation
import Starling
import Foundation
import StarlingTesting
import Testing
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct TranscriptTests {
    /// Every row kind the Gallery holds, at 140 columns and compact at 58, for the design's sign-off.
    @Test(arguments: [Size(columns: 140, rows: 50), Size(columns: 58, rows: 60)])
    func theGallerysRows(size: Size) async throws {
        let app = try await Studio.app()
        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        let transcript = try #require(app.transcript)
        for await isBuilt in Observations({ transcript.store.phase.isConnected && transcript.store.isLoaded }) where isBuilt { break }
        app.channelList.isOpenAsDrawer = false
        let host = TestHost(size: size, capabilities: ChannelListSnapshots.capabilities(.dark)) { app.body }
        try expectSnapshot(host.svg(), named: "transcript-gallery-\(size.columns)")
    }

    @Test func pageUpLeavesTheLatestMessageAndControlJComesBack() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 30), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        #expect(host.screen.contains("Press 1–3, or type a reply"))
        host.press(Key(.pageUp))
        #expect(!host.screen.contains("Press 1–3, or type a reply"))
        host.press(Key("j", .control))
        #expect(host.screen.contains("Press 1–3, or type a reply"))
    }
}
