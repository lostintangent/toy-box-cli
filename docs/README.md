# toy

`toy` is Toy Box in your terminal. It's a full-screen client for Toy Box channels that stands beside the web, Mac and iPhone apps as an equal, and it aims to be the best-made terminal app there is: as calm and dense as the best agent TUIs, faster than any of them to open and to answer, and quietly alive with the same presence, attention and motion the other clients have. It's one signed binary for macOS 27, from this repository's releases.

It's also the first app on Starling, the terminal UI framework this repository builds beside it, named for a bird beside Thrush that moves in murmurations, many as one. Starling imports nothing from Toy Box, so it can leave for a repository of its own when it's ready, the way Thrush serves Mutation. [The design](design.md) shows how `toy` looks and moves, and [Measuring toy](../Benchmarks/README.md) how we know it's fast.

## What it's for

`toy` is the channels core of the Toy Box iPhone app, in a terminal, and nothing more:

- **Connect** to a Toy Box server over loopback or the tailnet, and to the peers it lists.
- **The channel list**, across servers, with who's working, what's unread and what needs you.
- **The transcript**, the whole history of a channel, live, with its requests, quick replies, reactions, attachments and shared artifacts.
- **The composer**, which posts messages with @mentions and images, says who a message will wake, and answers a request in one key.
- **Presence**: who's working right now, and on what.
- **The overview**: a channel's purpose, team, tasks, artifacts and routines, and creating and editing channels.

Live agent sessions, screens, terminals, sessions, automations, apps, files, provider setup and push stay in the other clients.

## The bar

People who live in a terminal already use Claude Code, Codex, opencode, lazygit and Yazi. `toy` matches what each does best and goes past them where a client of one product can.

| Area | The bar | Where `toy` goes further |
| --- | --- | --- |
| Speed | Claude Code's 16 ms frame and diffed cell renderer | A first frame in tens of milliseconds, keys to frame in under 8 ms, and no CPU at all at rest |
| Layout | A fullscreen transcript with a pinned composer | Three panes that adapt from 58 to 200 columns, becoming drawers rather than truncating |
| Look | opencode's calm and Codex's contrast discipline | The Toy Box apps' identity drawn in cells: avatars, attention marks, the request's wash, and themes that follow light and dark as the terminal switches |
| Motion | Spinners and an occasional fade | A shimmer on working agents, springs on scrolling and drawers, and arrivals that fade in, all optional and free at rest |
| Navigation | opencode's palette and leader keys | One palette for every channel on every server and every action, with hints for the keys that matter where you are |
| Images | Yazi's ladder of image protocols | Attachments and artifacts at full fidelity where the terminal can draw them, and half-block thumbnails everywhere else |
| The terminal | Notifications in Claude Code and Codex | A tab title that counts what needs you, progress while agents work, notifications only when you're away, and artifacts that open beside `toy` in Mutation |
| Parity | — | The same rules and the same words as the web, Mac and iPhone apps, from the same Swift code |

## Workflows

These define what's correct for `toy`.

1. **See what needs you.** Open `toy` and land on the channel that needs you most, with every server's waiting, finished and unread channels in the list and the totals in the status bar.
2. **Catch up.** Open a busy channel at its New line. Read the runs, requests and shared artifacts, page back through a long history, and find a message.
3. **Answer a request.** Press a number for one of the lead's quick replies, or write your own, and watch the lead start working.
4. **Talk to the team.** Write with @mentions, see who the message will wake, attach a screenshot, and send it. A message sent while the server is away delivers when it's back.
5. **Follow the work.** Open the overview to see the purpose, who's working on what, the tasks with their diffs, the artifacts and the routines, and read an artifact.
6. **Shape a channel.** Create a channel, edit its purpose or its lead's model, add an agent, and pin or archive it.
7. **Anywhere.** Do all of it at 58 columns, over SSH into a Mac across the tailnet, in tmux, in a split beside an editor, and in Mutation, with servers on the Mac or across the tailnet on Linux.

## Version one

Version one is everything the workflows need, and nothing they don't.

### Connecting

