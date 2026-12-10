#!/bin/bash
# Measure toy against the bars in Benchmarks/README.md. The run builds toy with scripts/build.sh and every benchmark in
# Benchmarks for release, then plays each benchmark in turn and writes its report, with the commit and the machine, to
# .build/benchmarks/NAME.json, beside toy.json with the binary's size.
#
#   scripts/bench.sh                    build, then play every benchmark
#   scripts/bench.sh ToyBench           build, then play the ones named
#   scripts/bench.sh --no-build         play what the last build left
#   scripts/bench.sh --build-only       build and stop, as CI does
#
# Arguments after `--` reach each benchmark. Each is an executable target in Benchmarks, played as
# `NAME --report FILE [ARGUMENTS]` with the release toy's path in TOY and the benchmark fixture's address in
# TOY_SERVER. It prints what it measured and writes FILE as
#   {"measurements": [{"name": "...", "unit": "ms", "value": 1.2, "bar": 4}]}
# where value is what the bar judges, bar is the bar's own, if there is one, and lower is better. A measurement can
# carry more, such as its median and maximum. Builds use the scratch path in SCRATCH_PATH, or .build.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=${SCRATCH_PATH:-.build}
reports="$PWD/.build/benchmarks"
build=true run=true names=() forms=()
while (($#)); do
    case "$1" in
        --no-build) build=false ;;
        --build-only) run=false ;;
        --) shift; forms=("$@"); break ;;
        -*) echo "Usage: scripts/bench.sh [--no-build | --build-only] [NAME...] [-- ARGUMENTS]" >&2; exit 2 ;;
        *) names+=("$1") ;;
    esac
    shift
done

benchmarks=()
while IFS= read -r name; do benchmarks+=("$name"); done < <(swift package --scratch-path "$scratch" dump-package |
    jq -r '.targets[] | select(.type == "executable" and ((.path // "") | startswith("Benchmarks/"))) | .name')
if ((${#names[@]})); then
    for name in "${names[@]}"; do
        [[ " ${benchmarks[*]-} " == *" $name "* ]] || { echo "There's no benchmark named $name." >&2; exit 2; }
    done
    benchmarks=("${names[@]}")
fi

if $build; then
    scripts/build.sh
    for name in ${benchmarks[@]+"${benchmarks[@]}"}; do
        # The flags scripts/build.sh builds toy with, so the benchmarks share its build.
        swift build -c release --scratch-path "$scratch" -Xswiftc -cross-module-optimization --product "$name"
    done
fi
$run || exit 0
bin=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
[[ -x "$scratch/dist/toy" ]] || { echo "There's no toy in $scratch/dist. Build it first." >&2; exit 1; }
toy="$(cd "$scratch/dist" && pwd)/toy"

# Teammates share a Mac, and two runs at once would time each other, so a run waits for the one playing to finish.
# A run that died leaves its lock to the next.
lock=/tmp/toy-bench.lock
until mkdir "$lock" 2>/dev/null; do
    holder=$(cat "$lock/process" 2>/dev/null || true)
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then rm -rf "$lock"; continue; fi
    if [[ -z "${waiting:-}" ]]; then echo "Waiting for another run of the benchmarks to finish."; waiting=true; fi
    sleep 1
done
echo $$ >"$lock/process"
work=$(mktemp -d)
server=
trap 'if [[ -n "$server" ]]; then kill "$server" 2>/dev/null; wait "$server" 2>/dev/null; fi; rm -rf "$lock" "$work"' EXIT
mkdir -p "$reports"

# Each run serves the benchmarks a fresh copy of toy-box-apple's benchmark fixture on a free port, from the
# toy-box-apple that toy built against, so a run never shares a teammate's demo server or reaches a real one. Its
# routes stream messages and statuses into a channel toy has open. It takes bun.
if command -v bun >/dev/null; then
    core=$(swift package --scratch-path "$scratch" show-dependencies --format json |
        jq -r 'first(.. | objects | select(.identity? == "toy-box-apple") | .path)')
    port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
    TOY_BOX_PERF_PORT=$port bun "$core/scripts/demo-server/perf.ts" >"$work/server.log" 2>&1 &
    server=$!
    export TOY_SERVER="http://127.0.0.1:$port"
    answers() { curl -fs --max-time 1 -o /dev/null "$TOY_SERVER/api/v1/channels"; }
    for _ in $(seq 100); do if answers; then break; fi; sleep 0.1; done
    answers || { cat "$work/server.log" >&2; echo "The benchmark fixture didn't start." >&2; exit 1; }
else
    echo "There's no bun to serve toy-box-apple's benchmark fixture, so a benchmark that needs a server fails."
fi

# Writes the named report with the machine it ran on and the load before and after, then prints it against its bars.
report() {
    python3 - "$1" "$2" "$3" "$reports/$1.json" <<'PY'
import json, os, platform, subprocess, sys
from pathlib import Path

name, source, load, destination = sys.argv[1:]
output = lambda *command: subprocess.run(command, capture_output=True, text=True).stdout.strip()
report = {"benchmark": name, **json.loads(Path(source).read_text())}
report["environment"] = {
    "commit": output("git", "rev-parse", "HEAD"),
    "worktreeDirty": bool(output("git", "status", "--porcelain")),
    "processor": output("sysctl", "-n", "machdep.cpu.brand_string"),
    "coreCount": os.cpu_count(),
    "memoryGB": int(output("sysctl", "-n", "hw.memsize")) / 2**30,
    "os": platform.mac_ver()[0],
    "toolchain": next(line for line in output("swift", "--version").splitlines() if "Swift version" in line),
    "loadAverage": {"before": float(load), "after": os.getloadavg()[0]},
}
Path(destination).write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
print(f"\n{name}, at one-minute load averages of {float(load):.0f} before and {os.getloadavg()[0]:.0f} after\n")
shown = lambda value: f"{value:,.0f}" if value >= 1000 else f"{value:.3g}"
for measurement in report["measurements"]:
    value, unit, bar = measurement["value"], measurement["unit"], measurement.get("bar")
    judged = "" if bar is None else f"  against {bar:g} {unit}{'' if value <= bar else '  over'}"
    print(f"  {measurement['name']:<48} {shown(value):>10} {unit}{judged}")
PY
}
load() { sysctl -n vm.loadavg | awk '{ print $2 }'; }

before=$(load)
bytes=$(stat -f %z "$toy")
printf '{"measurements": [{"name": "The binary", "unit": "MB", "value": %s, "bar": 15}]}\n' \
    "$(bc <<< "scale=3; $bytes / 1000000")" >"$work/toy.json"
report toy "$work/toy.json" "$before"

status=0
for name in ${benchmarks[@]+"${benchmarks[@]}"}; do
    before=$(load)
    printf '\nPlaying %s.\n' "$name"
    if TOY="$toy" "$bin/$name" --report "$work/$name.json" ${forms[@]+"${forms[@]}"} && [[ -s "$work/$name.json" ]]; then
        report "$name" "$work/$name.json" "$before"
    else
        echo "$name failed or wrote no report." >&2
        status=1
    fi
done
exit $status
