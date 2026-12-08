import Starling
import ToyBoxKit

/// The glyphs `toy` draws for a meaning, each one column wide in every terminal and never relying on color alone.
enum Glyphs {
    /// A working agent, in the agent's color. Until it can turn, it holds the first of its frames.
    static func working(reduceMotion: Bool) -> String { reduceMotion ? "⋯" : "⠋" }

    /// A channel's attention, in its ink and bold.
    static func attention(_ attention: Channel.Attention, theme: Theme) -> Text {
        switch attention {
        case .waiting: Text("?").bold().foregroundStyle(theme.waiting)
        case .finished: Text("✓").bold().foregroundStyle(theme.finished)
        case .unread: Text("•").bold().foregroundStyle(theme.unread)
        }
    }

    /// Where you are, in the accent: the row the list's cursor is on.
    static let cursor = "▌"
}
