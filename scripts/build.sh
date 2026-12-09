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
# shellcheck disable=SC2016 # The single-quoted dollars are jq's.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=${SCRATCH_PATH:-.build}
info=Sources/Main/Info.plist
# The install script, which toy holds for toy update to run.
installer=scripts/install.sh
# The apps' channel core, which toy reaches only through these products, as any client would.
core=toy-box-apple
products='["ToyBoxKit", "TranscriptKit", "ToyBoxClient"]'
megabytes=15

fail() { echo "$1" >&2; exit 1; }

version=$(plutil -extract CFBundleShortVersionString raw "$info")
if [[ -n "${TOY_VERSION:-}" && "${TOY_VERSION#v}" != "$version" ]]; then
    fail "The release is ${TOY_VERSION#v}, but $info says $version."
fi

# The package's manifest, and the manifest of every package it uses by its identity.
manifest=$(swift package --scratch-path "$scratch" dump-package)
packages=$(
    swift package --scratch-path "$scratch" show-dependencies --format json |
        jq -r '[.dependencies[] | .. | objects | select(has("identity"))] | unique_by(.identity)[] | "\(.identity)\t\(.path)"' |
        while IFS=$'\t' read -r identity path; do
            swift package dump-package --package-path "$path" | jq --arg identity "$identity" '{($identity): .}'
        done | jq -s 'add // {}'
)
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

# Starling's parts, each a target named Starling-something, take only the standard library and the system, so
# Starling can leave for a repository of its own. They depend on no target but each other's and no product, and import
# no other module of toy's or of any package toy uses.
leaks=$(query '.targets[] | select(.name | startswith("Starling")) | .name as $target | .dependencies[] |
    select(has("product") or ((.byName // .target)[0] | startswith("Starling") | not)) |
    "\($target) depends on \((.product // .byName // .target)[0])."')
others=$(query '[(.targets[] | select(.name | startswith("Starling") | not) | .name), $packages[].targets[].name] |
    join("|")')
starling=()
while IFS= read -r folder; do starling+=("$folder"); done < <(query '.targets[] | select(.name | startswith("Starling")) |
    .path // ((if .type == "test" then "Tests/" else "Sources/" end) + .name)')
if [[ -n "$leaks" ]] || imports "$others" "${starling[@]}"; then
    [[ -z "$leaks" ]] || echo "$leaks" >&2
    fail "Starling reaches past the standard library and the system."
fi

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
if [[ "${1:-}" == --checks ]]; then echo "Starling and toy reach only what they should."; exit 0; fi

# Cross-module optimization lets the compiler inline and specialize across modules, toy-box-apple's included. ToyBench
# measured it as a quarter less CPU to stream a long channel and a fifth less for a key, for a binary 0.5 MB larger.
# Link-time optimization and unchecked exclusivity measured no better, so they stay off. bench.sh builds the benchmarks
# with these flags too, so the two share one build.
build=(swift build -c release --scratch-path "$scratch" -Xswiftc -cross-module-optimization --product toy)
bin=$("${build[@]}" --show-bin-path)
# The linker embeds files that SwiftPM doesn't watch, so a binary older than either is linked again.
if [[ "$info" -nt "$bin/toy" || "$installer" -nt "$bin/toy" ]]; then rm -f "$bin/toy"; fi
"${build[@]}"

# The shipped binary keeps no symbols but the ones it exports, and the dSYM keeps the rest.
out="$scratch/dist"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
dsymutil "$bin/toy" -o "$stage/toy.dSYM"
cp "$bin/toy" "$stage/toy"
strip -Sx "$stage/toy"

# What a Mac running toy needs of the binary: Apple silicon alone, macOS 27, nothing to load but the system's
# libraries, the Info.plist that keeps its drafts and outbox apart from the Mac app's, the install script toy update
# runs, and the spec's size.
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
if ! segedit "$stage/toy" -extract __TEXT __install_sh "$stage/install.sh" 2>/dev/null ||
        ! cmp -s "$stage/install.sh" "$installer"; then
    fail "toy doesn't hold $installer."
fi
bytes=$(stat -f %z "$stage/toy")
(( bytes < megabytes * 1000 * 1000 )) || fail "toy is $bytes bytes, over the spec's $megabytes MB."

# Under the hardened runtime, as notarization requires. codesign takes the Info.plist's identifier for the signature.
codesign --force --sign "${CODESIGN_IDENTITY:--}" --options runtime --timestamp "$stage/toy"
codesign --verify --strict "$stage/toy"
rm -rf "$out/toy" "$out/toy.dSYM"
mv "$stage/toy" "$stage/toy.dSYM" "$out/"
echo "toy $version, $(( (bytes + 500) / 1000 )) KB: $out/toy"
