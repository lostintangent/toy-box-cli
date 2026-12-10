#!/bin/bash
# Run toy's tests, and end every process the run started however it ends, so a test that never returns can't leave a
# helper spinning after it. A run past TOY_TEST_MINUTES, 20 by default, building included, is stopped and fails, naming
# the tests that hadn't finished.
#
#   scripts/test.sh                        build, then run every test
#   scripts/test.sh --unit                 build the tests but not toy itself, then run only ToyTests
#   scripts/test.sh --no-build             run every test as the last build left them, as CI does once it has built,
#                                          or with --unit, only ToyTests, unless a Swift file changed since
#   scripts/test.sh --filter E2ETests      any other arguments reach one swift test
#
# Each test target other than ToyTests runs in a process of its own. ToyTests run on the main actor, so one process
# runs them one at a time however many cores the Mac has, and they're split across a process for each other core, or
# TOY_TEST_JOBS in all, balanced by the seconds each test took last time: whole suites, and a suite that would take
# longer than a process's share split by its tests. Each process runs a built test bundle through SwiftPM's testing
# helper, as swift test does, which starts in 0.07 s where swift test takes 1.5 s, or runs swift test where there's no
# helper. It prints a line as each process ends, and the whole output of any that fails. Builds use the scratch path in
# SCRATCH_PATH, or .build, as scripts/build.sh does.
#
# The tests build with SwiftPM's native build system, which builds a change in Toy 1 to 2 s sooner than Swift Build,
# its default. SwiftPM has deprecated it. To switch back, build with --target ToyTests for --unit and without
# --build-system native, here and in CI, and the tests run from the bundle Swift Build makes for each test target.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
scratch=${SCRATCH_PATH:-.build}
minutes=${TOY_TEST_MINUTES:-20}
jobs=${TOY_TEST_JOBS:-$(sysctl -n hw.ncpu)}
work=$(mktemp -d)
# The seconds each of ToyTests' tests took, which balances the next run.
times=$scratch/test-times
unit=false build=true
while [[ ${1:-} == --unit || ${1:-} == --no-build ]]; do
    if [[ $1 == --unit ]]; then unit=true; else build=false; fi
    shift
done
# The Xcode the run builds with, found without xcrun, whose first lookups on a fresh Mac take seconds each.
developer=${DEVELOPER_DIR:-$(xcode-select -p)}
helper=$developer/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper
platform=$developer/Platforms/MacOSX.platform/Developer
# The native build system builds every test target into one bundle, in a folder of its own beside Swift Build's.
together=$scratch/$(uname -m)-apple-macosx/debug/toyPackageTests.xctest/Contents/MacOS/toyPackageTests

# When the last build that made the tests, and the toy the E2E tests run, started. A build here notes it, and CI notes
# it after building them itself. A plain swift build doesn't, since it builds with Swift Build, not the native build
# system the tests run from. Nor would the products' own times do, since a build that compiles a file to the same code
# as before, as after a change to a comment, doesn't link them again.
built=$scratch/tests-built toyBuilt=$scratch/toy-built

# Without a build, the tests would run as the last build left them, so a run stops if a Swift file it's built from
# changed after that build started, naming the file.
current() {
    local changed
    if [[ ! -e $built ]] || { ! $unit && [[ ! -e $toyBuilt ]]; }; then
        echo "There are no tests built here to run. Run scripts/test.sh without --no-build, which builds them." >&2
        return 1
    fi
    changed=$(find Package.swift Package.resolved Sources/Toy Tests \( -name '*.swift' -o -name Package.resolved \) \
        -newer "$built" | head -1)
    if [[ -z $changed ]] && ! $unit; then
        changed=$(find Package.swift Package.resolved Sources \( -name '*.swift' -o -name Package.resolved \) \
            -newer "$toyBuilt" | head -1)
    fi
    [[ -z $changed ]] && return
    echo "The tests were built before $changed changed, so they'd run as they were. Run scripts/test.sh without" \
        "--no-build, which builds them first." >&2
    return 1
}

