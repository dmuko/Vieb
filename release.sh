#!/bin/bash
# Wim's release, from main to `brew upgrade`: builds Wim.app for Apple
# Silicon, signs it with the Developer ID, notarises and staples the disk
# image, tags the commit, puts the image on a GitHub release in dmuko/Wim
# and points the cask in dmuko/homebrew-tap at it, so that
#
#   brew install --cask dmuko/tap/wim
#
# installs it and brew upgrade brings the next one.
#
#   ./release.sh             the next Wim on this Search version: VERSION is
#                            1.0.22 and wim-1.0.22.1 is out, so 1.0.22.2
#   ./release.sh 1.0.22.3    that version
#   ./release.sh tap         the tap only, for the latest release (when the
#                            push to the tap failed after the release)
#
# This is Wim's own; tap.sh and publish.sh are Search's (its tap, its site
# and update feed) and are left as upstream has them. See FORK.md.
#
# What it needs, once:
#   - a Developer ID Application certificate in the login keychain
#     (SEARCH_SIGN_IDENTITY names it; otherwise build.sh takes the first)
#   - a notarytool profile for the same team: WIM_NOTARY_PROFILE names it,
#     default "dmucode", the one dmucode's releases use
#   - gh, signed in with push rights to dmuko/Wim and dmuko/homebrew-tap
#
# Before running it, WIM-CHANGELOG.md needs a section for the version
# ("## 1.0.22.2 — date"): it becomes the release's notes.
set -euo pipefail

cd "$(dirname "$0")"
REPO="dmuko/Wim"
TAP="dmuko/homebrew-tap"
PROFILE="${WIM_NOTARY_PROFILE:-dmucode}"
SEARCH_VERSION="$(tr -d '[:space:]' < VERSION)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "release: $*" >&2; exit 1; }

# The cask, written whole every time: the tap holds nothing of it by hand.
point_tap() {
  local V="$1" SHA="$2"
  git clone -q "https://github.com/$TAP.git" "$WORK/tap"
  mkdir -p "$WORK/tap/Casks"
  cat > "$WORK/tap/Casks/wim.rb" <<RUBY
cask "wim" do
  version "$V"
  sha256 "$SHA"

  url "https://github.com/$REPO/releases/download/wim-#{version}/Wim-#{version}.dmg"
  name "Wim"
  desc "Keyboard-driven WebKit browser with Vim keys, a fork of Search"
  homepage "https://github.com/$REPO"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Wim.app"

  zap trash: [
    "~/Library/Application Support/Wim",
    "~/Library/Caches/com.dmuko.wim",
    "~/Library/HTTPStorages/com.dmuko.wim",
    "~/Library/Preferences/com.dmuko.wim.plist",
    "~/Library/Saved Application State/com.dmuko.wim.savedState",
    "~/Library/WebKit/com.dmuko.wim",
  ]
end
RUBY
  git -C "$WORK/tap" add Casks/wim.rb
  if git -C "$WORK/tap" diff --cached --quiet; then
    echo "the tap already has Wim $V"
    return 0
  fi
  git -C "$WORK/tap" commit -qm "Wim $V"
  git -C "$WORK/tap" push -q
  echo "tap: Wim $V, sha256 $SHA"
}

command -v gh >/dev/null || fail "gh is missing (brew install gh)"
gh auth status >/dev/null 2>&1 || fail "gh isn't signed in (gh auth login)"

if [ "${1:-}" = "tap" ]; then
  TAG="$(gh release view -R "$REPO" --json tagName --jq .tagName)"
  V="${TAG#wim-}"
  gh release download "$TAG" -R "$REPO" -p "Wim-$V.dmg" -D "$WORK" \
    || fail "no Wim-$V.dmg on the $TAG release"
  point_tap "$V" "$(shasum -a 256 "$WORK/Wim-$V.dmg" | cut -d' ' -f1)"
  exit 0
fi

