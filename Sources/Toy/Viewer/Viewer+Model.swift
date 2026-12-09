import Foundation
import Observation
import Starling
import ToyBoxKit

extension Viewer {
    /// The message whose pictures the viewer shows, which one is on show, and what had the keyboard before it, which
    /// Esc gives back.
    @Observable
    final class Model {
        /// The pictures on show, with the words the Mac's toolbar says about them.
        struct Shown {
            let source: TranscriptImageSource
            let pictures: [ChannelAttachment]
            /// The open channel's pictures, which load them.
            let loader: Pictures
            var index: Int
            /// When the picture on show was asked for, which a slow one's spinner waits 300 ms from.
            var since: Date
        }

        private(set) var shown: Shown?

        /// Shows the picture at `index` of a message's pictures, from the open channel's `transcript`, and gives the
        /// viewer the keyboard.
        func open(_ message: ChannelMessage, at index: Int, in transcript: ChannelTranscript.Model, app: ToyApp) {
            let pictures = ChannelTranscript.Model.pictures(of: message)
            guard pictures.indices.contains(index) else { return }
            app.closeDrawer()
            shown = Shown(source: TranscriptImageSource(message: message, agents: transcript.store.roster),
                          pictures: pictures, loader: transcript.pictures, index: index, since: app.now())
            app.give(.viewer)
        }

        /// Puts everything back as it was, and gives the keyboard back to what had it.
        func close(app: ToyApp) {
            guard shown != nil else { return }
            shown = nil
            app.giveBack(from: .viewer)
        }

        /// ← and → move between the pictures, stopping at the first and the last, `o` opens the one on show in
        /// Preview, and Esc or `v` closes the viewer.
        func press(_ key: Key, app: ToyApp) -> KeyPress.Result {
            switch key {
            case Key(.left): move(by: -1, app: app)
            case Key(.right): move(by: 1, app: app)
            case Key("o"):
                if let shown { app.transcript?.open(shown.pictures[shown.index]) }
            case Key(.escape), Key("v"): close(app: app)
            default: return .ignored
            }
            return .handled
        }

        private func move(by step: Int, app: ToyApp) {
            guard let shown else { return }
            let index = min(max(shown.index + step, 0), shown.pictures.count - 1)
            guard index != shown.index else { return }
            self.shown?.index = index
            self.shown?.since = app.now()
        }
    }
}
