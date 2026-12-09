#!/bin/sh
# Installs toy, Toy Box in your terminal, from this repository's releases:
#
#   curl -fsSL https://raw.githubusercontent.com/lostintangent/toy-box-cli/main/scripts/install.sh | sh
#
# It takes the newest release, or the newest prerelease while there's no release, as toy update orders them. The
# download must match its checksum and then run as the version it claims before it's put at ~/.local/bin/toy, so a
# failure anywhere leaves toy as it was. A toy that Homebrew installed is Homebrew's to update. toy update runs this
# same script, from a copy inside the binary, to update itself. These change what it does:
#
#   TOY_VERSION=v0.1.0      a release by its tag, rather than the newest
#   TOY_INSTALL_DIR=<path>  the folder toy goes in, rather than ~/.local/bin
#   TOY_CURRENT=<version>   update a toy at this version: only to a newer one, and to a prerelease only from one
#   TOY_RELEASES_URL=<url>  the releases as GitHub's API lists them, which the tests point at a fake feed
set -euf

feed=${TOY_RELEASES_URL:-https://api.github.com/repos/lostintangent/toy-box-cli/releases?per_page=100}
folder=${TOY_INSTALL_DIR:-$HOME/.local/bin}
target=$folder/toy
current=${TOY_CURRENT:-}
done=installed sudo="Set TOY_INSTALL_DIR to a folder you can write to, or run it with sudo."
if [ -n "$current" ]; then done=updated sudo="Run it again with sudo."; fi

fail() {
  echo "toy wasn't $done: $1" >&2
  exit 1
}

[ "$(uname -s)" = Darwin ] || fail "toy runs only on macOS."
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "toy runs only on Apple silicon."
macos=$(sw_vers -productVersion)
[ "${macos%%.*}" -ge 27 ] || fail "toy needs macOS 27 or newer, and this Mac runs macOS $macos."
case "$folder/ $(readlink "$target" 2>/dev/null)" in
  */Cellar/*) fail "Homebrew installed the toy at $target, so it updates it too: brew upgrade toy" ;;
esac

work=$(mktemp -d)
staged=$folder/.toy-install-$$
# macOS's sh, bash 3.2, ends with 0 when an error such as an unset name stops a script with an EXIT trap, so only an
# end the script reaches on purpose succeeds.
succeeded=
trap 'rm -rf "$work" "$staged"; [ -n "$succeeded" ] || exit 1' EXIT

curl -fsSL -H "Accept: application/vnd.github+json" "$feed" -o "$work/releases.json" ||
  fail "it couldn't read the releases at $feed."

# Versions order as semantic versioning orders them, so a prerelease comes before its release and alpha.10 after
# alpha.2. A release that's a draft, or lacks the zip or its checksum, isn't one to install. It prints five words, since
# none holds a space: the tag, the two downloads' addresses, the release's page, and whether it's newer than the
# current toy.
# shellcheck disable=SC2046
set -- $(/usr/bin/jq -r --arg pinned "${TOY_VERSION:-}" --arg current "$current" '
  def parts: ltrimstr("v") | capture("^(?<core>[0-9]+\\.[0-9]+\\.[0-9]+)(-(?<pre>[0-9A-Za-z.-]+))?(\\+.*)?$");
  def order: parts | [(.core | split(".") | map(tonumber)), (if .pre then 0 else 1 end),
    ((.pre // "") | split(".") | map(tonumber? // .))];
  def asset($name): [.assets[] | select(.name == $name) | .browser_download_url][0];
  [.[] | select(.draft | not)
    | {tag: .tag_name, prerelease: (.prerelease or (.tag_name | parts | .pre != null)),
       zip: asset("toy-macos.zip"), checksum: asset("toy-macos.zip.sha256"), page: (.html_url // "-")}
    | select(.zip and .checksum)]
  | if $pinned != "" then map(select(.tag == $pinned or .tag == "v" + $pinned))
    elif $current != "" then (if ($current | parts | .pre) then . else map(select(.prerelease | not)) end)
    elif any(.[]; .prerelease | not) then map(select(.prerelease | not))
    else . end
  | max_by(.tag | order)
  | if . then .tag, .zip, .checksum, .page,
      (if $current != "" and (.tag | order) <= ($current | order) then "current" else "newer" end)
    elif $current != "" then "-", "-", "-", "-", "current"
    else empty end' "$work/releases.json" 2>/dev/null)
[ $# -eq 5 ] || fail "there's no release${TOY_VERSION:+ tagged $TOY_VERSION} to install."
version=${1#v} zip=$2 checksum=$3 page=$4
if [ "$5" = current ]; then
  echo "toy ${current#v} is up to date."
  succeeded=1
  exit 0
fi

# Braces end the name, since sh under a UTF-8 locale reads a letter like … as part of it.
echo "Downloading toy ${version}…"
curl -fsSL "$zip" -o "$work/toy-macos.zip" && curl -fsSL "$checksum" -o "$work/toy-macos.zip.sha256" ||
  fail "it couldn't download toy $version."
expected=$(awk '{ print $1; exit }' "$work/toy-macos.zip.sha256")
[ -n "$expected" ] && [ "$(shasum -a 256 "$work/toy-macos.zip" | awk '{ print $1 }')" = "$expected" ] ||
  fail "toy $version's download didn't match its checksum."
ditto -x -k "$work/toy-macos.zip" "$work/release" 2>/dev/null &&
  [ "$("$work/release/toy" --version 2>/dev/null </dev/null)" = "toy $version" ] ||
  fail "toy $version's download didn't run."

# A rename within the folder puts toy in place at once, so nothing ever runs half a binary.
mkdir -p "$folder" 2>/dev/null && cp "$work/release/toy" "$staged" 2>/dev/null && mv -f "$staged" "$target" ||
  fail "it can't write to $folder. $sudo"
if [ -n "$current" ]; then
  echo "Updated toy from ${current#v} to $version."
  [ "$page" = - ] || echo "What's new: $page"
  succeeded=1
  exit 0
fi
echo "Installed toy $version at $target."

case ":$PATH:" in
  *":$folder:"*)
    found=$(command -v toy || true)
    [ "$found" = "$target" ] || echo "Another toy comes first on your PATH, at $found."
    ;;
  *)
    case $folder in
      "$HOME"/*) shown="\$HOME${folder#"$HOME"}" ;;
      *) shown=$folder ;;
    esac
    echo
    echo "$folder isn't on your PATH yet. Add it, then open a new terminal:"
    shell=${SHELL:-zsh}
    case ${shell##*/} in
      fish) echo "  fish_add_path $shown" ;;
      bash) echo "  echo 'export PATH=\"$shown:\$PATH\"' >> ~/.bash_profile" ;;
      *) echo "  echo 'export PATH=\"$shown:\$PATH\"' >> ~/.zshrc" ;;
    esac
    ;;
esac
succeeded=1
