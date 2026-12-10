<p align="center"><img src="docs/logo.png" alt="The toy logo: a cream speech bubble with a magenta prompt and a green cursor, under a green antenna, on a charcoal plate" width="200"></p>

# Toy Box CLI (`toy`)

`toy` is a super fast TUI client for [Toy Box](https://github.com/lostintangent/toy-box) channels. It lets you navigate all of your channels, read and respond to messages, view attachments and artifacts, and follow along with team progress. It’s meant to act as a companion to the web and the [macOS and iOS apps](https://github.com/lostintangent/toy-box-apple), so you can enjoy the goodness of Toy Box from the comfort of your [favorite terminal](https://github.com/lostintangent/mutation) 🖥️

<p>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.png">
  <img src="docs/hero-light.png" alt="toy in a Mutation window: the channel list with Mac Studio and Mac mini and their pinned channels, the Workshop channel open with Pixel's two floor plans, your reading-nook picture and the lead's request with three quick replies, and the overview's team and tasks on the right">
</picture>
</p>

> 💡 The `toy` CLI is built with Swift, using a bespoke TUI framework called [Starling](https://github.com/lostintangent/starling). The use of Swift allows it to share all the core channel logic with the Toy Box clients for macOS/iOS, and therefore, make it slightly easier to maintain the suite of apps.

## Installation

> ℹ️ Currently, the `toy` CLI only works on macOS 27+, but I intend to port/migrate it to Linux/WSL2 once there’s enough interest in doing that.

Simply run the following script in your terminal, which will install the latest release into `~/.local/bin`. 

```sh
curl -fsSL https://raw.githubusercontent.com/lostintangent/toy-box-cli/main/scripts/install.sh | sh
```

Moving forward, you can simply run `toy update`, or pick Check for Updates… in toy's command palette (⌃K), to update it as new releases come out 🚀

## Basic Usage

Once installed, simply run `toy` in your terminal, which will auto-detect your locally running Toy Box server, and open the top channel. If you want to connect to a specific Toy Box server, simply run `toy <url>`. That’s it! Once running, you can use either your mouse or keyboard to navigate channels, the transcript and overview, just like you would from the Toy Box web or native macOS/iOS clients.

| Key | Does |
| --- | --- |
| ⏎, ⇧⏎ | Send, new line |
| 1 to 4 | Answer the request, from an empty composer |
| ⎋, or ↑ from an empty composer | Browse messages, where j and k move, ⏎ offers actions and ↓ past the newest comes back |
| ⌃K | Commands |
| ←, → | Move between the channel list, the messages and the overview, from an empty composer or when you're not typing |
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

⌃B is tmux's prefix, so press it twice to show or hide the channel list, or reach it with ← from an empty composer.
