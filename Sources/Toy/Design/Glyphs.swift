import Starling
import ToyBoxKit

/// The glyphs `toy` draws for a meaning, each one column wide in every terminal and never relying on color alone.
enum Glyphs {
    /// A channel's attention, in its ink and bold.
    static func attention(_ attention: Channel.Attention, theme: Theme) -> Text {
        let ink = switch attention {
        case .waiting: theme.waiting
        case .finished: theme.finished
        case .unread: theme.unread
        }
        return Text(mark(attention)).bold().foregroundStyle(ink)
    }

    /// A channel's attention as a mark: `?` while it waits for you, `✓` when its tasks finished, `•` when unread.
    static func mark(_ attention: Channel.Attention) -> String {
        switch attention {
        case .waiting: "?"
        case .finished: "✓"
        case .unread: "•"
        }
    }

    /// A pinned channel, before its time in the list.
    static let pin = "⍒"

    /// An agent waiting on a command, a shell's prompt, where symbols aren't images.
    static let command = "$"

    /// Where you are, in the accent: the row the list's cursor is on.
    static let cursor = "▌"

    /// A key as you press it. Inside tmux, a control key that's tmux's prefix reaches `toy` only pressed twice, so
    /// it's written twice, as `⌃B⌃B`.
    static func key(_ label: String, tmux: TmuxClient?) -> String {
        guard let prefixes = tmux?.prefixes, label.count == 2, label.first == "⌃",
              let letter = label.last?.lowercased().first, prefixes.contains(Key(letter, .control)) else { return label }
        return label + label
    }
}
