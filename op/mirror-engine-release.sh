#!/usr/bin/env bash
# Copy upstream's engine binaries for the pinned engine version into a release
# on the Open Paws fork, so the launchers never download from upstream.
#
# usage: op/mirror-engine-release.sh        (from the repository root, on op)
#
# Every binary is checked against engine-checksums.txt before anything is
# published, and nothing downloaded is ever executed. Needs the gh CLI, logged
# in with write access to the fork. Run it once per engine version, before
# tagging a release whose scripts/VERSION changed.
#
# OP_IMPECCABLE_GH_REPO overrides the fork (default Open-Paws/impeccable).
set -euo pipefail

UPSTREAM_REPO="pbakaus/impeccable"
FORK_REPO="${OP_IMPECCABLE_GH_REPO:-Open-Paws/impeccable}"
SCRIPTS=".claude/skills/impeccable/scripts"
MANIFEST="$SCRIPTS/engine-checksums.txt"

die() {
  echo "mirror-engine-release: $*" >&2
  exit 1
}

[ -f "$SCRIPTS/VERSION" ] && [ -f "$MANIFEST" ] || die "run this from the repository root"
VERSION="$(tr -d ' \t\r\n' < "$SCRIPTS/VERSION")"
TAG="engine-v$VERSION"

if gh release view "$TAG" --repo "$FORK_REPO" >/dev/null 2>&1; then
  die "$FORK_REPO already has a release $TAG; delete it first if it must be replaced"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The manifest decides which files are mirrored and what each must hash to.
awk -v v="$VERSION" '$1 == v { print $3 "  " $2 }' "$MANIFEST" | tr -d '\r' > "$TMP/SHA256SUMS"
[ -s "$TMP/SHA256SUMS" ] || die "$MANIFEST has no entries for engine $VERSION"

while read -r _ asset; do
  echo "Downloading $asset from $UPSTREAM_REPO $TAG"
  gh release download "$TAG" --repo "$UPSTREAM_REPO" --pattern "$asset" --dir "$TMP"
done < "$TMP/SHA256SUMS"

if command -v shasum >/dev/null 2>&1; then
  (cd "$TMP" && shasum -a 256 -c SHA256SUMS) || die "a download does not match $MANIFEST; nothing was published"
else
  (cd "$TMP" && sha256sum -c SHA256SUMS) || die "a download does not match $MANIFEST; nothing was published"
fi

# The release needs upstream's engine tag on the fork.
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null ||
  git fetch --quiet upstream "refs/tags/$TAG:refs/tags/$TAG"
git push --quiet "https://github.com/$FORK_REPO.git" "refs/tags/$TAG"

NOTES="Engine $VERSION binaries copied unchanged from https://github.com/$UPSTREAM_REPO/releases/tag/$TAG and verified against $MANIFEST. Built by upstream, not by Open Paws. Licensed Apache-2.0; see LICENSE and NOTICE.md in this repository."
gh release create "$TAG" --repo "$FORK_REPO" --verify-tag --latest=false \
  --title "Engine $VERSION (mirrored from upstream)" --notes "$NOTES" \
  "$TMP"/impeccable-* "$TMP/SHA256SUMS"

echo "Published $TAG on $FORK_REPO"
