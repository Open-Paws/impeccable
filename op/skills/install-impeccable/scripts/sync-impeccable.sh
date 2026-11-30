#!/usr/bin/env bash
# Copy the Open Paws build of the impeccable skill, at one released tag, into a
# project's .claude/skills/impeccable. Commit the result in that project so
# every version bump is a reviewable diff.
#
# usage: sync-impeccable.sh <tag|latest> <project-path> [--allow-unsigned] [--force]
#        sync-impeccable.sh --list
#
#   <tag>             a release tag of the Open Paws fork, e.g. op-v1
#   latest            the highest op-v<number> release tag
#   <project-path>    the project to install into
#   --allow-unsigned  accept a tag whose signature cannot be verified
#   --force           replace a skill copy that has uncommitted changes
#   --list            print the release tags, newest first, and exit
#
# Exit codes: 0 installed, 1 other failure, 2 usage, 3 the tag's signature was
# not verified, 4 the project's copy has uncommitted changes, 5 no such release.
#
# OP_IMPECCABLE_REPO overrides the repository the tag is read from.
set -euo pipefail

REPO="${OP_IMPECCABLE_REPO:-https://github.com/Open-Paws/impeccable.git}"
SKILL_PATH=".claude/skills/impeccable"

usage() {
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-2}"
}
die() {
  code="$1"
  shift
  echo "sync-impeccable: $*" >&2
  exit "$code"
}
# Release tags are op-v<number>; anything else in the repository is ignored.
release_tags() {
  git ls-remote --tags --refs "$REPO" 'refs/tags/op-v*' 2>/dev/null |
    sed 's|.*refs/tags/op-v||' | grep -E '^[0-9]+$' | sort -rn | sed 's/^/op-v/'
}

TAG=""
PROJECT=""
ALLOW_UNSIGNED=0
FORCE=0
LIST=0
for arg in "$@"; do
  case "$arg" in
    --allow-unsigned) ALLOW_UNSIGNED=1 ;;
    --force) FORCE=1 ;;
    --list) LIST=1 ;;
    -h|--help) usage 0 ;;
    -*) die 2 "unknown option $arg" ;;
    *)
      if [ -z "$TAG" ]; then TAG="$arg"
      elif [ -z "$PROJECT" ]; then PROJECT="$arg"
      else die 2 "unexpected argument $arg"
      fi ;;
  esac
done

if [ "$LIST" = 1 ]; then
  tags="$(release_tags || true)"
  [ -n "$tags" ] || die 5 "no op-v<number> release tags in $REPO (or the repository cannot be read)"
  echo "$tags"
  exit 0
fi

[ -n "$TAG" ] && [ -n "$PROJECT" ] || usage
[ -d "$PROJECT" ] || die 1 "$PROJECT is not a directory"
PROJECT="$(cd "$PROJECT" && pwd)"
DEST="$PROJECT/$SKILL_PATH"

if [ "$TAG" = latest ]; then
  TAG="$(release_tags | head -n 1 || true)"
  [ -n "$TAG" ] || die 5 "no op-v<number> release tags in $REPO (or the repository cannot be read)"
fi

# Projects consume tags only: a branch name here would make the copy drift.
git ls-remote --exit-code --tags "$REPO" "refs/tags/$TAG" >/dev/null 2>&1 ||
  die 5 "$TAG is not a tag in $REPO (or the repository cannot be read)"

# Never overwrite local edits to the skill copy without being asked to.
if [ "$FORCE" = 0 ] && git -C "$PROJECT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if [ -n "$(git -C "$PROJECT" status --porcelain -- "$SKILL_PATH")" ]; then
    die 4 "$SKILL_PATH has uncommitted changes in $PROJECT; commit or discard them, or pass --force"
  fi
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
SRC="$TMP/src"

# A shallow, sparse clone: only the skill folder and the licence files are
# fetched, not the whole upstream history.
git -c advice.detachedHead=false clone --quiet --depth 1 --filter=blob:none --sparse \
  --branch "$TAG" "$REPO" "$SRC" 2>/dev/null ||
  die 1 "could not clone $TAG from $REPO"
git -C "$SRC" sparse-checkout set --no-cone "/$SKILL_PATH/" /LICENSE /NOTICE.md 2>/dev/null
[ -f "$SRC/$SKILL_PATH/SKILL.md" ] || die 1 "$TAG has no $SKILL_PATH/SKILL.md"

SIGNATURE="verified"
if ! git -C "$SRC" verify-tag "$TAG" >/dev/null 2>&1; then
  if [ "$ALLOW_UNSIGNED" = 1 ]; then
    SIGNATURE="not verified"
    echo "sync-impeccable: warning: the signature on $TAG was not verified" >&2
  else
    die 3 "$TAG is unsigned or signed by a key this machine does not trust; pass --allow-unsigned to install it anyway"
  fi
fi
COMMIT="$(git -C "$SRC" rev-parse "$TAG^{commit}")"

PREVIOUS="none"
[ -f "$DEST/.op-version" ] && PREVIOUS="$(sed -n 's/^tag: //p' "$DEST/.op-version")"

rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
cp -R "$SRC/$SKILL_PATH" "$DEST"
# The licence travels with the copy: committing it into a project redistributes it.
cp "$SRC/LICENSE" "$DEST/LICENSE"
cp "$SRC/NOTICE.md" "$DEST/NOTICE.md"
chmod +x "$DEST/scripts/impeccable"
cat > "$DEST/.op-version" <<EOF
tag: $TAG
commit: $COMMIT
source: $REPO
signature: $SIGNATURE
EOF

echo "Installed impeccable $TAG ($(printf '%.12s' "$COMMIT")) into $DEST (previous: ${PREVIOUS:-unknown})"
echo "Next: review and commit $SKILL_PATH in $PROJECT, then restart Claude Code."
