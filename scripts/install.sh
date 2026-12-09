#!/bin/sh
# Installs toy, Toy Box in your terminal, from this repository's releases:
#
#   curl -fsSL https://raw.githubusercontent.com/lostintangent/toy-box-cli/main/scripts/install.sh | sh
#
# It takes the newest release, which GitHub's releases/latest link names, and downloads it from the release's own
# links, so it never asks GitHub's API, whose limit a busy office or VPN can use up. The download must match its
# checksum and then run as the version it claims before it's put at ~/.local/bin/toy, so a failure anywhere leaves toy
# as it was. A toy that Homebrew installed is Homebrew's to update. toy update runs this same script, from a copy inside
# the binary, to update itself. These change what it does:
#
#   TOY_VERSION=v0.1.0      a release or prerelease by its tag, rather than the newest release
#   TOY_INSTALL_DIR=<path>  the folder toy goes in, rather than ~/.local/bin
#   TOY_CURRENT=<version>   update a toy at this version, only to a newer one
#   TOY_RELEASES=<url>      the releases' pages, which the tests point at a stand-in for GitHub
set -euf

releases=${TOY_RELEASES:-https://github.com/lostintangent/toy-box-cli/releases}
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
[ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "toy runs only on Apple silicon."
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

if [ -n "${TOY_VERSION:-}" ]; then
  tag=v${TOY_VERSION#v}
else
  # releases/latest redirects to the newest release's page, whose address ends in its tag.
  latest=$(curl -fsS -o /dev/null -w '%{redirect_url}' "$releases/latest" 2>/dev/null || true)
  case $latest in
    */releases/tag/?*) tag=${latest##*/releases/tag/} ;;
    *) fail "it couldn't find the newest release at $releases/latest." ;;
  esac
fi
# Versions order as semantic versioning orders them, so a prerelease comes before its release and alpha.10 after
# alpha.2.
if [ -n "$current" ] && ! /usr/bin/jq -en --arg new "$tag" --arg current "$current" '
  def order: ltrimstr("v") | capture("^(?<core>[0-9]+\\.[0-9]+\\.[0-9]+)(-(?<pre>[0-9A-Za-z.-]+))?(\\+.*)?$")
    | [(.core | split(".") | map(tonumber)), (if .pre then 0 else 1 end),
       ((.pre // "") | split(".") | map(tonumber? // .))];
  ($new | order) > ($current | order)' >/dev/null 2>&1; then
  echo "toy ${current#v} is up to date."
  succeeded=1
  exit 0
fi
version=${tag#v}
zip=$releases/download/$tag/toy-macos.zip

echo "Downloading toy ${version}…"
curl -fsSL "$zip" -o "$work/toy-macos.zip" && curl -fsSL "$zip.sha256" -o "$work/toy-macos.zip.sha256" ||
  fail "it couldn't download $zip."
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
  echo "What's new: $releases/tag/$tag"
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
