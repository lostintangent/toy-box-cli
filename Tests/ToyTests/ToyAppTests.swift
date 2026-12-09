import Foundation
import Testing
import ToyBoxClient
@testable import Toy

/// Which server `toy` opens and saves.
@Suite(.timeLimit(.minutes(1)))
final class ToyAppTests {
    /// A suite named by a path keeps its plist there, out of the user's preferences.
    private let suite = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)")
    private var defaults: UserDefaults { UserDefaults(suiteName: suite.path)! }
    private var saved: String? { ChannelServers.saved(in: defaults) }

    deinit { try? FileManager.default.removeItem(at: suite.appendingPathExtension("plist")) }

    private func app(_ address: String?, saves: Bool = true) throws -> ToyApp {
        try .scratch(address, defaults: defaults, saves: saves)
    }

    @Test func anotherAddressIsSavedOnlyOnceItsServerAnswers() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "Studio"))
        try await app(studio).connect()
        #expect(saved == studio)

        let away = FakeServer.host(nil)
        await #expect(throws: (any Error).self) { try await self.app(away).connect() }
        #expect(saved == studio)

        let once = try app(away, saves: false)
        try await once.connect()
        #expect(once.servers.catalogs.map(\.api.baseURL.absoluteString) == [away])
        #expect(saved == studio)
    }

    @Test func theSavedServerReopensWithoutACheckWhileItsAway() async throws {
        let studio = FakeServer.host(FakeServer.server(named: "Studio"))
        try await app(studio).connect()
        FakeServer.stop(studio)

        let reopened = try app(studio.uppercased() + "/")
        try await reopened.connect()
        #expect(reopened.servers.catalogs.map(\.api.baseURL.absoluteString) == [studio])
        #expect(saved == studio)
    }
}
