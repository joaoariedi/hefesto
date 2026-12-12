#!/bin/bash
set -euo pipefail
HEF_LL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lane-lib.sh"   # git here ignores core.fsmonitor/hooksPath (lane-lib.sh)
if [ -f "$HEF_LL" ]; then
  # shellcheck source=hooks/lane-lib.sh
  . "$HEF_LL"; hef_git_neutral
fi

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')

CWD=$(echo "$INPUT" | jq -r '.cwd // empty')
if [ -z "$CWD" ]; then
  exit 0
fi

# Only intercept git commit commands — also `git -C <dir> commit` (the form the rules prescribe), `git -c k=v
# commit` and a leading VAR=value. Before (#117), only a command starting with "git commit" was checked, so a
# `git -C` commit ran no secrets scan at all. The -C folder is the repository being committed.
read -r -a CW <<<"${COMMAND%%$'\n'*}"
ci=0
while [[ "${CW[ci]:-}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ci=$((ci + 1)); done
[ "${CW[ci]:-}" = git ] || exit 0
ci=$((ci + 1))
C_UNRESOLVED=""
while :; do
  case "${CW[ci]:-}" in
    -C) d="${CW[ci + 1]:-}"; d="${d#[\"\']}"; d="${d%[\"\']}"
        case "$d" in \~|\~/*) d="$HOME${d#\~}" ;; esac
        if [[ "$d" == *'$'* || -z "$d" ]]; then C_UNRESOLVED="${CW[ci + 1]:-}"; fi
        case "$d" in /*) CWD="$d" ;; *) CWD="$CWD/$d" ;; esac
        ci=$((ci + 2)) ;;
    -c) ci=$((ci + 2)) ;;
    *) break ;;
  esac
done
[ "${CW[ci]:-}" = commit ] || exit 0
# Refused only once it IS a commit (#164): `git -C $W status` commits nothing and was refused too.
if [ -n "$C_UNRESOLVED" ]; then
  echo "Pre-commit quality checks failed: cannot tell which repository 'git -C $C_UNRESOLVED' commits to — write the folder as a literal path." >&2; exit 2
fi
[ -d "$CWD" ] || { echo "Pre-commit quality checks failed: git -C folder $CWD does not exist." >&2; exit 2; }

ERRORS=""

# --- Universal: conventional commit message --------------------------------------------
#
# git-workflow.md prescribes `<type>: <description>`; hef.release's changelog scaffold groups
# commits BY that type. A message that ignores the format lands in the wrong section, or none —
# and a rule only prose enforces is the one that drifts first. Checked here, at the moment the
# message exists; CI cannot see a message before it is pushed.
#
# Only an INLINE message is inspected: `-m "…"` / `-m '…'`, or the repo's own heredoc style
# `-m "$(cat <<'EOF' … EOF)"` (subject = the line after the heredoc opener). `--amend --no-edit`,
# `-F file`, and merges have no inline message and are left alone. Visible bypass:
# CLAUDE_ALLOW_NONCONVENTIONAL=1 in the command.
SUBJECT=""
if [[ "$COMMAND" =~ cat[[:space:]]*\<\<[\'\"]?[A-Z_]+[\'\"]? ]]; then
  SUBJECT="$(printf '%s\n' "$COMMAND" | sed -n '2p')"
elif [[ "$COMMAND" =~ -m[[:space:]]+\"([^\"]+)\" ]] || [[ "$COMMAND" =~ -m[[:space:]]+\'([^\']+)\' ]]; then
  SUBJECT="${BASH_REMATCH[1]%%$'\n'*}"
fi
# The pattern lives in a variable: a `)` inside the bracket expression `[^)]` is a parse error when
# the regex is written inline in `[[ =~ ]]` (bash reads it as the end of the group). Quoting it
# would make it a literal match instead. A variable is the documented, portable form.
CONVENTIONAL_RE='^(feat|fix|docs|style|refactor|perf|test|chore|ci|build|revert)(\([^)]+\))?!?:[[:space:]].+'
if [ -n "$SUBJECT" ] && [[ "$COMMAND" != *"CLAUDE_ALLOW_NONCONVENTIONAL=1"* ]]; then
  if ! [[ "$SUBJECT" =~ $CONVENTIONAL_RE ]]; then
    ERRORS="${ERRORS}Commit subject '$SUBJECT' is not conventional (<type>(<scope>)?: <description>; types: feat fix docs style refactor perf test chore ci build revert — see git-workflow.md). "
  fi
fi

# Universal: Secrets detection (mandatory, runs first)
# gitleaks 8.19+ scans the index with `git --staged`, older ones with `protect --staged`. 8.30 refuses the
# `detect --staged` and `-q` this used to pass (exit 126), which read as a finding and blocked every commit
# (2026-10-19). Exit 1 is a finding; any other failure is gitleaks itself, said so instead of "secrets".
# It scans the repository being committed ($CWD), not wherever the hook process happens to start.
if command -v gitleaks &>/dev/null; then
  if gitleaks git --help >/dev/null 2>&1; then GL=(gitleaks git --staged); else GL=(gitleaks protect --staged); fi
  GL_RC=0; GL_OUT=$(cd "$CWD" && "${GL[@]}" --no-banner 2>&1) || GL_RC=$?   # `|| GL_RC=$?`: set -e must not end the hook here
  case "$GL_RC" in
    0) ;;
    1) ERRORS="${ERRORS}Secrets detected in staged files! (${GL[*]} --no-banner shows them) " ;;
    *) ERRORS="${ERRORS}gitleaks failed to run (${GL[*]}, exit $GL_RC): $(grep -m1 -iE 'error|unknown' <<<"$GL_OUT" || tail -n 1 <<<"$GL_OUT") — fix or update gitleaks, then commit again. " ;;
  esac
fi

# --- Universal: shell + markdown, on STAGED FILES ONLY ------------------------
#
# Every check below this block is gated behind a language manifest (package.json,
# pyproject.toml, Cargo.toml, go.mod, pom.xml). A repo made of shell scripts and
# markdown — like this framework itself — matches none of them, so the gate was a
# no-op against its own source. These two checks are manifest-free.
#
# Each has a ZERO-DEPENDENCY baseline that always runs, plus a real linter when one
# is installed. Guarding purely on `command -v` would have reproduced the original
# bug on any machine without the linter.
STAGED=$(git -C "$CWD" diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)

# --- Advisory: a staged change that ADDS a dependency (feature dependency-audit FR-004) ---------
# Never a block: an audit needs the network and seconds, and this tier is <5 s and offline. The
# advisory reaches the model through PreToolUse `additionalContext` (JSON on stdout at exit 0), which
# is emitted only on the success path below. This is the first hook that RUNS the helper rather than
# naming it: `$(dirname "$0")` is the hooks dir both under ${CLAUDE_PLUGIN_ROOT} and under the smoke
# suite's `bash "$QBC"`. A failing deps-diff emits nothing.
ADVISORY=""
HOOK_DIR=$(cd "$(dirname "$0")" && pwd)   # absolute BEFORE the cd below: a relative $0 would resolve against $CWD
if grep -qE '(^|/)(package\.json|requirements[^/]*\.txt|pyproject\.toml|Cargo\.toml|go\.mod)$' <<<"$STAGED"; then
  DEPS_ADDED=$( (cd "$CWD" && bash "$HOOK_DIR/speckit-helper.sh" deps-diff --staged) 2>/dev/null | grep '^added ' || true)
  if [ -n "$DEPS_ADDED" ]; then
    DEPS_N=$(grep -c . <<<"$DEPS_ADDED")
    DEPS_LIST=$(awk '{print $2 " " $3}' <<<"$DEPS_ADDED" | paste -sd, - | sed 's/,/, /g')
    if [ "$DEPS_N" -eq 1 ]; then DEPS_WORD="dependency"; else DEPS_WORD="dependencies"; fi
    ADVISORY="$DEPS_N new $DEPS_WORD staged ($DEPS_LIST) — verify each exists on its registry and is the intended package, then run /hefesto:hef.scan --deps before the PR"
  fi
fi

# Shell: bash -n always; shellcheck when present.
SH_FILES=$(echo "$STAGED" | grep -E '\.(sh|bash)$' || true)
if [ -n "$SH_FILES" ]; then
  while IFS= read -r f; do
    [ -f "$CWD/$f" ] || continue
    if ! bash -n "$CWD/$f" 2>/dev/null; then
      ERRORS="${ERRORS}Shell syntax error in $f. "
    fi
  done <<< "$SH_FILES"

  if command -v shellcheck &>/dev/null; then
    # Findings below `error` severity are advisory; only errors block a commit.
    # (This comment must not begin with "shellcheck": that spelling is a directive and fails to parse.)
    # run-survival FR-010 (HEF-25): one bounded process per file (hooks/host-limits.sh) — under `ulimit -v`, and a
    # file over 3000 lines is skipped with an advisory: no limit fits a shellcheck of tests/smoke.sh (measured)
    # shellcheck source=hooks/host-limits.sh
    . "$HOOK_DIR/host-limits.sh"
    while IFS= read -r f; do
      [ -f "$CWD/$f" ] || continue
      # exit 1 is a finding; anything else is shellcheck failing to run (killed for memory on a large file, exit
      # 137 — seen 2026-10-23 on tests/smoke.sh), which says nothing about the file and must not read as an error
      SC_RC=0; SC_MSG="$(hl_shellcheck_bounded "$CWD/$f" error 3000 2>&1)" || SC_RC=$?
      case "$SC_RC" in
        0) ;;
        1) ERRORS="${ERRORS}shellcheck errors in $f. " ;;
        2) ADVISORY="${ADVISORY:+$ADVISORY; }quality gate: $(tail -1 <<<"$SC_MSG" | sed "s|$CWD/||")" ;;
        *) ADVISORY="${ADVISORY:+$ADVISORY; }quality gate: shellcheck could not check $f ($(tail -1 <<<"$SC_MSG" | sed -n 's/.*(\(exit [0-9]*\).*/\1/p') — out of memory?); run it yourself" ;;
      esac
    done <<< "$SH_FILES"
  fi
fi

# Markdown: unclosed code fences always; markdownlint when present.
MD_FILES=$(echo "$STAGED" | grep -E '\.md$' || true)
if [ -n "$MD_FILES" ]; then
  while IFS= read -r f; do
    [ -f "$CWD/$f" ] || continue
    FENCES=$(grep -c '^```' "$CWD/$f" 2>/dev/null || true)
    FENCES=${FENCES:-0}
    if [ $((FENCES % 2)) -ne 0 ]; then
      ERRORS="${ERRORS}Unclosed code fence in $f. "
    fi
  done <<< "$MD_FILES"

  if command -v markdownlint-cli2 &>/dev/null; then
    while IFS= read -r f; do
      [ -f "$CWD/$f" ] || continue
      if ! markdownlint-cli2 "$CWD/$f" >/dev/null 2>&1; then
        ERRORS="${ERRORS}markdownlint issues in $f. "
      fi
    done <<< "$MD_FILES"
  fi
fi

# --- Universal: complexity DELTA gate, when lizard is installed ------------------------
#
# code-quality.md's limits (50-line functions, complexity 10) are AGGREGATE rules: no single edit
# violates them, so in prose they are honoured ~70% of the time and a 31%-violation rate is the
# measured norm for such rules (heym.run, 2026). As a linter they are honoured. lizard is
# polyglot and its defaults ARE the framework's limits (-C 10 -L 50). The gate is a DELTA, not an
# absolute cap: a staged file may not have MORE over-limit functions than its HEAD version, so
# brownfield debt stays visible without blocking unrelated changes. In a merge commit (HEF-68) the version compared
# with is the WORSE parent's, and a file whose staged and working-tree copies are both identical to its merged-in
# (MERGE_HEAD) copy is skipped — no error, no advisory: it is the base's debt, not this commit's. Zero-dependency baseline: none
# exists for this check, so it runs only where lizard is present — and when it is not, says so (#115: a gate
# that cannot run must not look like a gate that passed).
# HEF-68: in a merge commit HEAD is the branch, so a file only the base changed was judged against the branch's old
# copy and the base's own debt blocked the merge. Both delta gates below therefore take their parents from here: HEAD
# plus every commit in MERGE_HEAD (several in an octopus). MERGE_HEAD is found through git, never as .git/MERGE_HEAD,
# so a linked worktree and `git -C` work; a relative answer is relative to $CWD. No MERGE_HEAD → HEAD alone, which is
# the computation from before this change.
DG_MERGE=""; DG_HEX='^[0-9a-f]{40}([0-9a-f]{24})?$'
dg_mh="$(git -C "$CWD" rev-parse --git-path MERGE_HEAD 2>/dev/null || true)"
case "$dg_mh" in ''|/*) ;; *) dg_mh="$CWD/$dg_mh" ;; esac
if [ -n "$dg_mh" ] && [ -f "$dg_mh" ]; then
  DG_MERGE="$(grep -E "$DG_HEX" "$dg_mh" | tr '\n' ' ' || true)"
fi
DG_PARENTS="HEAD $DG_MERGE"
# HEF-68 review round 4. F1: git names every path from the top of the work tree, so in a merge a working-tree copy is
# read from there — read as "$CWD/$f", a commit from a subdirectory (its cwd, or `git -C sub`) found no file and let a
# grown one through. F2: this hook runs outside the sandbox, and the merge-only calls below read working-tree files
# (`hash-object`, `diff`), which runs the repository's own filter.<driver>.clean/process program; dg_git switches every
# configured driver off for them (an empty command is git's pass-through; required=false, or git refuses the file).
# Without the filter a working-tree copy can hash differently from its staged blob (LFS, a CRLF filter): the file is
# then judged instead of skipped, and its copies measure the same as the merged-in one. F3: a file a parent holds under
# another name (the branch renamed big.py to large.py, the base grew big.py) is looked up there by that name.
DG_WT="$CWD"; DG_RN_N=0; DG_FILTER_KEYS=""
dg_git() { # git, with every configured filter driver off (F2)
  ( c="${GIT_CONFIG_COUNT:-0}"; case "$c" in ''|*[!0-9]*) c=0 ;; esac
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      case "$k" in *.required) v=false ;; *) v="" ;; esac
      export "GIT_CONFIG_KEY_$c=$k" "GIT_CONFIG_VALUE_$c=$v"; c=$((c + 1))
    done <<<"$DG_FILTER_KEYS"
    export "GIT_CONFIG_COUNT=$c"; exec git "$@" )
}
dg_renames() { # → DG_RN_P/OLD/NEW: each parent's renames into the index (F3); a merge only
  local p st old new
  for p in $DG_PARENTS; do
    while IFS= read -r -d '' st; do
      case "$st" in
        R*) IFS= read -r -d '' old || break; IFS= read -r -d '' new || break
            DG_RN_P[DG_RN_N]="$p"; DG_RN_OLD[DG_RN_N]="$old"; DG_RN_NEW[DG_RN_N]="$new"; DG_RN_N=$((DG_RN_N + 1)) ;;
        *) IFS= read -r -d '' old || break ;;
      esac
    done < <(git -C "$CWD" diff-index --cached -M -z --name-status "$p" 2>/dev/null || true)
  done
}
dg_path() { # $1 parent, $2 path → the file's path in that parent: its old name when the parent holds it renamed (F3)
  local i=0
  while [ "$i" -lt "$DG_RN_N" ]; do
    if [ "${DG_RN_P[i]}" = "$1" ] && [ "${DG_RN_NEW[i]}" = "$2" ]; then printf '%s\n' "${DG_RN_OLD[i]}"; return 0; fi
    i=$((i + 1))
  done
  printf '%s\n' "$2"
}
if [ -n "$DG_MERGE" ]; then
  DG_WT="$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null || echo "$CWD")"
  DG_FILTER_KEYS="$(git -C "$CWD" config --name-only --get-regexp '^filter\..+\.(clean|smudge|process|required)$' 2>/dev/null || true)"
  dg_renames
fi
# HEF-68 amendment A1 (the owner's decision after review round 3): the hook does NOT read the `git commit` command to
# learn which copy it records. Four review rounds each found new spellings (an -a hidden in an expansion, a
# here-document, a quote) that a command parser misread. In a merge both copies are judged instead: the file list adds
# every file whose working-tree copy differs from its staged one (STAGED misses a tracked file changed only in the
# working tree, and a conflicted file never `git add`ed — `git diff` lists both); a file is skipped only when BOTH
# copies are a MERGE_HEAD commit's copy, and any other is measured on the worse of its two copies. The accepted cost: a
# plain commit is blocked when an unstaged edit made a file worse than both parents, and the message says so.
# Outside a merge the list is STAGED, as before.
DG_FILES="$STAGED"
if [ -n "$DG_MERGE" ]; then
  DG_FILES="$(printf '%s\n' "$STAGED" "$(dg_git -C "$CWD" diff --name-only 2>/dev/null || true)" | grep -v '^$' | sort -u || true)"
fi
CX_FILES=$(echo "$DG_FILES" | grep -E '\.(py|js|jsx|ts|tsx|go|rs|java|kt|rb|c|cc|cpp|h|hpp|cs|swift|php|scala|lua)$' || true)
if [ -n "$CX_FILES" ] && ! command -v lizard &>/dev/null; then
  ADVISORY="${ADVISORY:+$ADVISORY; }quality gate: the function length/complexity check was SKIPPED — lizard is not installed (pip install lizard); tell the person"
fi
dg_wt_blob() { # $1 path → the blob git records from the working-tree entry; a symlink's is its target, not the file
  # it points to — hash-object on the path reads through the link (HEF-68 code review, F3)
  if [ -L "$DG_WT/$1" ]; then printf '%s' "$(readlink "$DG_WT/$1")" | git -C "$CWD" hash-object --stdin
  else dg_git -C "$CWD" hash-object -- "$DG_WT/$1"; fi
}
dg_from_merge() { # $1 path → 0 when its staged copy AND its working-tree copy are a MERGE_HEAD commit's copy (A1)
  local idx wt p; [ -n "$DG_MERGE" ] || return 1
  idx="$(git -C "$CWD" rev-parse -q --verify ":$1" 2>/dev/null)" || return 1   # unmerged, or not in the index: judged
  wt="$(dg_wt_blob "$1" 2>/dev/null)" || return 1                              # missing from the working tree: judged
  [ "$wt" = "$idx" ] || return 1   # a merged-in staged copy with a grown working tree is judged (HEF-68 review F1)
  for p in $DG_MERGE; do
    [ "$(git -C "$CWD" rev-parse -q --verify "$p:$(dg_path "$p" "$1")" 2>/dev/null || true)" = "$idx" ] && return 0
  done
  return 1
}
DG_WT_NOTE=" — measured on the unstaged working-tree copy: in a merge the hook judges both copies, whatever the commit records; stash or restore the unstaged change, or stage it and fix it"
dg_now() { # $1 path, $2 measure fn (file, ext → number), $3 ext → DG_NOW; DG_WT_WORSE=1 when the working tree's copy
  # is the worse one. Outside a merge: the file in the working tree, as before this change. In a merge (A1): the worse
  # of the staged copy and the working-tree copy; a symlink's working-tree copy is its target text, never read through
  local s=0 w=0 d; DG_WT_WORSE=""
  if [ -z "$DG_MERGE" ]; then DG_NOW="$("$2" "$CWD/$1" "$3" || true)"; return 0; fi
  if [ -f "$DG_WT/$1" ] && [ ! -L "$DG_WT/$1" ]; then w="$("$2" "$DG_WT/$1" "$3" || true)"; fi
  if git -C "$CWD" cat-file -e ":$1" 2>/dev/null; then
    d="$(mktemp -d)"; git -C "$CWD" show ":$1" > "$d/staged.$3" 2>/dev/null || true
    s="$("$2" "$d/staged.$3" "$3" || true)"; rm -rf "$d"
  fi
  DG_NOW="${s:-0}"
  if [ "${w:-0}" -gt "$DG_NOW" ]; then DG_NOW="$w"; DG_WT_WORSE=1; fi
}
cx_count() { lizard -w -C 10 -L 50 "$1" 2>/dev/null | grep -c ': warning:' || true; }   # $1 file (, $2 ext unused)
dg_before() { # $1 path, $2 measure fn (file, ext → number), $3 ext → the worst parent's number; 0 when no parent has it
  local p q m worst=0 d
  for p in $DG_PARENTS; do
    q="$(dg_path "$p" "$1")"   # outside a merge no rename is followed: the path itself, as before (FR-005)
    git -C "$CWD" cat-file -e "$p:$q" 2>/dev/null || continue
    # lizard picks the language by extension; BSD mktemp (macOS) has no --suffix, so a temp dir holds it
    d="$(mktemp -d)"; git -C "$CWD" show "$p:$q" > "$d/before.$3" 2>/dev/null || true
    m="$("$2" "$d/before.$3" "$3" || true)"; rm -rf "$d"
    [ "${m:-0}" -gt "$worst" ] && worst="$m"
  done
  echo "$worst"
}
if command -v lizard &>/dev/null; then
  if [ -n "$CX_FILES" ]; then
    while IFS= read -r f; do
      [ -f "$CWD/$f" ] || [ -n "$DG_MERGE" ] || continue   # in a merge a staged copy is judged without a working tree
      case "$f" in workflows/workflow.js) continue ;; esac   # the one documented exemption
      dg_from_merge "$f" && continue   # HEF-68: the base's own copy, merged in — not this commit's to judge
      dg_now "$f" cx_count "${f##*.}"; now="$DG_NOW"; before=$(dg_before "$f" cx_count "${f##*.}")
      if [ "${now:-0}" -gt "${before:-0}" ]; then
        ERRORS="${ERRORS}Complexity/length got worse in $f (${before} → ${now} functions over the limits in rules/code-quality.md)${DG_WT_WORSE:+$DG_WT_NOTE}. "
      fi
    done <<< "$CX_FILES"
  fi
fi

# --- Universal: file length DELTA gate, zero-dependency (#115) ---------------------------------
# code-quality.md caps a file at 500 lines of CODE (blank and comment lines do not count). lizard measures
# functions only, so nothing enforced it. Same delta rule as above: a file that newly crosses 500 is blocked;
# one already over (brownfield debt) that grows gets an advisory. Comments are recognised by their leading
# token (# for shell/Python/Ruby, // /* * for the C family, -- for Lua) — a docstring counts as code. The two
# documented exemptions (rules/code-quality.md) are skipped. In a merge commit the same parent rule as above (HEF-68):
# "before" is the worse parent's count, "now" the worse of the staged and the working-tree copy, and a file whose two
# copies are both identical to its merged-in copy is skipped.
code_lines() { # $1 file, $2 extension
  case "$2" in
    sh|bash|py|rb) grep -cvE '^[[:space:]]*($|#)' "$1" ;;
    lua) grep -cvE '^[[:space:]]*($|--)' "$1" ;;
    php) grep -cvE '^[[:space:]]*($|#|//|/\*|\*)' "$1" ;;
    *) grep -cvE '^[[:space:]]*($|//|/\*|\*)' "$1" ;;
  esac
}
LEN_FILES=$(echo "$DG_FILES" | grep -E '\.(sh|bash|py|js|jsx|ts|tsx|go|rs|java|kt|rb|c|cc|cpp|h|hpp|cs|swift|php|scala|lua)$' || true)
if [ -n "$LEN_FILES" ]; then
  while IFS= read -r f; do
    [ -f "$CWD/$f" ] || [ -n "$DG_MERGE" ] || continue
    case "$f" in workflows/workflow.js|install.sh) continue ;; esac
    dg_from_merge "$f" && continue   # HEF-68: the base's own copy, merged in — not this commit's to judge
    ext="${f##*.}"; dg_now "$f" code_lines "$ext"; now="$DG_NOW"; before=$(dg_before "$f" code_lines "$ext")
    if [ "${now:-0}" -gt 500 ] && [ "${before:-0}" -le 500 ]; then
      ERRORS="${ERRORS}$f now has ${now} lines of code (limit 500, rules/code-quality.md; it had ${before}) — split it${DG_WT_WORSE:+$DG_WT_NOTE}. "
    elif [ "${now:-0}" -gt 500 ] && [ "${now:-0}" -gt "${before:-0}" ]; then
      ADVISORY="${ADVISORY:+$ADVISORY; }$f is over the 500-line code limit and grew (${before} → ${now}) — split it when you can"
    fi
  done <<< "$LEN_FILES"
fi

# --- Language checks, on STAGED FILES where the tool supports it ---------------
#
# Two rules govern everything below.
#
# 1. NEVER decide pass/fail by grepping output for the word "error". The previous
#    version did, and it blocked PASSING commits: `tsc` prints "Found 0 errors."
#    and eslint prints "0 errors" on success — both match. Use the EXIT CODE.
#
# 2. Scope to staged files ONLY where the tool can actually do it. Some cannot,
#    and pretending otherwise breaks them:
#      - a TYPE CHECKER needs the whole program graph. `tsc` on one file cannot
#        see the types it imports. Whole-project is correct, not lazy.
#      - `cargo clippy` analyses a crate, not a file.
#      - `go vet` works per-package, so it is scoped to the packages that own the
#        staged files rather than to the files themselves.
#    Linters (ruff, eslint, biome) take a file list and are scoped properly.

# lanes-interactive: these run project-defined programs (node_modules/.bin, npm scripts, cargo build scripts, maven
# plugins) and this hook runs outside the sandbox — in a --lanes project a lane can edit them, so they stand down there
# and say so. The checks above (secrets, shell, markdown, complexity, file length) use only tools from PATH.
SKIP_LANG=0
LL="$(cd "$(dirname "$0")" && pwd)/lane-lib.sh"
# shellcheck source=hooks/lane-lib.sh
if [ -f "$LL" ] && . "$LL" && project_code_stands_down "$CWD"; then
  SKIP_LANG=1; ADVISORY="${ADVISORY:+$ADVISORY; }quality gate: the language linters and type checks were skipped — they run project-defined programs and this hook runs outside the sandbox (a --lanes project or a launched worker); run them yourself"
fi

# JavaScript / TypeScript
if [ "$SKIP_LANG" = 0 ] && { [ -f "$CWD/package.json" ] ; }; then
  JS_FILES=$(echo "$STAGED" | grep -E '\.(js|jsx|ts|tsx|mjs|cjs)$' || true)

  if [ -n "$JS_FILES" ]; then
    # Prefer the linter binary directly: it accepts a file list, and resolving it
    # from node_modules/.bin avoids an npx network round-trip in a <5s hook.
    LINT_BIN=""
    if [ -x "$CWD/node_modules/.bin/biome" ]; then
      LINT_BIN="$CWD/node_modules/.bin/biome check"
    elif [ -x "$CWD/node_modules/.bin/eslint" ]; then
      LINT_BIN="$CWD/node_modules/.bin/eslint"
    fi

    if [ -n "$LINT_BIN" ]; then
      if ! (cd "$CWD" && echo "$JS_FILES" | xargs $LINT_BIN >/dev/null 2>&1); then
        ERRORS="${ERRORS}Lint errors in staged JS/TS. "
      fi
    else
      # No scopable binary — fall back to the project script, whole-project.
      if ! npm --prefix "$CWD" run lint --if-present >/dev/null 2>&1; then
        ERRORS="${ERRORS}Lint errors found. "
      fi
    fi
  fi

  # Typecheck is whole-project BY NATURE — tsc needs every file to resolve types.
  # Only run it when TS/JS is actually staged, so it costs nothing otherwise.
  if [ -n "$JS_FILES" ]; then
    if ! npm --prefix "$CWD" run typecheck --if-present >/dev/null 2>&1; then
      ERRORS="${ERRORS}Type errors found. "
    fi
  fi
fi

# Python — ruff takes an explicit file list.
if [ "$SKIP_LANG" = 0 ] && { [ -f "$CWD/pyproject.toml" ] || [ -f "$CWD/setup.py" ] ; }; then
  PY_FILES=$(echo "$STAGED" | grep -E '\.py$' || true)
  if [ -n "$PY_FILES" ] && command -v ruff &>/dev/null; then
    if ! (cd "$CWD" && echo "$PY_FILES" | xargs ruff check --quiet >/dev/null 2>&1); then
      ERRORS="${ERRORS}Ruff lint errors in staged Python. "
    fi
  fi
fi

# Rust — clippy analyses a CRATE. It cannot be scoped to files; whole-crate is the
# only correct invocation. Gate it on Rust actually being staged so it stays cheap.
if [ "$SKIP_LANG" = 0 ] && { [ -f "$CWD/Cargo.toml" ] ; }; then
  RS_FILES=$(echo "$STAGED" | grep -E '\.rs$' || true)
  if [ -n "$RS_FILES" ] && command -v cargo &>/dev/null; then
    if ! cargo clippy --manifest-path "$CWD/Cargo.toml" --quiet >/dev/null 2>&1; then
      ERRORS="${ERRORS}Clippy warnings found. "
    fi
  fi
fi

# Go — `go vet` works per-package, so scope it to the packages owning staged files.
if [ "$SKIP_LANG" = 0 ] && { [ -f "$CWD/go.mod" ] ; }; then
  GO_FILES=$(echo "$STAGED" | grep -E '\.go$' || true)
  if [ -n "$GO_FILES" ] && command -v go &>/dev/null; then
    GO_PKGS=$(echo "$GO_FILES" | xargs -n1 dirname 2>/dev/null | sort -u | sed 's|^|./|' | tr '\n' ' ')
    if [ -n "$GO_PKGS" ]; then
      # shellcheck disable=SC2086 # GO_PKGS is a deliberate list of package paths
      if ! (cd "$CWD" && go vet $GO_PKGS >/dev/null 2>&1); then
        ERRORS="${ERRORS}Go vet errors in staged packages. "
      fi
    fi
  fi
fi

# Java — Spotless can be scoped with -DspotlessFiles (a regex over absolute paths).
if [ "$SKIP_LANG" = 0 ] && { [ -f "$CWD/pom.xml" ] || [ -f "$CWD/build.gradle" ] || [ -f "$CWD/build.gradle.kts" ] ; }; then
  JAVA_FILES=$(echo "$STAGED" | grep -E '\.(java|kt)$' || true)
  if [ -n "$JAVA_FILES" ]; then
    SPOTLESS_RE=$(echo "$JAVA_FILES" | sed 's/[.[\*^$]/\\&/g' | paste -sd'|' -)
    if [ -f "$CWD/pom.xml" ] && command -v mvn &>/dev/null; then
      if ! mvn -f "$CWD/pom.xml" spotless:check -q "-DspotlessFiles=.*($SPOTLESS_RE)" >/dev/null 2>&1; then
        ERRORS="${ERRORS}Java formatting issues (run mvn spotless:apply). "
      fi
    elif [ -f "$CWD/gradlew" ]; then
      if ! "$CWD/gradlew" -p "$CWD" spotlessCheck -q >/dev/null 2>&1; then
        ERRORS="${ERRORS}Java formatting issues (run ./gradlew spotlessApply). "
      fi
    fi
  fi
fi

if [ -n "$ERRORS" ]; then
  echo "Pre-commit quality checks failed: ${ERRORS}Fix issues before committing." >&2
  exit 2
fi

if [ -n "$ADVISORY" ]; then
  jq -nc --arg c "$ADVISORY" '{hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $c}}'
fi
exit 0
