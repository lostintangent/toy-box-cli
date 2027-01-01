import Starling

/// Chips on the raise, each a space wider than its label at both ends, as a request's quick replies are. A click on one
/// does `choose` with its index.
struct Chips: View {
    let labels: [Text]
    var choose: (@MainActor (Int) -> Void)?
    /// The chip that's chosen, on the selection's fill.
    var selected: Int?

    var body: some View {
        Flow {
            ForEach(labels.indices, id: \.self) { index in
                // The raise goes under what's tapped, so the pointer's fill shows over it, and the chosen chip keeps its
                // own.
                let chip = Text(" \(labels[index]) ").lineLimit(1)
                if index == selected {
                    chip.background(.selection).onTapGesture { choose?(index) }
                } else {
                    chip.onTapGesture { choose?(index) }.background(.fill)
                }
            }
        }
    }
}
