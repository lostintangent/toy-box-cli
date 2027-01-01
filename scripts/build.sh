#!/bin/bash
# Build toy for release, for macOS 27 on Apple silicon, check how its parts reach each other and what the binary
# holds, and sign it into dist/toy in the scratch path, beside the toy.dSYM that symbolicates its crashes. Builds use
# the scratch path in SCRATCH_PATH, or .build, so teammates sharing a working tree each build in their own.
#
# A release names its Developer ID in CODESIGN_IDENTITY, which signs ad hoc when it's empty, and its tag in
# TOY_VERSION, which has to match the version in Sources/Main/Info.plist.
#
#   scripts/build.sh            check, build and sign toy
#   scripts/build.sh --checks   only check how toy's parts reach each other, in seconds, as before a push
#   scripts/build.sh --sign     only sign the toy a build left in dist again, as a release does with CI's
# shellcheck disable=SC2016 # The single-quoted dollars are jq's.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=${SCRATCH_PATH:-.build}
info=Sources/Main/Info.plist
# The apps' channel core, which toy reaches only through these products, as any client would.
core=toy-box-apple
products='["ToyBoxKit", "TranscriptKit", "ToyBoxClient"]'
megabytes=15

# What toy's signed as. Every toy from 0.1.9 on installs an update only if it's signed so, so this never changes.
identifier=dev.toybox.toy

fail() { echo "$1" >&2; exit 1; }
# Signs toy under the hardened runtime, as notarization requires. codesign takes the Info.plist's identifier.
sign() {
    codesign --force --sign "${CODESIGN_IDENTITY:--}" --options runtime --timestamp "$1"
    codesign --verify --strict "$1"
    codesign --verify -R="identifier \"$identifier\"" "$1" 2>/dev/null ||
        fail "toy is signed as $(codesign -dv "$1" 2>&1 | sed -n 's/^Identifier=//p') rather than $identifier."
}

version=$(plutil -extract CFBundleShortVersionString raw "$info")
if [[ -n "${TOY_VERSION:-}" && "${TOY_VERSION#v}" != "$version" ]]; then
    fail "The release is ${TOY_VERSION#v}, but $info says $version."
fi
if [[ "${1:-}" == --sign ]]; then
    binary=$scratch/dist/toy
    [[ "$("$binary" --version 2>/dev/null)" == "toy $version" ]] || fail "$scratch/dist holds no toy $version."
    sign "$binary"
    exit 0
fi

