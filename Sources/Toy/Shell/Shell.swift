import Starling
import ToyBoxClient
import ToyBoxKit

/// The frame around a channel: the channel list and the overview each docked beside the transcript or sliding over it
/// as a drawer, and the status bar under them, with the viewer over everything above the status bar, and the palette
/// and the keys over it all when they're open. There's no bar above, so the frame's first row is the panes' margin.
/// ← and → move the keyboard between the panes, and ⌃B and ⌃O only show and hide the list and the overview, as the
/// status bar's toggles do.
struct Shell: View {
    let app: ToyApp

    @Environment(\.size) private var size
    @Environment(\.theme) private var theme
    @Environment(\.runInTerminal) private var runInTerminal
    @Environment(\.quitKeepingScreen) private var quitKeepingScreen
    @Environment(\.capabilities) private var capabilities

    var body: some View {
        let panes = Panes(columns: size.columns, widths: app.widths)
        let list = app.channelList
        let overview = app.overview
        let store = app.transcript?.store
        let showsOverview = store != nil && !overview.isHiddenWhenDocked
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if panes.isChannelListDocked && !list.isHiddenWhenDocked {
                    ChannelList(app: app, width: panes.channelList, isDrawer: false)
                        .overlay(alignment: .trailing) { PaneEdge(app: app, pane: .channelList, width: panes.channelList) }
                }
                transcript(columns: panes.transcript(columns: size.columns, showsChannelList: !list.isHiddenWhenDocked,
                                                     showsOverview: showsOverview))
                if panes.isOverviewDocked && showsOverview, let store {
                    Overview(app: app, store: store, width: panes.overview)
                        .overlay(alignment: .leading) { PaneEdge(app: app, pane: .overview, width: panes.overview) }
                }
            }
            .drawer(isPresented: Binding(get: { !panes.isChannelListDocked && app.drawer == .channelList },
                                         set: { if !$0 { app.closeDrawer() } }),
                    edge: .leading, width: panes.channelList) {
                ChannelList(app: app, width: panes.channelList, isDrawer: true)
            }
            .drawer(isPresented: Binding(get: { !panes.isOverviewDocked && app.drawer == .overview && store != nil },
                                         set: { if !$0 { overview.leave(app: app) } }),
                    edge: .trailing, width: panes.overview) {
                if let store { Overview(app: app, store: store, width: panes.overview) }
            }
            // The viewer floats over everything above the status bar, which dims under it, and the status bar stays
            // bright with the viewer's keys. A click outside it closes it, and lands in the composer's field too.
            .dimmed(app.viewer.shown != nil, onTap: { app.viewer.close(app: app) })
            .overlay {
                if let shown = app.viewer.shown { floating { Viewer(app: app, shown: shown) } }
            }
        }
        // The status bar runs along the bottom, and what floats over the frame, as a request beside the list, keeps
        // above it.
        .safeAreaInset(edge: .bottom) { StatusBar(app: app) }
        // A pane with the keyboard that stops docking as the terminal narrows comes along as a drawer, so the keyboard
        // never stays with a pane you can't see.
        .onChange(of: [panes.isChannelListDocked, panes.isOverviewDocked]) {
            app.undock(list: panes.isChannelListDocked, overview: panes.isOverviewDocked)
        }
        // Once the composer has the keyboard, however it got it, nothing is browsed.
        .onChange(of: app.focus.current) {
            if app.focus.current == .composer { app.transcript?.stopBrowsing() }
            // The reactors are a glance at what's on screen, so moving the keyboard elsewhere closes them.
            app.transcript?.showReactors(nil)
        }
        // Restart ends the run once its frame says so, keeping the screen, and `run` starts the new version in this
        // one's place, which takes the screen over where it stands.
        .onChange(of: app.update.state == .restarting) { if app.update.state == .restarting { quitKeepingScreen() } }
        // The tab's title and progress, and the notifications, which take no cells of their own.
        .background { Tab(app: app) }
        // The palette, the keys and the panels that manage a channel float over everything, which dims under them. A
        // click outside closes the palette or the keys, and lands in the composer's field too. A form keeps what's
        // typed, so a click outside it does nothing.
        .dimmed(app.palette.isOpen || app.palette.showsKeys || app.management.flow != nil, onTap: closesPanel)
        .overlay(alignment: .top) {
            if app.palette.isOpen {
                floating(alignment: .top) { Palette(app: app) }
            } else if app.palette.showsKeys {
                floating { Keys(app: app) }
            } else if let flow = app.management.flow {
                floating { Management(app: app, flow: flow) }
            }
        }
        .onKeyPress { key in
            switch key {
            case Key("b", .control): list.showOrHide(isDocked: panes.isChannelListDocked, app: app)
            case Key("o", .control): overview.showOrHide(isDocked: panes.isOverviewDocked, app: app)
            case Key(.left), Key("h"): return app.moveAcrossPanes(by: -1, panes: panes) ? .handled : .ignored
            case Key(.right), Key("l"): return app.moveAcrossPanes(by: 1, panes: panes) ? .handled : .ignored
            case Key("k", .control): app.palette.toggle(app: app)
            case Key("n", .control): app.management.newChannel(app: app)
            case Key("?"): app.palette.showKeys(app: app)
            case Key(.pageUp): app.transcript?.scroll(byPages: -1)
            case Key(.pageDown): app.transcript?.scroll(byPages: 1)
            case Key("j", .control): app.transcript?.scrollToEnd()
            case Key(.function(2)): app.transcript?.switchFilter()
            case Key("f", .control): app.startFinding()
            case Key("r", .control): app.browseRequest()
            case Key(.up, .alt): app.channelList.openAdjacent(.previous, app: app)
            case Key(.down, .alt): app.channelList.openAdjacent(.next, app: app)
            case Key("n", .alt): app.channelList.openNextNeedingYou(app: app)
            case Key("c", .control), Key("z", .control):
                // Typing writes a draft at most once a second, so what was just typed is written before the frame loop
                // quits or suspends, which it does with the keys toy leaves alone.
                ComposerDraft.finishSaving()
                return .ignored
            default: return .ignored
            }
            return .handled
        }
        // What the pointer is over lights a step past the surface under it, as the Mac's rows and controls do.
        .hoverHighlight(theme.hover)
        // A field's selected words keep their ink on the selection's fill, as the row you're on does.
        .textSelectionColor(theme.selection)
        // Menus are raised panels in the rule, whose row you're on takes the selection's fill, and whose destructive
        // actions are red.
        .menuColors(fill: theme.raise, selection: theme.selection, rule: theme.rule, destructive: theme.error)
    }

    /// What a click on the frame under a panel does: it closes the palette or the keys, and does nothing under a form,
    /// which keeps what's typed.
    private var closesPanel: (@MainActor () -> Void)? {
        guard app.management.flow == nil else { return nil }
        return { [app] in app.palette.close(app: app) }
    }

    /// A panel over the dimmed frame, where a click outside it goes through to the dim.
    private func floating(alignment: Alignment = .center, @ViewBuilder _ panel: () -> some View) -> some View {
        ZStack(alignment: alignment) {
            Spacer().frame(maxWidth: .infinity, maxHeight: .infinity)
            panel()
        }
    }

    /// The open channel's transcript, `columns` wide, which browsing gives the keyboard, with presence under it. Each
    /// keeps two columns of margin at each side, or one where the transcript is narrower than 70.
    private func transcript(columns: Int) -> some View {
        let accent = theme.accent(app.openCatalog?.accentColor)
        // With 16 colors or none, pictures are files, so there are none to view.
        let view = capabilities.colorDepth > .ansi ? { (message: ChannelMessage, index: Int) in
            if let transcript = app.transcript { app.viewer.open(message, at: index, in: transcript, app: app) }
        } : nil
        return VStack(spacing: 0) {
            if let transcript = app.transcript, app.reader.session.isPresented {
                // The reader takes the transcript's place until Esc puts it back as it was.
                Reader(app: app, store: transcript.store, columns: columns)
            } else if let transcript = app.transcript {
                let reply = { (agent: ChannelAgent) in
                    transcript.stopBrowsing()
                    app.composer?.reply(to: agent)
                    app.focus.current = .composer
                }
                // The frame's first row is a margin, as the panes' is. Each channel's transcript is a view of its own,
                // so nothing it kept of the last channel, such as its size or its rows' heights, carries over.
                ChannelTranscript(model: transcript, accent: accent, reply: reply, view: view,
                                  answer: { choice in
                                      // A choice that joins your reply gives the composer the keyboard, so Enter sends it.
                                      guard app.composer?.choose(choice) == true else { return }
                                      transcript.stopBrowsing()
                                      app.focus.current = .composer
                                  },
                                  read: { app.reader.open($0, in: transcript.store, app: app) }).id(app.openChannel)
                    .padding(.top, 1)
                    .focused(app.focus, equals: .transcript)
                    .onKeyPress { key in
                        // Esc closes a chip's reactors before it does anything else.
                        if key == .escape, transcript.reactors != nil {
                            transcript.showReactors(nil)
                            return .handled
                        }
                        if transcript.press(key, reply: reply, view: view) == .handled { return .handled }
                        guard key == Key(.escape) || key == Key(.down) else { return .ignored }
                        // Esc goes back to writing, and so does ↓ past the newest message.
                        transcript.stopBrowsing()
                        app.focus.current = .composer
                        return .handled
                    }
                if transcript.find.isPresented {
                    FindField(model: transcript, focus: app.focus, isCompact: Panes.isCompact(columns: columns),
                              close: { app.stopFinding() })
                } else {
                    HStack(spacing: 0) {
                        Presence(store: transcript.store, isCompact: Panes.isCompact(columns: columns),
                                 showsWorking: Bindable(transcript).showsWorking)
                        ChannelTranscript.LatestPill(model: transcript).layoutPriority(2)
                    }
                    .padding(.horizontal, Panes.margin(columns: columns))
                }
                if let composer = app.composer {
                    Composer(model: composer, focus: app.focus, accent: accent,
                             columns: columns - 2 * Panes.margin(columns: columns), locale: app.calendar.locale ?? .current,
                             openArtifact: { app.reader.open($0, in: transcript.store, app: app) },
                             showTasks: {
                                 app.overview.show(.heading(.tasks),
                                                   isDocked: Panes(columns: size.columns).isOverviewDocked, app: app)
                             },
                             revealRequest: { app.browseRequest() }) { key in
                        switch key {
                        case .escape where transcript.reactors != nil:
                            // Esc closes a chip's reactors before it does anything else.
                            transcript.showReactors(nil)
                        case _ where key == .escape || key == .up && !composer.draft.hasContent:
                            // Esc leaves the composer to browse, on the newest message, and so does ↑ from an empty
                            // one, which has no line above to move to.
                            app.focus.current = .transcript
                            transcript.browse()
                        case Key("g", .control):
                            Task { await composer.edit(running: runInTerminal) }
                        case .left where !composer.draft.hasContent, .right where !composer.draft.hasContent:
                            // An empty draft has no caret to move, so ← and → go to the list and the overview.
                            let panes = Panes(columns: size.columns, widths: app.widths)
                            return app.moveAcrossPanes(by: key == .left ? -1 : 1, panes: panes) ? .handled : .ignored
                        default: return .ignored
                        }
                        return .handled
                    }
                    .padding(.horizontal, Panes.margin(columns: columns))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A docked pane's inner edge, the rule you drag to resize it. Under the pointer and while you drag it takes the
/// server's accent, with the resize pointer where the terminal shows one, and the pane follows the pointer on every
/// frame. Letting go keeps the width it's left at.
private struct PaneEdge: View {
    let app: ToyApp
    let pane: ToyApp.Pane
    /// The pane's width as it's laid out now.
    let width: Int

    @Environment(\.theme) private var theme

    var body: some View {
        let isDragged = app.resizing?.pane == pane
        let accent = theme.accent(app.openCatalog?.accentColor)
        Canvas { region in
            for row in 0..<region.size.rows { _ = region.draw("│", at: Point(column: 0, row: row)) }
        }
        // It takes the accent under the pointer as it does while dragged, so it reads as a handle.
        .foregroundStyle(isDragged ? accent : theme.rule, hovered: accent)
        .frame(width: 1)
        .background(theme.panel)
        // The terminals that can show the resize pointer show it over the edge.
        .pointerStyle(.columnResize)
        .gesture(DragGesture()
            .onChanged { app.resize(pane, from: width, by: $0.translation.columns) }
            .onEnded { _ in app.endResizing(at: width) })
    }
}
