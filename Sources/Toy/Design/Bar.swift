import Starling

/// A column of one glyph as tall as what it's beside, in the ink it's given: the cursor's bar beside the row you're
/// on, a request's amber edge and a quote's mark.
struct Bar: View {
    let glyph: String

    init(_ glyph: String = Glyphs.cursor) {
        self.glyph = glyph
    }

    var body: some View {
        Canvas { region in
            for row in 0..<region.size.rows { _ = region.draw(glyph, at: Point(column: 0, row: row)) }
        }
        .frame(width: 1)
    }
}
