import Observation
import ToyBoxClient
import ToyBoxKit

/// The notifications for a new request and for finished tasks, decided as the Mac's `ChannelNotifications` decides
/// them and worded in ToyBoxKit's words, each titled with its channel's name. A server's first catalog is noted
/// without notifying. After that a channel notifies once for each new request, and once when its tasks finish while
/// it has messages you haven't read past them. A reconnect keeps the notes, so only what arrived while `toy` was away
/// notifies. Every channel takes part, the open one too, since Starling posts only while you're looking elsewhere.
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

    /// What a server's catalog says that the policy reads, so a change to anything else doesn't run it.
    struct Milestone: Equatable {
        let server: String
        let channel: String
        let request: Int?
        let completion: Int?
        let seen: Int
    }

    /// Each loaded server's milestones, which the tab runs the policy on whenever they change.
    static func milestones(_ servers: ChannelServers) -> [Milestone] {
        servers.catalogs.filter(\.isLoaded).flatMap { catalog in
            catalog.channels.map {
                Milestone(server: catalog.api.baseURL.absoluteString, channel: $0.id, request: $0.requestSequence,
                          completion: $0.completedSequence, seen: $0.seenThrough)
            }
        }
    }

    /// The notifications still true: a request not yet answered, or a completion not yet read. Each stays on screen
    /// while it is, so Starling posts it once.
    private(set) var pending: [Notification] = []
    /// Each server's notes, by its address.
    @ObservationIgnored private var policies: [String: Policy] = [:]

    /// Notes what each loaded server's catalog holds now, adds a notification for what's new, and drops the ones
    /// the Mac would withdraw.
    func note(_ servers: ChannelServers) {
        var pending = pending
        for catalog in servers.catalogs where catalog.isLoaded {
            let server = catalog.api.baseURL.absoluteString
            let channels = catalog.channels
            let events = policies[server, default: Policy()].events(channels: channels)
            let waiting = events.isEmpty ? [] : catalog.waitingRequests()
            for event in events {
                let body = switch event.kind {
                case .request:
                    waiting.first { $0.channel.id == event.channel.id && $0.sequence == event.sequence }?.request
                        .map { ChannelNotification.Content(request: $0).body } ?? ChannelNotification.Content.waitingBody
                case .completion: ChannelNotification.Content.completionBody
                }
                let delivered = ChannelNotification.Delivered(
                    identifier: "\(server):\(event.channel.id):\(event.kind.rawValue):\(event.sequence)", scope: server,
                    channelID: event.channel.id, kind: event.kind, sequence: event.sequence)
                pending.append(Notification(delivered: delivered, title: event.channel.name, body: body))
            }
            let stale = Set(ChannelNotification.Delivered.stale(pending.map(\.delivered), channels: channels,
                                                               scope: server, activeChannelID: nil))
            pending.removeAll { stale.contains($0.id) }
        }
        if pending != self.pending { self.pending = pending }
    }

    struct Event: Equatable {
        let channel: Channel
        let sequence: Int
        let kind: ChannelPushPayload.Kind
    }

    /// The Mac's rule for one server: the first catalog is noted without notifying, then each channel notifies when
    /// its request changes, or else when its tasks finish past what you've read. Requests and completions are both on,
    /// as `toy` has no settings, and no channel is skipped for being open.
    struct Policy {
        private var milestones: [String: (request: Int?, completion: Int?)] = [:]
        private var hasBaseline = false

        mutating func events(channels: [Channel]) -> [Event] {
            let shouldNotify = hasBaseline
            hasBaseline = true
            var events: [Event] = []
            for channel in channels {
                let old = milestones[channel.id]
                milestones[channel.id] = (channel.requestSequence, channel.completedSequence)
                guard shouldNotify else { continue }
                if let sequence = channel.requestSequence, old?.request != sequence {
                    events.append(Event(channel: channel, sequence: sequence, kind: .request))
                } else if let sequence = channel.completedSequence, sequence > channel.seenThrough,
                          old?.completion != sequence {
                    events.append(Event(channel: channel, sequence: sequence, kind: .completion))
                }
            }
            return events
        }
    }
}