# What gets released is main as GitHub has it, and nothing else.
[ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || fail "not on main"
git diff --quiet && git diff --cached --quiet || fail "the working tree has changes"
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main isn't origin/main — pull or push first"

TAGS="$(git ls-remote --tags origin | sed -n 's|.*refs/tags/wim-\([0-9.]*\)$|\1|p')"
if [ $# -ge 1 ]; then
  V="$1"
else
  LAST="$(printf '%s\n' "$TAGS" | sed -n "s/^$SEARCH_VERSION\.\([0-9]*\)$/\1/p" | sort -n | tail -1)"
  V="$SEARCH_VERSION.$(( ${LAST:-0} + 1 ))"
fi
[[ "$V" =~ ^${SEARCH_VERSION//./\\.}\.[1-9][0-9]*$ ]] \
  || fail "a Wim version is VERSION ($SEARCH_VERSION) and a number of its own, as $SEARCH_VERSION.1 — not “$V”"
grep -qxF "$V" <<< "$TAGS" && fail "wim-$V is out already"

# The notes: the version's section of WIM-CHANGELOG.md, without its heading.
NOTES="$WORK/notes.md"
awk -v v="$V" '
  /^## / { if (on) exit; if ($2 == v) { on = 1; next } }
  on { print }' WIM-CHANGELOG.md > "$NOTES"
grep -q '[^[:space:]]' "$NOTES" || fail "WIM-CHANGELOG.md has no section “## $V — date” with something in it"

xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 \
  || fail "no notarytool profile “$PROFILE” (xcrun notarytool store-credentials $PROFILE, or WIM_NOTARY_PROFILE)"
grep -q "Developer ID Application" <<< "$(security find-identity -v -p codesigning)" \
  || fail "no Developer ID Application certificate in the keychain"

echo "release: Wim $V, on Search $SEARCH_VERSION, from $(git rev-parse --short HEAD)"

# Passkeys and Sync with iCloud need a provisioning profile Wim doesn't have
# (build.sh leaves their entitlements out without one), so the app is the
# Developer ID build without them. "release dmg" signs the app and the image;
# the notarising is done here, the image alone, which covers the app in it.
SEARCH_ARCH=arm64 WIM_VERSION="$V" ./build.sh release dmg
APP="build/Wim.app"
DMG="build/Wim.dmg"
[ "$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist")" = "$V" ] \
  || fail "$APP isn't $V"
[ "$(lipo -archs "$APP/Contents/MacOS/Wim")" = "arm64" ] || fail "$APP isn't an Apple Silicon build"
codesign --verify --deep --strict "$APP" || fail "$APP doesn't verify"
# Read whole first: grep -q stops reading early, and under pipefail
# codesign's broken pipe would count as a failure.
SIGNATURE="$(codesign -dvv "$APP" 2>&1)"
grep -q "Authority=Developer ID Application" <<< "$SIGNATURE" || fail "$APP isn't signed with the Developer ID"

xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format json > "$WORK/notary.json" \
  || { cat "$WORK/notary.json" >&2; fail "notarising failed"; }
STATUS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$WORK/notary.json")"
if [ "$STATUS" != "Accepted" ]; then
  ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("id",""))' "$WORK/notary.json")"
  [ -n "$ID" ] && xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2 || true
  fail "Apple said “$STATUS” to $DMG"
fi
xcrun stapler staple -q "$DMG"
xcrun stapler validate -q "$DMG"
spctl --assess --type open --context context:primary-signature "$DMG" || fail "Gatekeeper refuses $DMG"

OUT="build/Wim-$V.dmg"
cp "$DMG" "$OUT"
SHA="$(shasum -a 256 "$OUT" | cut -d' ' -f1)"

git tag -a "wim-$V" -m "Wim $V"
git push -q origin "wim-$V"
gh release create "wim-$V" "$OUT" -R "$REPO" --verify-tag --latest \
  --title "Wim $V" --notes-file "$NOTES"
point_tap "$V" "$SHA"
echo "released: Wim $V — https://github.com/$REPO/releases/tag/wim-$V"
