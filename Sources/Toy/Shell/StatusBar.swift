import ToyBoxClient

/// The status bar: the connection, as a fact rather than a screen, then the keys that matter where you are.
struct StatusBar {
    /// The least healthy server's connection, the first of them in the list's order.
    let connection: Connection
    /// What the bar says of it: the server's name, or how many there are while every one is live, and
    /// otherwise what the least healthy one is doing, as the Apple apps' sidebar footer words it.
    let words: String

    init(_ servers: ChannelServers) {
        self.init(servers: servers.shown.map { ($0.name, Connection($0)) })
    }

    init(servers: [(name: String, connection: Connection)]) {
        let worst = servers.max { $0.connection < $1.connection }
        connection = worst?.connection ?? .connecting
        switch worst {
        case nil: words = "No server"
        case (let name, .live)?: words = servers.count == 1 ? name : "\(servers.count) servers"
        case (let name, .connecting)?: words = "Connecting to \(name)…"
        case (let name, .reconnecting)?: words = "Reconnecting to \(name)…"
        case (let name, .failed)?: words = "Can't connect to \(name)"
        }
    }
}
