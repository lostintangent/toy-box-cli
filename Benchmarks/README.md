# Measuring toy

`scripts/bench.sh` measures `toy` against [the bars its spec sets](../docs/README.md#how-we-know-its-right). It builds `toy` with `scripts/build.sh` and every benchmark in this folder for release, plays each in turn, and prints what each measured against its bar.

```sh
scripts/bench.sh                 # build, then play every benchmark
scripts/bench.sh StarlingBench   # build, then play one
scripts/bench.sh --no-build      # play what the last build left
```

**The bars.** Each is measured on release builds on the reference Mac, an M1 Max, by the benchmark beside it.

| Bar | Measured by |
| --- | --- |
| The first frame draws within 30 ms of launch | ToyBench, launch to the first frame |
| The channel list is live within 150 ms over loopback | ToyBench, launch to a live channel list |
| A key changes the screen within 2 ms, and within 8 ms for the slowest one in a hundred | ToyBench, a key to its frame while typing |
| A server event draws within 16 ms of its last byte | ToyBench, a status and a message to their frames, and a message in 5,000 |
| Building and diffing a full 200 by 60 frame takes under 4 ms | StarlingBench |
| Scrolling a channel of 5,000 messages holds 60 frames a second without dropping one | ToyBench, a wheel notch to its frame, and StarlingBench, scrolling by a line |
| With nothing moving, `toy` uses no CPU | ToyBench, not yet |
| A shimmer costs under 1% of a core and under 2 KB a frame | ToyBench, not yet, and StarlingBench, a shimmer's diff |
| Three servers with 200 channels and a 5,000-message channel open take under 60 MB | ToyBench, not yet |
| The binary is under 15 MB | `scripts/build.sh`, which fails a build over it |

**The benchmarks.** StarlingBench, in `Starling`, measures the framework alone: widths, wrapping, layout, diffing and writing a frame. ToyBench, in `Toy`, measures the app as a person meets it. It runs the release `toy` full screen in StarlingTesting's pseudo-terminal, which reads every frame into a test terminal, and times:
- **Launch:** to `toy`'s first output, to its first frame, and to a live channel list with `toy --once`. These judge the CPU time `toy` spent, since the shared Mac's load counts against the wall clock.
- **The open channel:** the fixture changes who's working in it, timed to the frame whose top bar shows it, then streams an agent's message, timed to the frame that shows its text. These judge the wall clock a person waits, from the moment the bench asks the fixture for the event.
- **Typing:** with the channel list's filter open, the bench types a letter and deletes it, a hundred times or more, each key timed on the wall clock from the moment `toy` could read it to the first frame that shows it. The bar judges the median and the slowest in a hundred, and the CPU time a key costs sits beside them. The filter is a text field as the composer is, and the composer takes its place once it lands.
- **A long channel:** 5,000 messages stream in as fast as the fixture sends them, timed in the CPU time `toy` spends until the frame that shows the last, since the bench's terminal reads more slowly than a real one and holds up `toy`'s writes. Then a message streams in again, now in 5,000, and the wheel scrolls up a notch every 60th of a second, each timed to its frame. The scrolling bar judges the slowest notch.

Each is an executable target in this folder, which `bench.sh` finds in the package, so a new one needs no change to the script.

The script plays each as `NAME --report FILE`, with the release `toy`'s path in `TOY`, a server's address in `TOY_SERVER`, and any arguments given after `--`. A benchmark prints what it measured and writes its report as JSON, with a measurement for each thing it times. Its `value` is the number the bar judges, `bar` is the spec's if it sets one, and lower is better:

```json
{"measurements": [{"name": "Build and diff a 200×60 frame", "unit": "ms", "value": 1.2, "bar": 4}]}
```

A measurement can carry more beside them, such as its median and slowest sample. The script adds the commit, whether the working tree was clean, the machine, the toolchain and the load average before and after, and writes each report to `.build/benchmarks/NAME.json`, beside `toy.json` with the binary's size. A benchmark that fails or writes no report fails the run, and a measurement over its bar is marked `over`.

**The server.** Each run starts toy-box-apple's benchmark fixture (`bun run demo:perf` there) on a free port, from the checkout `toy` built against, so a run never shares a teammate's demo server or reaches a real one. It serves three channels, and its `/perf/working` and `/perf/messages` routes change who's working in a channel and stream messages into it while `toy` has it open. It runs on bun.

Teammates share one Mac, and two runs at once would time each other, so a run waits for the one playing to finish. Builds use the scratch path in `SCRATCH_PATH`, as `scripts/build.sh` does.

**On a hosted Mac.** The [Benchmark workflow](../.github/workflows/benchmark.yml) plays the benchmarks on a hosted Apple silicon Mac. That Mac is slower and busier than the reference Mac, so its numbers judge a change against what came before it, never the bars. Given a base, it builds the base too and alternates their rounds, so each round compares the two under the same load. Its summary shows each measurement's median for the base and the head, with the change, and it keeps every report with the run. A change made for speed shows this run against main.

```sh
gh workflow run benchmark.yml --ref BRANCH -f base=main
```

## Today's numbers

One run at 0958efe on the reference Mac with macOS 27.2.1, shared with the team's builds at a one-minute load average near 760. StarlingBench's times are the 99th percentile of 400 samples. Launch times are the median of 30 launches in CPU time, event times the median of 30 events on the wall clock, and typing more than a hundred keys, with the slowest beside each.

| Bar | Measured | Against |
| --- | ---: | ---: |
| The first frame | 30 ms of CPU | 30 ms |
| A live channel list | 42 ms of CPU | 150 ms |
| A status to its frame | 9.2 ms | 16 ms |
| A message to its frame | 7.6 ms | 16 ms |
| A message to its frame in 5,000 messages | **28 ms**, tracked by toy-box-apple's t1509 | 16 ms |
| A wheel notch to its frame in 5,000 messages, the slowest | 6.3 ms | 16.7 ms |
| A key to its frame while typing | 1.5 ms | 2 ms |
| A key to its frame, the slowest in a hundred | 5.6 ms | 8 ms |
| Build and diff a full 200 by 60 frame | 0.74 ms | 4 ms |
| Scroll a 5,000-message transcript by a line | 2.2 ms | 4 ms |
| The binary | 5.27 MB | 15 MB |

**Everything meets its bar but a long channel's message, even at this load.** The first frame sits on its bar here, and runs at loads near 185 measured 25 ms of CPU.

**A long channel costs every frame what the whole channel costs, a known miss.** 5,000 messages streamed in took **40 s** of `toy`'s CPU time, and a message arriving among them takes 28 ms to draw. Each frame runs the shared core's row builder, items, list rows and `Transcript.apply` over every message, which at 5,000 messages takes about 15 ms before Starling draws anything. toy-box-apple's t1509 makes TranscriptKit's transcript update incrementally, with a bar of a new message under 16 ms with 20,000 loaded, and `toy` takes it from there rather than working around it. A channel loads 100 messages at a time, so only paging far back reaches these lengths.

**Typing costs 1.35 ms of CPU a key** at this load, measured in the channel list's filter.

StarlingBench measured these besides, which no bar judges:

| Measurement | p99 |
| --- | ---: |
| Measure 1,000 characters' widths | 23 µs |
| Wrap 1,000 characters at 80 columns | 57 µs |
| Build and diff a 200 by 60 frame that scrolls a band | 0.6 ms |
| Draw a 200 by 60 frame whole, as after a resize | 0.21 ms |
| Lay out and draw a 200 by 60 screen of views whole | 1.5 ms |
| Evaluate every view on a 200 by 60 screen again | 6.9 ms |
| Diff a frame where a shimmer moves | 35 µs |
| Turn a screen of views' spinners | 0.32 ms |
| Diff a frame where nothing changed | 0.5 µs |
