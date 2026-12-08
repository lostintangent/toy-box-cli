import ToyBoxClient

/// A server's connection, as the status bar and its section in the channel list show it. It follows
/// the catalog's phase, which holds through a quick reconnect, so one never shows.
///
/// It's the rule ToyBoxUI's `SidebarFooter` holds, which toy can't take. Delete this once ToyBoxClient has it.
enum Connection: Equatable {
    /// Before the server's first catalog or failure.
    case connecting
    case live
    /// The stream failed after the channels loaded, which stay as they were while it retries.
    case retrying(String)
    /// The channels never loaded, or the server refused `toy`. It retries all the same.
    case failed(String)

    init(_ catalog: ChannelCatalogStore) {
        switch catalog.phase {
        case .connecting: self = .connecting
        case .connected: self = .live
        case .failed(let error):
            let refused = if case .http(let status, _) = error as? ChannelAPIError { [401, 403].contains(status) } else { false }
            let message = error.localizedDescription
            self = catalog.isLoaded && !refused ? .retrying(message) : .failed(message)
        }
    }
}
