import Starling

/// A light line across whatever space it's offered, one row tall.
struct Rule: View {
    var body: some View {
        Canvas { region in
            _ = region.draw(String(repeating: "─", count: max(0, region.size.columns)), at: Point(column: 0, row: 0))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 1)
    }
}
