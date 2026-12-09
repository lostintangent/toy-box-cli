#!/bin/bash
# Run toy's tests with `swift test`, and end every process the run started however it ends, so a test that never
# returns can't leave swiftpm-testing-helper spinning after it. A run past TOY_TEST_MINUTES, 20 by default, building
# included, is stopped and fails, naming the tests that hadn't finished.
#
#   scripts/test.sh                        build and run every test
#   scripts/test.sh --filter Workflows     arguments reach swift test
#
# Builds use the scratch path in SCRATCH_PATH, or .build, as scripts/build.sh does.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
scratch=${SCRATCH_PATH:-.build}
minutes=${TOY_TEST_MINUTES:-20}
log=$(mktemp)

# Unbuffered, so the log holds every test that started even if the run is stopped.
NSUnbufferedIO=YES swift test --scratch-path "$scratch" "$@" > >(tee "$log") 2>&1 &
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
trap 'end; rm -f "$log"; exit 130' INT TERM

deadline=$((SECONDS + minutes * 60))
while kill -0 "$run" 2>/dev/null && ((SECONDS < deadline)); do sleep 1; done
if kill -0 "$run" 2>/dev/null; then
    end
    wait "$run" 2>/dev/null
    echo "The tests ran past $minutes minutes and were stopped. These hadn't finished:" >&2
    grep -oE '◇ Test [^ ]+ started' "$log" | sed -E 's/◇ Test (.*) started/\1/' | grep -vx run | sort -u > "$log.started"
    grep -oE '[✔✘] Test [^ ]+ (passed|failed)' "$log" | sed -E 's/. Test (.*) (passed|failed)/\1/' | sort -u |
        comm -23 "$log.started" - | sed 's/^/  /' >&2
    rm -f "$log" "$log.started"
    exit 1
fi
wait "$run"
status=$?
rm -f "$log"
exit $status
