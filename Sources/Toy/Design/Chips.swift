import Starling

/// Chips on the raise, each a space wider than its label at both ends, flowing onto as many lines as `width` needs,
/// two columns apart, as a request's quick replies are. A click on one does `choose` with its index.
struct Chips: View {
    let labels: [Text]
    /// Each label's columns, without its spaces.
    let widths: [Int]
    let width: Int
    let theme: Theme
    var choose: (@MainActor (Int) -> Void)?
    /// The chip that's chosen, on the selection's fill.
    var selected: Int?

    var body: some View {
        let lines = Self.lines(widths.map { $0 + 2 }, within: width)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines.indices, id: \.self) { line in
                HStack(spacing: 2) {
                    ForEach(lines[line], id: \.self) { index in
                        // The raise goes under what's tapped, so the pointer's fill shows over it, and the chosen chip
                        // keeps its own.
                        let chip = Text(" \(labels[index]) ").lineLimit(1)
                        if index == selected {
                            chip.background(theme.selection).onTapGesture { choose?(index) }
                        } else {
                            chip.onTapGesture { choose?(index) }.background(theme.raise)
                        }
                    }
                }
            }
        }
    }

    /// The indices of items this many columns wide on lines no wider than `width`, two columns apart, as chips and
    /// the draft's attachments flow. An item wider than a line has one to itself.
    static func lines(_ widths: [Int], within width: Int) -> [[Int]] {
        var lines: [[Int]] = []
        var used = 0
        for (index, itemWidth) in widths.enumerated() {
            if let last = lines.indices.last, used + 2 + itemWidth <= width {
                lines[last].append(index)
                used += 2 + itemWidth
            } else {
                lines.append([index])
                used = itemWidth
            }
        }
        return lines
    }
}
