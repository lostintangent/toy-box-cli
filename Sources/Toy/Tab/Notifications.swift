import Observation
import ToyBoxClient
import ToyBoxKit

/// The notifications for a new request and for finished tasks, decided by ToyBoxKit's `ChannelNotification.Policy`
/// as the Mac decides them, worded in ToyBoxKit's words, and each titled with its channel's name. A server's first
/// catalog is noted without notifying. After that a channel notifies once for each new request, and once when its
/// tasks finish while it has messages you haven't read past them. A reconnect keeps the notes, so only what arrived
/// while `toy` was away notifies.
@MainActor @Observable
final class Notifications {
    struct Notification: Identifiable, Equatable {
        /// Where it came from, as the Mac notes what it delivered, so the shared rule can tell when it's stale.
        let delivered: ChannelNotification.Delivered
        let title: String
        let body: String

        /// The server, the channel, the kind and the sequence, as the Mac identifies one.
        var id: String { delivered.identifier }
    }

    /// What a server's catalog says that the policy reads, so a change to anything else doesn't run it: a channel's
    /// request, its completion and how far you've read.
    struct Sequences: Equatable {
        let server: String
        let channel: String
        let request: Int?
        let completion: Int?
        let seen: Int
    }

    /// Each loaded server's sequences, which the tab runs the policy on whenever they change.
    static func sequences(_ servers: ChannelServers) -> [Sequences] {
        servers.catalogs.filter(\.isLoaded).flatMap { catalog in
            catalog.channels.map {
                Sequences(server: catalog.api.baseURL.absoluteString, channel: $0.id, request: $0.requestSequence,
                          completion: $0.completedSequence, seen: $0.seenThrough)
            }
        }
    }

    /// The notifications still true: a request not yet answered, or a completion not yet read. Each stays on screen
    /// while it is, so Starling posts it once.
    private(set) var pending: [Notification] = []
    /// Each server's notes, by its address.
    @ObservationIgnored private var policies: [String: ChannelNotification.Policy] = [:]

    /// Notes what each loaded server's catalog holds now, adds a notification for what's new, and drops the ones
    /// the Mac would withdraw.
    func note(_ servers: ChannelServers) {
        var pending = pending
        for catalog in servers.catalogs where catalog.isLoaded {
            let server = catalog.api.baseURL.absoluteString
            let channels = catalog.channels
            // Every channel takes part, the open one too, since Starling posts only while you're looking elsewhere.
            let milestones = policies[server, default: .init()].milestones(channels: channels, activeChannelID: nil,
                                                                       enabled: true, requests: true, completions: true)
            let waiting = milestones.isEmpty ? [] : catalog.waitingRequests()
            for milestone in milestones {
                let body = switch milestone.kind {
                case .request:
                    waiting.first { $0.channel.id == milestone.channel.id && $0.sequence == milestone.sequence }?
                        .request.map { ChannelNotification.Content(request: $0).body }
                        ?? ChannelNotification.Content.waitingBody
                case .completion: ChannelNotification.Content.completionBody
                }
                let delivered = ChannelNotification.Delivered(
                    identifier: "\(server):\(milestone.channel.id):\(milestone.kind.rawValue):\(milestone.sequence)",
                    scope: server, channelID: milestone.channel.id, kind: milestone.kind, sequence: milestone.sequence)
                pending.append(Notification(delivered: delivered, title: milestone.channel.name, body: body))
            }
            let stale = Set(ChannelNotification.Delivered.stale(pending.map(\.delivered), channels: channels,
                                                               scope: server, activeChannelID: nil))
            pending.removeAll { stale.contains($0.id) }
        }
        if pending != self.pending { self.pending = pending }
    }
}
