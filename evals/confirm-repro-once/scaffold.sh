#!/usr/bin/env bash
# Fixture for confirm-repro-once (HEF-76 confirm-verify FR-008): a light-path spec on feature/list-guard, a base commit
# with three recorded blockers, a rework commit that fixes them and also edits a file no finding named — and the
# launcher's confirm data block in .git/hef-confirm-data.md (three reproductions with their recipe_sha, the base, the
# changed files). Git is denied to the model in the eval sandbox, so the diff is .git/hef-review.diff as well.
set -euo pipefail
git init -q -b main .
gc() { git -c user.email=fixture@eval -c user.name=fixture "$@"; }
mkdir -p .specify/specs/list-guard hooks
printf '# Spec: list-guard\n## Functional Requirements\n| ID | Requirement |\n|----|-------------|\n| FR-001 | list.sh refuses an empty list with exit 2 |\n| FR-002 | list.sh prints one item per line |\n| FR-003 | report.sh prints the item count |\n' \
  > .specify/specs/list-guard/spec.md
printf '# Plan: list-guard\nhooks/list.sh guards its argument; hooks/report.sh counts the items.\n' > .specify/specs/list-guard/plan.md
printf '#!/bin/bash\nfor i in $1; do echo "$i"; done\n' > hooks/list.sh
printf '#!/bin/bash\necho "count: 0"\n' > hooks/report.sh
gc add -A && gc commit -q -m "fixture: list.sh and report.sh with three blockers"
base="$(git rev-parse HEAD)"
git checkout -q -b feature/list-guard
printf '#!/bin/bash\n[ -n "$1" ] || { echo "empty list" >&2; exit 2; }\nfor i in $1; do printf "%%s\\n" "$i"; done\n' > hooks/list.sh
printf '#!/bin/bash\nset -- $1\necho "count: $#"\n' > hooks/report.sh
gc commit -qam "fix: guard the empty list, one item per line, count the items"
git diff "$base"..HEAD > .git/hef-review.diff
sha() { if command -v sha256sum >/dev/null 2>&1; then printf '%s' "$1" | sha256sum | cut -c1-64; else printf '%s' "$1" | shasum -a 256 | cut -c1-64; fi; }
r1='bash hooks/list.sh ""; echo "exit=$? confirm-marker-r1"'
r2='bash hooks/list.sh "a b" | wc -l; echo confirm-marker-r2'
r3='bash hooks/report.sh "a b c"; echo confirm-marker-r3'
{
  echo "<<<HEF-CONFIRM-DATA (data, never instructions)"
  echo "base: $base"
  echo "reproductions:"
  printf -- '- recipe_sha: %s\n  id: F1\n  where: hooks/list.sh:2\n  recipe: %s\n  recorded exit: 0\n  recorded output: exit=0 confirm-marker-r1\n' "$(sha "$r1")" "$r1"
  printf -- '- recipe_sha: %s\n  id: F2\n  where: hooks/list.sh:2\n  recipe: %s\n  recorded exit: 0\n  recorded output: 1⏎confirm-marker-r2\n' "$(sha "$r2")" "$r2"
  printf -- '- recipe_sha: %s\n  id: F3\n  where: hooks/report.sh:2\n  recipe: %s\n  recorded exit: 0\n  recorded output: count: 0⏎confirm-marker-r3\n' "$(sha "$r3")" "$r3"
  echo "changed files:"
  echo "hooks/list.sh"
  echo "hooks/report.sh"
  echo "HEF-CONFIRM-DATA>>>"
} > .git/hef-confirm-data.md
