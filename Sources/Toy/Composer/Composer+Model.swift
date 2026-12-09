import Foundation
import Observation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Composer {
    /// The open channel's composer: its draft, which ToyBoxClient's `ComposerDraft` saves as you type and keeps
    /// through quitting, sent through `ChannelComposerSession` and the outbox as the Apple apps send, with the mention
    /// you're typing and the request it answers.
    @Observable
    final class Model {
        let session: ChannelComposerSession
        /// What the field edits. It and the draft follow each other, so a send that clears the draft or `$EDITOR`'s
        /// words show in the field, and what you type saves.
        let field: EditableText
        /// The mention choice the menu is on, which Tab and Enter complete.
        private(set) var mentionIndex = 0
        @ObservationIgnored private var following: [Task<Void, Never>] = []

        var store: ChannelStore { session.store }
        var draft: ComposerDraft { session.draft }

        init(store: ChannelStore, draft: ComposerDraft) {
            session = ChannelComposerSession(store: store, draft: draft)
            let field = EditableText(draft.text)
            self.field = field
            following = [
                Task {
                    for await text in Observations({ field.text }) where draft.text != text { draft.text = text }
                },
                Task {
                    for await text in Observations({ draft.text }) where field.text != text { field.text = text }
                },
            ]
        }

        isolated deinit {
            for task in following { task.cancel() }
        }

        /// The request waiting on your reply, while there is one.
        var request: ChannelMessage? { store.request }

        /// Who the draft will reach, as delivery works it out: the lead without mentions, and otherwise whoever it
        /// mentions, or nobody when its mentions match no one.
        var audience: [ChannelAgent] {
            guard let lead = store.roster.first else { return [] }
            return AgentMentions(parsing: field.text).audience(sender: .user, lead: lead,
                                                               members: Array(store.roster.dropFirst()))
        }

        /// The mention the cursor is in, and the agents it could be: Everyone first, then a new one by that name.
        var mention: (query: AgentMentions.Query, choices: [AgentMentions.Choice])? {
            let text = field.text
            let cursor = text.index(text.startIndex, offsetBy: field.cursor).utf16Offset(in: text)
            guard let query = AgentMentions.Query.match(text: text, selection: NSRange(location: cursor, length: 0))
            else { return nil }
            let choices = AgentMentions.Choice.choices(matching: query.text, among: store.roster)
            return choices.isEmpty ? nil : (query, choices)
        }

        /// Enter sends, or completes the mention the menu is on, as Tab does, and ↑ and ↓ move in the menu. With
        /// nothing written, 1 to 4 answer the waiting request with that quick reply.
        func press(_ key: Key) -> KeyPress.Result {
            settle()
            if let mention {
                switch key {
                case .tab, .enter:
                    complete(mention.choices[min(mentionIndex, mention.choices.count - 1)], replacing: mention.query)
                    return .handled
                case .down:
                    mentionIndex = min(mentionIndex + 1, mention.choices.count - 1)
                    return .handled
                case .up:
                    mentionIndex = max(mentionIndex - 1, 0)
                    return .handled
                default: break
                }
            }
            switch key {
            case .enter:
                send()
                return .handled
            case Key("1"), Key("2"), Key("3"), Key("4"):
                guard !draft.hasContent, let replies = request?.suggestedReplies, case .character(let digit) = key.code,
                      let number = digit.wholeNumberValue, replies.indices.contains(number - 1) else { return .ignored }
                answer(with: replies[number - 1])
                return .handled
            default:
                return .ignored
            }
        }

        /// Puts the chosen mention in place of the one being typed, with a space after it.
        func complete(_ choice: AgentMentions.Choice, replacing query: AgentMentions.Query) {
            let text = field.text
            guard let range = Range(query.range, in: text) else { return }
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            field.replace(start..<(start + text[range].count), with: "\(choice.handle) ")
            mentionIndex = 0
        }

        func send() {
            settle()
            Task { await session.send() }
        }

        /// Brings the draft up to the field. The field's words reach the draft a turn after they're typed, so a key
        /// that follows them in the same read, as Enter after a fast typist's last word, settles it first, or it
        /// would send the draft without its last characters, or read a digit in a sentence as a quick reply.
        private func settle() {
            if draft.text != field.text { draft.text = field.text }
        }

        /// Sends a quick reply as the answer to the waiting request.
        func answer(with reply: String) {
            guard let outbox = store.outbox else { return }
            let store = store
            Task { await outbox.send(reply, to: store.id, on: store.api.baseURL) }
        }

        /// Starts the draft with `@name `, as Reply does in the Apple apps.
        func reply(to agent: ChannelAgent) {
            settle()
            session.reply(to: agent)
            field.text = draft.text
            field.cursor = field.text.count
        }

        /// Hands the draft to `$EDITOR`, or `vi` without one, and takes back what it saved.
        func edit(running runInTerminal: RunInTerminalAction) async {
            let file = URL.temporaryDirectory.appending(path: "toy-draft-\(UUID().uuidString).md")
            guard (try? Data(field.text.utf8).write(to: file)) != nil else { return }
            defer { try? FileManager.default.removeItem(at: file) }
            guard await runInTerminal(["sh", "-c", "exec ${EDITOR:-vi} \"$1\"", "sh", file.path]) == 0,
                  let edited = try? String(contentsOf: file, encoding: .utf8) else { return }
            field.text = edited.hasSuffix("\n") ? String(edited.dropLast()) : edited
            field.cursor = field.text.count
        }
    }
}
