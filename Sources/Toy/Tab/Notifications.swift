import ToyBoxClient
import ToyBoxKit

/// The notifications for a new request and for finished tasks, decided as the Mac's `ChannelNotifications` decides
/// them and worded in ToyBoxKit's words, each titled with its channel's name. A server's first catalog is noted
/// without notifying. After that a channel notifies once for each new request, and once when its tasks finish while
/// it has messages you haven't read past them. A reconnect keeps the notes, so only what arrived while `toy` was away
/// notifies. Every channel takes part, the open one too, since Starling posts only while you're looking elsewhere.
@MainActor
final class Notifications {
    struct Notification: Identifiable, Equatable {
        /// The server, the channel, the kind and the sequence, as the Mac identifies one.
        let id: String
        let title: String
        let body: String
    }

    /// Each server's notes, by its address.
    private var policies: [String: Policy] = [:]
    /// The newest notification for each channel and kind, which stays on screen so Starling posts it only once.
    private var newest: [String: Notification] = [:]

    /// Notes what each loaded server's catalog holds now, and returns the newest notification for each channel and
    /// kind.
    func update(_ servers: ChannelServers) -> [Notification] {
        for catalog in servers.catalogs where catalog.isLoaded {
            let server = catalog.api.baseURL.absoluteString
            let events = policies[server, default: Policy()].events(channels: catalog.channels)
            guard !events.isEmpty else { continue }
            let waiting = catalog.waitingRequests()
            for event in events {
                let body = switch event.kind {
                case .request:
                    waiting.first { $0.channel.id == event.channel.id && $0.sequence == event.sequence }?.request
                        .map { ChannelNotification.Content(request: $0).body } ?? ChannelNotification.Content.waitingBody
                case .completion: ChannelNotification.Content.completionBody
                }
                let key = "\(server):\(event.channel.id):\(event.kind.rawValue)"
                newest[key] = Notification(id: "\(key):\(event.sequence)", title: event.channel.name, body: body)
            }
        }
        return newest.keys.sorted().compactMap { newest[$0] }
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
