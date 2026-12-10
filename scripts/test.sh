#!/bin/bash
# Run toy's tests with `swift test`, and end every process the run started however it ends, so a test that never
# returns can't leave swiftpm-testing-helper spinning after it. A run past TOY_TEST_MINUTES, 20 by default, building
# included, is stopped and fails, naming the tests that hadn't finished.
#
#   scripts/test.sh                        build, then run every suite
#   scripts/test.sh --filter E2ETests      arguments reach one swift test
#
# ToyTests run on the main actor, so one process runs them one at a time however many cores the Mac has. A whole run
# builds once, then runs the other test targets in a process of their own and splits ToyTests' suites across a process
# for each other core, or TOY_TEST_JOBS in all, balanced by the seconds each suite took last time. It prints a line as
# each process ends, and the whole output of any that fails. Builds use the scratch path in SCRATCH_PATH, or .build,
# as scripts/build.sh does.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
scratch=${SCRATCH_PATH:-.build}
minutes=${TOY_TEST_MINUTES:-20}
jobs=${TOY_TEST_JOBS:-$(sysctl -n hw.ncpu)}
work=$(mktemp -d)
# The seconds each of ToyTests' suites took, which balances the next run.
times=$scratch/test-times

# Runs one process of tests, the `number`th, whose output goes to a log of its own with its status beside it, and says
# how it went.
process() {
    local number=$1 label=$2 status summary mark
    shift 2
    NSUnbufferedIO=YES swift test --scratch-path "$scratch" --skip-build --ignore-lock "$@" > "$work/$number.log" 2>&1
    status=$?
    echo "$status" > "$work/$number.status"
    summary=$(grep -E "Test run with" "$work/$number.log" | tail -1 | sed -E 's/^. Test run with //')
    if ((status == 0)); then mark=✔; else mark=✘; fi
    echo "$mark $label: ${summary:-exited with $status}"
}

# The other test targets in one process, which starts at once, then ToyTests' suites in the rest, a line each in
# shards.
shards() {
    swift build --scratch-path "$scratch" --build-tests || return
    find Tests -mindepth 1 -maxdepth 1 -type d ! -name ToyTests -exec basename {} \; | sort | paste -sd ' ' - \
        > "$work/shards"
    process 1 "$(sed 's/ /, /g' "$work/shards")" --skip '^ToyTests\.' &
    if ! swift test list --scratch-path "$scratch" --skip-build --ignore-lock > "$work/list" 2> "$work/list.log"; then
        cat "$work/list.log" >&2
        wait
        return 1
    fi
    sed 's|/.*||' "$work/list" | sort -u > "$work/suites"
    touch "$times"
    # The slowest suite goes to the process with the least to do, and one never timed has a process of its own while
    # there's one to spare. Once every suite is timed, there are only as many processes as the slowest suite allows,
    # since more would only start more processes and finish no sooner.
    grep '^ToyTests\.' "$work/suites" |
        awk 'FILENAME == ARGV[1] { took[$2] = $1; next } { print ($1 in took ? took[$1] : 1e9), $1 }' "$times" - |
        sort -rn | awk -v cores=$((jobs > 1 ? jobs - 1 : 1)) '{ seconds[NR] = $1; name[NR] = $2; total += $1 } END {
            count = seconds[1] < 1e9 ? int(total / seconds[1]) + 1 : cores
            if (count > cores) count = cores
            for (i = 1; i <= NR; i++) {
                best = 1; for (shard = 2; shard <= count; shard++) if (load[shard] < load[best]) best = shard
                load[best] += seconds[i]; suites[best] = suites[best] " " name[i]
            }
            for (shard = 1; shard <= count; shard++) if (suites[shard] != "") print substr(suites[shard], 2)
        }' >> "$work/shards"
    echo "Running $(wc -l < "$work/suites" | tr -d ' ') suites in $(wc -l < "$work/shards" | tr -d ' ') processes."
    local number=1 suites
    while read -r suites; do
        number=$((number + 1))
        process "$number" "${suites// /, }" --filter "^($(sed 's/\./\\./g; s/ /|/g' <<< "$suites"))/" &
    done < <(tail -n +2 "$work/shards")
    wait
}

if (($#)); then
    # Unbuffered, so the log holds every test that started even if the run is stopped.
    NSUnbufferedIO=YES swift test --scratch-path "$scratch" "$@" > >(tee "$work/run.log") 2>&1 &
else
    shards &
fi
run=$!
# swift test starts its helper in a process group of its own, so the run ends by its tree rather than its group.
descendants() {
    local child
    for child in $(pgrep -P "$1"); do descendants "$child"; echo "$child"; done
}
end() {
    local processes
    processes=$(descendants "$run")
    # shellcheck disable=SC2086
    kill -KILL $processes "$run" 2>/dev/null
}
trap 'end; rm -rf "$work"; exit 130' INT TERM

deadline=$((SECONDS + minutes * 60))
while kill -0 "$run" 2>/dev/null && ((SECONDS < deadline)); do sleep 1; done
if kill -0 "$run" 2>/dev/null; then
    end
    wait "$run" 2>/dev/null
    echo "The tests ran past $minutes minutes and were stopped. These hadn't finished:" >&2
    cat "$work"/*.log 2>/dev/null | grep -oE '◇ Test [^ ]+ started' | sed -E 's/◇ Test (.*) started/\1/' |
        grep -vx run | sort -u > "$work/started"
    cat "$work"/*.log 2>/dev/null | grep -oE '[✔✘] Test [^ ]+ (passed|failed)' |
        sed -E 's/. Test (.*) (passed|failed)/\1/' | sort -u | comm -23 "$work/started" - | sed 's/^/  /' >&2
    rm -rf "$work"
    exit 1
fi
wait "$run"
status=$?
if ((!$#)) && [[ -s $work/shards ]]; then
    status=0 tests=0 number=0
    while read -r suites; do
        number=$((number + 1))
        count=$(grep -E "Test run with" "$work/$number.log" 2>/dev/null | sed -E 's/.* with ([0-9]+) tests?.*/\1/' |
            tail -1)
        tests=$((tests + ${count:-0}))
        [[ $(cat "$work/$number.status" 2>/dev/null) == 0 ]] && continue
        status=1
        printf '\n%s failed:\n' "${suites// /, }"
        cat "$work/$number.log" 2>/dev/null
    done < "$work/shards"
    if ((status == 0)); then echo "All $tests tests passed."; fi
    # A process's seconds go to its suites: a suite alone takes them all, and suites never timed share what the timed
    # ones beside them didn't take.
    number=0
    while read -r suites; do
        number=$((number + 1))
        seconds=$(grep -E "Test run with" "$work/$number.log" | sed -E 's/.* after ([0-9.]+) seconds.*/\1/' | tail -1)
        [[ $suites == ToyTests.* && -n $seconds ]] && echo "$seconds $suites"
    done < "$work/shards" | awk 'FILENAME == ARGV[1] { took[$2] = $1; next } {
        seconds = $1; known = 0; unknown = 0
        for (i = 2; i <= NF; i++) if (NF > 2 && ($i in took)) known += took[$i]; else unknown++
        for (i = 2; i <= NF; i++) if (NF == 2 || !($i in took)) {
            share = (seconds - known) / unknown; took[$i] = share > 0.01 ? share : 0.01
        }
    } END { for (suite in took) print took[suite], suite }' "$times" - |
        awk 'FILENAME == ARGV[1] { current[$1]; next } $2 in current' "$work/suites" - | sort -rn > "$work/times" &&
        mv "$work/times" "$times"
fi
rm -rf "$work"
exit $status
