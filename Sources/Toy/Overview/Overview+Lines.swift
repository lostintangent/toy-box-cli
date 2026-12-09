import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension Overview {
    /// The overview's sections after its top, in their order, with the web's titles and empty states.
    enum Section: Hashable {
        case team, tasks, artifacts, routines

        var title: String {
            switch self {
            case .team: "Team members"
            case .tasks: "Task list"
            case .artifacts: "Artifacts"
            case .routines: "Routines"
            }
        }

        var empty: String {
            switch self {
            case .team: ""
            case .tasks: "No tasks yet."
            case .artifacts: "No artifacts shared yet."
            case .routines: "No routines scheduled yet."
            }
        }
    }

    /// One row of the overview, of one or more lines: its top, a section's heading, an agent, Add an agent, a task, an
    /// artifact, a routine, a section's empty state, or a blank between rows. Each is a value, so a row whose value
    /// hasn't changed doesn't draw again.
    enum Line: View, Identifiable, Equatable {
        case purpose(PurposeRow)
        case folder(FolderRow)
        case preview(PreviewRow)
        case heading(Heading)
        case agent(AgentRow)
        case addAgent(AddAgentRow)
        case task(TaskRow)
        case artifact(ArtifactRow)
        case routine(RoutineRow)
        case empty(EmptyRow)
        case gap(ID)

        indirect enum ID: Hashable {
            /// Where the overview starts, which only its first blank names.
            case top
            case purpose, folder, preview
            case heading(Section)
            case agent(String)
            case addAgent
            /// A task by its key: its id, under its parent's key.
            case task(String)
            case artifact(String)
            case routine(String)
            case empty(Section)
            /// The blank after a row.
            case gap(ID)
        }

        var id: ID {
            switch self {
            case .purpose: .purpose
            case .folder: .folder
            case .preview: .preview
            case .heading(let heading): .heading(heading.section)
            case .agent(let row): .agent(row.agent.id)
            case .addAgent: .addAgent
            case .task(let row): .task(row.key)
            case .artifact(let row): .artifact(row.artifact.id)
            case .routine(let row): .routine(row.routine.id)
            case .empty(let row): .empty(row.section)
            case .gap(let after): .gap(after)
            }
        }

        var body: some View {
            switch self {
            case .purpose(let row): row
            case .folder(let row): row
            case .preview(let row): row
            case .heading(let heading): heading
            case .agent(let row): row
            case .addAgent(let row): row
            case .task(let row): row
            case .artifact(let row): row
            case .routine(let row): row
            case .empty(let row): row
            case .gap: Text(" ")
            }
        }
    }

    /// What the rows are drawn from: the channel's store, the task tree's disclosure, where the cursor is, and the
    /// pane's width, colors and clock.
    struct Context {
        let store: ChannelStore
        let disclosure: ChannelTask.Disclosure
        /// The row the cursor is on, while the overview has the keyboard.
        let cursor: Line.ID?
        /// The actions open under a row.
        var menu: (row: Line.ID, view: ActionMenu)?
        /// The pane's width, whose first column is its edge's rule.
        let width: Int
        let accent: Color
        let theme: Theme
        let now: Date
        let locale: Locale

        /// The columns between the margins: the rule, the cursor's column and a space before them, and two after.
        var columns: Int { max(1, width - 5) }
    }

    /// Every row of the overview, top to bottom.
    static func lines(_ context: Context) -> [Line] {
        let store = context.store
        // Until the channel loads, its store would say it has no purpose, no team and no tasks, which isn't so.
        guard store.isLoaded else { return [] }
        let theme = context.theme
        let accent = context.accent
        var lines: [Line] = [.gap(.top)]
        let about = About(store.details, api: store.api)
        lines.append(.purpose(PurposeRow(purpose: about.purpose, hasCursor: hasCursor(.purpose), accent: accent, theme: theme)))
        if about.folder != nil || about.preview != nil { lines.append(.gap(.purpose)) }
        if let folder = about.folder { lines.append(.folder(FolderRow(folder: folder, theme: theme))) }
        if let preview = about.preview {
            lines.append(.preview(PreviewRow(title: preview.title, url: preview.url, hasCursor: hasCursor(.preview),
                                             accent: accent, theme: theme)))
        }
        lines.append(.gap(.preview))
        func heading(_ section: Section, count: String, diff: DiffStats? = nil, bar: ProgressBar? = nil) {
            lines.append(.heading(Heading(section: section, count: count,
                                          diff: diff.map { Diff($0, locale: context.locale) }, bar: bar, theme: theme)))
        }
        func hasCursor(_ id: Line.ID) -> Bool { context.cursor == id }
        func menu(_ id: Line.ID) -> ActionMenu? { context.menu?.row == id ? context.menu?.view : nil }

        let roster = store.roster
        heading(.team, count: "\(roster.count)")
        let isAvailable = !store.phase.isUnavailable
        for agent in roster.teamOrder {
            let presence = store.presence[agent.id]
            let countdown = ChannelAgent.Countdown.wake(for: presence, isAvailable: isAvailable).map {
                ChannelAgent.Countdown(wake: $0, now: context.now, locale: context.locale).text
            }
            lines.append(.agent(AgentRow(agent: agent, status: ChannelAgent.StatusLine(presence: presence, isAvailable: isAvailable),
                                         isIdle: isAvailable && presence != nil, countdown: countdown,
                                         hasCursor: hasCursor(.agent(agent.id)), menu: menu(.agent(agent.id)),
                                         accent: accent, theme: theme)))
            lines.append(.gap(.agent(agent.id)))
        }
        lines.append(.addAgent(AddAgentRow(hasCursor: hasCursor(.addAgent), accent: accent, theme: theme)))
        lines.append(.gap(.addAgent))

        let tasks = store.tasks
        let progress = tasks.progress
        heading(.tasks, count: progress.total == 0 ? "0" : "\(progress.done)/\(progress.total)", diff: tasks.diff,
                bar: progress.total == 0 ? nil : ProgressBar(progress, columns: context.columns, theme: theme))
        if tasks.isEmpty { lines.append(.empty(EmptyRow(section: .tasks, theme: theme))) }
        func add(_ task: ChannelTask, key: String, depth: Int) {
            let isExpanded = context.disclosure.isExpanded(task, key: key)
            let artifact = task.artifactId.map { id in store.artifacts.first { $0.id == id }?.title }
            lines.append(.task(TaskRow(task: task, key: key, depth: depth, isExpanded: isExpanded,
                                       owner: task.owner(in: roster), timing: task.timing(now: context.now), artifact: artifact,
                                       diff: task.visibleDiff.map { Diff($0, locale: context.locale) },
                                       hasCursor: hasCursor(.task(key)), accent: accent, theme: theme)))
            guard isExpanded else { return }
            for child in task.children ?? [] { add(child, key: "\(key)/\(child.id)", depth: depth + 1) }
        }
        for task in tasks { add(task, key: task.id, depth: 0) }
        lines.append(.gap(.heading(.tasks)))

        let artifacts = store.artifacts.newestFirst
        heading(.artifacts, count: "\(artifacts.count)")
        if artifacts.isEmpty { lines += [.empty(EmptyRow(section: .artifacts, theme: theme)), .gap(.empty(.artifacts))] }
        for artifact in artifacts {
            let detail = ArtifactRow.detail(artifact, share: store.artifactShares[artifact.file.id], agents: roster,
                                            now: context.now, locale: context.locale)
            lines.append(.artifact(ArtifactRow(artifact: artifact, detail: detail,
                                               hasCursor: hasCursor(.artifact(artifact.id)),
                                               menu: menu(.artifact(artifact.id)), accent: accent, theme: theme)))
            lines.append(.gap(.artifact(artifact.id)))
        }

        let routines = store.routines
        heading(.routines, count: "\(routines.count)")
        if routines.isEmpty { lines += [.empty(EmptyRow(section: .routines, theme: theme)), .gap(.empty(.routines))] }
        for routine in routines {
            let schedule = RoutineSchedule(routine.schedule).summary(locale: context.locale)
            lines.append(.routine(RoutineRow(routine: routine, schedule: schedule,
                                             hasCursor: hasCursor(.routine(routine.id)), menu: menu(.routine(routine.id)),
                                             accent: accent, theme: theme)))
            lines.append(.gap(.routine(routine.id)))
        }
        return lines
    }
}

