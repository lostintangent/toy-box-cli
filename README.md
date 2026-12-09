<p align="center"><img src="docs/logo.png" alt="The toy logo: a cream speech bubble with a magenta prompt and a green cursor, under a green antenna, on a charcoal plate" width="200"></p>

# Toy Box CLI (toy)

`toy` is a fast, full-screen CLI client for [Toy Box](https://github.com/lostintangent/toy-box) channels: see what needs you across every server, read a channel's whole transcript as it happens, answer the lead in one key, and follow the team's work in the overview. It's a companion to the web and the [Mac and iPhone apps](https://github.com/lostintangent/toy-box-apple), built on the same Swift channel core.

<p>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.png">
  <img src="docs/hero-light.png" alt="toy in a Mutation window: the channel list with Mac Studio and Mac mini and their pinned channels, the Workshop channel open with Pixel's two floor plans, your reading-nook picture and the lead's request with three quick replies, and the overview's team and tasks on the right">
</picture>
</p>

It's built on Starling, the terminal UI framework that grows up in this repository.

## Install

`toy` runs on macOS 27 on Apple silicon:

```sh
curl -fsSL https://raw.githubusercontent.com/lostintangent/toy-box-cli/main/scripts/install.sh | sh
```

It installs the newest release, or the newest prerelease until there's a release, into `~/.local/bin`. `toy update` updates it the same way. To build it from this repository instead, use Xcode 27:

```sh
swift build -c release
.build/release/toy
```

## Use

```sh
toy                         # reopen your server, or try Toy Box on this Mac the first time
toy my-mac.tail1234.ts.net  # connect to another server and save it
toy --once                  # print the channel list and exit
toy update                  # update to the newest release
eval "$(toy completions zsh)"
```

`toy` opens on the channel that needs you most, with the keyboard in the composer. Press `1` to answer the lead, or write and press Enter. `?` shows the keys wherever you are, and ⌃K finds any channel, action, artifact, agent or task.

| Key | Does |
| --- | --- |
| ⏎, ⇧⏎ | Send, new line |
| 1 to 4 | Answer the request, from an empty composer |
| ⎋ | Browse messages, where j and k move and ⏎ offers actions |
| ⌃K | Commands |
| ←, → | Move between the channel list, the messages and the overview, when you're not typing |
| ⌃B, ⌃O | Show or hide the channel list, the overview |
| ⌥↑, ⌥↓, ⌥N | Previous channel, next channel, next one that needs you |
| ⌃J, ⌃R | Jump to the latest message, to the request |
| ⌃F, F2 | Find, all or your messages |
| ⌃G | Edit the draft in `$EDITOR` |
| ⌃C | Quit, keeping the draft |

`/attach <path>` or a file dropped on the terminal attaches a picture, and ⌃V pastes one from the Mac's clipboard. `--reduce-motion` holds motion still, and `--no-color` or `NO_COLOR` draws without color.

### In tmux

```tmux
set -g allow-passthrough all  # pictures and avatars, where tmux's own terminal draws them
set -sg escape-time 10        # Esc without tmux's half-second wait
```

⌃B is tmux's prefix, so press it twice to show or hide the channel list, or reach it with Esc then ←.
