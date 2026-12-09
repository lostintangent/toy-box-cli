import Foundation
import ToyBoxClient
import ToyBoxKit

/// A channel's preview, which the overview's top and the composer's tray link to: its address, named as the Mac names
/// it, by its host, port and path.
struct Preview: Equatable {
    let title: String
    let url: URL

    init?(_ details: ChannelDetails?, api: ChannelAPI) {
        guard let url = details?.preview.flatMap({ $0.kind == "url" ? $0.url.flatMap(api.resourceURL) : nil }),
              let host = url.host() else { return nil }
        title = host + (url.port.map { ":\($0)" } ?? "") + (url.path() == "/" ? "" : url.path())
        self.url = url
    }
}
