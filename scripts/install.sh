#!/bin/sh
# Installs toy, Toy Box in your terminal, with Starling's installer at the revision toy is built with, which
# scripts/build.sh --checks keeps the same as Package.resolved's, so no change to Starling reaches an install before toy
# takes it:
#
#   curl -fsSL https://raw.githubusercontent.com/lostintangent/toy-box-cli/main/scripts/install.sh | sh
#
# TOY_VERSION names a release by its tag, rather than the newest, and TOY_INSTALL_DIR the folder toy goes in, rather
# than ~/.local/bin.
set -eu
starling=bd17f94d4739d87f7ce4d8a2956071b79aeffe4a
url=https://raw.githubusercontent.com/lostintangent/starling/$starling/Sources/StarlingUpdate/install.sh
installer=$(curl -fsSL "$url") && [ -n "$installer" ] ||
  { echo "toy wasn't installed: it couldn't download Starling's installer." >&2; exit 1; }
sh -c "$installer" install.sh lostintangent/toy-box-cli --name toy --identifier dev.toybox.toy \
  ${TOY_VERSION:+--version "$TOY_VERSION"} ${TOY_INSTALL_DIR:+--to "$TOY_INSTALL_DIR"} "$@"
