# toy

`toy` is Toy Box in your terminal, a full-screen client for Toy Box channels built on [Starling](https://github.com/lostintangent/starling), our terminal UI framework, which lives in a repository of its own. The code and its tests say what `toy` does, [Measuring toy](Benchmarks/README.md) holds the speed and memory bars it meets, and [docs/design.md](docs/design.md) is how it looks and moves. When work changes a decision either doc records, update it in the same change.

## Scope

`toy` is the channels core of the Toy Box iPhone app, in a terminal: connecting to servers and their peers, the channel list with who's working and what needs you, the transcript, the composer, presence, and the overview, with creating and editing channels. Live agent sessions, screens, terminals, automations, apps, files, provider setup and push stay in the other clients, and so do native Windows, plugins and a config language. Scripting (`toy send`, `toy wait`, `--json`), an inline mode in the terminal's scrollback, and Linux builds wait until someone needs them.

## Layout

- [`Sources/Toy`](Sources/Toy) is the app, in folders named for what a person sees: `Shell`, `ChannelList`, `Transcript`, `Composer`, `Presence`, `Overview`, `Reader`, `Viewer`, `Palette`, `Management`, `Tab`, `Install` and `Design`.
- [`Sources/Main`](Sources/Main) is the `toy` executable.
- `Tests` holds `ToyTests`, the unit tests, and `E2ETests`, which drive the real `toy` through a terminal against a demo server as a person would, a file for each surface.
- `Benchmarks` holds `ToyBench`, which [Measuring toy](Benchmarks/README.md) explains.
- `scripts` builds, checks, benchmarks and releases `toy`.

## Principles

- `toy` takes ToyBoxKit, TranscriptKit and ToyBoxClient from toy-box-apple's main branch through their library products, as any client would. Every channel rule lives there, so `toy` draws what they hold and sends through them, and a rule it needs changed lands there, through Lead. Ask toy-box-apple only for tactical changes, such as making a member public or exposing a parameter it already has. A new type, option or subsystem goes in there only when the Apple apps gain from it too. Build anything else in `toy`, or ask Toy Box's server when it already knows the answer. `scripts/build.sh` checks that `toy` reaches nothing else.
- `toy` takes Starling and StarlingTesting from Starling's main branch the same way. What `toy` needs from the framework lands in Starling's repository first, through its owner, and the `toy` change that uses it bumps the pin. Starling imports nothing from Toy Box.
- Add behavior only when someone using `toy` needs it, and only within its scope.
- Every noun earns its place. Each type is a noun a person meets on screen or in the design, or a mechanism a reader already knows, and each concept has one word across the screen, the docs and the code. The folders follow the nouns, so a reader finds a surface's code by its name.
- Each piece of state lives in one place, and nothing is left over from an approach the code moved past.
- Write the newest Swift. Swift 6.4 with the Swift 6 language mode, macOS 27 and nothing older, with no availability checks. Observation for state, structured concurrency with the app on the main actor by default, value types first, and Swift Testing. Build and test from the command line. There is no checked-in Xcode project.
- Match the other Toy Box clients in behavior and words. The web's channel pane is the reference, and the Apple apps already follow it.
- Speed is a feature. A change that misses a bar in Measuring toy, or slows one, waits for the user's approval. A change made for speed shows its benchmark against main.
- Status never relies on color alone, and text keeps 4.5:1 contrast on its surface.
- Never touch real data. Test against toy-box-apple's demo server (`bun run demo` there, on port 3210), and run every `toy` you dogfood with `TOY_DATA` naming a folder of your own, so it never saves a server, a draft or pane widths into the user's defaults. You may read the user's own server, but never post to it or change it without Lead's approval of a specific scratch channel.
- Write plans, specs, designs and reviews as Markdown. Docs are durable and concise and describe `toy` as it is today, never as a log of what changed. History belongs in commit messages, and pictures live beside the Markdown that explains them.

## Shipping a change

- Edit only what your role in the channel owns, and ask its owner there for anything else. Never edit toy-box-apple, toy-box or Thrush. Lead asks their channels.
- Work on `main` in small commits, each as soon as it builds and passes, at least every 45 minutes of work. Stage only the paths you own, because teammates share this working tree, and build in your own scratch path (`--scratch-path /tmp/toy-<you>`) so builds never collide.
- Commit only what's ready to land, and push it at once with `git commit -- <paths>` then `git push`. Never leave a commit unpushed in the shared tree, since the next teammate's push carries it. To hold a change for review, keep it in a worktree of your own (`git worktree add /tmp/toy-<you>-<topic>`). In a file a teammate is editing too, stage only your hunks with `git add -p <path>` and commit those, and never copy a file over from another checkout, which erases their uncommitted work.
- `toy` builds the toy-box-apple and Starling revisions that `Package.resolved` records, and CI's daily run builds both newest mains to show what a bump would bring. To take a newer revision, run `swift package --scratch-path /tmp/toy-<you> update toy-box-apple` or `update starling`, build and test, then commit `Package.resolved` with the change that needs it, and say in the message what the revision brings. Every build in the shared tree reads its one `Package.resolved`, so bump it only to commit it. toy-box-apple targets the current Toy Box release with no fallback, so take a revision that needs a newer server only once the user's servers run that release.
- Before pushing a change to `Sources` or `Tests`, run the whole of `scripts/test.sh`, E2E tests included, since `--unit` alone can't see what a person would, and always `scripts/build.sh --checks`, which catches any reach past toy-box-apple's products that `swift test` can't. A red main is everyone's first priority, and its owner fixes it before anything else.
- A new visible surface starts as a picture: the Designer's mockup, or a snapshot, posted before it's built. Nothing visible goes 30 minutes unseen.
- Dogfood a change to what `toy` draws, how it lays out, moves or takes input before you ask for review. Run it in Ghostty and Terminal.app at 200, 140, 96 and 58 columns, in dark and light, with `--reduce-motion`, and attach snapshots or a short recording saying what you tried and what you couldn't check.
- Benchmark reports stay out of the repository. Runs write them under `.build/benchmarks`, and [Measuring toy](Benchmarks/README.md) keeps only today's numbers.
- Releases batch a meaningful set of work rather than following each fix, and ship one at a time, each when the user approves it. A fix waits on main for the next batch unless it's urgent. Before cutting one, Lead checks that `Package.resolved` pins the newest Starling and toy-box-apple revisions the release's work needs, and that no member still has a change for it landing.
- Each release's `toy-macos.zip`, holding one arm64 executable named `toy` at its root, and the `toy-macos.zip.sha256` beside it, keep their names and layout, since every installed `toy` updates through the copy of Starling's installer it was built with. `scripts/install.sh`, which runs Starling's installer, at the revision `Package.resolved` pins, stays at its path, installs the newest release to `~/.local/bin/toy` by default without asking anything, and exits non-zero when it fails, because Mutation runs it from `main` the first time someone types `toy`.
- Commit messages use the imperative mood and end with the Copilot trailers.

## Testing

Channel rules are proved once, in toy-box-apple, and the framework once, in Starling. Toy's tests prove the app's own logic, and its surfaces snapshot at 200, 140, 96 and 58 columns, in dark and light, with reduced motion and a test clock. The end-to-end tests cover only the key happy paths, each driving the real `toy` through a terminal against the demo server. Tests wait on signals and the test clock, never on elapsed time. A test earns its place by catching what none of the others would, and its name says what.

Build and test with Xcode 27's full toolchain, since Command Line Tools lack Swift Testing's macros. Run tests through `scripts/test.sh`, which spreads them across the Mac's cores and ends every process the run started, so a hung test can't leave a helper spinning on the shared Mac. `--unit` builds and runs only ToyTests, the main loop, and a bare run adds the E2E tests before you commit.

The loop is fast, and stays that way. On the reference Mac, after a one-line edit to Toy, `scripts/test.sh --unit` is green within 5 s and a bare run within 7 s. CI's test result arrives within 90 s of a push that finds its cache warm, and a release publishes within 60 s of its tag, not counting notarization, by signing the build CI already proved. A change that slows the loop past a bar shows how long it takes, as a change to `toy`'s speed shows its benchmark.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build --scratch-path /tmp/toy-<you>
SCRATCH_PATH=/tmp/toy-<you> scripts/test.sh --unit
SCRATCH_PATH=/tmp/toy-<you> scripts/build.sh --checks
```