- `toy` reopens the last server, and `toy <address>` connects to another, where an address without a scheme is HTTPS. A server is checked once before it's saved, and the peers it lists open beside it, as the Apple apps open them.
- With no server saved, `toy` tries Toy Box on this Mac at `localhost:3000`, then at `localhost:3100`, where a development build runs, and saves the first that answers as Toy Box. Otherwise it says how to connect with `toy <address>`, so the first run asks nothing.
- Toy Box has no app-level sign-in. A server trusts loopback and its owner's tailnet, and so does `toy`.
- Connection is a fact in the status bar (connecting, live, or failed and retrying), never a screen that replaces the channel. Stale state looks stale, and a quick reconnect shows nothing.

### The channel list

- Channels by server: pinned ones first, then the rest by their latest activity, then a collapsed Archived, with no Pinned or Recent headings. A row shows the channel's tile, its initial on its color, then its name, a pin before its time when it's pinned, its time, its purpose or folder, who's working as a small stack of avatars with `+N` past a few, and its attention: an amber `?` when it's waiting for you, a green `✓` when its tasks finished since you read it, and a blue `•` when it's unread.
- Attention follows the Apple apps' rules exactly, including that the channel you're in shows only waiting.
- `/` filters. Alt+↑ and Alt+↓ move between channels, and Alt+N goes to the next one that needs you.
- There's no top bar. The status bar names the open channel and totals what needs you across every server, and who's working shows above the composer.

### The transcript

- The rows the Apple apps build: an agent's run with its avatar, its sender, who it's to, and the time; your own messages on the right, on a neutral wash; grouped system lines; Today and New dividers; a request on an amber wash, headed Needs your reply, with its quick replies numbered; reactions as small chips; attachments; and shared artifacts as links that open in the reader.
- Messages render their Markdown: emphasis, code, lists, tables, quotes and links, with code highlighted.
- The transcript follows the latest message and holds your place when you scroll away, with a pill that counts what arrived below. History pages back a hundred messages at a time as you scroll.
- Esc leaves the composer to browse, and so does ↑ from an empty composer, on the newest message: j and k move by message, ↓ past the newest returns to the composer, and Enter offers Reply, Copy, Bookmark and Open for the one you're on. ⌃F finds, and F2 switches between All and Yours.
- Whenever you're not typing, and from an empty composer, ← and →, or h and l outside it, move between the channel list, the transcript and the overview, sliding a drawer in or out where a pane is one. ⌃B and ⌃O only show and hide their panes, and a click on a pane's toggle does the same.
- Only reading a channel or sending to it marks it read.

### The composer

- A rounded field under the transcript, with a tray for the newest artifact, the tasks' progress and the preview. On its bottom edge, who the message goes to, as the web words it: To Lead, or To Ada and Iris, or `! No one will be notified` when its mentions match nobody. A mention of a name nobody has offers to create that agent from the mention menu.
- Enter sends and Shift+Enter adds a line, or Alt+Enter where the terminal can't tell them apart. @ completes an agent's name with their status beside it.
- With an empty composer, 1 to 4 answer the open request with that quick reply.
- Images attach by dropping a file on the terminal, which types its path, with `/attach <path>`, or with ⌃V from the Mac's clipboard when `toy` runs on that Mac. They upload as their original bytes.
- ⌃G edits the draft in `$EDITOR`. Pasted text has its control characters removed.
- A draft saves as you type and outlives quitting. Every send goes through the Apple apps' outbox, so a message shows Sending, then sent, or Not Sent with a retry, and a retry never posts twice.

### Presence

- Above the composer: a spinner per working agent, then who's working under a soft shimmer, as the iPhone app says it: `Ada is working`, `Ada and Iris are working` or `Ada and 2 others are working`. When one agent is working and wrote a status, it follows in its own words: `Ada is working · Wiring the waitlist form`.
- A status reads as the other apps word it: Working, Waiting for…, Idle, or an error in red with a `!`.
- Presence comes from the server's stream, never a timer, and it shows as unavailable while `toy` is disconnected, without blinking through a quick reconnect.

### The overview

- The channel's purpose, folder and preview link; the team, with each agent's avatar, name, status and how long it's waited; the tasks, with how many are done, the tree with its status marks, each task's diff, its owner's avatar and its artifact; the artifacts, with their kind, who shared them and when; and the routines, with their schedule in words and the cron line, as the Apple apps show them.
- It docks beside the transcript when there's room, or slides over it as a drawer with ⌃O. Every row does something: open an artifact, write to an agent, run a routine.
- The team, tasks, artifacts and routines collapse to their headings and counts with a click on the heading or Enter on it, as the web and the Mac collapse them. What's collapsed holds while `toy` runs, and every launch starts with them open.