# Runs a test target's bundle, its tests that `filter` matches or all of them, with any further arguments.
tests() {
    local target=$1 filter=$2 bundle=$together
    shift 2
    if [[ -x $bundle ]]; then
        filter=${filter:-^$target\.}
    else
        bundle=$scratch/debug/$target.xctest/Contents/MacOS/$target
    fi
    if [[ -x $helper && -x $bundle ]]; then
        DYLD_FRAMEWORK_PATH="$platform/Library/Frameworks" DYLD_LIBRARY_PATH="$platform/usr/lib" \
            "$helper" --test-bundle-path "$bundle" "$bundle" --testing-library swift-testing \
            ${filter:+--filter "$filter"} "$@"
    elif [[ ${1:-} == --list-tests ]]; then
        swift test list --scratch-path "$scratch" --build-system native --skip-build --ignore-lock
    else
        swift test --scratch-path "$scratch" --build-system native --skip-build --ignore-lock \
            --filter "${filter:-^$target\.}" "$@"
    fi
}

# Runs one process of tests, the `number`th, whose output goes to a log of its own with its status and its tests'
# times beside it, and says how it went.
process() {
    local number=$1 label=$2 status summary mark
    shift 2
    NSUnbufferedIO=YES tests "$@" --xunit-output "$work/$number.xml" > "$work/$number.log" 2>&1
    status=$?
    echo "$status" > "$work/$number.status"
    summary=$(grep -E "Test run with" "$work/$number.log" | tail -1 | sed -E 's/^. Test run with //')
    if ((status == 0)); then mark=✔; else mark=✘; fi
    echo "$mark $label: ${summary:-exited with $status}"
}

# A process for each other test target, then for each share of ToyTests, a line each in shards: what it runs, its
# test target and its filter.
shards() {
    if $build; then
        # A file whose time is when the build started, so a change made while it builds counts as after it.
        : > "$work/built"
        if $unit; then
            swift build --scratch-path "$scratch" --build-system native --product toyPackageTests || return
        else
            swift build --scratch-path "$scratch" --build-system native --build-tests || return
            cp -p "$work/built" "$toyBuilt"
        fi
        mv "$work/built" "$built"
    else
        current || return
    fi
    local others number=0 label target filter
    : > "$work/plan"
    if ! $unit; then
        find Tests -mindepth 1 -maxdepth 1 -type d ! -name ToyTests -exec basename {} \; | sort |
            awk '{ printf "%s\t%s\t\n", $1, $1 }' > "$work/plan"
    fi
    if ! tests ToyTests '' --list-tests > "$work/list" 2> "$work/list.log"; then
        cat "$work/list.log" >&2
        return 1
    fi
    touch "$times"
    python3 - "$work/list" "$times" $((jobs > 1 ? jobs - 1 : 1)) >> "$work/plan" <<'PLAN' || return
import collections, re, sys

listing, times, processes = sys.argv[1], sys.argv[2], int(sys.argv[3])
took = {}
for line in open(times):
    seconds, _, test = line.strip().partition(" ")
    if test:
        took[test] = float(seconds)
suites = collections.defaultdict(list)
for test in (line.strip() for line in open(listing)):
    if test.startswith("ToyTests."):
        suites[test.split("/")[0]].append(test)

# A test never timed counts as long as the average one that was, or a second when none was. A suite is one share,
# unless it would take longer than a process's share, when each of its tests is one.
known = [took[test] for tests in suites.values() for test in tests if test in took]
guess = sum(known) / len(known) if known else 1.0
cost = lambda test: took.get(test, guess)
seconds = {suite: sum(cost(test) for test in tests) for suite, tests in suites.items()}
share = sum(seconds.values()) / processes
units = []
for suite, tests in suites.items():
    if seconds[suite] > share and len(tests) > 1:
        units += [(cost(test), suite, [test]) for test in tests]
    else:
        units.append((seconds[suite], suite, tests))

# The slowest share goes to the process with the least to do.
loads = [[0.0, []] for _ in range(processes)]
for time, suite, tests in sorted(units, key=lambda unit: -unit[0]):
    load = min(loads, key=lambda load: load[0])
    load[0] += time
    load[1].append((suite, tests))
for _, assigned in loads:
    if not assigned:
        continue
    here = collections.Counter()
    for suite, tests in assigned:
        here[suite] += len(tests)
    labels = [suite if count == len(suites[suite]) else f"{suite}, {count} of {len(suites[suite])}"
              for suite, count in here.items()]
    patterns = [re.escape(suite) + "/" if len(tests) == len(suites[suite]) else re.escape(tests[0])
                for suite, tests in assigned]
    print("; ".join(labels), "ToyTests", "^(" + "|".join(patterns) + ")", sep="\t")
PLAN
    mv "$work/plan" "$work/shards"
    others=$(grep -v '^ToyTests' "$work/shards" | cut -f1 | paste -sd , - | sed 's/,/, /g')
    echo "Running ${others:+$others and }ToyTests' $(grep -c '^ToyTests\.' "$work/list") tests" \
        "in $(wc -l < "$work/shards" | tr -d ' ') processes."
    # ToyTests wait their turn for the main actor, so each process runs them one at a time, which takes no longer and
    # times each test alone.
    while IFS=$'\t' read -r label target filter; do
        number=$((number + 1))
        if [[ $target == ToyTests ]]; then
            process "$number" "$label" "$target" "$filter" --no-parallel &
        else
            process "$number" "$label" "$target" "$filter" &
        fi
    done < "$work/shards"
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
    processes=$(descendants "$1")
    # shellcheck disable=SC2086
    kill -KILL $processes "$1" 2>/dev/null
}
# Stops the run at the deadline, and otherwise sleeps until the run ends it.
(
    sleep $((minutes * 60))
    : > "$work/late"
    end "$run"
) &
watchdog=$!
trap 'end "$watchdog"; end "$run"; rm -rf "$work"; exit 130' INT TERM

