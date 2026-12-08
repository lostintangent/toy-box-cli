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
| The first frame draws within 30 ms of launch | ToyBench |
| The channel list is live within 150 ms over loopback | ToyBench |
| A key changes the screen within 2 ms, and within 8 ms for the slowest one in a hundred | ToyBench |
| A server event draws within 16 ms of its last byte | ToyBench |
| Building and diffing a full 200 by 60 frame takes under 4 ms | StarlingBench |
| Scrolling a channel of 5,000 messages holds 60 frames a second without dropping one | ToyBench |
| With nothing moving, `toy` uses no CPU | ToyBench |
| A shimmer costs under 1% of a core and under 2 KB a frame | ToyBench |
| Three servers with 200 channels and a 5,000-message channel open take under 60 MB | ToyBench |
| The binary is under 15 MB | `scripts/build.sh`, which fails a build over it |

**The benchmarks.** StarlingBench, in `Starling`, measures the framework alone: widths, wrapping, layout, diffing and writing a frame. ToyBench, in `Toy`, measures the app as a person meets it: launch, an event or a key to its frame, scrolling, rest and memory. Each is an executable target in this folder, which `bench.sh` finds in the package, so a new one needs no change to the script.

The script plays each as `NAME --report FILE`, with the release `toy`'s path in `TOY`, a server's address in `TOY_SERVER`, and any arguments given after `--`. A benchmark prints what it measured and writes its report as JSON, with a measurement for each thing it times. Its `value` is the number the bar judges, `bar` is the spec's if it sets one, and lower is better:

```json
{"measurements": [{"name": "Build and diff a 200×60 frame", "unit": "ms", "value": 1.2, "bar": 4}]}
```

A measurement can carry more beside them, such as its median and slowest sample. The script adds the commit, whether the working tree was clean, the machine, the toolchain and the load average before and after, and writes each report to `.build/benchmarks/NAME.json`, beside `toy.json` with the binary's size. A benchmark that fails or writes no report fails the run, and a measurement over its bar is marked `over`.

**The server.** Each run starts toy-box-apple's demo server on a free port, from the checkout `toy` built against, so a run never shares a teammate's demo server or reaches a real one. It runs on bun.

Teammates share one Mac, and two runs at once would time each other, so a run waits for the one playing to finish. Builds use the scratch path in `SCRATCH_PATH`, as `scripts/build.sh` does.

**On a hosted Mac.** The [Benchmark workflow](../.github/workflows/benchmark.yml) plays the benchmarks on a hosted Apple silicon Mac. That Mac is slower and busier than the reference Mac, so its numbers judge a change against what came before it, never the bars. Given a base, it builds the base too and alternates their rounds, so each round compares the two under the same load. Its summary shows each measurement's median for the base and the head, with the change, and it keeps every report with the run. A change made for speed shows this run against main.

```sh
gh workflow run benchmark.yml --ref BRANCH -f base=main
```

## Today's numbers

One run at 53f0090 on the reference Mac with macOS 27.2.1, shared with the team's builds at a one-minute load average near 240. Frame times are the 99th percentile of 400 frames, with the median beside it, and launch times are the median of 30 launches, with the slowest beside it.

| Bar | Measured | Against |
| --- | ---: | ---: |
| Build and diff a full 200 by 60 frame | **4.02 ms**, median 0.38 ms | 4 ms |
| The channel list is live over loopback | 59 ms, slowest 104 ms | 150 ms |
| The binary | 3.83 MB | 15 MB |

**The frame misses only at this load.** Its median is a tenth of the bar, and a run at a load near 80 measured 0.82 ms. The benchmark times each frame on the wall clock, so another process holding the core counts against it.

**Launch to `toy`'s first output takes 32 ms**, slowest 62 ms, which is the floor under the first frame's 30 ms bar while `toy` draws nothing. Most of it is dyld loading SwiftUI, AVFoundation, Speech and UserNotifications, which ToyBoxClient links though `toy` uses none of them.

StarlingBench measured these besides, which no bar judges:

| Measurement | p99 | Median |
| --- | ---: | ---: |
| Measure 1,000 characters' widths | 45 µs | 14 µs |
| Wrap 1,000 characters at 80 columns | 121 µs | 44 µs |
| Draw a 200 by 60 frame whole, as after a resize | 0.18 ms | 0.09 ms |
| Diff a frame where a shimmer moves, writing 234 bytes | 74 µs | 26 µs |
| Diff a frame where nothing changed, writing nothing | 43 µs | 17 µs |