extension Overview {
    /// A row inside the overview's margins: the cursor's column and a space before it, and two columns after it. The
    /// row the cursor is on wears the selection's fill, with the accent's bar beside every line it covers.
    struct Margins<Content: View>: View {
        let hasCursor: Bool
        let accent: Color
        let theme: Theme
        let content: Content

        var body: some View {
            let row = content.padding(.horizontal, 2).frame(maxWidth: .infinity, alignment: .leading)
            if hasCursor {
                row.background(theme.selection).overlay(alignment: .leading) {
                    Canvas { region in
                        for line in 0..<region.size.rows { region.draw(Glyphs.cursor, at: Point(column: 0, row: line)) }
                    }
                    .foregroundStyle(accent)
                    .frame(width: 1)
                }
            } else {
                row
            }
        }
    }

    /// What the top says, from the channel's details: its purpose, its folder in full, and its preview's address as
    /// the Mac names it, by its host, port and path. A server's home isn't this Mac's, so the folder is never
    /// shortened to `~`.
    struct About {
        let purpose: String?
        let folder: String?
        let preview: (title: String, url: URL)?

        init(_ details: ChannelDetails?, api: ChannelAPI) {
            let purpose = details?.purpose?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.purpose = purpose.isEmpty ? nil : purpose
            folder = details?.directory.flatMap { $0.isEmpty ? nil : $0 }
            if let url = details?.preview.flatMap({ $0.kind == "url" ? $0.url.flatMap(api.resourceURL) : nil }),
               let host = url.host() {
                let port = url.port.map { ":\($0)" } ?? ""
                let path = url.path() == "/" ? "" : url.path()
                preview = (host + port + path, url)
            } else {
                preview = nil
            }
        }
    }

