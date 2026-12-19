#!/usr/bin/env bash
# Bumps the marketing version in VERSION and opens a CHANGELOG entry for it.
#
# Usage: script/bump_version.sh patch|minor|major ["Summary line"]
#   patch  fixes and polish           1.2.3 -> 1.2.4
#   minor  new features               1.2.3 -> 1.3.0
#   major  breaking or data changes   1.2.3 -> 2.0.0
# Only VERSION and CHANGELOG.md are edited here; build numbers are never edited by hand.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LEVEL="${1:-}"
SUMMARY="${2:-}"
[[ "$LEVEL" =~ ^(patch|minor|major)$ ]] || { echo "usage: $0 patch|minor|major [\"summary\"]" >&2; exit 64; }

CURRENT="$(tr -d '[:space:]' < "$ROOT/VERSION")"
IFS=. read -r MAJOR MINOR PATCH <<< "$CURRENT"
case "$LEVEL" in
  major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
  minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
  patch) PATCH=$((PATCH + 1)) ;;
esac
NEXT="$MAJOR.$MINOR.$PATCH"
printf '%s\n' "$NEXT" > "$ROOT/VERSION"

# Insert a new section above the most recent one.
ENTRY="## [$NEXT] - $(date +%Y-%m-%d)"$'\n\n'"- ${SUMMARY:-Describe the change.}"$'\n'
python3 - "$ROOT/CHANGELOG.md" "$ENTRY" <<'PY'
import sys
path, entry = sys.argv[1], sys.argv[2]
text = open(path).read()
i = text.find("\n## [")
text = text + "\n" + entry if i < 0 else text[:i + 1] + entry + "\n" + text[i + 1:]
open(path, "w").write(text)
PY
echo "$CURRENT -> $NEXT"
