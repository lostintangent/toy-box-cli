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
| With nothing moving, `toy` draws no frames and does no work beyond reading the server's keepalives | ToyBench, at rest |
| A shimmer costs under 1% of a core and under 2 KB a frame | ToyBench, an agent working, and StarlingBench, a shimmer's diff |
| Three servers with 200 channels and a 5,000-message channel open take under 60 MB | ToyBench, memory |
| After a day of use, three servers and 24 visits to channels, `toy` sits idle in under 40 MB | ToyBench, a day of use |
| The binary is under 15 MB | `scripts/build.sh`, which fails a build over it |

**The benchmarks.** StarlingBench, in `Starling`, measures the framework alone: widths, wrapping, layout, diffing and writing a frame. ToyBench, in `Toy`, measures the app as a person meets it. It runs the release `toy` full screen in StarlingTesting's pseudo-terminal, which reads every frame into a test terminal, and times:
- **Launch:** to `toy`'s first output, to its first frame, and to a live channel list with `toy --once`. These judge the CPU time `toy` spent, since the shared Mac's load counts against the wall clock.
- **The open channel:** the fixture changes who's working in it, timed to the frame whose presence row above the composer shows it, then streams an agent's message, timed to the frame that shows its text. These judge the wall clock a person waits, from the moment the bench asks the fixture for the event.
- **Typing:** with the composer taking the keyboard, the bench types a letter and deletes it, a hundred times or more, each key timed on the wall clock from the moment `toy` could read it to the first frame that shows it. The bar judges the median and the slowest in a hundred, and the CPU time a key costs sits beside them.
- **A long channel:** 5,000 messages stream in as fast as the fixture sends them, timed in the CPU time `toy` spends until the frame that shows the last, since the bench's terminal reads more slowly than a real one and holds up `toy`'s writes. Then a message streams in again, now in 5,000, and the wheel scrolls up a notch every 60th of a second, each timed to its frame. The scrolling bar judges the slowest notch.
- **At rest, and an agent working:** on the channel `toy` opens, first with nobody working anywhere, then with one agent working, whose spinners turn and whose words shimmer. After a second to settle, each samples five seconds of the frames `toy` draws and the share of a core it spends. At rest the bar judges the frames, with the CPU beside them, and with an agent working it judges the CPU and the bytes a frame.
- **Memory:** two stand-in servers of quiet channels join the fixture, for three servers and 200 channels, and `toy` opens the fixture's channel that needs you. 5,000 messages stream into it, and two seconds after the last one shows, the bench reads `toy`'s footprint as Activity Monitor counts it.
- **A day of use:** with the same three servers, at 200 columns, a person visits the fixture's channels 24 times, opening each from the palette, paging back through its history and walking down its overview. Then `toy` sits idle for five seconds. The bar judges the footprint once it's idle, and the most it held along the way sits beside it, so a channel kept after you leave it shows as growth.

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

One run at 704a6b0 on the reference Mac with macOS 27.2.1, while the team's builds were quiet, at a one-minute load average near 20, and one of the rest, working and memory measures at d33e76f. StarlingBench's times are the 99th percentile of 400 samples. Launch times are the median of 30 launches in CPU time, event times the median of 30 events on the wall clock, and typing more than a hundred keys in the composer.

| Bar | Measured | Against |
| --- | ---: | ---: |
| The first frame | 24 ms of CPU | 30 ms |
| A live channel list | 30 ms of CPU | 150 ms |
| A status to its frame | 8.4 ms | 16 ms |
| A message to its frame | 7.8 ms | 16 ms |
| A message to its frame in 5,000 messages | **20 ms**, tracked by toy-box-apple's t1509 | 16 ms |
| A wheel notch to its frame in 5,000 messages, the slowest | 3.5 ms | 16.7 ms |
| A key to its frame while typing | 0.76 ms | 2 ms |
| A key to its frame, the slowest in a hundred | 1.5 ms | 8 ms |
| Frames at rest | 0 | 0 |
| CPU with an agent working | 0.60% of a core | 1% |
| Bytes a frame with an agent working | 0.11 KB | 2 KB |
| Memory with 3 servers, 200 channels and 5,000 messages open | **153–200 MB**, tracked by toy-box-apple's t1509 | 60 MB |
| Memory after a day of use, idle | **80–82 MB**, at aab7e77 | 40 MB |
| Memory after a day of use, at its most | 86–88 MB, at aab7e77 | |
| Build and diff a full 200 by 60 frame | 0.52 ms | 4 ms |
| Scroll a 5,000-message transcript by a line | 1.6 ms | 4 ms |
| The binary | 5.63 MB | 15 MB |

**Everything meets its bar but a long channel's message, its memory, and memory after a day of use.** A key costs 1.5 ms of `toy`'s CPU. At rest, `toy` spends 0.025% of a core, all of it reading the server's keepalive on its two streams every 5 s. With an agent working, it draws 13 frames a second.

**A long channel costs every frame what the whole channel costs, a known miss.** 5,000 messages streamed in took **31 s** of `toy`'s CPU time, and a message arriving among them takes 20 ms to draw. Each frame runs the shared core's row builder, items, list rows and `Transcript.apply` over every message, which at 5,000 messages takes about 15 ms before Starling draws anything. toy-box-apple's t1509 makes TranscriptKit's transcript update incrementally, with a bar of a new message under 16 ms with 20,000 loaded, and `toy` takes it from there rather than working around it. A channel loads 100 messages at a time, so only paging far back reaches these lengths.

**A long channel's memory is the same known miss.** Three servers and 200 channels take 18 MB before the burst. After it, 38 MB is alive, most of it the shared core's transcript: six copies of the message array, its list rows, run entries and rows. The rest of the 153–200 MB is memory the burst freed that malloc keeps, 125 MB of it in large blocks, from rebuilding the whole pipeline on every frame, with a peak of 283 MB. t1509's bar now covers memory at 5,000 messages as well as time.

StarlingBench measured these besides, which no bar judges:

| Measurement | p99 |
| --- | ---: |
| Measure 1,000 characters' widths | 12 µs |
| Wrap 1,000 characters at 80 columns | 36 µs |
| Build and diff a 200 by 60 frame that scrolls a band | 0.54 ms |
| Draw a 200 by 60 frame whole, as after a resize | 0.10 ms |
| Lay out and draw a 200 by 60 screen of views whole | 0.80 ms |
| Evaluate every view on a 200 by 60 screen again | 4.4 ms |
| Diff a frame where a shimmer moves | 12 µs |
| Turn a screen of views' spinners | 0.26 ms |
| Diff a frame where nothing changed | 0.5 µs |
