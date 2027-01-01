import AppKit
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
        /// What's selected in the draft, or where its cursor is, which the field binds.
        var selection: TextSelection?
        /// Where the cursor is in the draft, in characters, which a mention and ⌫ read, and which completing a
        /// mention, Reply and `$EDITOR` move. It's where the selection ends, and never past the draft's end, which a
        /// send clears. The field edits the draft's text itself.
        var cursor: Int {
            get { min(selection?.range.upperBound ?? draft.text.count, draft.text.count) }
            set { selection = TextSelection(insertionPoint: newValue) }
        }
        /// The mention choice the menu is on, which Tab and Enter complete.
        private(set) var mentionIndex = 0
        /// Whether nothing is typed or attached, which changes only as the draft empties or fills, so the status bar
        /// that follows it doesn't draw again with every key.
        private(set) var isEmpty: Bool

        var store: ChannelStore { session.store }
        var draft: ComposerDraft { session.draft }

        init(store: ChannelStore, draft: ComposerDraft) {
            session = ChannelComposerSession(store: store, draft: draft)
            selection = TextSelection(insertionPoint: draft.text.count)
            isEmpty = !draft.hasContent
        }

        /// Follows the draft as it empties or fills.
        func draftChanged() {
            if isEmpty == draft.hasContent { isEmpty = !draft.hasContent }
        }

        /// Whether a request waits on your reply.
        var isRequested: Bool { !store.requests.isEmpty }

        /// The open requests' quick replies, numbered on across them.
        var quickReplies: QuickReplies { QuickReplies(store.requests) }

        /// Who the draft will reach, as delivery works it out: the lead without mentions, and otherwise whoever it
        /// mentions, or nobody when its mentions match no one.
        var audience: [ChannelAgent] {
            guard let lead = store.roster.first else { return [] }
            return AgentMentions(parsing: draft.text).audience(sender: .user, lead: lead,
                                                               members: Array(store.roster.dropFirst()))
        }

        /// The mention the cursor is in, and the agents it could be: Everyone first, then a new one by that name.
        var mention: (query: AgentMentions.Query, choices: [AgentMentions.Choice])? {
            let text = draft.text
            let cursor = text.index(text.startIndex, offsetBy: self.cursor).utf16Offset(in: text)
            guard let query = AgentMentions.Query.match(text: text, selection: NSRange(location: cursor, length: 0))
            else { return nil }
            let choices = AgentMentions.Choice.choices(matching: query.text, among: store.roster)
            return choices.isEmpty ? nil : (query, choices)
        }

        /// Enter sends, or completes the mention the menu is on, as Tab does, and ↑ and ↓ move in the menu. With
        /// nothing written, a number picks the open requests' quick reply it names.
        func press(_ key: Key) -> KeyPress.Result {
            if draft.error != nil { draft.error = nil }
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
                if !attachNamedFiles() { send() }
                return .handled
            case Key("v", .control):
                return pasteImage() ? .handled : .ignored
            case .backspace where cursor == 0:
                // Backspace at the draft's start takes off the last attachment.
                guard let last = draft.attachments.last else { return .ignored }
                draft.removeAttachment(id: last.id)
                return .handled
            case _ where key.digit != nil:
                guard !draft.hasContent, let choice = quickReplies.choice(for: key) else { return .ignored }
                choose(choice)
                return .handled
            default:
                return .ignored
            }
        }

        /// Puts the chosen mention in place of the one being typed, with a space after it.
        func complete(_ choice: AgentMentions.Choice, replacing query: AgentMentions.Query) {
            var text = draft.text
            guard let range = Range(query.range, in: text) else { return }
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            text.replaceSubrange(range, with: "\(choice.handle) ")
            draft.text = text
            cursor = start + choice.handle.count + 1
            mentionIndex = 0
        }

        func send() {
            Task { await session.send() }
        }

        /// `/attach` and a path, or several, anywhere in the draft attaches those files and takes the command out of
        /// the words, in place of sending, so a draft never posts a path from this Mac. The paths run to the end of the
        /// command's line, each quoted or with its spaces escaped, as a terminal types a dropped file's.
        private func attachNamedFiles() -> Bool {
            var paths: [String] = []
            let lines = draft.text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
                guard let command = line.ranges(of: /(^|\s)\/attach\s+/).first else { return line }
                paths += Self.paths(in: String(line[command.upperBound...]))
                return line[..<command.lowerBound]
            }
            guard !paths.isEmpty else { return false }
            draft.text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            cursor = draft.text.count
            attach(paths)
            return true
        }

        private func attach(_ paths: [String]) {
            draft.attachFiles(paths.map(Self.file(at:)), allowingLocalPaths: true)
        }

        /// A paste of nothing but files on this Mac, as a terminal types their paths when they're dropped on it,
        /// attaches them rather than typing the paths.
        func paste(_ text: String) -> KeyPress.Result {
            let paths = Self.paths(in: text)
            guard !paths.isEmpty, paths.allSatisfy({ path in
                var isFolder: ObjCBool = false
                return FileManager.default.fileExists(atPath: Self.file(at: path).path, isDirectory: &isFolder)
                    && !isFolder.boolValue
            }) else { return .ignored }
            attach(paths)
            return .handled
        }

        /// A path as typed, with `~` for home, or a `file://` address, as some terminals drop a file.
        private static func file(at path: String) -> URL {
            if path.hasPrefix("file://"), let url = URL(string: path) { return url }
            return URL(filePath: (path as NSString).expandingTildeInPath)
        }

        /// The paths in what a person typed or a terminal typed for dropped files: each quoted, or with its spaces
        /// escaped by a backslash.
        static func paths(in text: String) -> [String] {
            var paths: [String] = []
            var current = ""
            var quote: Character?
            var escaped = false
            for character in text {
                if escaped { current.append(character); escaped = false; continue }
                switch character {
                case "\\" where quote != "'": escaped = true
                case "'" where quote == nil, "\"" where quote == nil: quote = character
                case let mark where mark == quote: quote = nil
                case let space where space.isWhitespace && quote == nil:
                    if !current.isEmpty { paths.append(current); current = "" }
                default: current.append(character)
                }
            }
            if !current.isEmpty { paths.append(current) }
            return paths
        }

        /// ⌃V attaches the picture on this Mac's pasteboard, as PNG, when `toy` runs on the Mac you're at rather than
        /// over SSH.
        private func pasteImage() -> Bool {
            let environment = ProcessInfo.processInfo.environment
            guard environment["SSH_CONNECTION"] == nil, environment["SSH_TTY"] == nil else { return false }
            let pasteboard = NSPasteboard.general
            let png = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
                .flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
            guard let png else { return false }
            draft.append(ComposerAttachment(name: "Pasted Image.png", mimeType: "image/png", data: png))
            return true
        }

        /// Picks a quick reply. While its request is the one open, it sends as written, as its answer, and tells
        /// `chose`, so the transcript shows which you chose. Otherwise it joins the draft, as the apps join it, with
        /// the cursor after it, and says so.
        @discardableResult
        func choose(_ choice: QuickReplies.Choice) -> Bool {
            guard store.choiceSends, store.requests.contains(where: { $0.sequence == choice.request }) else {
                session.addToReply(choice.words)
                cursor = draft.text.count
                return true
            }
            guard let outbox = store.outbox else { return false }
            chose(choice)
            let store = store
            Task { await outbox.send(choice.words, to: store.id, on: store.api.baseURL, answering: choice.request) }
            return false
        }

        /// Told which quick reply you chose for a request.
        @ObservationIgnored var chose: @MainActor (QuickReplies.Choice) -> Void = { _ in }

        /// Starts the draft with `@name `, as Reply does in the Apple apps.
        func reply(to agent: ChannelAgent) {
            session.reply(to: agent)
            cursor = draft.text.count
        }

        /// Hands the draft to `$EDITOR`, or `vi` without one, and takes back what it saved.
        func edit(running runInTerminal: @MainActor ([String]) async -> Int32?) async {
            let file = URL.temporaryDirectory.appending(path: "toy-draft-\(UUID().uuidString).md")
            guard (try? Data(draft.text.utf8).write(to: file)) != nil else { return }
            defer { try? FileManager.default.removeItem(at: file) }
            guard await runInTerminal(["sh", "-c", "exec ${EDITOR:-vi} \"$1\"", "sh", file.path]) == 0,
                  let edited = try? String(contentsOf: file, encoding: .utf8) else { return }
            draft.text = edited.hasSuffix("\n") ? String(edited.dropLast()) : edited
            cursor = draft.text.count
        }
    }
}
