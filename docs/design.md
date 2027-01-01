# toy's design

**`toy` is the channel, drawn in your terminal's own colors.** One transcript fills the screen, with the composer pinned under it and a status bar at the foot, and no bar above it. The channel list and the overview dock beside the transcript when there's room and slide over it as drawers when there isn't. The code and its tests say what `toy` does, and this document says how it looks and moves.

![toy at 140 columns, in Ghostty's default dark theme and in Terminal.app's light one. Ghostty draws real avatars and Terminal.app their tiles. The channel list is docked on the left with the open channel selected. The transcript shows Ada's run with a code block, a New divider in blue, Pixel's message with a picture of two hero directions and two reactions, a shared artifact, and Lead's request on an amber wash with three numbered quick replies. Under it, the presence row with Ada's and Iris's avatars stacked, and the composer, whose top edge carries the newest artifact and the preview on the left and the tasks in its far corner, and whose bottom edge says "To Lead" and "? Input needed". The status bar names Launch site after its green dot and ends with "? Inbox" in amber.](window.png)

Every picture here is drawn by [the living mock](prototype.html). The mock builds a real grid of cells each frame, diffs it with the last frame and paints only the cells that changed, so it can't show anything a terminal can't. It draws box-drawing characters and blocks as shapes, as Ghostty and iTerm2 do. Its widths and glyphs are the ones Starling uses. Its timings are the mock's and haven't yet been stepped through in a recording of `toy`.

Four rules shape the rest.

- **The terminal's colors are `toy`'s.** The canvas is left as the terminal's own background. Every other surface is layered from the terminal's background and foreground, so `toy` belongs to whatever theme it runs in, Mutation's included.
- **The transcript is the screen.** Everything else comes in when it's needed, and a pane docks only where the transcript keeps at least 80 columns.
- **Color is quiet, means something, and never stands alone.** Amber is waiting on you, green is finished, blue is unread, red is wrong, and the accent is where you are. A shape or a word always says the same thing as the color.
- **Nothing moves at rest.** Motion means something changed or someone is working. It holds still while the terminal isn't focused, and every motion has a reduced form.

## The frame

![toy at 200 and 140 columns in Ghostty. At 200 the channel list and the overview are both docked, and the overview shows the purpose, the team members with their statuses, the task list with its owners' avatars, the artifacts and the routines. At 140 only the channel list is docked.](widths-wide.png)

| Part | Where | Holds |
| --- | --- | --- |
| The channel list | The left edge | Docked at 32 columns from 180 columns, and at 30 from 120. Below that it's a drawer, 34 columns wide or the width less 8. |
| The transcript | Between the panes | The messages, with 2 columns of margin on each side, or 1 when the transcript is narrower than 70. |
| Presence | The row above the composer | Who's working and on what |
| The composer | Above the status bar | A field of 1 to 6 lines in a rounded border. The tray rides its top edge and the audience its bottom edge. |
| The overview | The right edge | Docked at 46 columns from 180 columns. Below that it's a drawer, 48 columns wide or the width less 6. |
| The status bar | The last row, on the panel | The channel list's toggle, the connection and the open channel, the keys that matter where you are, the Inbox across every server, and the overview's toggle |

A docked pane sits on the panel surface, with one column of rule at its inner edge. That edge is what you drag to resize the pane: the list from 24 to 48 columns and the overview from 36 to 64, never leaving the transcript under 80. While the pointer is over it, the rule takes the accent, so you can see it's a handle before you press, as the Mac's divider shows a resize pointer. It keeps the accent while you drag, and the pane follows the pointer on every frame. The width you leave is remembered across launches. A narrower terminal holds the pane to what it leaves the transcript without forgetting it, so widening the terminal brings it back. ⌃B and ⌃O show and hide the list and the overview, and [← and →](#moving-between-panes) move the keyboard between them. Hide Channels and Hide Overview in the palette do what the keys do. A hidden docked pane stays hidden until you show it again or the terminal crosses a breakpoint.

| Width | Channel list | Overview | Transcript |
| --- | --- | --- | --- |
| 200 | Docked, 32 | Docked, 46 | 122 columns |
| 140 | Docked, 30 | A drawer | 110 columns |
| 96 | A drawer | A drawer | 96 columns |
| 58 | A drawer | A drawer | 58 columns, compact |

![toy at 96 by 40, 58 by 34 and 80 by 24. At 96 nothing is docked. At 58 the transcript is compact, with each sender's avatar beside their name. At 80 by 24 the channel list's channels sit line under line, and the composer has no tray.](widths-narrow.png)

**Compact.** Under 70 columns the transcript drops its avatar column. A run's tile moves into its header beside the name, a system line's icon moves to the edge, and presence names who's working without saying on what.

**There's no top bar.** The channel list shows which channel is open, the overview leads with its purpose, and the status bar names it, so a row above the transcript would only repeat them. The frame's first row is a margin: the panes' headings and the transcript's first line start on the second.

**Under 25 rows** the tray leaves the composer's top edge, the field grows to 3 lines at most, and the channel list and the overview's team drop the blank rows between their entries. An 80 by 24 terminal keeps 18 rows of transcript.

**Drawers** slide in from their edge over the transcript and dim everything under them to 45% of its color. Esc, the drawer's own key, or a click on the dimmed transcript closes one. Only one drawer is open at a time. A docked pane that has the keyboard when the terminal narrows past where it docks becomes a drawer and keeps the keyboard, so a key never goes to a pane you can't see.

**What has the keyboard keeps its mark under whatever opens over it,** a menu, the palette, the keys, the viewer, a form or a question. The list's or the overview's row keeps the mark its cursor gives it, and the composer its accent border, dimmed with the frame where the frame dims, since that's where the keyboard goes back when it closes.

**A click gives the keyboard to what it lands on,** as a click on a Mac text field does, so Esc is never the only way back to writing.

| A click on | Does |
| --- | --- |
| The composer's field | Gives it the keyboard from anywhere: the docked list or overview, browsing, or find. The caret goes to the cell clicked, or to the end of that line when the click is past it, or to the end of the draft below its last line or on its border. The list's `▌` and the overview's selection go, since they only show where the keyboard is. |
| The composer's edges | The tray's items, `? Input needed` and an attachment's chip do their own thing and leave the keyboard where it was. The rest of the edge counts as the field. |
| The dim under a drawer, the palette or the keys | Closes it. When the click lands on the composer's field, the same click gives it the keyboard too, with the caret where it landed. |
| The list's `/ filter` | Starts filtering, as `/` does, with the keyboard in the field the heading becomes. In a drawer the list is already showing, so the click only starts the filter. |
| Outside an open menu or the reactors | Closes it, and does nothing more, as a click away from a Mac menu does, so the menu never stays open after the keyboard has gone. A click on the composer's field lands there too, and one on another reaction chip opens that chip's instead. A click on another row only closes the menu, even a row whose click opens its own, as on the Mac, and a right-click on another row opens that row's menu instead. A menu dims nothing, since it covers only the rows under it. |
| Outside a popover the pointer can open: a member, who's working, or a request | Closes it, and lands as it would have without it, as a click outside the Mac's popover does, even while a request has the keyboard, whose typed reply stays in its channel's draft. A right-click lands the same way. |
| A pane's toggle at the status bar's end | Shows or hides the pane, as [the bars](#the-bars) say, without giving a docked pane the keyboard |
| A row in the channel list or overview | Gives that pane the keyboard with the cursor on that row, and does what ⏎ does there, so a click on an overview section's heading collapses or opens it. A channel that opens hands the keyboard to the composer, as ⏎ does. |
| A quick reply | Sends it, as its number does: the chip takes the selection's fill and [answering a request](#motion) plays. A click can't be mistaken for typing, so it sends even with a draft, which it leaves alone, and the keyboard stays where it was. |
| The transcript | A link, a picture, a folded message or the pill does its thing. Anywhere else, the keyboard stays where it was. |

A form, or a panel that asks first, holds until ⏎ or ⎋, as the Mac's sheets do, so a stray click never loses what you typed.

**A right-click opens a row's menu at the pointer,** as a Mac's context menu does. It's the menu ⏎ opens on a message or an overview row, with the same rows, keys and red, and a channel's, which only a right-click opens.

- **Where:** its top border sits on the row under the pointer, with its left border in the pointer's column, so the line you clicked stays in view. Without room under it, its bottom border sits on the row over the pointer, and without room to the right, it moves left only as far as it needs to. It stays above the status bar and floats over a pane's edge and a drawer's dim, undimmed.
- **What it's for** keeps the hover fill while it's open, and a message takes it across every row it covers, as the selection's fill runs when browsing, so you can see what the menu acts on. Nothing else moves: the open channel, the cursor and the keyboard's place stay as they were.
- **Choosing:** it has the keyboard while it's open, and the status bar reads `↑↓ choose` `⎋ close`. No row is selected until the pointer moves onto one, or ↓ selects the first and ↑ the last, as in a Mac menu. A click, ⏎ or a row's key does it. Holding the button, moving onto a row and letting go does it too, as on the Mac. A click outside or ⎋ closes it and gives the keyboard back, and a right-click on another row opens that row's instead.
- **Dividers** sit where the Mac's menus have them: a row of `─` in the rule's color, a column in from each side of the border, which ↑↓ and the pointer pass over. A channel's menu has one after Mark as Read and one before Delete Channel…, an agent's before Edit Agent…, an artifact's before Copy Link and before Remove from Channel, a routine's before Delete Routine…, and a message that didn't send before Delete. A message's other actions have none, as on the Mac.
- **Elsewhere** a right-click does nothing, so it never does a left click's job by surprise. ⇧ with a right-click opens the terminal's own menu.

**The pointer lights what a click would do,** as the Mac's hover fill does, so you see what a click hits before you make it.

- **The hover fill** is the surface under the thing, a step lighter: 4% more of the ink in dark and 3% in light, so the panel's 4% becomes 8%, and a chip's raise of 7% becomes 11%. It fills the thing's own cells, a whole row's width and both its lines for a row. A row keeps its own inks, and a control written in the secondary ink, such as `❐ Copy Code`, `/ filter` or `+ New channel`, turns to ink while it's lit, as the Mac's do. It stays below the selection's fill, so text keeps its contrast on it, and it never draws `▌`, so it never reads as where the keyboard is.
- **It lights** the list's channels, server headings, Archived and `+ New channel`. It lights the overview's rows, section headings with their fold marks, and `+ Add an agent`. It lights reaction chips, quick replies, `❐ Copy Code`, the tray's items, `? Input needed`, `↓ Latest`, `/ filter`, the toggles, the bar's channel name and `↻ Restart`. A pane's edge takes the accent rather than the fill, since it's a line to drag, not a thing to click. Pictures and links don't take it, since a picture can't be filled and the terminal marks its own links.
- **What's selected stays selected.** The open channel, the overview's selected row and a chosen chip keep their fill under the pointer.
- **In the palette and a menu, the selection follows the pointer,** as in a Mac menu. They have one highlight, which the mouse and ↑↓ share, so a row under the pointer takes the selection's fill and the accent bar, and Enter or a click does it.
- **It changes at once,** with no fade, and only when the pointer crosses onto something else, so moving within a row draws nothing. A key clears it until the mouse moves again, since a terminal hides the pointer while you type. After the wheel scrolls, the hover moves to whatever is now under the pointer. It clears when the pointer leaves the window.

### Moving between panes

**← and → move the keyboard between the channel list, the messages and the overview, in the order they sit on screen,** and `h` and `l` do too, beside `j` and `k`. Each key does one thing: the arrows move, and ⌃B and ⌃O only show and hide. They work wherever you aren't typing, and from an empty composer too, which has no caret to move, as 1 to 4 answer the request only from an empty one. Once there's a draft, and in a field or the list's filter, ← and → move the caret, so it's Esc, then ←. In the composer `h` and `l` are always letters.

| From | ← | → |
| --- | --- | --- |
| The composer, with nothing typed | The list, as from browsing | The overview, as from browsing |
| The channel list | Nothing, at the left edge | The messages, browsing the message you were last on, or the newest |
| The messages, browsing | The list, its cursor on the open channel, or on the folded server or closed Archived row that holds it | The overview, on the row you were last on, or its first row that does something |
| The overview | The messages, as from the list | Nothing, at the right edge |

- **A drawer.** Where a pane is a drawer, the arrow toward it slides it in with the keyboard, and the arrow back slides it out, so ← and → feel the same at 96 columns as at 200. Esc still closes a drawer and returns to the composer.
- **A hidden pane.** A docked pane you've hidden stays hidden, so the arrow toward it does nothing. Its `□` toggle at that end of the status bar says how to bring it back.
- **Where ← and → are taken.** An open menu, the viewer, a form's choice, the palette, find and the reader keep their own arrows, or ignore them, and ← and → don't leave them. Esc first.
- **↑ and ↓ between the messages and the composer.** ↑ from an empty composer browses the newest message, as Esc does, and ↓ on the newest message comes back to the composer. `j` stops at the newest, so holding it never types into the draft. With a draft, ↑ and ↓ move the caret. So the arrows alone reach everything.
- **⌃B and ⌃O** show and hide from anywhere, even while you type, and never move the keyboard, except that a drawer slides in with it. Hiding the pane that has the keyboard gives it back to the composer. Inside tmux ⌃B is `⌃B⌃B`, and ← reaches the list without it.

### The bars

![The status bar four ways at 140 columns: connected, with a green dot, Launch site's tile and name, the composer's keys and "? Inbox" in amber at its end; reconnecting, with a spinner and "Reconnecting to mac-studio…"; failed, with a red exclamation mark and "Can't connect to mac-studio"; and while Your Messages is on, with "⇄ Your Messages" after the channel's name and the keys beginning with "F2 all messages".](bars.png)

**The panes' toggles hold the status bar's two ends,** each at the edge where its pane lives: `◧ ⌃B` at the left for the channel list and `⌃O ◨` at the right for the overview. Each is a picture of its pane beside its key, which is how you find the key without the keys panel. The pane's half is filled, in ink, while the pane shows, docked or as a drawer. While it's hidden the picture is an empty `□` in the secondary ink, so the two states differ in shape, not only in color. A click does what its key does, and both only show or hide. A showing pane hides, and the keyboard goes back to the composer if the pane had it. A hidden docked pane shows and leaves the keyboard where it was. Either way it's remembered, so a wide terminal can keep the overview tucked away. A drawer slides in with the keyboard, since everything under it is dimmed, and slides out with another click. Inside tmux the list's reads `◧ ⌃B⌃B`. The toggles never drop as the bar narrows.

After the list's toggle and three columns, the status bar names the connection, as a fact, never as a screen that replaces the channel. It follows ToyBoxUI's `SidebarFooter` rule and words, and it names the least healthy server when there are several:

| State | When | Shows |
| --- | --- | --- |
| Connected | Every server is connected | `●` in the finished green, then the open channel's tile and its name in bold, with no server named, however many there are. While F2 shows only your messages, `⇄` in the secondary ink and "Your Messages" in ink follow it, the words the iPhone puts under the channel's name. A click on the channel opens the overview, as ⌃O does. |
| Connecting | A server's first load | A spinner and "Connecting to mac-studio…" in the secondary ink |
| Reconnecting | A loaded server failed, and its channels stay | A spinner and "Reconnecting to mac-studio…" in ink |
| Can't connect | It never loaded, or it refused `toy` with a 401 or 403 | `!` in bold red, then "Can't connect to mac-studio" in ink |

A spinner shows only once a load has run for 300 ms, as the Mac's does, so a quick reconnect shows nothing. Reconnecting isn't amber, since amber means a request waits on you. After the connection come the keys that matter where you are: the key in bold ink and its word in the secondary ink, three columns apart. Keys drop from the end as the bar narrows. Inside tmux, a key that's tmux's prefix, as ⌃B is by default, is written twice, `⌃B⌃B`, here and in the keys panel, since tmux passes the prefix on only when it's pressed twice. The palette reaches the same thing with ⌃K either way.

| Focus | Keys |
| --- | --- |
| The composer | `⇧⏎ new line` `⌃K commands` `⌃G editor` `⎋ browse`. Enter sends, which everyone knows, so it isn't listed. With nothing typed, it reads `↑ messages` `←→ panes` `⌃K commands` `⌃G editor`. The arrows take the new line's place, since a new line has nothing to follow yet, and `↑ messages` takes `⎋ browse`'s, since it does the same. The first letter you type swaps them back. |
| Browsing | `↑↓ move` `←→ panes` `⏎ actions` `r reply` `⌃J latest` `⎋ write` |
| The channel list | `↑↓ move` `→ messages` `⏎ open`, then `␣ inbox` on any row but the open channel's, `/ filter` `⌃N new`, then `⎋ write` where it's docked, since Esc hands the keyboard back to the composer, or `⎋ close` in a drawer |
| The overview | `↑↓ move` `← messages`, `⏎` with what Enter does there, then `⎋ back` where it's docked or `⎋ close` in a drawer |
| A row's inbox | With the reply empty, `1–3 answer`, or `1–4 add` while several requests are open, then `↑ messages` `⏎ open` `⎋ close`. With words in it, `⏎ send` `⇧⏎ new line` `⎋ close`. Reading its messages, `↑↓ move` `⏎ read` `o open` `⎋ reply`, with `⏎ read` only on a message, not a request. |
| A menu | `↑↓ choose` `⎋ close`. Its rows show their own keys and Enter does the one selected, so neither is repeated, and the arrows to other panes leave the bar, since the menu holds the keyboard until it closes. |

While the message you're on has pictures, `v view` follows `⏎ actions`. Where the pane an arrow leads to is hidden, that arrow leaves the keys, so with the list hidden, browsing reads `→ panes`. Where Esc closes something or goes back, as `⎋ close`, `⎋ back`, `⎋ clear` and `⎋ write` do, its key holds its place at the end of the keys and the keys before it drop instead. While Your Messages is on, `F2 all messages` leads the keys wherever you are. So the way back never drops off a narrow bar.

Check for Updates… reports three columns before the Inbox, and the keys give way to it, as [Updating](#updating) says. **The Inbox** ends three columns before the overview's toggle and sums up every channel, as the apps' tray does: `? Inbox` in amber while any channel waits on your reply, `• Inbox` in the unread blue while any holds a message for you, and nothing once you're caught up. Its mark is bold. Under 100 columns the mark stands alone, so the keys keep their room. It never counts, since the tray doesn't, and it never drops as the bar narrows. Archived channels leave it, as they leave the Dock's badge, and so does the open channel unless it waits on you. A click opens the first channel in the Inbox's order, the ones waiting on you first and then the most recently active, as [its row's inbox](#a-channels-inbox), with the list shown and its cursor on that row. When the only one is the open channel, whose row has no inbox, the click goes to its request, as ⌃R does. Who's working isn't marked here, since [presence](#presence) says so above the composer. While a server isn't connected, its state takes the channel's place, since that's the fact that matters then.

## Themes

**`toy` wears your terminal.** At launch it asks the terminal for its default background and foreground (OSC 11 and OSC 10) in the same probe as everything else. It never paints the canvas, so a terminal's transparency, blur or background image still shows through. Every other surface is the foreground laid over the background at a small strength, the way the Apple apps lay their fills over the window.

![The same 96-column transcript in four terminals: Ghostty's default dark, Catppuccin Mocha, Terminal.app's light, and Catppuccin Latte. Each keeps its own background, and its panels, washes and inks are layered from its own colors.](themes.png)

| Surface | Is | Dark | Light | On Ghostty's dark | On Terminal.app's light |
| --- | --- | --- | --- | --- | --- |
| Canvas | The terminal's own background, never painted | | | `#282C34` | `#FFFFFF` |
| Panel | The docked panes and the two bars | 4% | 3% | `#31343C` | `#F7F7F7` |
| Raise | Chips, code, menus and the palette. It's the Apple apps' neutral fill. | 7% | 4.5% | `#373B42` | `#F4F4F4` |
| Selection | The row you're on | 12% | 8% | `#42454C` | `#EBEBEB` |
| Yours | Your own messages | 10% | 6% | `#3E4148` | `#F0F0F0` |
| Rule | Rules and edges, never text | 20% | 15% | `#53565D` | `#D9D9D9` |
| Request | A request that waits on you: amber `#F59E0B` | 10% | 9% | `#3D3730` | `#FEF6E9` |
| Not sent | A message that didn't send: red `#EF4444` | 10% | 10% | `#3C2E36` | `#FDECEC` |

There are two inks, and no third, fainter one. Placeholders, hints and times use the secondary ink.

| Ink | Is | On Ghostty's dark | On Terminal.app's light |
| --- | --- | --- | --- |
| Ink | The terminal's own foreground, never painted | `#FFFFFF`, 9.6:1 at worst | `#000000`, 17.6:1 |
| Secondary | The foreground mixed 42% toward the background, then moved back just far enough | `#B1B2B5`, 4.53:1 | `#6A6A6A`, 4.54:1 |
| Waiting | The web's amber, 400 in dark and 700 in light | `#FBBF24`, 5.75:1 | `#AB4F09`, 4.57:1 |
| Finished | The web's emerald | `#34D399`, 4.99:1 | `#047854`, 4.61:1 |
| Unread | The web's blue, 400 in dark and 500 in light | `#7DB5FB`, 4.51:1 | `#2F68C5`, 4.51:1 |
| Error | The web's destructive red | `#FA9696`, 4.51:1 | `#CD2323`, 4.56:1 |
| Link | The unread blue, always underlined | | |
| Added, removed | The web's diff green and red | | |

**Every ink keeps 4.5:1 on every surface it's drawn on.** Each hue starts at the web's value for its appearance. If it falls short on any surface it can sit on, it moves toward white in a dark theme or toward black in a light one, in 1% steps, until it doesn't. The ratios above are the worst ones, measured on the request's wash or the selection. An agent's color used as text, as in an @mention, is held to 4.5:1 the same way. Used as a mark, such as a spinner or an initial, it's held to 3:1.

**The accent is the server's own**, the color its owner picks in Toy Box's settings, and Toy Box yellow `#FACC15` by default. As on the web, it marks only where you are: the composer's border while it has focus, the selection bar, the palette's `›` and the current find match. It never colors text, so it's held to 3:1 as a mark. On Terminal.app's white it deepens to `#A0830D`.

**Your own messages sit on a neutral wash, not the accent's.** A yellow accent at 9% reads as the request's amber, and the two often sit next to each other.

**Light and dark follow the terminal.** Where the terminal reports color-scheme changes (mode 2031), `toy` asks for the colors again and redraws in the same frame. Elsewhere it asks again whenever the terminal regains focus. A terminal that never answers is assumed to follow macOS's appearance, with `#E5E5E5` on black or `#1A1A1A` on white.

### Fewer colors

![The same 80 by 24 frame four ways: truecolor; 256 colors, where the request's wash rounds to a gray and its edge keeps the amber; 16 colors, where the surfaces are gone, the tiles are reversed initials and the image is a caption; and no color, where only bold, underline and reverse are left.](depths.png)

`toy` draws in truecolor where the terminal says it can (Terminal.app on macOS 27 does), and steps down otherwise. Every meaning survives the step down in shape and words.

| | 256 colors | 16 colors | No color |
| --- | --- | --- | --- |
| When | `TERM` names 256 colors without truecolor | `TERM` names 8 or 16 | `NO_COLOR`, `--no-color` or `TERM=dumb` |
| Surfaces | The nearest color in the 256-color cube or the grays | None: everything sits on the canvas | None |
| Washes | The nearest gray. The request keeps its amber edge. | None. The request keeps its edge in yellow. | None. The request keeps its edge. |
| Hues | The nearest color in the cube, then checked again for contrast | The terminal's own: waiting is yellow, finished green, unread bright blue, error red, and the accent bright yellow | None |
| Secondary | The nearest gray that keeps 4.5:1 | The terminal's foreground, with hierarchy left to bold | The foreground |
| Avatars | Tiles in the nearest colors | The initial in reverse video over the nearest of the terminal's six hues | The initial in reverse video |
| The selection | The fill and the bar | The bar | The bar |
| Hover | The fill, in the nearest color | None, since nothing is quieter than the selection there | None |
| Images | Half blocks in the nearest colors | A caption with `▤`, and `o` opens it | A caption |

## Glyphs

**Every glyph is one column wide in every terminal, and none relies on color.** To be sure of that, each glyph meets three tests:

- It isn't East Asian Wide.
- It doesn't have Unicode's Emoji property, which would let a terminal draw it in color or two columns wide.
- It's in SF Mono or Menlo, Terminal.app's default font and its fallback.

Ghostty and iTerm2 draw box drawing, blocks and braille themselves. Those tests rule out `▶ ↗ ♥ ❤ ☺ ✔ ⏸ ⚠ ☰`. Each of those looks right in one terminal but takes two columns or turns into an emoji in another.

![Every glyph toy draws, in dark and light: the attention marks, the statuses, the connection, the task marks, the marks for things and events, the selection and progress marks, the keys, the avatars, drawn as images in dark and as tiles in light, and ToyBoxKit's seven reactions with a reaction chip.](glyphs.png)

| Glyph | Means | Ink |
| --- | --- | --- |
| `?` | A request waits for you | Waiting, bold |
| `✓` | Its tasks finished since you last read it | Finished, bold |
| `•` | A message for you | Unread, bold |
| `⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏` | Working | The agent's color |
| `⋯` | Working, with reduced motion | The agent's color |
| `◷` | A wait, a routine, or time spent | Secondary |
| `!` | An error, a blocked task, a message that wasn't sent, or a server that can't connect | Error, bold |
| `●` | Connected | Finished |
| `✓` `◐` `!` `○` | A task that's done, in progress, blocked or pending | Finished, secondary, error, secondary |
| `▤` | An artifact or a file | Link, or secondary |
| `+` `−` `✎` | Joined or added, left or removed, renamed or edited | Secondary |
| `▸` `▾` | Collapsed, or open | Secondary |
| `⚑` | Bookmarked | Unread blue, as the Apple apps' bookmark is |
| `❐` | Copy Code | Secondary |
| `↻` | Check for Updates…, and Restart | Secondary, or ink when it restarts |
| `$` | An agent waiting on a command, where avatars aren't images. Where they are, it's [the terminal](#the-folder). | Secondary |
| `⍒` | A pinned channel, where avatars aren't images. Where they are, it's [the pin](#the-pin). | Secondary |
| `→` | Who a message is to | Secondary |
| `▌` | The row you're on, and focus | Accent |
| `▎` | A request's edge | Amber, at 3:1 |
| `⇄` | Your Messages, and switching back to All Messages | Secondary |
| `◧` `◨` `□` | The channel list and the overview showing, or hidden | Ink, or secondary when hidden |
| `⌃` `⌥` `⇧` `⏎` `⎋` `␣` | Keys, as macOS writes them, and Space | Ink, bold |

SF Mono covers every glyph above except braille, which falls back to Apple Braille, and `⋯ ◐ ◷ ▤ ✎ ⇄ ⚑ ⍒ ◧ ◨ □ ❐ ↻ ⎋`, which fall back to Menlo. CoreText confirms all of that.

**Reactions are the one place `toy` draws emoji.** They're ToyBoxKit's own, the same emoji the web and Apple apps show: 👀 looking, 🏃 working, ✅ done, 👍 agreed, 🎉 celebrated, ❤️ loved and 😂 laughed. `toy` gives each one two columns. Starling moves the cursor explicitly after each one, so a terminal that draws ❤️ one column wide can't shift the rest of the line.

**A click on a reaction chip names who reacted,** as the Mac's chip does, since the chip shows only three faces. Reactions are the agents', so there's nothing to add or take back. A raised panel with a rounded rule border opens under the chip, with its left edge on the chip's and moved left as far as it needs to stay inside the transcript, or above the chip when there's no room under it. It covers the rows it's over and dims nothing, since it's a glance, not a choice.

- **Its header** is the emoji and ToyBoxKit's words for it in bold, as in `👍 Agreed`, `👀 Looking` or `❤️ Loved this`.
- **Then each reactor** in the order they reacted, one to a row: the inline avatar, a space, and the name in ink.
- **It's as wide** as its longest line plus a column of padding on each side, 20 columns at least and 34 at most, and a name too long is cut short at its end.
- **It closes** with Esc, a second click on the chip, or a click anywhere else, which does nothing more, except that a click on the composer's field lands there too, as through a dim, and one on another chip opens that chip's instead. It never takes the keyboard, and the status bar adds `⎋ close` while it's open. Its rows don't light, since there's nothing to click.

### The pin

**Where avatars draw as images, a pinned channel's pin is one too.** It's the Mac's `pin.fill` in one cell, a flat cap, a waist, a domed flange and a needle, filled in the secondary ink and transparent around it, so the row's surface shows through. It's this path on a 20 by 28 grid, drawn 60% of the cell tall and centered in the cell, with its needle at least a pixel wide:

```
M4 0H16C17.2 0 17.8 1.2 17.1 2.1C15.4 3.6 13.6 4.6 13.6 6.6V10.2C17.6 11.4 20 14 20 16.6C20 17.4 19.4 18 18.6 18H10.8V26.8C10.8 27.5 10.4 28 10 28C9.6 28 9.2 27.5 9.2 26.8V18H1.4C0.6 18 0 17.4 0 16.6C0 14 2.4 11.4 6.4 10.2V6.6C6.4 4.6 4.6 3.6 2.9 2.1C2.2 1.2 2.8 0 4 0Z
```

Every pinned row shares one image, kept as an avatar's variants are, by the cell size, the appearance and the opacity, so it dims with its row under a drawer. Everywhere else, it's `⍒`.

### The folder

**Where avatars draw as images, a channel's folder has an icon too.** It's the Mac's folder token's symbol, filled as `folder.fill` is, in one cell before the name and a space: a body with rounded corners and a tab at its top left, in the secondary ink and transparent around it. It's drawn 90% of the cell wide, as wide as a letter is, centered in the cell and a hair below center so it sits on the text's middle, from this path on a 20 by 16 grid:

```
M0 2.4C0 1.1 1.1 0 2.4 0H7.1C7.8 0 8.4 0.3 8.9 0.8L10.5 2.6H17.6C18.9 2.6 20 3.7 20 5V13.6C20 14.9 18.9 16 17.6 16H2.4C1.1 16 0 14.9 0 13.6Z
```

The Mac draws the outline `folder`, but at one cell an outline's strokes fall under a pixel, so `toy` fills it, as the pin is `pin.fill`. Every folder shares one image, kept as the pin's is. With the icon there's no trailing `/`, since the icon says it's a folder. Everywhere else, the name keeps its `/`.

**An agent waiting on a command has the Mac's terminal symbol,** `terminal`, drawn the same way: a filled rounded rectangle with its `>_` cut out, one cell, 90% of the cell wide, in the secondary ink, from this path on the same 20 by 16 grid, filled even-odd:

```
M2.4 0H17.6C18.9 0 20 1.1 20 2.4V13.6C20 14.9 18.9 16 17.6 16H2.4C1.1 16 0 14.9 0 13.6V2.4C0 1.1 1.1 0 2.4 0ZM3.7 5.4L6.5 8.2L3.7 11L5 12.3L9.1 8.2L5 4.1ZM10 10.6V12.4H16V10.6Z
```

Where avatars aren't images, it's `$`, a shell's prompt, in the secondary ink.

## Avatars

**Where the terminal draws images, an avatar is the server's own: its mark on its fill.** Everywhere else it's a tile, its initial on its fill. Both take the same three columns, so text never moves when one stands in for the other.

![Avatars at 140 columns in Ghostty. In dark, the channel list and transcript with real avatars: each channel's mark in a rounded square of its color, two rows tall beside its name and purpose, and each agent's mark in a circle beside its run. Beside it, the same frame with images off, where each avatar is a tile with its initial. In light, the overview as a drawer: the team members' avatars at full strength, and the transcript's avatars dimmed with the text under the drawer.](avatars.png)

### Images

`toy` rasterizes each avatar with CoreGraphics, as the Apple apps' `AvatarFace` and `ChannelMark` draw them, and places it with the kitty graphics protocol's Unicode placeholders. That makes an avatar ordinary cells, which scroll, clip and diff like text.

| Where | Cells | The avatar |
| --- | --- | --- |
| Heading a row: a channel in the list, an agent's run, a team member | The tile's 3 columns, on the row and the one under it | A square `min(3w, 2h) − w/2` pixels on a side, centered in the 3 by 2 box, for cells `w` by `h` pixels. With 8 by 17 cells that's 20. |
| Inline: the status bar, the mention menu, the palette, a compact run's header, a task's owner | The tile's 3 columns, on one row | A square `h − 2` pixels on a side, centered |

| Avatar | Is drawn as |
| --- | --- |
| An agent's | A circle of its fill, lit softly from the top, with its mark stroked in ToyBoxKit's `resolvedInk` at 64% of the side, 2.25 units of 24 wide, with round ends and joins |
| A channel's mark | The same, in a rounded square with corners 26% of the side |
| A channel's image | The image, scaled to fill the rounded square, with a hairline of the foreground at 10% |
| No avatar | The web's cyan: a circle of cyan at 15% with the initial in cyan 300 in dark or 700 in light, bold, at 42% of the side. A channel with none is a white `#` on `#0891B2`. |
| A removed agent | A circle of the raise with `×` in the secondary ink |
| You, as a task's owner | The Apple apps' `person.crop.circle.fill`, in the secondary ink |

Outside its shape an avatar is transparent, so the surface under it shows through: the canvas, the panel, the selection's fill or a wash. A selected row needs nothing more.

| State | The avatar |
| --- | --- |
| Under a drawer, or a panel that dims the frame: the palette, the keys, the viewer, a form or a question | A variant at 45% opacity, so it dims as the text beside it does. It steps there once, as the dimming starts, and back once as it ends, never through the fade's frames, and each variant is sent before the frame that uses it, so no frame shows an avatar missing. Images in messages dim the same way. |
| Arriving | It steps through 25, 50, 75 and 100% opacity during its row's 240 ms fade. With reduced motion it appears at once. |
| Covered | Whatever draws over its cells hides that part of it, as with text |

Each variant is its own image, sent once and kept by its avatar, the cell size, the appearance and the opacity. Placeholders carry their image's number in their foreground color, so dimming or fading an avatar changes only its cells' colors, which costs a few bytes. A new cell size from a resize or a font change draws each avatar again at that size.

Avatars draw as images where the terminal draws Unicode placeholders, in truecolor or 256 colors. A terminal says so by answering kitty's feature query for them, and Ghostty and kitty are trusted without it. Today that's Ghostty, kitty, iTerm2 from 3.7.10, and Mutation, whose Thrush answers the query. Everywhere else, including Terminal.app, iTerm2 3.7.9, WezTerm, 16 colors and no color, it's the tile, since an avatar needs placeholders to be cells. Attachments still draw at full fidelity with iTerm2's inline images where those are spoken.

### The tile

**The tile is two cells of the avatar's fill with its initial on it.** It's three cells: `▐`, the initial on the fill, then `▌`. The half blocks round its ends, so it reads as two cells of color, about as wide as it is tall. It sits on the row's first line.

| Avatar | Tile |
| --- | --- |
| An agent's | The avatar's fill, with the initial in ToyBoxKit's `resolvedInk`, uppercased and bold |
| No avatar | Cyan at 15% over the surface, with the initial in cyan 300 or 700 |
| A removed agent | `×` on the raise, in the secondary ink |
| You, as a task's owner | `Y` on the raise, in the secondary ink |
| A channel's | The same, with the channel's initial on its fill. A channel with no avatar shows a white `#` on `#0891B2`. An image avatar shows its average color, worked out once with ImageIO, with the initial on it. |

### The stack

**Who's working stacks up to three avatars, as the iPhone's `AgentAvatarStack` does, the first in front.** Above the composer the rest are counted in the words beside it, so there's no `+N`. In the channel list and a reaction's chip, `+N` follows in the secondary ink. On the composer's edge the names say the rest. A stack of `n` takes `2n + 1` columns in both forms, so text never moves when one stands in for the other.

| Form | The stack |
| --- | --- |
| Images | One image, drawn as the iPhone draws its stack: faces `h − 2` pixels across, each overlapping the one before it by a fifth of a face, with a gap of 7.5% of a face cut around the one in front so the surface shows through. It's centered in its columns, and it's sent once for each set of faces, as any avatar is. |
| Tiles | The first tile whole, then each later one tucked behind the one before it, its left half block left out: `▐A▌I▌K▌`. The half cell between two tiles is the gap. With 16 colors or none, the initials stand in reverse video a column apart, in the same columns. |

The stack changes at once when someone starts or stops working, and dims under a drawer as any avatar does.

**An avatar stands for someone wherever `toy` shows who they are,** and a letter alone never does. An avatar heads every row that's about someone: an agent's run, a team member, a row in the mention menu or the palette, and a channel in the list. Inline, one row tall, it marks the open channel in the status bar, a compact run's header and a task's owner. Stacked, it shows who's working, who reacted and who a draft goes to. Names stay words where the Apple apps write them, as in a run's header, a system line and an artifact's sharer, and Everyone and a new agent in the mention menu keep their `@` and `+`, since they aren't anyone's face. Where images don't draw, each is its tile, so the initial on its fill is the fallback, and with 16 colors or none it's the initial in reverse video.

## The channel list

![The channel list three ways. Docked at 140 columns in dark, at rest: Launch site is pinned, with a pin before its time, and open on the selection's fill, with Ada's and Iris's faces stacked and an amber question mark, Recipe box has three faces and `+2`, Trip to Lisbon waits on you, Bug bash has finished, Weekly digest is unread, and mac-studio's Archived row holds 12. mac-mini has its own section, with Trail Mix unread while Lead works. In light, the list has focus with its accent bar on Trip to Lisbon while Launch site stays open, and mac-mini can't connect: its name is led by a red exclamation mark and its rows show no one working. As a drawer at 58 columns, mac-mini's first load is running, so a spinner leads its name over three placeholder rows.](channel-list.png)

| Part | Is |
| --- | --- |
| The heading | "Toy Box" in bold, as the iPhone titles its sidebar, with `/ filter` at its end in the secondary ink |
| A server | Every server has its section, even the only one, so a peer arriving never reshapes the list, as on the Mac. Its name is bold, in the secondary ink. A healthy server's name starts at the edge. A failing one is led by `!` in red and followed by "Can't connect", or led by a spinner and followed by "Reconnecting…". Its heading ends with its mark in the attention column, `▾` in the secondary ink while it's open and `▸` while it's folded, as the overview's headings have theirs, so a mouse user can see that it folds. Enter on the heading, or a click on it, folds or opens the section, and the status bar reads `⏎ hide` or `⏎ show` there. Folded, it marks what its rows would, two columns before its fold mark so that never moves: `?` while any of its channels waits on you, otherwise `•` while one other than the open channel holds a message for you. A finished channel keeps to its own row's `✓`, and archived channels mark neither, as on the iPhone. |
| The order | A server's pinned channels come first, then the rest by their latest activity, with no headings between them. Its archived channels fold into an Archived row after its channels: "Archived" and the count in the secondary ink from column 2, with the same mark at its end. Enter or a click opens it, and the archived channels follow it, by their latest activity. |
| A channel | Two lines. The first has the tile, the name and, at its end, the time. A pinned channel has [the pin](#the-pin) in the secondary ink a column before its time, as the Apple apps put theirs. The name is bold when the channel waits on you or is unread. The second line has the folder, as the Mac and the web show it, or with no folder the purpose, in the secondary ink. Where avatars draw as images, a folder is [the folder icon](#the-folder) and its name. Where they don't, it's the name with a trailing `/`, as `ls -F` marks a folder (`api/`). Then who's working as [a stack](#the-stack), then the attention mark in the last column. |
| The time | ToyBoxKit's `ChannelActivityTime`, in its words: "8:30 PM" today, "Yesterday", "Tuesday" within the week, then "12/1/26" |
| The open channel | The selection's fill on both lines. Where there are no fills, in 16 colors and with no color, its name is underlined instead. |
| The cursor | While the list has focus, `▌` in the accent on both lines of the channel it's on. It starts on the open channel, or, when that channel is folded away, on the server heading or the Archived row that holds it, so the cursor always shows. ↑ and ↓ or `j` and `k` move it without opening anything, Enter opens its channel, and Esc gives focus back to the composer. A click on a channel opens it, as on the Mac, and leaves the cursor there. So the fill always means open and the bar always means where you are. |
| A server's first load | Nothing for 300 ms, then three placeholder channels, spaced as channels are: a blank tile, and thin bars where the name, the time and the purpose go, in upper half blocks of the selection's color. With 16 colors or none, there are no placeholders. |
| A server that isn't connected | Its channels stay, with their names, times and attention, but no one working, since presence is unavailable until it's back |
| New channel | `+ New channel` at the foot, with `⌃N` |
| A channel's menu | [A right-click](#the-frame) on a channel opens the Mac's sidebar actions for it, in its words and order: Mark as Read, then a divider, while it has something to clear, a message for you or its finished mark, then Pin Channel or Unpin Channel, Archive Channel or Unarchive Channel, Edit Channel…, and Delete Channel… in red. Its rows have no keys, as the Mac's have none, so a stray key in the list never starts one, and each title starts a column after the cursor's. |

In cells, for a list `w` columns wide whose last column is the edge:

| Column | Holds |
| --- | --- |
| 0 | The cursor, `▌` in the accent |
| 2 to 4 | The tile. A healthy server's name starts at column 2. A failing server's mark sits in column 2, and its name starts at column 4. |
| 6 | The name and, under it, the purpose |
| Ending at `w − 3` | The time, in the secondary ink, after the pin and a space when the channel is pinned. Under it, the attention mark sits in column `w − 3`. A server's heading and the Archived row put their mark there too. |
| Ending at `w − 5` | Who's working: a stack of up to three faces, with `+N` in the secondary ink a column after it for the rest. The folder or purpose keeps at least 10 columns. Before it gives up more, the stack gives up faces as the Apple apps' `AgentAvatarStack.faceLimits` allows, one at a time and only while `+N` then counts at least two, since `+1` is no narrower than the face it replaces. The folder or purpose is cut short with `…` a column before the stack. |

From the top, the list has its heading, a blank row, then each server's name, its channels and its Archived row. A blank row follows each channel's two lines, as one follows each team member in the overview, and one blank row separates servers. Under 25 rows, where every row counts, both the list and the overview's team drop the blank rows between entries, and a channel's lines sit directly under the last. A name gives way to the time, so with "Wednesday" a 30-column list leaves a name 12 columns, or 10 when the channel is pinned. `+ New channel` sits two rows above the bottom.

Attention follows the Apple apps' rules exactly, from the channel's inbox, which its server keeps: `?` while it asks for your reply, `•` while it holds a message for you, and `✓` once its tasks finish, with no count and no preview. Agents talking among themselves leave a channel unmarked. The channel you're in shows only `?`, since reading it is what clears the others. `/` turns the heading into a field that matches names and keeps pinned channels. With no match it reads "No channels match your filter", and with no channels at all it reads "Channels keep a team of agents working together."

### A channel's inbox

![A channel's inbox four ways. At 140 columns in dark, resting on Trip to Lisbon opens its inbox beside the list: Kit's unread message with a blue dot, his avatar, name and time, then Lead's request under "? Needs your reply" on the amber wash with three numbered replies, then the reply well reading "Reply to Lead". At 96 in light, Space on Weekly digest opened its inbox with the keyboard, and ↑ has moved onto Kit's message, which takes the selection's fill and the accent bar over Lead's unread message, with "Message the team" in the well. At 140 in light, two requests are open, so each reply ends in `+` and the numbers run 1 to 4, and the well holds "Yes, and May 15–18". At 58 in dark, the list is a drawer and Weekly digest's inbox opens under its row across the frame, and the status bar ends with "? Inbox".](inbox.png)

**Resting the pointer on a channel opens its inbox beside it,** as the Mac's sidebar and the web's do, so you can read what's for you and reply without opening the channel. toy follows the iPhone in having no Inbox page: the list is the inbox, and each row opens its own. It's built on ToyBoxClient's `InboxCards` and the channel's `inbox`, which its server keeps.

| Part | Is |
| --- | --- |
| Opening | The pointer rests half a second on any row but the open channel's, whose transcript already shows it all, and the inbox opens. The row keeps its hover fill while it's open. Opening it never reads anything. |
| Where | Beside the list, a column right of its edge, with its top border on the row's first line, moved up as far as it needs to stay above the status bar. It's 50 columns wide at most. Where fewer than 40 columns are free beside the list, as in the 58-column drawer, it opens under the row instead, a column in from the frame and as wide as the frame less two, or over the row when there's no room under it. Where neither holds it whole, with its messages down to a line, it rises over the row only as far as it needs to stay whole above the status bar. Over a drawer's dim it isn't dimmed. |
| The panel | A raised panel on the raise with a rounded rule border, a column inside each side and a blank row inside the top and the bottom. No header, since the row beside it names the channel. |
| A message for you | The channel's inbox, oldest first, a blank row between each. An unread message has `•` in bold unread blue in the first column, and its words start two columns in. The lead is the inbox's usual voice, so its words start on the first line. A member's first line is their avatar and their name in bold, with the words under it. Either way, the first line ends with the time in the secondary ink. |
| A request | `? Needs your reply` in bold amber, the time at the line's end, then the message on the request's wash with its `▎` edge in the first column, as in the transcript: its Markdown and pictures narrowed to fit, then its quick replies as the transcript's numbered chips, with `+` after each while several requests are open, as [the request](#the-request) says. |
| The reply | Always last, after a blank row: a well of the canvas's color as wide as the panel's content, from one line to five, with `›` in the accent while it has the keyboard and in the secondary ink otherwise. Until you type, it reads "Reply to Lead" while a request is open and "Message the team" otherwise, the Mac's words, in the secondary ink. It's the channel's own draft, so what you type there is in its composer too, and closing keeps it. A quiet channel's inbox is its reply alone. |
| Scrolling | Past 24 rows the messages scroll, and past fewer where the room is short, since they give up rows before the reply does. When they don't all fit, the inbox opens scrolled so the newest request's quick replies show just above the reply, or at the top when no request is open. The wheel scrolls them, and so does moving among them. `↓` in the secondary ink sits in the right border beside the last row while there's more below, and `↑` beside the first while there's more above. |
| Reading | A click on a message reads it and every one before it. A request stays until it's answered. What it read fades into the panel, text and fills alike, then the rest close up. Reading the last of it with the reply empty closes the inbox at once, the read's fade being its motion, as the Mac's popover closes and the iPhone's card folds. Emptied any other way, by a read on another device, a request answered elsewhere, or a read while the reply holds words, it keeps the rows its messages held, so the reply stays put, and says "✓ You're caught up" in the secondary ink in the middle of them, across and down, as the Mac's does, until you leave it. A right-click on the row offers Mark as Read for the whole channel. |
| Opening the channel | A click on a message's time opens the channel at that message, as the web's does. |
| The pointer | Crossing from the row into the inbox within 0.3 s keeps it open, and leaving both for 0.3 s closes it, as on the Mac. A click anywhere inside pins it open and gives it the keyboard, with the caret in the reply. A click outside closes it and lands where it would have, as [a click](#the-frame) says. |
| The keyboard | Space opens the inbox of the row under the list's cursor, pinned, with the keyboard, as Space previews in Finder, and the status bar reads `␣ inbox` after `⏎ open` there. With the keyboard, the caret is in the reply, and typing types. With the reply empty, a number picks a quick reply, ↑ moves into the messages from the newest, Enter opens the channel as ⏎ on its row does, and Esc closes it, back on the row. Among the messages, ↑↓ move with the selection's fill and the accent's bar, Enter reads through the one you're on, `o` opens the channel at it, and Esc or ↓ past the newest goes back to the reply. |
| Answering | Enter sends the reply, ⇧⏎ adds a line. With one request open, a number or a click on a chip sends it as written, and the chip takes the selection's fill at once. With several, it joins the reply instead, and one reply answers them all. A reply that sends, or a chip, closes the inbox, and its row's mark becomes `✓` in the finished green for 2 seconds before it settles back to whatever the channel's inbox now says, as the apps' rows wear their done check. While its server isn't connected, the chips and the reply sit in the secondary ink and take no clicks or Enter, as the Mac's wait. |
| Fewer colors | At 16 colors and with none, there's no panel fill and no wash, the chips' numbers stay in yellow, then in bold, and `•` stays bright blue, then bold. |

Hover needs a terminal that reports the pointer's motion. Where one never does, Space is the way in.

## The transcript

![Two views of the transcript at 140 columns. Scrolled up: the Yesterday divider, your first message on its wash at the right, "Ada and 3 others joined the channel", Lead's plan to everyone with a bulleted list, "Kit shared Launch copy", then the Today divider and Ada's run with an @mention, a reaction and a code block. At the bottom: Ada's message to Kit collapsed after five lines, the New divider, Pixel's message with the hero image and reactions, and Lead's request.](transcript.png)

The transcript draws ToyBoxKit's rows: an agent's run, your own message, and system lines. A rule falls between days and where unread messages begin.

| Row | Looks like |
| --- | --- |
| An agent's run | The avatar in a 4-column avatar column. The header has the name in bold, `→ Iris` in the secondary ink when the message is for someone, whose mentions at the start of the message the body then leaves out, as `TranscriptRowBuilder` does, the time, then `⚑` when it's bookmarked and the request's tag. The body wraps at 100 columns at most. A run's later messages are one blank row apart and get a header only when the addressee changes, the message is bookmarked, or it's a request. A run's messages, attachments and reactions all sit in the body's column. |
| A removed agent's run | Named "Deleted agent", as ToyBoxKit names it, in italic secondary ink, with the removed avatar |
| Coordination | An agent's message to another agent that's longer than 6 lines shows its first 5, drawn as it would be in full, with its Markdown and its blank lines, then `… 9 more lines` in italic, counting the lines it hides, blank ones included. It never stops on a blank line, so it shows 4 when the fifth is blank. As on the Mac, the fold clips the message rather than flattening it. |
| Your message | Right-aligned on the yours wash, at most 80% of the transcript's width. Its attachments sit under it, against the right margin. Under them, one line ends at the right margin with its reactions, `⚑` when it's bookmarked, and the time. A message still sending after 1 s says "Sending" before the time. |
| Not sent | Your message on the not-sent wash, with `! Not sent` in bold red and `r retry` under it in place of the time. A retry never posts twice. |
| A system line | Its icon in the avatar column, then the web's words, from ToyBoxKit, in the secondary ink, with names and the changed value in ink. A new name, purpose or routine wraps under the words to 3 lines at most, the last cut short with `…`. A folder and a preview's link keep one line, a path cut short at its start. An artifact's title and a preview's link are underlined in the link blue. Joins merge, as in "Ada and 3 others joined the channel", and so do one person's removals or artifact changes. Consecutive system lines sit together, and a blank row sets them apart from messages. |
| A day | The day's name in bold secondary ink: "Today", "Yesterday", or the full date. A rule runs from it to the far margin. |
| New | The rule turns the unread blue, and "New" ends it in bold. When a day and the unread messages begin together, one rule does both. |
| Older messages | While older messages load, the transcript's first row is centered `⠋ Loading history…` in the secondary ink, with a blank row under it. If they can't load, it reads `Couldn't load older messages  r retry`. |

![The rows the demo channel doesn't have, at 140 columns in Ghostty, then at 96 in Terminal.app's light theme scrolled to the top. A removed agent's message, attributed to Deleted agent in italic with a crossed-out avatar. System lines in a group: an agent removed, a rename, a purpose wrapped under its words, a working directory, a preview link, a routine and an artifact removed, each with its icon and its names and values in ink. Ada's message with two pictures side by side and a PDF as a chip. A bookmarked message with its flag. Your message with a picture, reactions and its flag beside the time. All tasks completed with a green check. A message that wasn't sent. At the top of the light one, "Couldn't load older messages" with r retry.](rows.png)

The words are the web's, from ToyBoxKit, and what's in bold here is in ink.

| System line | Icon | Words |
| --- | --- | --- |
| Joined | `+` | "**Ada** joined the channel", or "**Ada and 3 others** joined the channel" |
| Removed | `−` | "You removed **Nova**", or "**Lead** removed **Nova and 1 other**" |
| Renamed | `✎` | "Channel renamed: **Launch site**" |
| Avatar | `✎` | "Avatar updated:" then the new avatar, inline |
| Purpose | `✎` | "Purpose updated: **…**", or "Purpose cleared" |
| Folder | `✎` | "Working directory changed: **…/launch**", or "Working directory cleared" |
| Preview | `✎` | "Preview updated:" and its link, or "Preview cleared" |
| Artifacts | `▤` | "**Kit** shared Launch copy", "**Kit** removed Old copy", and "**Kit** shared A, B, and C" for several, each title a link |
| Routines | `◷` | "New routine scheduled: **Daily standup**", "Routine edited: …", "Routine deleted: …" |
| Tasks | `✓` in bold finished green | "All tasks completed" |

**An empty channel** reads "Your lead is getting started" in bold over "Send a message or type @ to add a member", the web's words, centered in the transcript under three dots that brighten in turn, one after another, every 1.2 s. With reduced motion the dots hold still.

**Markdown** draws as text can: bold is bold and italic is italic, and code sits on the raise. A code block is a raised block under a header, with keywords in bold, strings in the finished green and comments in the secondary ink. A block tagged `md` or `markdown` shows its source with every mark kept: headings and strong text in bold, emphasis in italic, struck text struck, code spans in the finished green, and list, task and quote markers, fences and link destinations in the secondary ink. A link's label stays plain, since an underline in `toy` means a click opens it. Code only ever uses the two inks and the finished green, never the terminal's faint or its own palette, so it keeps 4.5:1 on the raise. Lists use `•` or their numbers in the secondary ink. A quote gets a `▎` in the rule's color and italic text. A table is drawn in light box-drawing characters in the rule's color. A link is underlined in the link blue and is an OSC 8 hyperlink. A heading is bold, and the first level is underlined too. An @mention is bold in the agent's own color.

**A code block copies with a click,** as the Mac's Copy Code button does. Its header is the block's first line, on the raise: the language, or "Code" when it names none, as the Mac labels it, in the secondary ink, and `❐ Copy Code` in the secondary ink at the other end, a column in from the raise's edge, as the language is. A click on `❐ Copy Code` copies the code as it was written, without the wrapping `toy` adds or the margins a terminal's own selection picks up, and all of it even when its message is folded. The words turn to `✓ Copied` in the finished green for 1.5 s, ending in the same column, then go back. The keyboard stays where it was, as with any click in the transcript. When the header runs short, the language is cut short first, then "Copy Code" goes and `❐` stays. Copying goes through Starling's `Clipboard.copy`: `pbcopy` on your own Mac, tmux's buffer inside tmux, and OSC 52 over SSH. The reader's code blocks copy the same way.

**Blocks get a blank line between them,** as the Mac puts the same space between each of its blocks: paragraphs, headings, quotes, code, tables and rules, and a list before and after it. A list's items sit line under line while each fits on one, and when any of them wraps, every item in that list gets a blank line before it, so a long item never runs into the next. A nested list counts as part of its parent's list.

**Images** draw at full fidelity with the kitty graphics protocol or iTerm2's inline images, in a box up to 36 columns by 8 rows that keeps their shape. Several sit side by side, each up to 24 by 6, two columns apart, wrapping when they don't fit. Elsewhere they're half-block thumbnails in the same boxes, each cell holding two pixels. Only the pictures show, with no name or size under them. A picture the server has sized holds its final cells while it loads, on the raise, so nothing under it moves when it lands. Once it's taken 300 ms, a spinner and its name in the secondary ink sit on its middle row, centered with at least a column inside each side, and the name cut in the middle to fit, as [the viewer](#the-viewer) shows a slow picture. One without a size shows its name on one row until it loads. While the message is selected, the status bar's `v view` shows them large in [the viewer](#the-viewer), and its actions' Open `o` opens the first in Preview. A click on a picture shows it in the viewer too. With 16 colors or none, images are files.

**Files** are chips on the raise, one a line: `▤`, the name in ink, cut short in the middle, and its kind in the secondary ink, such as "PDF document". `o` opens one with Quick Look.

**Reactions** are chips on the raise, as the Apple apps' `TranscriptReactionPill`: a space, the emoji, then up to three reactors as [the stack](#the-stack), in the order they reacted, then `+2` in the secondary ink for the rest, and a space. The stack's own half cell of edge is the gap after the emoji, so `👍` with Ada, Lead and Kit takes 11 columns. Chips sit two columns apart and wrap.

**Landing.** A channel opens where ToyBoxClient's `TranscriptLanding` says, as the web and the Apple apps do: at the New line when more than eight messages are unread, otherwise at the end. A request below the fold is a click on the composer's `? Input needed` away, or ⌃R, as the Mac's Input Needed capsule reveals it.

**Following.** The transcript follows the newest message. Scrolled away, a pill on the raise at the far end of the presence row counts what arrived below, as in `↓ 3 new`, or offers `↓ Latest ⌃J`. The Mac puts its Jump to Latest beside who's working in the same way, so the pill never covers a message, and presence is cut short two columns before it. A click or ⌃J goes to the newest message. A transcript shorter than the screen starts at the top, on the frame's second row, as the Apple apps and the web lay one out.

### Browsing and finding

![Browsing at 96 columns, with Ada's bookmarked message selected: the selection's fill and the accent bar run beside it, and its actions are open under it, Reply to Ada, Copy Message and Remove Bookmark, each with its key, and scrolled away, `↓ Latest ⌃J` sits at the presence row's far end. Beside it, ⌃F with "hero" typed: the presence row has become the find field, each match in view sits on the selection's fill and the current one on the accent, and the field's end reads "1 of 4", the first match in view being the current one.](browse-find.png)

Esc, or ↑ from an empty composer, leaves the composer and selects the newest message. The message you're on gets the selection's fill and the accent bar in the transcript's first column, beside every row it covers. `j` and `k` move by message, as ↓ and ↑ do, and ↓ on the newest message goes back to the composer.

Enter opens the message's actions in a menu under it, or above it when there's no room. It's a raised panel with a rounded rule border that lines up with the message's text, or ends at the right margin under yours, and covers the rows under it. Each row is the cursor's column, a space, the action's key in bold, two spaces and the action, with two columns after the longest. The first row starts selected, and the key works without the menu too. [A right-click](#the-frame) on a message opens the same menu at the pointer. Esc closes it, and so does a click outside it, as [a click](#the-frame) says.

| Message | Actions |
| --- | --- |
| An agent's | Show all `⏎` when it's collapsed, Reply to Ada `r`, Copy Message `c`, Bookmark `b` or Remove Bookmark, View Picture `v` or View Pictures when it has any, and Open `o` for its first attachment |
| Yours | Copy Message `c`, Bookmark `b`, View Picture `v` or View Pictures, and Open `o` |
| Not sent | Retry `r`, Copy Message `c`, and Delete `d` in red |
| A removed agent's | Copy Message `c` and Bookmark `b`, since nobody's there to reply to |

A message with code adds Copy Code `y` after Copy Message. It copies every code block in the message, in order with a blank line between them, and each block's header shows that it was copied, as a click does.

Reply puts `@ada ` at the start of the draft and gives the composer focus, keeping whatever was written.

⌃F turns the presence row into a field, closing a drawer first so nothing covers it. As you type, it lands on the first loaded match, as the Mac does, and counts it among every match in time order. A match that turns up in older history comes before it, so the count can read `2 of 11`. While it's open no message is selected, so every match in view can sit on the selection's fill. The current match sits on the accent in bold, in whichever of the canvas's color and the foreground contrasts more with it: the canvas's on a dark theme, and the foreground on a light one, where the accent deepens. If neither keeps 4.5:1, the accent moves away from that ink until it does. The field ends with `3 of 5`, the keys that move between matches, and `⎋ close`. Esc closes it and leaves you browsing on the current match's message.

F2 switches between All Messages and Your Messages, the Apple apps' words. Your Messages keeps your messages, the agents' messages to you, and your bookmarks. Coordination between agents and system changes stay in All Messages. While it's on, the status bar says so after the channel's name, and `F2 all messages` leads its keys.

## The request

![A request in three moments at 96 columns. Waiting: Lead's message with "? Needs your reply" in amber, on the amber wash with its edge, three chips numbered in amber, and "Press 1–3, or type a reply". Answered: the tag reads "✓ Replied", the wash is gone, "Ship B" sits on the right, and the presence row shows Lead briefing Ada and Iris. Then Lead's reply to Ada and Iris, with reactions from both.](request.png)

| Part | Is |
| --- | --- |
| The tag | `? Needs your reply` in bold amber after the time. It becomes `✓ Replied` in the secondary ink once you've answered. |
| The wash | The request's amber wash behind the body, with a blank row above and below, and a `▎` edge in amber at 3:1 |
| Quick replies | Chips on the raise, each with its number in bold amber, wrapping as the width needs. Its number sends one from an empty composer, and a click on a chip sends it with or without a draft. |
| Several open | While more than one request is open, a reply answers them all, so a chip joins your draft instead of sending, as in the apps: `+` in the secondary ink follows its words, and its number or a click adds them to the draft, after a space, and gives the composer the keyboard. The numbers run on across the open requests, oldest first, so each key picks one chip: with two replies each, the first request's are 1 and 2 and the second's 3 and 4, up to 9. Each request's hint names its own numbers, as "Press 3–4 to add to your reply". |
| The hint | "Press 1–3, or type a reply" in the secondary ink. It teaches the keys, which nothing else shows, and leaves out clicking, since the chips already look like something to press. |
| The composer | Its placeholder becomes "Reply to Lead, or @mention an agent", and its bottom edge ends with `? Input needed`. ⌃R jumps to the request. |

## The composer

![The composer four ways at 140 columns. Empty with a request open: the accent border, the tray on its top edge, "To Lead" and "? Input needed" on its bottom edge, and the cursor at the start of the placeholder. Mentioning: "Looks great @i" with the mention menu above it showing Iris, Kit and Pixel with their roles, then "Creates and starts a new agent", while the bottom edge warns that no one will be notified yet. In light, with "@zed" in a two-line draft: the bottom edge warns "! No one will be notified" in amber. Last, two pictures attached to an empty draft as chips above it, with "⌫ remove" after them.](composer.png)

| Part | Is |
| --- | --- |
| The field | 1 to 6 lines inside a rounded border, which is the accent while the field has focus and the rule's color otherwise. A longer draft scrolls inside it. |
| The placeholder | "Message #launch-site, or @mention an agent", or "Reply to Lead, or @mention an agent" while a request is open. Both are the web's words, in the secondary ink. |
| The cursor | The terminal's own cursor, set to a bar with DECSCUSR, so it blinks without `toy` drawing a frame. A click in the field puts it where you clicked. |
| A selection | ⇧ with any move selects, as in a Mac text field, and typing, pasting or ⌫ replaces it. ⌘C copies it and ⌘X cuts it where the terminal passes those keys on, as Ghostty does when it has nothing of its own selected. The selected words keep their ink on the selection's fill, as the row you're on does, and the cursor hides until the selection ends, as on the Mac. With 16 colors and none, they're in reverse video. Every field selects the same way. |
| The tray | On the top edge. The newest artifact with a count of the rest and the preview's address start at the left, and the tasks done with their diff hold the far corner, as `? Input needed` holds the bottom's. Each one is a link and opens its thing. |
| The audience | On the bottom edge, as the Apple apps' audience pill: up to three recipients as [the stack](#the-stack), then "To" in the secondary ink and the names in bold ink, from the same rule delivery uses. When the mentions match no one, it reads `! No one will be notified` in amber, as the Apple apps do while a mention is still being typed. |
| Attachments | Pictures attached to the draft sit inside the field above it, side by side as the transcript's file chips, two columns apart and wrapping: `▤`, the name in ink and the size in the secondary ink, on the raise. They don't count toward the field's 6 lines. While the cursor is at the draft's start, `⌫ remove` follows the last chip, and ⌫ removes it. A click on a chip removes that one. One that can't be read is red, led by `!`, as the Mac's "must be reattached". A file that can't be attached says why on a red line led by `!` above the draft, where the Mac puts its notices, until the next key. |
| The request | `? Input needed` in amber at the bottom edge's far end while a request is open |

**The edges' words sit one space in from the corners,** so they line up with the draft: `╭ ▤ Hero directions +1 ─ localhost:5173 ──── Tasks 1/5 +686 −59 ╮` above it, and `╰ To Lead ──── ? Input needed ╯` under it. The tray never shows a stub. When it doesn't all fit, it gives up, in this order, until it does:

1. The tasks' diff, leaving `Tasks 1/5`
2. The preview
3. The end of the artifact's title, cut with `…` to no fewer than 16 columns
4. The artifact

The tasks go last. The preview and the tasks show whole or not at all. At 50 columns that leaves `╭ ▤ Hero directions +1 ──── Tasks 1/5 ╮`.

**The mention menu** opens above the field as you type `@`, with ToyBoxKit's choices and words. It's a raised panel with a rounded rule border. Each row has a tile, the name in bold and the agent's role in the secondary ink, or "Onboarding" before it has one. The first row is selected and Tab completes it. Everyone comes first, with "Notify everyone in the channel". A name nobody has offers itself last, on a `+` tile, with "Creates and starts a new agent".

## Presence

Presence takes the row above the composer:

- First, [the stack](#the-stack) of who's working, up to three, in roster order, where the iPhone puts it, and a space.
- Then who's working, said once in the iPhone app's words: `Ada is working`, `Ada and Iris are working`, or `Ada and 2 others are working`. Names come in roster order, as the stack does. This phrase shimmers, and it's the row's only motion.
- With one agent working, the status they wrote follows after a `·`: `Ada is working · Wiring the waitlist form`. With more, or with no status of their own, the phrase stands alone, so the row never says "Working" twice. The overview says what each one is doing.

**Resting the pointer on the row lists who's working,** each whole, as [the overview's members](#the-overview) show one, so a narrow terminal, where the overview is a drawer, still tells you what each agent is doing. It opens upward from the row, its left edge on the stack's, 40 columns wide at most, and lists each working agent in roster order with a blank row between them. It's the member popover's panel and rows, and it follows the same pointer rules.

A status keeps the case its agent wrote it in, and stays still in the secondary ink. A compact transcript says who's working but not on what. While `toy` is disconnected the row reads "Status unavailable while disconnected", as the Apple apps do. Through a reconnect, presence holds what it last knew.

## The overview

![The overview as a drawer over a dimmed 140-column frame, and docked at 200 columns in light. It holds the purpose and folder, the preview link, then Team members with Lead waiting for your pick, Ada and Iris working with shimmering statuses, Kit idle with her role, and Pixel's error in red. Then the Task list with 1/5 and the diff, and the tree of tasks with their marks, times, diffs, artifacts and owners' avatars.](overview.png)

| Section | Holds |
| --- | --- |
| The top | The purpose, clamped to three lines, then the folder in full, cut short in the middle when it's too long, and the preview's address as a link. A server's home isn't this Mac's, so `toy` never shortens a path to `~`. With no purpose, it reads "No purpose defined yet." |
| Team members | The count, then each agent's tile and bold name with their status under them. A working agent has a spinner and a shimmering status. A waiting one has "Waiting for your pick" in amber, with `◷ 8m` at the row's end. A wait can also have a time it checks again and a command it waits on, and the row's end shows whichever it has, in that order: `◷ 8m`, then [the terminal](#the-folder), a space apart. An agent with an error has `!` and the error in red. An idle one has its role in the secondary ink. `+ Add an agent` ends the list. |
| Task list | Done over total and the diff, then the tree, indented 2 columns a level. Each task has its mark, its title (done tasks in the secondary ink), cut short a column before its owner's inline avatar at the row's end. Your own tasks end with yours. A detail line under it gives its children done, its time as `◷ 42m / 18m` with the check-in, its diff, and its artifact as a link. A parent follows ToyBoxKit's disclosure, so one with nothing in progress starts folded, and its detail line begins `▸ 1/2`. |
| Artifacts | `▤` and the title, underlined, then the kind, who shared it and when, in the Mac's words, as in `5 min. ago` |
| Routines | `◷` and the title, then the schedule in words, as in "Weekdays at 9:00 AM", then the cron line. Like the other clients, it doesn't show the next run. |

A rule separates the sections. The empty states are the web's: "No tasks yet.", "No artifacts shared yet." and "No routines scheduled yet."

**Team members, the Task list, Artifacts and Routines collapse to their headings,** as the Mac's sections do.

- **The heading's mark** sits at its end, after the count and the Task list's diff, as the Mac puts its chevron there, so the title never moves. It's `▾` in the secondary ink while the section is open and `▸` while it's collapsed, and it's always there, as the web's chevron is, since a terminal has no hover to reveal it and a mouse user needs to see that a heading collapses.
- **A collapsed section** keeps its heading line whole: its title, its count, as `5` or `1/5`, and the Task list's diff. Everything under it goes, and the next section's rule follows after the usual blank row.
- **Each heading is a row that does something,** so `j` and `k` stop on it, Enter collapses or opens it, and the status bar reads `⏎ hide` or `⏎ show` there, the Mac's Hide and Show. A click anywhere on its line does the same and leaves the cursor on it, as a click on any row does.
- **The rows inside a collapsed section** aren't stops, so `j` and `k` pass over them. Whatever shows you a row inside one opens its section first: choosing an agent or a task in the palette, and the tray's Tasks.
- **The collapsed set** holds while `toy` runs, across channels, servers and the drawer, as the Mac keeps one set for its window. Nothing is saved, so every launch starts with all four open. In a drawer and under 25 rows the sections collapse the same way, and a collapsed one is how to fit the Task list under a long team.
- **Collapsing and opening happen at once,** as a parent task's fold does, and the sections below move up or down in the same frame.

**Resting the pointer on a team member shows them whole,** since a long status is cut short in the row. It's a raised panel with a rounded rule border, 40 columns wide at most, with a column and a blank row inside each edge, and it holds the row as it is, unclipped: the avatar, the name in bold, then the status wrapped under the name, a working one with its spinner and shimmer, a waiting one in amber, an error with `!` in red, and an idle one's role in the secondary ink. A wait has up to three parts, and the popover shows whichever the status has, in this order, each on its own lines: the message, in amber as in the list, when it checks again as `◷ 8m` in the secondary ink, and the command it waits on, as [the terminal](#the-folder), a space and the command in ink, wrapped. The row keeps its summary: the message, with `◷ 8m` and the terminal at its end. It updates as the status does.

- **Where:** beside the overview, a column left of its edge, its top border on the member's first line and moved up as far as it needs to stay above the status bar. Where fewer than 30 columns are free there, as in a 58-column drawer, it opens under the row inside the overview, as wide as the overview less a column each side, so no cut-off row peeks out beside it, or over it without room under it, and where neither holds it whole, it rises over the row only as far as it needs to.
- **The pointer:** it opens after the pointer rests half a second, and crossing into it within 0.3 s keeps it open, as [a channel's inbox](#a-channels-inbox) does. It holds nothing to click, so it takes no clicks, and its rows don't light.
- **The keyboard:** the overview's cursor acts as the pointer does. Resting on a member for the same half second opens it beside them, once it's open, moving to another member moves it there at once, as Quick Look follows the selection, and moving off the team or leaving the overview closes it, as Esc does. It never takes the keyboard, so `j`, `k` and the arrows keep moving.

→ from browsing gives the overview the keyboard, and ← gives it back. The row you're on gets the selection's fill and the accent bar in the column inside the rule, as when browsing, and `j` and `k` move only between rows that do something. Enter does a row's one action, or opens its actions when it has several, as [Managing channels](#managing-channels) describes. The status bar reads as [the bars](#the-bars) say.

## The reader and the keys

![The keys panel over a dimmed 140-column frame, in two columns: Writing, Reading and Moving, each key in bold. Beside it, the reader in light: Launch copy, with its kind, author and age and "⎋ back" in its header, and the Markdown below at a reading width, with headings, a list, a quote and a table.](keys-reader.png)

**The reader** takes the transcript's place. Its header has `▤`, the title in bold, the kind, author and age in the secondary ink, and `⎋ back` at its end. The artifact is laid out at 80 columns at most, centered. Its Markdown draws as the transcript's does, and its images draw as images. An artifact it can't draw shows the Mac's words, centered, as an OSC 8 link in the link blue: "Open in Browser" for SVG and HTML, and "Open in Default Application" for anything else, with the address under it in the secondary ink. A click opens it, which Mutation does in a tab beside `toy`, and so does `o`, which joins the status bar's keys. Esc returns to the same place in the transcript.

**The keys** panel opens with `?` from an empty composer, or from anywhere but a field. It lists the keys that matter where you are, grouped under Writing, Reading and Moving, in two columns from 90 columns and in one below that. Each key is in bold, right-aligned to its description.

### The viewer

![The viewer at 140 columns. In Ghostty's dark theme, Pixel's hero-directions.png large on a raised panel over the dimmed frame, under a header reading "Pixel", "hero-directions.png · Today at 8:25 PM" and "⎋ close", with "o open" and "⎋ close" in the status bar. In Terminal.app's light theme, the second of Ada's two pictures as half blocks filling the panel, its header ending "2 of 2", and "←→ pictures" leading the status bar's keys.](viewer.png)

**The viewer** shows a picture as large as the terminal allows, over everything above the status bar, which dims as it does under the palette. A click on a picture opens it, and so does `v` on a message with pictures.

| Part | Is |
| --- | --- |
| The panel | On the raise with a rounded rule border, two columns in from each side, a row below the top and a row above the status bar, so the dimmed frame rings it. A click outside it closes it. |
| The header | The Mac's toolbar in a row: the sender's name in bold, then the picture's name, when it was sent and, with several, which one, in the secondary ink, as in "signup-done.png · Today at 9:40 AM · 2 of 2". `⎋ close` sits at its end, and a rule runs under it. Where the row runs short, the time goes first, then the picture's name is cut short at its end, so the sender, "2 of 2" and `⎋ close` always show. At 58 columns the status bar has no room for `←→ pictures`, so the count is what says there are more. |
| The picture | Centered in the space under the rule, less two columns a side and a row above and below. It keeps its shape, worked out from the cell's size in pixels, and grows as large as the space allows. Where it draws as an image it never grows past its own pixels, as the Mac's never upscales. As half blocks it fills the space, since at two pixels a cell, that's where large helps most. |
| Moving | ← and → move between the message's pictures, stopping at the first and the last. In the viewer they never move between panes. |
| Keys | `o` opens the picture in Preview, as the Mac's Open in Preview does. Esc, or `v` again, closes it, back where you were. The status bar stays bright and reads `←→ pictures` when there are several, then `o open` and `⎋ close`. |
| Motion | The frame dims over 120 ms, as under the palette, and the panel appears at once. With reduced motion, both at once. |
| Loading | A picture that takes longer than 300 ms shows a spinner and its name where it will go |

With 16 colors or none there are no pictures to view, so `v` isn't offered, and a click on a picture's file chip opens it in Preview, as `o` does.

## The palette

![The palette over a dimmed 140-column frame, in dark with nothing typed and in light with "her" typed. With nothing typed it lists recent channels with their attention, then actions with their keys, artifacts, agents and tasks under their own headings. With "her" typed it narrows to Hero directions, then Design the hero, then Check for Updates…, whose letters only match in order, with the matched letters in bold.](palette.png)

| Part | Is |
| --- | --- |
| The panel | 72 columns, or the width less 4, centered, with its top at 14% of the height. It sits on the raise with a rounded rule border, and everything under it dims to 45%. |
| The field | `›` in the accent, then the query, or "Channels, actions, artifacts, agents and tasks" in the secondary ink |
| The list | Groups for Channels, Actions, Artifacts, Agents and Tasks, under headings in bold secondary ink. Each row has its avatar or glyph, its title and, at its end, its detail. A channel's and an agent's avatar is the one the list and the overview draw, inline: an image where images draw, and the tile only where they don't. The detail is a channel's attention and server, an action's key, an artifact's kind and author, an agent's status. Actions use the Mac's command words, as in "New Channel…", "Find…", "Jump to Input Needed" and "Your Messages". An action's glyph says what it does: `⇄` for Your Messages, `/` for Find…, `↓` for Jump to Latest, `?` in amber for Jump to Input Needed, as the request's own mark, `»` in amber for Next Channel Needing Attention, `›` and `‹` for Next and Previous Channel, `▸` for showing or hiding a pane, `+` and `✎` for making and editing, and `↻` for Check for Updates… and Restart to Update. |
| The selection | The selection's fill with the accent bar, starting on the first row |
| Matching | Letters match in order, ranked as the Mac ranks its channels: the whole title, then a prefix, then a contained word, then letters in order. With a query, the groups follow their best match, so the selection starts on the best match of all. The matched letters draw bold, on the selected row too. With no match, a centered "No matches". |
| The footer | `↑↓ choose`, `⏎ open` and `⎋ close` |

With nothing typed, the palette lists recent channels first, in the Inbox's order, then the actions. So ⌃K then Enter takes you to the channel the Inbox would show first.

### Updating

**Check for Updates…** is an action in the palette, in the Mac's words, with `↻` and the running version, as `0.1.1`, at its end. It runs what `toy update` runs, in the background, and `toy` never checks unless asked. What it's doing shows in the status bar, three columns before the total, in `toy update`'s words, and the keys give way to it as they do to a narrow bar:

| State | Shows | For |
| --- | --- | --- |
| Checking | A spinner and "Checking for updates…" in the secondary ink | Until it knows |
| Updating | A spinner and "Updating to 0.1.2…" in the secondary ink | Until it's installed |
| Up to date | `✓` in the finished green and "toy 0.1.1 is up to date" in the secondary ink | 5 s |
| Updated | "Updated to 0.1.2" in ink, then `↻ Restart` in bold ink. Where there's no room for both, only `↻ Restart` shows. | Until you restart or quit |
| Failed | `!` in bold red and why, in ink, in sentence case without a period, as in "Couldn't find the newest release", "Couldn't download 0.1.2", "0.1.2's download isn't signed as dev.toybox.toy" or, for Homebrew's, "Homebrew installed toy, so run brew upgrade toy". It's cut with `…` at its end only where it doesn't fit. `toy update` says the whole sentence. | 8 s |

Choosing it again while it runs does nothing. Once an update is in, the palette's action becomes **Restart to Update**, with `↻` and the new version in the finished green, leading the actions.

**Restart** is a click on `↻ Restart` or Restart to Update. `toy` saves the draft, puts the terminal's modes back and starts the new version in its place. The terminal stays on the alternate screen, so the last frame holds, with a spinner and "Restarting…" in the update's place, until the new version's first frame replaces it, and the shell never flashes between them. The new version opens the same channel, with its draft and the composer focused, as launching into that channel does. If it can't start, the old one carries on and reads "Couldn't restart, so open toy again to use the update" with `!`. Starling's `UpdateStatus` draws all of this, so every app built on it says the same.

## Managing channels

![Managing channels four ways. New Channel over a dimmed 140-column frame in dark: Server, Name with "Pricing page" typed and the accent bar beside it, Purpose showing its prompt in a three-line well, then Lead model, Reasoning and Context with their choices, and "⏎ create ⇥ next ⎋ cancel". Add Agent at 96 columns in Terminal.app's light theme, with "Iris" typed and "Another agent is already mentioned as @iris." in red under it, so "⏎ add" is dimmed. The overview at 140 columns with Ada's row selected and her actions open under it: Reply to Ada, Edit Agent… and Remove Agent… in red. At 58 columns, "Remove Ada?" with the Mac's consequence and "⏎ remove" in red.](manage.png)

**Forms.** New Channel (⌃N, or `+ New channel`), Edit Channel, Add Agent (`+ Add an agent`) and Edit Agent are one form, in the Mac's words. It's a panel 68 columns wide at most, centered on the raise with a rounded rule border over a frame dimmed to 45%, as the palette is. It opens with a bold title, the channel's or agent's tile before it when editing, and the Mac's subtitle in the secondary ink, as in "The lead starts right away and adds specialists as needed." Each field's label sits in the secondary ink in a column as wide as the longest label the form can show, plus 2, counting Reasoning and Context before they appear, so the wells never move when a model's options load. The field beside it is a well of the canvas's color.

| Field | Is |
| --- | --- |
| Text | One line, with the Mac's prompt in the secondary ink while it's empty, as "Required" for a name |
| Long text | Purpose and Role: 3 lines, growing to 6 and then scrolling, with the Mac's prompt wrapping as text does. ⇧⏎ adds a line. |
| Choice | Server, Lead model, Model, Reasoning and Context, with `▾` at the well's end. ← and → step through the choices, and Space opens them in a menu that typing narrows. The menu is a raised panel right under the well, its left edge on the well's and at least as wide, and it opens above the well when there's no room below. Its first row is `›` in the accent and what you've typed, over a rule, as the palette's field is, and the matched letters in the choices draw bold. |
| Read-only | Working directory, in ink two columns after its label, outside the labels' column |

The field you're on has its label in ink, the accent bar at the panel's edge, and the cursor. ⇥ and ⇧⇥ move between fields. Under a field, ToyBoxKit's violation reads in red after `!`, as in "Another agent is already mentioned as @iris." Otherwise its help reads in the secondary ink, as in "Mentioned as @ada. Names are unique in this channel." and "Model changes apply the next time Ada works. Its history is kept."

The footer holds `⏎ create`, `⏎ add` or `⏎ save`, then the field's own keys, then `⎋ cancel`. Enter sends the form from any field. Its word is in ink while the form can be sent, and its key and word dim to the secondary ink while it can't: with an empty name, no model, a violation, or an edit that changes nothing. While it sends, the key becomes a spinner and "Creating…", "Adding…" or "Saving…", and the fields hold still. A failure keeps everything you typed, says why in red above the footer, and puts the cursor back where it was. While the channel is disconnected, "Your edits are kept. Save them when the channel connects." sits above the footer in the secondary ink. New Channel shows Server only when there's more than one, and opens the channel it makes.

**Asking first.** Remove Agent…, Delete Channel… and Delete Routine… ask in a panel 58 columns wide at most: the Mac's question in bold, as "Remove Ada?", its consequence in the secondary ink, then `⏎ remove` or `⏎ delete` with the word in bold red, and `⎋ cancel`. While it sends, the key becomes a spinner and "Removing…" or "Deleting…". If it fails, the title becomes "Couldn't Remove Agent", and the footer offers only `⎋ close`. As on the Mac, removing an artifact and pinning or archiving a channel happen without asking.

**Actions.** A row in the overview with one thing to do does it on Enter. The lead starts a reply, a parent task folds or unfolds, the purpose opens Edit Channel, the preview's address opens in the browser, and `+ Add an agent` opens Add Agent. A row with more opens its actions in the transcript's menu, under the row, or at the pointer on [a right-click](#the-frame), and each action's key works without the menu too:

| Row | Actions |
| --- | --- |
| An agent | Reply to Ada `r`, Edit Agent… `e`, and Remove Agent… `d` in red |
| An artifact | Open Artifact `o`, Copy Link `c`, and Remove from Channel `d` in red |
| A routine | Run Now `r`, and Delete Routine… `d` in red |

The channel's own actions are in the palette, in the Mac's words: Edit Channel…, Pin Channel or Unpin Channel, Archive Channel or Unarchive Channel, and Delete Channel…. An action that ends in `…` opens a form or asks first.

## Motion

**One clock drives every motion, and it ticks only while something moves.** Every spinner reads the same clock, so all of them turn in step, the way the web aligns its arcs to one timeline. Motion pauses while the terminal isn't focused and picks up where it left off. With reduced motion (`--reduce-motion`), nothing travels or fades, as the table says.

| Moment | What moves | Timing | Reduced motion |
| --- | --- | --- | --- |
| **Working**, beside an agent in the overview | The spinner steps through ten braille frames | One turn every 1.5 s, 150 ms a frame | `⋯`, held still |
| **Working shimmers** | A highlight five cells wide sweeps from the secondary ink to ink and back, along who's working above the composer and along a working agent's status in the overview | A cell every 50 ms, resting 18 cells' worth between sweeps | None: the text stays in the secondary ink |
| **A message arrives** | Its row fades in from the canvas to its own colors, and its avatar steps through 25, 50, 75 and 100% opacity | 240 ms, ease-out cubic | It appears |
| **Scrolling by a key** | A jump the keyboard asks for, such as a page, ⌃J to the latest, ⌃R to the request or find's next match, springs to its target in whole rows. A new input retargets the spring without stopping it. The wheel and the trackpad never spring: each step lands in the frame it arrives in, in every list, transcript and field, since the hand is already the motion and a spring would only make it lag. | Critically damped, about 0.2 s | It jumps |
| **A drawer** | It slides in from its edge in whole columns as the transcript dims | 180 ms in with ease-out cubic, 140 ms out with ease-in | It appears, and the transcript dims at once |
| **The palette, the keys, the viewer, a form or a question** | Everything under it dims, its images in one step | 120 ms | At once |
| **A count changes** | It steps through the numbers between, then flashes from ink back to its color | 40 ms a step, then 400 ms | It changes |
| **An attention mark arrives** | It flashes from ink to its color | 300 ms | It appears |
| **Answering a request** | The chosen chip takes the selection's fill at once, as a pressed button does, and holds it while your reply goes. Once your reply is on its way, the wash fades to the canvas, the tag cross-fades from `? Needs your reply` to `✓ Replied`, and the quick replies close up as the fade ends. The status bar's Inbox takes its next mark, `•` or none, when no channel waits on you any more. | At once, then 300 ms | All at once |
| **Reading from an inbox** | What a click or Enter read fades into the panel, then the messages under it close up. Reading the last closes the inbox as the fade ends. | 200 ms, ease-out | They go at once |
| **Sending from an inbox** | The inbox closes at once, and its row's mark becomes `✓` in the finished green, then settles back to the channel's own | 2 s, then at once | The same |
| **The cursor** | The terminal blinks its own bar | The terminal's own rate | A steady bar |

The spinner and the shimmer are the only motions that last. A shimmer frame changes about a dozen cells, which comes to a few hundred bytes. A spinner's frame changes one cell per agent, about seven times a second. Nothing else draws until something changes.

## The details

- **The tab's title** is `? 3 · Launch site` while three channels have something for you and one waits on your reply, or `• 2 · Launch site` while two only hold messages for you: the Inbox's mark, then how many channels it holds, since the tab is what you see of `toy` from elsewhere. A finished channel alone leaves it unmarked, as it leaves the Inbox. It's `Launch site` otherwise, or `toy` with no channel open. A reader or form doesn't change it. The terminal's progress indicator (OSC 9;4) spins while agents work in the open channel and clears when they stop.
- **Notifications** follow the Mac's rules and ToyBoxKit's words. They fire only while the terminal isn't focused, for any channel, the open one included, since you aren't reading it. Each one's title is the channel's name. A new request's body is `ChannelNotification.Content(request:)`: the request's words as plain text without its leading mentions, or "Your team is waiting for your reply." when it has none. Finished tasks read "All tasks completed", and only while the channel has unread messages past them. A channel notifies once for each new request or completion, as the Mac's policy keeps it: never for what it held when its server first loaded, and after a reconnect only for what arrived while `toy` was away. Names and text are cleaned of controls before they go out.
- **Fields hold one line or grow,** by what they're for. Find, the list's filter, the palette and a form's short fields, such as Name, hold one line, so ⇧⏎ does nothing there and Enter does the field's thing. The composer, a request's reply, and a form's Purpose and Role grow a line at a time to their limits, and ⇧⏎ adds a line. Every one edits and selects the same way.
- **An empty channel** reads "Your lead is getting started" over "Send a message or type @ to add a member", the web's words.
- **Times** are ToyBoxKit's `ChannelActivityTime` in the channel list, and the clock time, "8:30 PM", in a transcript header, as the Apple apps show them.
- **Words** are the web's and the Apple apps' throughout, including "Inbox", "Mark as Read", "Message the team", "You’re caught up", "Needs your reply", "Replied", "Input needed", "No one will be notified", "Team members", "Task list", "Add an agent", and "Status unavailable while disconnected".

## What this needs from Starling

- **The terminal's colors.** OSC 10 and 11 in the launch probe, mode 2031 for theme changes and focus events to ask again, and macOS's appearance when the terminal doesn't answer.
- **Color depth.** Truecolor, 256 and 16 colors, and none, with each style stepped down as [Fewer colors](#fewer-colors) says, and SGR 7 for reversed tiles.
- **Widths that match the terminal.** Every emoji is placed with an explicit cursor move after it, so a terminal that disagrees about its width can't shift the rest of its line.
- **The cursor.** The real terminal cursor placed in the composer, with DECSCUSR's bar, steady under reduced motion.
- **Blends.** Styles whose colors mix toward the canvas, for arrivals, drawers and dimming, computed per frame without allocating.
- **One clock.** A frame clock that ticks only while a motion is live, at the rate that motion needs: 150 ms for spinners alone, 50 ms for a shimmer, 60 frames a second for springs and fades.
- **Images.** The kitty graphics protocol with Unicode placeholders, so an image is cells, trusted only where the terminal answers the placeholder feature query or is Ghostty or kitty. iTerm2's inline images for attachments elsewhere where they're spoken. Half blocks from ImageIO otherwise. The cell's size in pixels (`CSI 16 t`, and again on every resize), images that keep their transparency, and an image's variants told apart by the placeholders' foreground color.