# The shell would say how a run the watchdog stopped was killed, which the message below says better.
wait "$run" 2>/dev/null
status=$?
end "$watchdog"
wait "$watchdog" 2>/dev/null
if [[ -e $work/late ]]; then
    echo "The tests ran past $minutes minutes and were stopped. These hadn't finished:" >&2
    cat "$work"/*.log 2>/dev/null | grep -oE '◇ Test [^ ]+ started' | sed -E 's/◇ Test (.*) started/\1/' |
        grep -vx run | sort -u > "$work/started"
    cat "$work"/*.log 2>/dev/null | grep -oE '[✔✘] Test [^ ]+ (passed|failed)' |
        sed -E 's/. Test (.*) (passed|failed)/\1/' | sort -u | comm -23 "$work/started" - | sed 's/^/  /' >&2
    rm -rf "$work"
    exit 1
fi
if ((!$#)) && [[ -s $work/shards ]]; then
    status=0 tests=0 number=0
    while IFS=$'\t' read -r label _ _; do
        number=$((number + 1))
        count=$(grep -E "Test run with" "$work/$number.log" 2>/dev/null | sed -E 's/.* with ([0-9]+) tests?.*/\1/' |
            tail -1)
        tests=$((tests + ${count:-0}))
        [[ $(cat "$work/$number.status" 2>/dev/null) == 0 ]] && continue
        status=1
        printf '\n%s failed:\n' "$label"
        cat "$work/$number.log" 2>/dev/null
    done < "$work/shards"
    if ((status == 0)); then echo "All $tests tests passed."; fi
    # Each test's seconds this run, and last run's for a test this run didn't time, for every test that's still there.
    python3 - "$work/list" "$times" "$work"/*.xml > "$work/times" <<'TIMES' && mv "$work/times" "$times"
import sys
import xml.etree.ElementTree as tree

listing, times, *reports = sys.argv[1:]
tests = {line.strip() for line in open(listing)}
took = {}
for line in open(times):
    seconds, _, test = line.strip().partition(" ")
    if test:
        took[test] = seconds
for report in reports:
    try:
        cases = tree.parse(report).iter("testcase")
    except (OSError, tree.ParseError):
        continue
    for case in cases:
        took[f"{case.get('classname')}/{case.get('name')}"] = case.get("time")
for test, seconds in sorted(took.items(), key=lambda item: -float(item[1])):
    if test in tests:
        print(seconds, test)
TIMES
fi
rm -rf "$work"
exit $status
