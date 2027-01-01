import Starling
import ToyBoxKit

/// The open requests' quick replies, numbered on across them, oldest first, up to 9, so each number picks one. While
/// more than one request is open, one reply answers them all, so a choice joins your reply instead of sending, as in
/// the apps.
struct QuickReplies: Equatable {
    /// A quick reply, by its request's sequence and its place among the request's replies.
    struct Choice: Equatable {
        let request: Int
        let index: Int
        let words: String
    }

    /// The open requests' sequences, oldest first.
    let requests: [Int]
    /// Every quick reply a number picks, the first numbered 1.
    let numbered: [Choice]
    /// Whether a choice joins your reply rather than sending, as it does while more than one request is open.
    let joins: Bool

    init(_ requests: [ChannelMessage]) {
        self.requests = requests.map(\.sequence)
        numbered = Array(requests.flatMap { request in
            request.suggestedReplies.enumerated().map { Choice(request: request.sequence, index: $0, words: $1) }
        }.prefix(9))
        joins = !SuggestedReplies.choiceSends(openRequests: requests.count)
    }

    /// The number of a request's quick reply, or nil past 9. A request that's no longer open keeps its own numbers
    /// while it fades.
    func number(_ index: Int, of request: Int) -> Int? {
        guard requests.contains(request) else { return index + 1 }
        return numbered.firstIndex { $0.request == request && $0.index == index }.map { $0 + 1 }
    }

    /// Whether a choice on `request` joins your reply. One that's no longer open sends nothing either way.
    func joins(_ request: Int) -> Bool { joins && requests.contains(request) }

    /// The quick reply a digit key picks.
    func choice(for key: Key) -> Choice? {
        guard let digit = key.digit, numbered.indices.contains(digit - 1) else { return nil }
        return numbered[digit - 1]
    }

    /// The numbers that pick a quick reply, as a hint or the status bar names them: `1`, or `1–4`. Nil with none.
    var keys: String? { Self.range(numbered.indices) }

    /// The numbers of one request's quick replies, as its hint names them.
    func keys(of request: ChannelMessage) -> String? {
        guard requests.contains(request.sequence) else { return Self.range(request.suggestedReplies.indices) }
        return Self.range(numbered.indices.filter { numbered[$0].request == request.sequence })
    }

    private static func range(_ indices: some Collection<Int>) -> String? {
        guard let first = indices.first, let last = indices.max() else { return nil }
        return first == last ? "\(first + 1)" : "\(first + 1)–\(last + 1)"
    }
}

extension Key {
    /// The number a digit key types, without a modifier.
    var digit: Int? {
        guard case .character(let character) = code, modifiers.isEmpty else { return nil }
        return character.wholeNumberValue
    }
}
