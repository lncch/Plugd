#!/bin/bash
# Run after the GitHub release is up. Checks that the release's Plugd.zip and Plugd.dmg are the files built
# here, then publishes Sparkle's feed (docs/appcast.xml) and bumps both Homebrew casks.
# build.sh only stages the feed: a feed signed for a zip that is missing, or for a rebuilt zip with other
# bytes, breaks updates for everyone. Commit and push docs/appcast.xml and the casks after this passes.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/^VERSION=//p' build.sh)
STAGED=appcast.staged.xml
SIGN=vendor/sparkle/bin/sign_update
fail() { echo "publish: $*. Nothing was published." >&2; exit 1; }
[ -f "$STAGED" ] || fail "no $STAGED (a notarized ./build.sh writes it)"
grep -q "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" "$STAGED" || fail "$STAGED is not for $VERSION"
DL=$(mktemp -d)
trap 'rm -rf "$DL"' EXIT
for f in Plugd.zip Plugd.dmg; do
  curl -fsSL -o "$DL/$f" "https://github.com/lncch/Plugd/releases/download/v$VERSION/$f" || fail "cannot download $f for v$VERSION"
  [ "$(shasum -a 256 < "$DL/$f")" = "$(shasum -a 256 < "$f")" ] || fail "$f on GitHub differs from the local one (rebuilt after the release?)"
done
"$SIGN" --account plugd --verify "$STAGED" >/dev/null || fail "the staged feed's signature is bad"
ED=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$STAGED")
LEN=$(sed -n 's/.*length="\([0-9]*\)".*/\1/p' "$STAGED")
"$SIGN" --account plugd --verify "$DL/Plugd.zip" "$ED" >/dev/null || fail "the feed's signature does not match the released zip"
[ "$LEN" = "$(stat -f %z "$DL/Plugd.zip")" ] || fail "the feed's length does not match the released zip"
grep -q "url=\"https://github.com/lncch/Plugd/releases/download/v$VERSION/Plugd.zip\"" "$STAGED" || fail "the feed points at another URL"
cp "$STAGED" docs/appcast.xml
SHA=$(shasum -a 256 "$DL/Plugd.dmg" | cut -d' ' -f1)
for c in Casks/plugd.rb "$(brew --repository lncch/tap 2>/dev/null)/Casks/plugd.rb"; do
  if [ -f "$c" ]; then
    sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$c"
    echo "cask $c: $VERSION $SHA"
  fi
done
echo "published docs/appcast.xml for Plugd $VERSION"
