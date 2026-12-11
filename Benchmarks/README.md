# Measuring toy

`scripts/bench.sh` measures `toy` against the bars below, which say how fast and lean it has to be. It builds `toy` with `scripts/build.sh` and every benchmark in this folder for release, plays each in turn, and prints what each measured against its bar.

```sh
scripts/bench.sh                 # build, then play every benchmark
scripts/bench.sh ToyBench        # build, then play one
scripts/bench.sh --no-build      # play what the last build left
```

**The bars.** Each is measured on release builds on the reference Mac, an M1 Max, by the benchmark beside it.

| Bar | Measured by |
| --- | --- |
| The first frame draws within 30 ms of launch | ToyBench, launch to the first frame |
| The channel list is live within 150 ms over loopback | ToyBench, launch to a live channel list |
| A key changes the screen within 2 ms, and within 8 ms for the slowest one in a hundred | ToyBench, a key to its frame while typing |
| A server event draws within 16 ms of its last byte | ToyBench, a status and a message to their frames, and a message in 5,000 |
| Building and diffing a full 200 by 60 frame takes under 4 ms | StarlingBench, in Starling |
| Scrolling a channel of 5,000 messages holds 60 frames a second without dropping one | ToyBench, a wheel notch, in instructions, and StarlingBench, in Starling, scrolling by a line |
| With nothing moving, `toy` draws no frames and does no work beyond reading the server's keepalives | ToyBench, at rest |
| A shimmer costs under 1% of a core and under 2 KB a frame | ToyBench, an agent working, in instructions, and StarlingBench, in Starling, a shimmer's diff |
| Three servers with 200 channels and a 5,000-message channel open take under 60 MB | ToyBench, memory |
| After a day of use, three servers and 24 visits to channels, `toy` sits idle in under 40 MB | ToyBench, a day of use |
| The binary is under 15 MB | `scripts/build.sh`, which fails a build over it |

