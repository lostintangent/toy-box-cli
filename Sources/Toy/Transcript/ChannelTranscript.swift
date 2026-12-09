import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit
import TranscriptKit

/// The open channel's transcript: the rows the Apple apps build, each where TranscriptKit's `Transcript` puts it,
/// so it lands where the channel opens, follows the newest message and holds the reader's place.
struct ChannelTranscript: View {
    let model: Model

    @Environment(\.theme) private var theme

    var body: some View {
        let _ = model.version
        let _ = model.prepare()
        let place = model.place
        let band = CGRect(x: 0, y: place.contentOffset.y, width: place.visibleSize.width, height: place.visibleSize.height)
        let shown = model.hasLanded ? place.items(in: band).compactMap { item in
            model.rowsByID[item.id].map { Shown(row: $0, top: Int(item.frame.minY)) }
        } : []
        let context = TranscriptRow.Context(store: model.store, agents: model.store.roster, theme: theme,
                                            width: Int(place.visibleSize.width), now: model.now())
        Viewport(shown, id: \.id, top: \.top, offset: Int(place.contentOffset.y),
                 onMeasure: { model.measure($0, height: $1) },
                 onResize: { model.resize(to: (columns: $0.columns, rows: $0.rows)) },
                 onScroll: { model.scroll(by: $0) }) { shown in
            TranscriptRow(row: shown.row, context: context)
        }
    }

    /// A row on screen, and the row of the content it starts at.
    struct Shown {
        let row: TranscriptListRow
        let top: Int
        var id: String { row.id }
    }
}