### The reader

- A Markdown artifact opens in `toy` at a reading width. An image artifact draws as images do below.
- SVG and HTML artifacts open in the browser through a link, which Mutation opens in a web tab beside `toy`.
- Esc returns to the same place in the transcript.

### The palette and keys

- ⌃K opens one search across every channel on every server, every action, artifact, agent and task, with recent ones first. Every action is there with its key, so no key needs memorizing.
- `?` shows the keys that matter where you are.
- The mouse works everywhere: click rows, chips and links, scroll with the wheel, and drag a pane's edge. Shift and drag selects text as the terminal does.

| Key | Does |
| --- | --- |
| Enter, Shift+Enter | Send, new line |
| 1 to 4 | Answer the open request, from an empty composer |
| ⌃K | The palette |
| ←, → | Move between the channel list, the transcript and the overview, from an empty composer or when you're not typing |
| ⌃B, ⌃O | Show or hide the channel list, the overview |
| Alt+↑, Alt+↓, Alt+N | Previous channel, next channel, next channel that needs you |
| ⌃J, ⌃R | Jump to the latest message, jump to the open request |
| ⌃F, F2 | Find, switch between All and Yours |
| ⌃G | Edit the draft in `$EDITOR` |
| Esc | Close what's on top, or browse the transcript |
| ⌃C, ⌃Z | Quit with the draft saved, suspend to the shell |

### Managing channels

- New Channel (⌃N) asks for a name, a purpose and the lead's model. A channel's name, purpose and model edit in place, and it can be pinned, archived or deleted.
- Agents can be added, edited and removed, routines run or deleted, and artifacts unshared.
- These follow the Apple apps' rules: each change is sent once, keeps what you entered if it fails, and a change to the channel itself shows at once and goes back if it fails. Deleting asks first.

### Images

- Attachments and image artifacts draw at full fidelity with the kitty graphics protocol's Unicode placeholders wherever the terminal says it draws them, or is Ghostty or kitty: today Ghostty, kitty, iTerm2 3.7.10 and later, and Mutation once Thrush draws them. Elsewhere iTerm2's inline images carry them, in older iTerm2, WezTerm and VS Code.
- Everywhere else, including Terminal.app and a bare SSH session, they're half-block thumbnails, and `o` opens the original.
- A click on a picture opens it large over the transcript, as big as the terminal allows, and Esc closes it.
- Inside tmux, images draw when tmux's own terminal is Ghostty or kitty and tmux has `set -g allow-passthrough all`, which `toy` reads from tmux rather than probing through it.
- `toy` keeps the images it has sent within a budget, deleting the ones no cell shows and sending them again when they return, so a terminal's own limit never leaves an empty picture.
- Avatars are real wherever placeholders are: a channel's image, or its mark on its color, and an agent's mark on its fill, drawn with CoreGraphics two cells wide and one tall and placed with the kitty protocol's Unicode placeholders, so they scroll, clip and redraw like text. Everywhere else an avatar is a two-cell tile of its color with its initial.
- Both protocols take the original bytes, and half-blocks decode them with ImageIO.

### Living in the terminal

- `toy` runs full screen and puts the terminal back exactly as it found it however it exits, crashes included.
- It asks the terminal what it can do once at launch and uses the best of it: synchronized output for every frame, truecolor, the kitty keyboard protocol, the mouse, bracketed paste, focus, OSC 8 links, OSC 52 copying, images, light and dark as the terminal switches, and resizes reported in band. Without any of them it still works, and works the same.
- The tab's title reads `? 2 · Launch site`, and the terminal shows progress while agents work in the open channel. A new request or finished tasks notify only while the terminal isn't focused. Anything an agent wrote is cleaned before it reaches a title or notification.
- `NO_COLOR`, `--no-color` and `--reduce-motion` are honored, and motion stops while the terminal isn't focused.

### Installing and updating

- `toy` is one arm64 binary for macOS 27 and nothing older, which runs only on Apple silicon. It ships ad hoc signed, which Homebrew, the install script and `toy update` need nothing more than, and the release signs it with a Developer ID and notarizes it once the repository has the Mac app's signing secrets.
- Each release is on GitHub. A Homebrew tap and an install script fetch it, and `toy update` updates it, leaving Homebrew's copies to Homebrew. Check for Updates… in the palette does the same from inside `toy`, then offers to restart into the new version on the same channel, with the draft kept. `toy` never checks unless asked.
- Shell completions for zsh, bash and fish.
- `toy --once` prints the channel list with its totals and exits, saving nothing and sending nothing, so a script or a benchmark can check a server.

