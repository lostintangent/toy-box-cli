/// Which panes dock beside the transcript and which slide over it as drawers, at a width. A pane docks only where
/// the transcript keeps at least 80 columns.
struct Panes {
    /// The channel list's width, with the rule at its edge.
    let channelList: Int
    let isChannelListDocked: Bool

    init(columns: Int) {
        isChannelListDocked = columns >= 120
        channelList = columns >= 180 ? 32 : columns >= 120 ? 30 : min(34, columns - 8)
    }
}