# The package's manifest and the channel core's, which the checks read, side by side.
dumps=$(mktemp -d)
trap 'rm -rf "$dumps"' EXIT
checkout=$scratch/checkouts/$core
[[ -d "$checkout" ]] || swift package --scratch-path "$scratch" resolve
swift package --scratch-path "$scratch" dump-package > "$dumps/toy.json" &
swift package dump-package --package-path "$checkout" > "$dumps/core.json" || fail "$core's manifest didn't load."
wait $! || fail "The package's manifest didn't load."
manifest=$(cat "$dumps/toy.json")
packages=$(jq --arg core "$core" '{($core): .}' "$dumps/core.json")
query() { jq -r --arg core "$core" --argjson products "$products" --argjson packages "$packages" "$1" <<< "$manifest"; }
# Prints each import of the modules, a pattern such as "A|B", in the folders that exist, and fails if there are none.
imports() {
    local modules=$1 folder folders=() import end
    shift
    for folder in "$@"; do if [[ -d "$folder" ]]; then folders+=("$folder"); fi; done
    [[ -n "$modules" && ${#folders[@]} -gt 0 ]] || return 1
    import="^[[:space:]]*(@[^[:space:]]+[[:space:]]+)*([a-z]+[[:space:]]+)?import[[:space:]]+([a-z]+[[:space:]]+)?"
    end="([.;[:space:]]|$)"
    grep -rnE --include='*.swift' "$import($modules)$end" "${folders[@]}"
}

# toy takes the apps' channel core only through its library products: no other product, no module those products
# don't hold, and no @testable or @_spi import of any of it.
wrong=$(query '.targets[] | .name as $target | .dependencies[] |
    select(.product and .product[1] == $core and (.product[0] | IN($products[]) | not)) |
    "\($target) depends on \(.product[0])."')
core_modules=$(query '[($packages[$core].targets // [])[].name] | join("|")')
hidden=$(query '($packages[$core] // {targets: [], products: []}) |
    [.products[] | select(.name | IN($products[])) | .targets[]] as $public |
    [.targets[].name | select(IN($public[]) | not)] | join("|")')
sources=()
for folder in Sources Tests Benchmarks; do if [[ -d "$folder" ]]; then sources+=("$folder"); fi; done
if [[ -n "$wrong" ]] || imports "$hidden" "${sources[@]}" ||
        { [[ -n "$core_modules" ]] &&
            grep -rnE --include='*.swift' "@(testable|_spi).*import.*($core_modules)([.;[:space:]]|$)" "${sources[@]}"; }
then
    [[ -z "$wrong" ]] || echo "$wrong" >&2
    fail "toy reaches $core other than through $(jq -r 'join(", ")' <<< "$products")."
fi
if find "${sources[@]}" -type l -print | grep .; then fail "A file is linked in from outside toy."; fi
# toy updates through the copy of Starling's installer it's built with, and installs through the one install.sh fetches,
# so the two are the same revision.
pinned=$(jq -r '.pins[] | select(.identity == "starling") | .state.revision' Package.resolved)
fetched=$(sed -n 's/^starling=//p' scripts/install.sh)
[[ "$fetched" == "$pinned" ]] ||
    fail "scripts/install.sh fetches Starling's installer at ${fetched:-no revision}, but Package.resolved pins $pinned."
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == "$identifier" ]] ||
    fail "$info names toy $(plutil -extract CFBundleIdentifier raw "$info"), but toy's updates need $identifier."
if [[ "${1:-}" == --checks ]]; then echo "toy reaches only what it should."; exit 0; fi

# Cross-module optimization lets the compiler inline and specialize across modules, toy-box-apple's included. ToyBench
# measured it as a quarter less CPU to stream a long channel and a fifth less for a key, for a binary 0.5 MB larger.
# Link-time optimization and unchecked exclusivity measured no better, so they stay off. bench.sh builds the benchmarks
# with these flags too, so the two share one build.
build=(swift build -c release --scratch-path "$scratch" -Xswiftc -cross-module-optimization --product toy)
bin=$("${build[@]}" --show-bin-path)
# The linker embeds the Info.plist, which SwiftPM doesn't watch, so a binary older than it is linked again.
if [[ "$info" -nt "$bin/toy" ]]; then rm -f "$bin/toy"; fi
"${build[@]}"

# The shipped binary keeps only the symbols the dynamic linker needs, as an app does, which is 11% smaller than
# keeping its globals too. The dSYM keeps them all, so a crash report symbolicates against the release's.
out="$scratch/dist"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
trap 'rm -rf "$stage" "$dumps"' EXIT
dsymutil "$bin/toy" -o "$stage/toy.dSYM"
cp "$bin/toy" "$stage/toy"
strip "$stage/toy"

# What a Mac running toy needs of the binary: Apple silicon alone, macOS 27, nothing to load but the system's
# libraries, the Info.plist that keeps its drafts and outbox apart from the Mac app's, and a size under the bar
# Benchmarks/README.md sets.
archs=$(lipo -archs "$stage/toy")
[[ "$archs" == arm64 ]] || fail "toy is for $archs rather than Apple silicon alone."
minimum=$(vtool -show-build "$stage/toy" | awk '$1 == "minos" { print $2 }')
[[ "$minimum" == 27.0 ]] || fail "toy requires macOS $minimum rather than 27.0."
if otool -L "$stage/toy" | tail -n +2 | awk '{ print $1 }' | grep -vE '^(/usr/lib|/System/Library)/'; then
    fail "toy loads a library from outside the system."
fi
if ! segedit "$stage/toy" -extract __TEXT __info_plist "$stage/Info.plist" 2>/dev/null ||
        ! cmp -s "$stage/Info.plist" "$info"; then
    fail "toy doesn't hold $info."
fi
bytes=$(stat -f %z "$stage/toy")
(( bytes < megabytes * 1000 * 1000 )) || fail "toy is $bytes bytes, over its $megabytes MB bar."

sign "$stage/toy"
rm -rf "$out/toy" "$out/toy.dSYM"
mv "$stage/toy" "$stage/toy.dSYM" "$out/"
echo "toy $version, $(( (bytes + 500) / 1000 )) KB: $out/toy"
