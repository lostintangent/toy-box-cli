import Starling
import StarlingTesting
import Testing
@testable import Toy

struct TranscriptTests {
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
