# toy

`toy` is Toy Box in your terminal, a full-screen client for Toy Box channels built on Starling, the terminal UI framework this repository builds beside it. [docs/README.md](docs/README.md) is the spec and the source of truth for what `toy` does and the bars it meets, and [docs/design.md](docs/design.md) is how it looks and moves. When work changes a decision either records, update it in the same change.

## Layout

- [`Sources/Toy`](Sources/Toy) is the app, in folders that follow the spec's nouns: `Shell`, `ChannelList`, `Transcript`, `Composer`, `Presence`, `Overview`, `Reader`, `Viewer`, `Palette`, `Management`, `Tab`, `Install` and `Design`.
- [`Sources/Starling`](Sources/Starling) is the framework, in folders for its parts: `Terminal`, `Input`, `Text`, `Rendering`, `Images`, `Layout`, `Views` and `Motion`. `Sources/StarlingTesting` is its test kit.
- [`Sources/Main`](Sources/Main) is the `toy` executable.
- `Tests` holds `StarlingTests`, `ToyTests`, and `Workflows`, which drives `toy` through a terminal against a demo server as a person would.
- `Benchmarks` holds `StarlingBench` and `ToyBench`, which [Measuring toy](Benchmarks/README.md) explains.
- `scripts` builds, checks, benchmarks and releases `toy`.

## The team

- **The user** sets direction, picks between designs and approves every release.
- **Lead** frames each change, reviews what lands and keeps the spec, this file and the README current. Lead writes no product code, and only Lead asks the user for decisions or talks to other channels.
- **Framework** owns `Sources/Starling`, `Sources/StarlingTesting`, `Tests/StarlingTests` and `Benchmarks/Starling`.
- **App** owns `Sources/Main`, `Sources/Toy` and `Benchmarks/Toy`, with their tests in `Tests/ToyTests`.
- **Designer** owns `docs/design.md`, its pictures and `docs/prototype.html`, and signs off every surface. `Sources/Toy/Design` is App's, built to the design.
- **Quality** owns `Package.swift`'s platforms, dependencies and products, `scripts`, `.github`, `Tests/Workflows` and `Benchmarks/README.md`. Each owner adds their own targets to `Package.swift`.

Edit only what you own, and ask its owner in the channel for anything else. Never edit toy-box-apple, toy-box or Thrush. Ask Lead, who asks their channels.

## Principles

- `toy` takes ToyBoxKit, TranscriptKit and ToyBoxClient from toy-box-apple's main branch through their library products, as any client would. Every channel rule lives there, so `toy` draws what they hold and sends through them, and a rule it needs changed lands there, through Lead. Ask toy-box-apple only for tactical changes, such as making a member public or exposing a parameter it already has. A new type, option or subsystem goes in there only when the Apple apps gain from it too. Build anything else in `toy`, or ask Toy Box's server when it already knows the answer. Starling imports nothing from Toy Box or Toy. `scripts/build.sh` checks both.
- Add behavior only when a workflow in the spec needs it.
- Every noun earns its place. Each type is a noun from the spec or the design, or a mechanism a reader already knows, and each concept has one word across the screen, the docs and the code. The folders follow the nouns, so a reader finds a surface's code by its name.
- Each piece of state lives in one place, and nothing is left over from an approach the code moved past.
- Write the newest Swift. Swift 6.4 with the Swift 6 language mode, macOS 27 and nothing older, with no availability checks. Observation for state, structured concurrency with the app on the main actor by default, value types first, and Swift Testing. Build and test from the command line. There is no checked-in Xcode project.
- Match the other Toy Box clients in behavior and words. The web's channel pane is the reference, and the Apple apps already follow it.
- Speed is a feature. A change that misses a bar in the spec, or slows one, waits for the user's approval. A change made for speed shows its benchmark against main.
- Status never relies on color alone, and text keeps 4.5:1 contrast on its surface.
- Never touch real data. Test against toy-box-apple's demo server (`bun run demo` there, on port 3210). You may read the user's own server, but never post to it or change it without Lead's approval of a specific scratch channel.
- Write plans, specs, designs and reviews as Markdown. Docs are durable and concise and describe `toy` as it is today, never as a log of what changed. History belongs in commit messages, and pictures live beside the Markdown that explains them.

## Shipping a change

- Work on `main` in small commits, each as soon as it builds and passes, at least every 45 minutes of work. Stage only the paths you own, because teammates share this working tree, and build in your own scratch path (`--scratch-path /tmp/toy-<you>`) so builds never collide.
- Commit only what's ready to land, and push it at once with `git commit -- <paths>` then `git push`. Never leave a commit unpushed in the shared tree, since the next teammate's push carries it. To hold a change for review, keep it in a worktree of your own (`git worktree add /tmp/toy-<you>-<topic>`). In a file a teammate is editing too, stage only your hunks with `git add -p <path>` and commit those, and never copy a file over from another checkout, which erases their uncommitted work.
- `toy` builds the toy-box-apple revision that `Package.resolved` records, and CI's daily run builds toy-box-apple's newest main to show what a bump would bring. To take a newer revision, run `swift package --scratch-path /tmp/toy-<you> update toy-box-apple`, build and test, then commit `Package.resolved` with the change that needs it, and say in the message what the revision brings. Every build in the shared tree reads its one `Package.resolved`, so bump it only to commit it.
- Before committing, run the build, the tests and the checks below for what you changed, and always `scripts/build.sh --checks`, which catches any reach past toy-box-apple's products or into Toy from Starling that `swift test` can't.
- A new visible surface starts as a picture: the Designer's mockup, or a snapshot, posted before it's built. Nothing visible goes 30 minutes unseen.
- Dogfood a change to what `toy` draws, how it lays out, moves or takes input before you ask for review. Run it in Ghostty and Terminal.app at 200, 140, 96 and 58 columns, in dark and light, with `--reduce-motion`, and attach snapshots or a short recording saying what you tried and what you couldn't check.
- Benchmark reports stay out of the repository. Runs write them under `.build/benchmarks`, and [Measuring toy](Benchmarks/README.md) keeps only today's numbers.
- Commit messages use the imperative mood and end with the Copilot trailers.

## Testing

Channel rules are proved once, in toy-box-apple. Starling's tests prove the framework: input decoding, widths, wrapping, layout, the editor, and a property test that the renderer's diff, applied to the test terminal, always equals a full redraw. Toy's tests prove the app's own logic, and its surfaces snapshot at 200, 140, 96 and 58 columns, in dark and light, with reduced motion and a test clock. The workflow tests are a few smoke tests of the spec's workflows. Tests wait on signals and the test clock, never on elapsed time. A test earns its place by catching what none of the others would, and its name says what.

Build and test with Xcode 27's full toolchain, since Command Line Tools lack Swift Testing's macros. Run tests through `scripts/test.sh`, which passes its arguments to `swift test` and ends every process the run started, so a hung test can't leave a helper spinning on the shared Mac.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build --scratch-path /tmp/toy-<you>
SCRATCH_PATH=/tmp/toy-<you> scripts/test.sh --filter ToyTests
SCRATCH_PATH=/tmp/toy-<you> scripts/build.sh --checks
```
