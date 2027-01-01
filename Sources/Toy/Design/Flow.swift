import Starling

/// Views side by side on as many lines as they need, two columns apart, as chips flow. One wider than a line has it to
/// itself.
struct Flow: Layout {
    /// The widest its lines run, however much room there is.
    var maxWidth = Int.max

    func sizeThatFits(proposal: ProposedViewSize, subviews: [LayoutSubview]) -> Size {
        let places = places(subviews, within: min(maxWidth, proposal.columns ?? .max))
        return Size(columns: places.map(\.maxColumn).max() ?? 0, rows: places.map(\.maxRow).max() ?? 0)
    }

    func placeSubviews(in bounds: Rect, subviews: [LayoutSubview]) {
        for (subview, place) in zip(subviews, places(subviews, within: min(maxWidth, bounds.size.columns))) {
            subview.place(at: Point(column: bounds.minColumn + place.minColumn, row: bounds.minRow + place.minRow),
                          proposal: ProposedViewSize(place.size))
        }
    }

    private func places(_ subviews: [LayoutSubview], within width: Int) -> [Rect] {
        var next = Point.zero
        return subviews.map { subview in
            let size = subview.sizeThatFits(), columns = min(size.columns, width)
            if next.column > 0, next.column + columns > width { next = Point(column: 0, row: next.row + 1) }
            defer { next.column += columns + 2 }
            return Rect(origin: next, size: Size(columns: columns, rows: size.rows))
        }
    }
}