**The benchmarks.** StarlingBench measures the framework alone: widths, wrapping, layout, diffing and writing a frame. It lives in [Starling](https://github.com/lostintangent/starling), whose CI plays it on every push, and it judges toy's bars when it's played on the reference Mac from a checkout of Starling at the revision `Package.resolved` records, with `swift run -c release StarlingBench`. ToyBench, in `Toy`, measures the app as a person meets it. It runs the release `toy` full screen in StarlingTesting's pseudo-terminal, which reads every frame into a test terminal, and times:
- **Launch:** to `toy`'s first output, to its first frame, and to a live channel list with `toy --once`. These judge the CPU time `toy` spent, since the shared Mac's load counts against the wall clock.
- **The open channel:** the fixture changes who's working in it, timed to the frame whose presence row above the composer shows it, then streams an agent's message, timed to the frame that shows its text. These judge the wall clock a person waits, from the moment the bench asks the fixture for the event.
- **Typing:** with the composer taking the keyboard, the bench types a letter and deletes it, a hundred times or more, each key timed on the wall clock from the moment `toy` could read it to the first frame that shows it. The bar judges the median and the slowest in a hundred, and the CPU time a key costs sits beside them.
- **A long channel:** 5,000 messages stream in as fast as the fixture sends them, timed in the CPU time `toy` spends until the frame that shows the last, since the bench's terminal reads more slowly than a real one and holds up `toy`'s writes. Then a message streams in again, now in 5,000, and the wheel scrolls up a notch every 60th of a second, each counted in the instructions `toy` retires from that notch to the next and timed on the wall clock to its frame. The scrolling bar judges the instructions of the notch that takes the most, and the wall clock sits beside it, judging nothing.
- **At rest, and an agent working:** on the channel `toy` opens, first with nobody working anywhere, then with one agent working, whose spinners turn and whose words shimmer. After a second to settle, each samples five seconds of the frames `toy` draws, the instructions it retires and the share of a core it spends. At rest the bar judges the frames, and with an agent working it judges the instructions and the bytes a frame. The share of a core sits beside them, judging nothing, since it depends on where macOS runs `toy`.
- **Memory:** two stand-in servers of quiet channels join the fixture, for three servers and 200 channels, and `toy` opens the fixture's channel that needs you. 5,000 messages stream into it, and once the last one shows, the bench reads `toy`'s footprint as Activity Monitor counts it every half second, until it has fallen by no more than 1 MB for 40 s, or for two minutes at most. The bar judges the footprint it settles at, since until then it counts memory `toy` has already freed, and the peak just after the last message sits beside it, judging nothing, as what a person sees for the first minute.
- **A day of use:** with the same three servers, at 200 columns, a person visits the fixture's channels 24 times, opening each from the palette, paging back through its history and walking down its overview. Then `toy` sits idle while the bench reads its footprint every half second, until it has fallen by no more than 1 MB for 40 s, or for two minutes at most, as with a long channel. The bar judges the footprint it settles at, and the most it held along the way sits beside it, so a channel kept after you leave it shows as growth.

**Work, in instructions.** Two bars judge the instructions `toy` retires, which `proc_pid_rusage` counts wherever they run, rather than the time they take, which on a shared Mac depends on the cores macOS picks.

**1% of a core.** macOS runs light, steady work like a shimmer mostly on the efficiency cores, where the same instructions take about four times the CPU time they take on a performance core, and which cores it chooses changes from run to run. So the share of a core a shimmer costs read 0.4% in one run and 2% in the next, with the same frames and bytes. 1% of a performance core on the reference Mac is **25M instructions a second**: `toy`'s shimmer retires 0.79 instructions a cycle on the M1 Max's performance cores over a minute of `proc_pid_rusage`'s split by core type, and those cores run at up to 3.2 GHz. Stretches that stay on the performance cores run nearer one instruction a cycle, which would allow 31M, so 25M is the stricter of the two.

**A 60th of a second.** A wheel notch in 5,000 messages takes the same work every time, a median of 7.5M instructions and about 10M at the most, but not the same time. Across six passes of 120 notches, `toy` retired about 5M instructions a millisecond whenever macOS ran it on a performance core, and the slowest notch drew in 2.3 to 3.4 ms. When the Mac was busy it ran partly on the efficiency cores at 1.4M to 2M a millisecond, and the slowest notch took 16 to 21 ms. Held to the efficiency cores by `taskpolicy -c utility`, it ran at 1.6M a millisecond and its slowest notch took 23 to 31 ms. So the bar judges the notch's instructions against a 60th of a second on a performance core: the notch's work retired 1.57 to 2.02 instructions a cycle on the M1 Max's performance cores across the six passes, and at the stricter 1.5 a cycle and 3.2 GHz, a 60th of a second is **80M instructions**.

Each is an executable target in this folder, which `bench.sh` finds in the package, so a new one needs no change to the script.

The script plays each as `NAME --report FILE`, with the release `toy`'s path in `TOY`, a server's address in `TOY_SERVER`, and any arguments given after `--`. A benchmark prints what it measured and writes its report as JSON, with a measurement for each thing it times. Its `value` is the number the bar judges, `bar` is the bar's own if there is one, and lower is better:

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

ToyBench ran three times at f46e844, a release build with cross-module optimization, with toy-box-apple at 288d1cd and Starling at 09fb59c, on the reference Mac with macOS 27.2.1, at a one-minute load average of 4 to 7, and each number is the median of the three. StarlingBench ran three times at 09fb59c, and its times are the median of three 99th percentiles of 200 samples. Launch times are the median of 30 launches in CPU time, event times the median of 30 events on the wall clock, typing more than a hundred keys in the composer, and scrolling 120 notches. The binary was built at b439a8f and stripped as a release is, down to the symbols the dynamic linker needs.

| Bar | Measured | Against |
| --- | ---: | ---: |
| The first frame | 21 ms of CPU | 30 ms |
| A live channel list | 24 ms of CPU | 150 ms |
| A status to its frame | 8.0 ms | 16 ms |
| A message to its frame | 8.2 ms | 16 ms |
| A message to its frame in 5,000 messages | 15.2 ms | 16 ms |
| A wheel notch in 5,000 messages, the most it takes | 10.4M instructions | 80M instructions |
| A key to its frame while typing | 0.69 ms | 2 ms |
| A key to its frame, the slowest in a hundred | 1.2 ms | 8 ms |
| Frames at rest | 0 | 0 |
| Instructions with an agent working | 13.1M a second | 25M a second |
| Bytes a frame with an agent working | 0.09 KB | 2 KB |
| Memory with 3 servers, 200 channels and 5,000 messages open, settled | 43 MB | 60 MB |
| Memory with 3 servers, 200 channels and 5,000 messages open, at its most | 250 MB | |
| Memory after a day of use, idle and settled | 27 MB | 40 MB |
| Memory after a day of use, at its most | 53 MB | |
| Build and diff a full 200 by 60 frame | 0.23 ms | 4 ms |
| Scroll a 5,000-message transcript by a line | 0.41 ms | 4 ms |
| The binary | 6.3 MB | 15 MB |

**Everything meets its bar.** A key costs 0.70 ms of `toy`'s CPU. At rest, `toy` retires 0.22M instructions a second, 0.02% of a core, all of it reading the server's keepalive on its two streams every 5 s. With an agent working, it draws 12 frames a second for 13.1M instructions a second, about half the bar, which was 1.3% to 1.7% of a core across the three runs. A wheel notch takes an eighth of its bar, and on the wall clock its median was 7.1 to 7.5 ms across the three runs and its slowest 13 to 23 ms, depending on where macOS ran `toy`.

**A day of use settles at 27 MB.** Until it settles, its footprint also counts memory `toy` has freed that macOS 27's allocator hands back over the following seconds, as a long channel's does, so a fixed wait read anywhere from 37 to 44 MB. Nothing in `toy` or Starling holds more than 2 MB, and leaving a channel frees what it held.

**A long channel costs every frame what the whole channel costs.** 5,000 messages streamed in took **24 s** of `toy`'s CPU time, and a message arriving among them takes 15.2 ms to draw, just inside its bar. Each frame runs the shared core's row builder, items, list rows and `Transcript.apply` over every message before Starling draws anything. toy-box-apple's t1509 makes TranscriptKit's transcript update incrementally, with a bar of a new message under 16 ms with 20,000 loaded, and `toy` takes it from there rather than working around it. A channel loads 100 messages at a time, so only paging far back reaches these lengths.

**A long channel settles at 43 MB, from a peak six times that.** Three servers and 200 channels take 18 MB before the burst. Once the last message shows, `toy`'s footprint reads 200 to 310 MB, nearly all of it memory the burst has already freed, from decoding messages and rebuilding the whole pipeline as each arrives. Activity Monitor counts it until malloc hands it back to macOS, which it does in two steps, about 14 s after the last message and again 24 to 35 s later. Where a reading falls along that slope varies, so a fixed wait swung by 100 MB between runs of the same build, and the bench waits for the footprint to settle instead. What stays is mostly the shared core's transcript: copies of the message array, its list rows, run entries and rows. t1509 makes that transcript update incrementally, which should bring down the peak a person sees for the first minute after a burst as well as what settles.

[Starling's own numbers](https://github.com/lostintangent/starling#benchmarks) cover the rest of what a frame costs, which no bar of toy's judges.