## Later

- **Scripting.** `toy send`, `toy wait` and `--json`, so scripts and agents can use channels too.
- **An inline mode** that keeps a chat in the terminal's own scrollback, for a quick word without the full screen.
- **Starling on its own,** in a repository of its own once its API settles or a second app wants it.
- **Linux and WSL2,** as static binaries, once someone needs `toy` on a Linux box. It needs toy-box-apple's core to build on Linux, with a few gates, a seam for SSE's bytes and drafts that hold images as bytes, and a small Swift decoder for PNG and JPEG.

These are out of scope: everything outside channels listed above, native Windows, plugins and a config language.

## How it's built

**Swift, at its newest.** `toy` is one Swift package in Swift 6.4 with the Swift 6 language mode, and it requires macOS 27 and checks for no earlier version. It uses the language and the platform as they are today: Observation for state, structured concurrency with the app's code isolated to the main actor by default, value-first models, and Swift Testing.

**Three parts.** The package holds Starling, the framework; Toy, the app; and Main, the `toy` executable. Toy takes ToyBoxKit and ToyBoxClient from toy-box-apple's main branch through their library products, as any client would, and Starling imports nothing from Toy Box, which `scripts/build.sh` checks.

**One core with the Apple apps.** Every channel rule `toy` follows already lives in toy-box-apple's shared modules. ToyBoxKit has the reducer, attention, mentions, the audience and the transcript's rows. ToyBoxClient has the stores, `@MainActor @Observable`: the servers, each server's catalog, each channel and the outbox, with resuming, grace, backoff and idempotent sends. `toy` draws what they hold and sends through them, so it behaves as the Mac and iPhone apps do from its first commit. toy-box-apple publishes them as library products, and nothing else in it changes. `toy` follows its main branch as any client would, so a rename there is ours to follow. `toy` keeps its drafts, outbox and saved servers apart from the Mac app's: its binary embeds an Info.plist whose `ToyBoxDataFolder` names its own folder in Application Support, and its servers save to a defaults suite of their own.

**The nouns.** Every type is a noun from this spec or [the design](design.md), or a mechanism a reader already knows, and each concept has one word across the screen, the docs and the code. The folders tell the story in that order:

```text
Sources/
  Main/              The toy executable: its arguments, then the app
  Toy/               The app, in folders named for this spec's nouns
    ToyApp.swift       The servers, the open channel and what has focus, as Starling's App
    Shell/             The frame around a channel: which panes dock or become drawers, and the status bar
    ChannelList/       Channels by server and group, with attention and who's working
    Transcript/        Rows, requests, reactions, attachments, find and paging
    Composer/          The draft, mentions, the audience, attachments and sending
    Presence/          Who's working, and on what
    Overview/          Purpose, team, tasks, artifacts and routines
    Reader/            Artifacts read in toy
    Viewer/            A message's pictures, large over everything
    Palette/           One search across everything, and the keys that matter here
    Management/        Creating and editing channels and agents
    Tab/               The terminal's tab: its title, progress and notifications
    Install/           toy update and the shell completions
    Design/            The theme, glyphs and avatars
  Starling/          The terminal UI framework, which imports nothing from Toy Box
    App.swift          The app and its frame loop: events in, one frame out, the terminal given back on exit
    Terminal/          The device: raw mode, signals, the capability probe and writing bytes
    Input/             Bytes in: keys, the mouse, paste, focus and resizes
    Text/              Widths, wrapping, styled text, Markdown and fuzzy matching
    Rendering/         The buffer of cells, styles and colors, and the renderer that diffs it into bytes
    Images/            kitty and iTerm2 images, and half-block thumbnails
    Layout/            Everything that only arranges: stacks, frames, padding, overlays, drawers and popovers
    Views/             View, the node tree, the environment, focus, and the views that show something
    Motion/            The frame clock, timelines, springs, fades, shimmer and spinners
  StarlingTesting/   A test terminal, a test host, a pseudo-terminal, scripted input and a test clock
Tests/
  StarlingTests/     The framework's logic
  ToyTests/          The app's logic and its snapshots
  Workflows/         This spec's workflows, driven through a terminal against a demo server
Benchmarks/
  Starling/          StarlingBench: widths, wrapping, layout, diffing and writing
  Toy/               ToyBench: launch, event to frame, keys to frame, scrolling, idle and memory
```