    /// The purpose, clamped to three lines, which Enter edits.
    struct PurposeRow: View, Equatable {
        let purpose: String?
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            Margins(hasCursor: hasCursor, accent: accent, theme: theme, content: VStack(alignment: .leading, spacing: 0) {
                if let purpose {
                    Text(purpose).lineLimit(3)
                } else {
                    Text("No purpose defined yet.").foregroundStyle(theme.secondary)
                }
            })
        }
    }

    /// The working directory, cut short in the middle when it's too long.
    struct FolderRow: View, Equatable {
        let folder: String
        let theme: Theme

        var body: some View {
            Text(folder).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 2)
        }
    }

    /// The preview's address as a link, which Enter opens too.
    struct PreviewRow: View, Equatable {
        let title: String
        let url: URL?
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            let link = Text(title).underline().foregroundStyle(theme.link).link(url?.absoluteString ?? "")
            Margins(hasCursor: hasCursor, accent: accent, theme: theme,
                    content: Text("\(link) \(Text("preview").foregroundStyle(theme.secondary))").lineLimit(1)
                        .truncationMode(.tail))
        }
    }

    /// A section's heading under a rule across the pane: its title in bold and its count in the secondary ink, with
    /// the tasks' diff at its end and their progress bar under it.
    struct Heading: View, Equatable {
        let section: Section
        let count: String
        let diff: Diff?
        let bar: ProgressBar?
        let theme: Theme

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Divider().foregroundStyle(theme.rule)
                Text(" ")
                HStack(spacing: 0) {
                    Text("\(Text(section.title).bold())  \(Text(count).foregroundStyle(theme.secondary))").lineLimit(1)
                    Spacer(minLength: 1)
                    if let diff { diff.text(theme).lineLimit(1).layoutPriority(1) }
                }
                .padding(.horizontal, 2)
                if let bar { bar.padding(.horizontal, 2) }
                Text(" ")
            }
        }
    }

    /// Lines added and removed, in the web's diff green and red, written short as the Apple apps write them.
    struct Diff: Equatable {
        let added: String
        let removed: String

        init(_ diff: DiffStats, locale: Locale) {
            let style = IntegerFormatStyle<Int>.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale)
            added = "+" + diff.added.formatted(style)
            removed = "−" + diff.removed.formatted(style)
        }

        func text(_ theme: Theme) -> Text {
            Text("\(Text(added).foregroundStyle(theme.added)) \(Text(removed).foregroundStyle(theme.removed))")
        }
    }

    /// How many top-level tasks are done, across the columns between the margins in eighths of a cell, in the finished
    /// green on the raise.
    struct ProgressBar: View, Equatable {
        let eighths: Int
        let columns: Int
        let theme: Theme

        init(_ progress: ChannelTask.Progress, columns: Int, theme: Theme) {
            eighths = columns * 8 * progress.done / max(1, progress.total)
            self.columns = columns
            self.theme = theme
        }

        var body: some View {
            let filled = String(repeating: "█", count: eighths / 8) + ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉"][eighths % 8]
            let rest = String(repeating: " ", count: max(0, columns - ColumnWidth.of(filled)))
            Text("\(Text(filled).foregroundStyle(theme.finished))\(rest)").background(theme.raise)
        }
    }

    /// An agent: their tile and bold name, with how long until they check again at the row's end while they wait,
    /// then their status under the name. A working agent has a spinner in their color and a shimmering status, a
    /// waiting one says what for in amber, one with an error has `!` and the error in red, and an idle one has their
    /// role in the secondary ink.
    struct AgentRow: View, Equatable {
        let agent: ChannelAgent
        let status: ChannelAgent.StatusLine
        /// Whether a quiet status means the agent is idle, rather than that nothing's known.
        let isIdle: Bool
        let countdown: String?
        let hasCursor: Bool
        let menu: ActionMenu?
        let accent: Color
        let theme: Theme

        var body: some View {
            Margins(hasCursor: hasCursor, accent: accent, theme: theme, content: HStack(alignment: .top, spacing: 0) {
                Tile(agent, theme: theme, rows: 2)
                Text(" ")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text(agent.name).bold().lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 1)
                        if let countdown {
                            Text("◷ \(countdown)").foregroundStyle(theme.secondary).lineLimit(1).layoutPriority(1)
                        }
                    }
                    HStack(spacing: 0) {
                        statusLine
                        Spacer(minLength: 0)
                    }
                }
            })
            .popover(isPresented: menu != nil, arrowEdge: .bottom) { menu.padding(.leading, 6) }
        }

        @ViewBuilder
        private var statusLine: some View {
            switch status.cue {
            case .working:
                ProgressView().foregroundStyle(theme.mark(agent.avatar?.color ?? Tile.channelFill,
                                                          on: hasCursor ? theme.selection : theme.panel))
                Text(" ")
                Text(status.text).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail).shimmer()
            case .waiting:
                Text(status.text).foregroundStyle(theme.waiting).lineLimit(1).truncationMode(.tail)
            case .error:
                Text("\(Text("!").bold()) \(Text(status.text))").foregroundStyle(theme.error).lineLimit(1)
                    .truncationMode(.tail)
            case .none:
                Text(Self.words(agent, status: status, isIdle: isIdle)).foregroundStyle(theme.secondary).lineLimit(1)
                    .truncationMode(.tail)
            }
        }

        /// What an agent's row says: its status, or an idle agent's role while it has nothing to say.
        static func words(_ agent: ChannelAgent, status: ChannelAgent.StatusLine, isIdle: Bool) -> String {
            let role = agent.role?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return status.cue == .none && isIdle && !role.isEmpty ? role : status.text
        }
    }

    /// `+ Add an agent`, the web's words, which ends the team.
    struct AddAgentRow: View, Equatable {
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        var body: some View {
            Margins(hasCursor: hasCursor, accent: accent, theme: theme,
                    content: Text(" +  Add an agent").foregroundStyle(theme.secondary))
        }
    }

    /// A task in the tree, indented two columns a level: its mark, its title, in the secondary ink once it's done, and
    /// its owner's initial at the row's end. Under it, when it has any: how many of its children are done, led by `▸`
    /// while they're folded away, how long it's run with its check-in, its diff, and its artifact as a link.
    struct TaskRow: View, Equatable {
        let task: ChannelTask
        let key: String
        let depth: Int
        let isExpanded: Bool
        let owner: ChannelTask.Owner?
        /// How long it's run, and how long until its check-in, once it's started.
        let timing: ChannelTask.Timing?
        /// The linked artifact's title, which is nil inside once the artifact is no longer shared.
        let artifact: String??
        let diff: Diff?
        let hasCursor: Bool
        let accent: Color
        let theme: Theme

        /// Whether it has children, which Enter folds away and brings back.
        var isParent: Bool { task.children?.isEmpty == false }

        var body: some View {
            let indent = String(repeating: " ", count: depth * 2)
            Margins(hasCursor: hasCursor, accent: accent, theme: theme, content: VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("\(indent)\(mark) ")
                    Text(task.title.trimmingCharacters(in: .whitespacesAndNewlines))
                        .foregroundStyle(task.status == "done" ? theme.secondary : .default).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 1)
                    owner.map(initial) ?? Text(" ")
                }
                if let detail {
                    Text("\(indent)  \(detail)").lineLimit(1).truncationMode(.tail)
                }
            })
        }

        /// Done, in progress, blocked or pending, as a mark that keeps its meaning without its color.
        private var mark: Text {
            let color = switch task.status {
            case "done": theme.finished
            case "blocked": theme.error
            default: theme.secondary
            }
            return Text(Self.mark(task.status)).bold().foregroundStyle(color)
        }

        /// A task's status as its mark: `✓` done, `◐` in progress, `!` blocked and `○` pending.
        static func mark(_ status: String) -> String {
            switch status {
            case "done": "✓"
            case "in_progress": "◐"
            case "blocked": "!"
            default: "○"
            }
        }

        private var detail: Text? {
            var parts: [Text] = []
            if isParent, let children = task.children {
                let progress = children.progress
                parts.append(Text("\(isExpanded ? "" : "▸ ")\(progress.done)/\(progress.total)").foregroundStyle(theme.secondary))
            }
            if let timing {
                let time = "◷ " + timing.elapsedText + (timing.checkInText.map { " / " + $0 } ?? "")
                parts.append(Text(time).italic().foregroundStyle(theme.secondary))
            }
            if let diff { parts.append(diff.text(theme)) }
            switch artifact {
            case .some(.some(let title)):
                parts.append(Text("▤ \(Text(title).underline())").foregroundStyle(theme.link))
            case .some(.none): parts.append(Text("▤ Artifact unavailable").foregroundStyle(theme.secondary))
            case .none: break
            }
            guard var line = parts.first else { return nil }
            for part in parts.dropFirst() { line = Text("\(line)  \(part)") }
            return line
        }

        /// A detail's person: their initial alone, bold, in their color at 4.5:1, or in ink for you.
        private func initial(_ owner: ChannelTask.Owner) -> Text {
            switch owner {
            case .you: return Text("Y").bold()
            case .agent(let agent) where agent.deleted == true: return Text("×").foregroundStyle(theme.secondary)
            case .agent(let agent):
                let color = theme.text(agent.avatar?.color ?? Tile.channelFill, on: hasCursor ? theme.selection : theme.panel)
                return Text(Tile.initial(of: agent.name)).bold().foregroundStyle(color)
            }
        }
    }

    /// A shared artifact: `▤` and its title, underlined, then its kind, who shared it and when.
    struct ArtifactRow: View, Equatable {
        let artifact: ChannelArtifact
        let detail: String
        let hasCursor: Bool
        let menu: ActionMenu?
        let accent: Color
        let theme: Theme

        var body: some View {
            Margins(hasCursor: hasCursor, accent: accent, theme: theme, content: VStack(alignment: .leading, spacing: 0) {
                Text("\(Text("▤").foregroundStyle(theme.link)) \(Text(artifact.title).underline())").lineLimit(1)
                    .truncationMode(.tail)
                Text("  " + detail).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
            })
            .popover(isPresented: menu != nil, arrowEdge: .bottom) { menu.padding(.leading, 4) }
        }

        /// Who shared it, as the Mac names them: "You", or the agent.
        static func sharer(_ share: ChannelArtifact.Share?, agents: [ChannelAgent]) -> String? {
            switch share?.actor?.type {
            case "user": "You"
            case "agent": share?.actor?.agentId.map { ChannelAgent(id: $0, in: agents).name }
            default: nil
            }
        }

        /// Its kind, who shared it in the latest share the channel has loaded, and how long ago, as the Mac says them.
        static func detail(_ artifact: ChannelArtifact, share: ChannelArtifact.Share?, agents: [ChannelAgent], now: Date,
                           locale: Locale) -> String {
            var parts = [ArtifactContentKind(artifact).label(for: artifact)] + [sharer(share, agents: agents)].compactMap(\.self)
            if let shared = (share?.sharedAt ?? artifact.sharedAt).flatMap({ try? Date($0, strategy: .iso8601) }) {
                let formatter = RelativeDateTimeFormatter()
                formatter.dateTimeStyle = .named
                formatter.unitsStyle = .short
                formatter.locale = locale
                // Anything newer than a minute reads "now" rather than a count of seconds.
                parts.append(formatter.localizedString(for: now.timeIntervalSince(shared) < 60 ? now : shared, relativeTo: now))
            }
            return parts.joined(separator: " · ")
        }
    }

    /// A routine: `◷` and its title, then its schedule in words, then its cron line. A schedule with no words is its
    /// cron line alone.
    struct RoutineRow: View, Equatable {
        let routine: ChannelRoutine
        let schedule: String
        let hasCursor: Bool
        let menu: ActionMenu?
        let accent: Color
        let theme: Theme

        var body: some View {
            let title = routine.title.trimmingCharacters(in: .whitespacesAndNewlines)
            Margins(hasCursor: hasCursor, accent: accent, theme: theme, content: VStack(alignment: .leading, spacing: 0) {
                Text("\(Text("◷").foregroundStyle(theme.secondary)) \(Text(title))").lineLimit(1).truncationMode(.tail)
                if schedule != routine.schedule {
                    Text("  " + schedule).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
                }
                Text("  " + routine.schedule).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
            })
            .popover(isPresented: menu != nil, arrowEdge: .bottom) { menu.padding(.leading, 4) }
        }
    }

    /// A section with nothing in it, in the web's words.
    struct EmptyRow: View, Equatable {
        let section: Section
        let theme: Theme

        var body: some View {
            Text(section.empty).foregroundStyle(theme.secondary).padding(.horizontal, 2)
        }
    }
}
