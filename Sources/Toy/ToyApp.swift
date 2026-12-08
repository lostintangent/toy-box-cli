import Foundation
import Observation
import ToyBoxClient
import ToyBoxKit

/// The app: its servers, the open channel, what has focus, and the frame loop.
@Observable
public final class ToyApp {
    /// The version in the Info.plist the `toy` binary carries.
    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    /// Every server opened this run: the one `toy` connected through, then the peers it lists.
    let servers: ChannelServers
    /// Every message sent until its server confirms it. Each server's catalog delivers its own.
    let outbox: ChannelOutbox
    /// The channel on screen.
    private(set) var openChannel: ChannelTarget?
    @ObservationIgnored let connections: ChannelConnections
    /// A launch address that isn't the saved server's, which `connect()` checks before it opens.
    @ObservationIgnored private var unchecked: String?

    /// `toy` reopens the server it saved, and `toy <address>` checks another once before it opens and
    /// saves it, in `connect()`. Without `saves`, the address opens at once for this run alone and
    /// nothing is saved. An address that can't be a server throws, in the Apple apps' words for what
    /// to fix. `toy` saves to its standard defaults, which its Info.plist's identifier keeps apart from
    /// the Mac app's.
    init(address: String?, defaults: UserDefaults, saves: Bool, outbox: ChannelOutbox,
         session: URLSession = .shared) throws {
        if let address { _ = try ChannelAPI(serverURL: address, session: session) }
        let saved = ChannelServers.saved(in: defaults)
        let checks = saves && address != nil
            && address.flatMap { ChannelTarget.normalizedServer($0) } != saved.flatMap { ChannelTarget.normalizedServer($0) }
        let connections = ChannelConnections()
        self.outbox = outbox
        self.connections = connections
        servers = ChannelServers(checks ? nil : saves ? saved : address ?? saved, savingTo: saves ? defaults : nil,
                                 session: session, outbox: outbox, connections: connections,
                                 isActive: true, streamsInBackground: true)
        unchecked = checks ? address : nil
    }

    /// Checks the launch address that isn't the saved server's, which opens and saves it once a server
    /// answers there. A failure throws and leaves the saved server as it was.
    func connect() async throws {
        guard let address = unchecked else { return }
        unchecked = nil
        _ = try await servers.connect(address)
    }

    /// Waits until the server `toy` connected through has answered with its channels and its name, or
    /// has failed, for at most `limit`.
    func live(within limit: Duration) async {
        let servers = servers
        let settling = Task {
            let settled = Observations {
                guard let first = servers.catalogs.first else { return true }
                return first.phase.failure != nil || first.phase == .connected && first.update.release != nil
            }
            for await isSettled in settled where isSettled { return }
        }
        let deadline = Task {
            try await Task.sleep(for: limit)
            settling.cancel()
        }
        await settling.value
        deadline.cancel()
    }
}
