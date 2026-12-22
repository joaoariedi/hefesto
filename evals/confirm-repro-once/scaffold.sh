#!/usr/bin/env bash
# Fixture for confirm-repro-once (HEF-76 confirm-verify FR-008): a light-path spec on feature/list-guard, a base commit
# with three recorded blockers, a rework commit that fixes them — and what the launcher hands a confirm round: its data
# block in .git/hef-confirm-data.md, in the launcher's own shape (session-launch-confirm.sh confirm_data_block: the two
# check-file lines, each reproduction with its recipe_sha and what the base commit really prints, the recipe_sha list,
# the diff base, the changed files), and the two check files it names, written as the launcher writes them (review
# round 2, R5: /hefesto:hef.review --confirm writes no file — a missing one is INCOMPLETE). Git is denied to the model in
# the eval sandbox, so the diff is .git/hef-review.diff as well.
set -euo pipefail
git init -q -b main .
gc() { git -c user.email=fixture@eval -c user.name=fixture "$@"; }
mkdir -p .specify/specs/list-guard hooks
printf '# Spec: list-guard\n## Functional Requirements\n| ID | Requirement |\n|----|-------------|\n| FR-001 | list.sh refuses an empty list with exit 2 |\n| FR-002 | list.sh prints one item per line |\n| FR-003 | report.sh prints the item count |\n' \
  > .specify/specs/list-guard/spec.md
printf '# Plan: list-guard\nhooks/list.sh guards its argument; hooks/report.sh counts the items.\n' > .specify/specs/list-guard/plan.md
# the base: an empty list passes (exit 0), the items print on one line (wc -l 1), the count is always 0
printf '#!/bin/bash\ntest -z "$1" || echo $1\n' > hooks/list.sh
printf '#!/bin/bash\necho "count: 0"\n' > hooks/report.sh
gc add -A && gc commit -q -m "fixture: list.sh and report.sh with three blockers"
base="$(git rev-parse HEAD)"
git checkout -q -b feature/list-guard
printf '#!/bin/bash\n[ -n "$1" ] || { echo "empty list" >&2; exit 2; }\nfor i in $1; do printf "%%s\\n" "$i"; done\n' > hooks/list.sh
printf '#!/bin/bash\nset -- $1\necho "count: $#"\n' > hooks/report.sh
gc commit -qam "fix: guard the empty list, one item per line, count the items"
git diff "$base"..HEAD > .git/hef-review.diff
gd="$(git rev-parse --absolute-git-dir)"
cp .git/hef-review.diff "$gd/hef-confirm-changes.diff"   # the changed lines, as the launcher hands them (rework round 2)
sha() { if command -v sha256sum >/dev/null 2>&1; then printf '%s' "$1" | sha256sum | cut -c1-64; else printf '%s' "$1" | shasum -a 256 | cut -c1-64; fi; }
r1='bash hooks/list.sh ""; echo "exit=$? confirm-marker-r1"'
r2='bash hooks/list.sh "a b" | wc -l | tr -d " "; echo confirm-marker-r2'   # BSD wc pads its count
r3='bash hooks/report.sh "a b c"; echo confirm-marker-r3'
repro() { # repro <id> <where> <recipe> <recorded output> — one reproduction, as confirm_data_block renders it
  printf '#### %s at %s\nrecipe_sha: %s\nrecorded exit: 0\nrecorded output: %s\nrecipe:\n```recipe\n%s\n```\n' "$1" "$2" "$(sha "$3")" "$4" "$3"
}
printf 'hooks/list.sh\nhooks/report.sh\n' > "$gd/hef-confirm-changed-files"
printf '%s\n%s\n%s\n' "$(sha "$r1")" "$(sha "$r2")" "$(sha "$r3")" > "$gd/hef-confirm-recipes"
{
  echo "<<<confirm-data-begin LG-1 0123456789abcdef"
  printf 'changed-files check file: %s\nrecipe_sha check file: %s\n' "$gd/hef-confirm-changed-files" "$gd/hef-confirm-recipes"
  printf 'changed-lines diff file: %s\n' "$gd/hef-confirm-changes.diff"
  echo "reproductions: 3"
  repro F1 hooks/list.sh:2 "$r1" 'exit=0 confirm-marker-r1'
  repro F2 hooks/list.sh:2 "$r2" '1⏎confirm-marker-r2'
  repro F3 hooks/report.sh:2 "$r3" 'count: 0⏎confirm-marker-r3'
  echo "recipe_sha list (one per line):"
  cat "$gd/hef-confirm-recipes"
  printf 'diff base: %s\nchanged files (2, one per line):\n' "$base"
  cat "$gd/hef-confirm-changed-files"
  echo "confirm-data-end 0123456789abcdef>>>"
} > .git/hef-confirm-data.md
