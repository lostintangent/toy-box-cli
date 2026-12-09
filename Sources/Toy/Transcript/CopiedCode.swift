import Foundation
import Observation
import Starling
import TranscriptKit

/// The code blocks Copy Code copied and when, so each one's header says `✓ Copied` for a moment. A click on a
/// header copies its block, and a message's Copy Code all of its blocks, through `Clipboard.copy`.
@Observable
@MainActor
final class CopiedCode {
    /// How long a header says its code was copied.
    static let showing: TimeInterval = 1.5

    /// When each code was copied, by its text, for as long as its header says so.
    private var copied: [String: Date] = [:]
    @ObservationIgnored private let now: () -> Date

    init(now: @escaping () -> Date) {
        self.now = now
    }

    /// Copies `codes` as they were written, a blank line between each, and marks each one copied.
    func copy(_ codes: [String]) {
        Clipboard.copy(codes.joined(separator: "\n\n"))
        let now = now()
        copied = copied.filter { now.timeIntervalSince($0.value) < Self.showing }
        for code in codes { copied[code] = now }
    }

    /// Until when `code`'s header says it was copied, or nil when it hasn't been.
    func copiedUntil(_ code: String) -> Date? {
        copied[code].map { $0.addingTimeInterval(Self.showing) }
    }

    /// The code blocks in a message's Markdown, in order, as they were written.
    static func codes(in text: String) -> [String] {
        MarkdownBlock.parse(text).compactMap { if case .code(_, let code) = $0.kind { code } else { nil } }
    }
}