**One frame loop.** An event from the server lands in a store, which changes what the app's views read, and only those views draw again. Starling lays them out in whole cells, draws them into a buffer, diffs it with the last frame, and writes only the cells that changed, scrolling a moved band rather than repainting it, in one write inside synchronized output, at most as often as the display can show. A key travels the other way: Starling decodes it, focus routes it to a view, and a send goes through the outbox. Nothing draws while nothing changes, and the frame clock runs only while something moves.

**Starling.** It's a small framework with SwiftUI's vocabulary where that fits (stacks, text, modifiers and Observation) and none of SwiftUI's machinery. It keeps everything platform-specific in two folders, raw mode and signals in `Terminal` and decoding in `Images`, so Linux later is an addition rather than a rewrite. It keeps its own table of character widths, built to the rules Thrush uses: Unicode 11 widths, with the wide emoji in U+1F000 to U+1FFFF. Its test terminal reads back everything the renderer writes, so a test can render any view at any size and compare its cells.

## How we know it's right

- **We use it.** The team and the user use `toy` for every channel for two weeks before 1.0, in Ghostty, Terminal.app, iTerm2, Mutation and tmux, and over SSH across the tailnet, and every annoyance becomes a task.
- **The workflows pass.** Each workflow runs end to end in a few tests that drive `toy` through a terminal against toy-box-apple's demo server, never a real server, and in a dogfooding pass before each release.
- **It's fast.** ToyBench and StarlingBench run on release builds from the first milestone, on the reference Mac (an M1 Max), and [Measuring toy](../Benchmarks/README.md) keeps today's numbers. CI runs them on hosted runners to compare a change with main. A change that misses a bar, or slows one, needs the user's approval.
  - The first frame draws within 30 ms of launch, and the channel list is live within 150 ms over loopback.
  - A key changes the screen within 2 ms, and within 8 ms for the slowest one in a hundred.
  - A server event draws within 16 ms of its last byte.
  - Building and diffing a full 200 by 60 frame takes under 4 ms, and scrolling a channel of 5,000 messages holds 60 frames a second without dropping one.
  - With nothing moving, `toy` draws no frames and does no work beyond reading the server's keepalives. A shimmer costs under 1% of a core and under 2 KB a frame.
  - Three servers with 200 channels and a 5,000-message channel open take under 60 MB.
  - After a day of use, three servers and 24 visits to channels, `toy` sits idle in under 40 MB, and leaving a channel frees what it held.
  - The binary is under 15 MB.
- **It's polished.** Every surface is signed off against [the design](design.md) at 200, 140, 96 and 58 columns, in dark and light, with reduced motion, from snapshots of its cells and recordings of it running. A frame that tears, flickers, jumps or lags a key is a bug.
- **It's minimal.** Each type is a noun from this spec or the design, each concept has one word, each piece of state lives in one place, the folders follow the nouns, and each test proves something no other check does.
- **It shares, not copies.** `toy` uses only toy-box-apple's library products, and Starling only the standard library.

## Milestones

1. **It draws.** toy-box-apple publishes its core as library products. Starling draws: the terminal, capabilities, input, the canvas and its renderer, widths and the test terminal, with their benchmarks. `toy` connects and shows a live channel list. CI builds, tests and benchmarks every push, and a tag publishes a signed binary.
2. **Read.** The channel list and the transcript in full: history, Markdown, runs, requests, reactions, images and real avatars, find, All and Yours, and every width.
3. **Write.** The composer with drafts, mentions, the audience, quick replies, attachments and the outbox, and marking channels read.
4. **Overview.** The overview, the reader, the palette, and managing channels and agents.
5. **1.0.** Motion, themes, notifications, the title and progress, every bar held in CI, the two weeks of use, and the install script, Homebrew and `toy update`.

## Decisions for the user

- **Notarizing.** A binary downloaded from the Releases page in a browser needs a Developer ID signature and notarization to open without a warning. That takes the Mac app's three signing secrets in this repository, whenever the user wants it.
- **Homebrew.** The formula needs a tap, such as `lostintangent/homebrew-tap`.
