/// Which panes dock beside the transcript and which slide over it as drawers, at a width. A pane docks only where
/// the transcript keeps at least 80 columns, and a docked pane takes the width you dragged it to, held back where
/// that would leave the transcript less.
struct Panes {
    /// The channel list's width, with the rule at its edge.
    let channelList: Int
    let isChannelListDocked: Bool
    /// The overview's width, with the rule at its edge.
    let overview: Int
    let isOverviewDocked: Bool

    /// The widths a docked list and overview can be dragged to.
    static let listWidths = 24...48
    static let overviewWidths = 36...64

    init(columns: Int, widths: [ToyApp.Pane: Int] = [:]) {
        isChannelListDocked = columns >= 120
        isOverviewDocked = columns >= 180
        let list = columns >= 180 ? 32 : columns >= 120 ? 30 : min(34, columns - 8)
        let overview = columns >= 180 ? 46 : min(48, columns - 6)
        guard isChannelListDocked else {
            (channelList, self.overview) = (list, overview)
            return
        }
        // The list gives way first, leaving the overview at least its narrowest where it docks too.
        let room = columns - 80
        channelList = min(widths[.channelList] ?? list, room - (isOverviewDocked ? Self.overviewWidths.lowerBound : 0))
        self.overview = isOverviewDocked ? min(widths[.overview] ?? overview, room - channelList) : overview
    }

    /// Under 70 columns the transcript and what's around it go compact: the avatar column goes, presence and Find
    /// say less, and the margins narrow to one column.
    static func isCompact(columns: Int) -> Bool { columns < 70 }

    /// The transcript's margin at each side, and presence's and the composer's: two columns, or one where compact.
    static func margin(columns: Int) -> Int { isCompact(columns: columns) ? 1 : 2 }

    /// Under 25 rows the composer gives up its tray and grows to 3 lines, and the list and the overview's team drop the
    /// blank rows between their entries.
    static func isShort(rows: Int) -> Bool { rows < 25 }

    /// The transcript's width, beside whichever panes show docked.
    func transcript(columns: Int, showsChannelList: Bool, showsOverview: Bool) -> Int {
        columns - (isChannelListDocked && showsChannelList ? channelList : 0) - (isOverviewDocked && showsOverview ? overview : 0)
    }
}
