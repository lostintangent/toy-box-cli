/// Which panes dock beside the transcript and which slide over it as drawers, at a width. A pane docks only where
/// the transcript keeps at least 80 columns.
struct Panes {
    /// The channel list's width, with the rule at its edge.
    let channelList: Int
    let isChannelListDocked: Bool
    /// The overview's width, with the rule at its edge.
    let overview: Int
    let isOverviewDocked: Bool

    init(columns: Int) {
        isChannelListDocked = columns >= 120
        channelList = columns >= 180 ? 32 : columns >= 120 ? 30 : min(34, columns - 8)
        isOverviewDocked = columns >= 180
        overview = columns >= 180 ? 46 : min(48, columns - 6)
    }

    /// Under 25 rows the top bar folds into the status bar, and the composer gives up its tray and grows to 3 lines.
    static func isShort(rows: Int) -> Bool { rows < 25 }

    /// The transcript's width, beside whichever panes show docked.
    func transcript(columns: Int, showsChannelList: Bool, showsOverview: Bool) -> Int {
        columns - (isChannelListDocked && showsChannelList ? channelList : 0) - (isOverviewDocked && showsOverview ? overview : 0)
    }
}
