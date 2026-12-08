import ToyBoxClient

/// A server's connection, as the status bar and its section in the channel list show it. It follows
/// the catalog's phase, which holds through a quick reconnect, so one never shows.
///
/// It's the rule ToyBoxUI's `SidebarFooter` holds, which toy can't take. Delete this once ToyBoxClient has it.
enum Connection: Equatable, Comparable {
    case live
    /// Before the server's first catalog or failure.
    case connecting
    /// The stream failed after the channels loaded, which stay as they were while it retries.
    case reconnecting(String)
    /// The channels never loaded, or the server refused `toy`. It retries all the same.
    case failed(String)

    init(_ catalog: ChannelCatalogStore) {
        switch catalog.phase {
        case .connecting: self = .connecting
        case .connected: self = .live
        case .failed(let error):
            let refused = if case .http(let status, _) = error as? ChannelAPIError { [401, 403].contains(status) } else { false }
            let message = error.localizedDescription
            self = catalog.isLoaded && !refused ? .reconnecting(message) : .failed(message)
        }
    }

    /// Healthier first: live, then connecting, reconnecting and failed.
    static func < (lhs: Connection, rhs: Connection) -> Bool { lhs.severity < rhs.severity }

    private var severity: Int {
        switch self {
        case .live: 0
        case .connecting: 1
        case .reconnecting: 2
        case .failed: 3
        }
    }

    /// Why it's reconnecting or failed, in the server's or the system's words.
    var failure: String? {
        switch self {
        case .reconnecting(let reason), .failed(let reason): reason
        case .live, .connecting: nil
        }
    }
}
