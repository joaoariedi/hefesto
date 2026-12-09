# shellcheck shell=bash
#
# spec-root-lib.sh — a .specify/ per app folder in one git repository (monorepo-spec-roots, #172).
#
# SOURCED, never run: by speckit-helper.sh, the three spec guards, precompact-progress.sh, ledger.sh, status-board.sh and launch-item.sh (for session-launch.sh). It holds no
# state and calls no other hefesto file, so a guard can source it without board-lib.sh.
#
# A spec root is a folder holding .specify/. It is FOUND the way git finds .git: the nearest ancestor of a path
# that holds one, never above the repository top. An app is a NAMED spec root, declared by the code repository in
# its own .claude/project-status.json: "spec_roots": {"backend": "backend", "web": "apps/web"}. Every function
# that reads that config takes the repository top as $1, so the ledger, the launcher and the helper agree.

# scoped-fr-citations FR-001: the citation grammar, `[<spec>/]FR-NNN`, ONE string for req-coverage and
# spec-cite-probe.sh so the two cannot disagree. Matched with `grep -owE`: leftmost-longest keeps
# `<spec>/FR-NNN` one token, so a bare id can never match inside it (a `grep -w FR-001` does — `/` is a
# word boundary). A qualifier that is itself FR-<digits> is an id list (two bare ids); callers split it.
# shellcheck disable=SC2034  # read by the files that source this one
HEF_FR_CITE_RE='([A-Za-z0-9][A-Za-z0-9._-]*/)?FR-[0-9]+'

# spec_root_find <path> → the folder holding .specify/ nearest to <path> (a file or folder, which may not exist
# yet); the nearest existing folder of <path> when there is none up to the top. Example:
#   spec_root_find "$PWD/backend/internal/store"   # → /repo/backend
spec_root_find() {
  local d="$1" top start real
  [ -n "$d" ] || d="$PWD"
  while [ ! -d "$d" ]; do d="$(dirname "$d")"; done
  d="$(cd "$d" && pwd -P)" || return 1
  top="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || top="$d"
  start="$d"
  while :; do
    if [ -d "$d/.specify" ]; then
      # FR-019: a .specify that resolves outside the top (a link to another repository) is not this one's
      real="$(cd "$d/.specify" && pwd -P)"
      [ "${real#"$top/"}" = "$real" ] || { printf '%s\n' "$d"; return 0; }
    fi
    # FR-017: never above the top (a home-folder .specify/). The check above already refuses any .specify outside
    # the top, so this bound only ends the walk early; it is kept so a deep tree is not walked to /.
    { [ "$d" = "$top" ] || [ "$d" = / ]; } && break
    d="$(dirname "$d")"
  done
  printf '%s\n' "$start"
}

# The code repository's config: its own file in this checkout, else the main worktree's (a linked worktree of a
# repository that ignores .claude/, #160) — the rule repo_config in board-lib.sh follows, copied here because the
# guards and the helper do not source board-lib.sh.
spec_roots_config() { # $1 repo top → the config path; nothing when neither file exists
  local c main
  [ -f "$1/.claude/project-status.json" ] && { printf '%s\n' "$1/.claude/project-status.json"; return 0; }
  c="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 0
  case "$c" in */.git) main="${c%/.git}" ;; *) return 0 ;; esac
  [ -f "$main/.claude/project-status.json" ] && printf '%s\n' "$main/.claude/project-status.json"
  return 0
}

# spec_roots_json <repo top> → the validated spec_roots as compact JSON ({} when undeclared); exit 1 naming the
# bad entry and the shape (FR-006). A name is `backend`; a folder is a plain relative path, never `.`, `..`,
# `.claude` or under it.
spec_roots_json() {
  local cfg bad
  # an empty top would make git -C "" read the CWD's config (on an external board, the board's): refused (code review)
  [ -n "$1" ] || { echo "spec_roots: no repository top to read spec_roots from" >&2; return 1; }
  cfg="$(spec_roots_config "$1")"; [ -n "$cfg" ] || { echo '{}'; return 0; }
  jq -e '(.spec_roots // {}) | type == "object"' "$cfg" >/dev/null 2>&1 \
    || { echo "spec_roots in $cfg must be an object like {\"backend\": \"backend\"}" >&2; return 1; }
  bad="$(jq -r '(.spec_roots // {}) | to_entries[]
    | select((.key | test("^[a-z0-9][a-z0-9-]{0,31}$") | not)
      or (.value | type) != "string"
      or (.value | test("^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$") | not)
      or (.value | split("/") | any(. == "." or . == ".."))
      or (.value | . == ".claude" or startswith(".claude/")))
    | "\(.key)=\(.value | tostring)"' "$cfg" | head -1 | tr -cd 'a-zA-Z0-9._/=-' | head -c 80)"
  [ -z "$bad" ] || { echo "spec_roots in $cfg: bad entry '$bad' — a name like backend (a-z, 0-9, -; at most 32) and a relative folder like apps/web (no '.', '..' or .claude)" >&2; return 1; }
  jq -c '.spec_roots // {}' "$cfg"
}

spec_root_names() { # $1 repo top → the declared names, space-separated (for messages and forms)
  local j; j="$(spec_roots_json "$1")" || return 1
  jq -r 'keys | join(" ")' <<<"$j"
}

spec_root_folder() { # $1 repo top, $2 name → the app's folder (relative to the top); exit 1 naming the declared ones
  local j f; j="$(spec_roots_json "$1")" || return 1
  f="$(jq -r --arg n "$2" '.[$n] // empty' <<<"$j")"
  [ -n "$f" ] || { echo "app '$(printf '%s' "$2" | tr -cd 'a-zA-Z0-9._-' | head -c 40)' is not declared in spec_roots (declared: $(jq -r 'keys | join(", ")' <<<"$j" | sed 's/^$/none/'))" >&2; return 1; }
  printf '%s\n' "$f"
}

spec_root_label() { # $1 a spec root folder → its declared app name, else its basename (the constitution heading)
  local top rel j n
  top="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || { basename "$1"; return 0; }
  rel="${1#"$top"/}"
  j="$(spec_roots_json "$top")" || j='{}'   # a bad entry is named on stderr; the heading falls back to the folder
  n="$(jq -r --arg f "$rel" 'to_entries[] | select(.value == $f) | .key' <<<"$j" | head -1)"
  printf '%s\n' "${n:-$(basename "$1")}"
}

# spec_root_owner <repo top> <spec_dir> → the app owning a recorded spec_dir, `.` for the top: the LONGEST declared
# folder F that the relative spec_dir starts with F/ (apps/web, and backend/api over backend). An entry planned
# before spec_roots existed keeps working without a form (the migration rule; plan review round 4).
spec_root_owner() {
  local j; j="$(spec_roots_json "$1")" || return 1
  { [ -z "$2" ] || [ "${2#/}" != "$2" ]; } && { echo .; return 0; }   # absolute (9.2.0) or none: the top
  jq -r --arg s "$2" '[to_entries[] | select(.value as $v | $s | startswith($v + "/"))] | sort_by(.value | length) | last | .key // "."' <<<"$j"
}

# spec_dir_abs <entry JSON> [repo top] → the entry's spec folder as an absolute path, or nothing. A relative
# spec_dir is relative to the entry's worktree (FR-010); an absolute one from a 9.2.0 entry is used as is. A
# relative one recorded by hand on an entry with no worktree is the repository top's, as 9.2.0 read it from there;
# with no top given it resolves to nothing — never to /<path>.
spec_dir_abs() {
  jq -r --arg top "${2:-}" 'if (.spec_dir // "") == "" then empty elif (.spec_dir | startswith("/")) then .spec_dir
         elif (.worktree // "") != "" then .worktree + "/" + .spec_dir elif $top != "" then $top + "/" + .spec_dir else empty end' <<<"$1"
}

# plan_question_write <entry JSON> <outcome JSON> <repo top> <ledger dir> → writes the planner's summary as the block's
# question file and prints its path. Under <spec folder>/.questions (HEF-61, Amendment A1 group H) only when that folder
# is a real directory inside the item's worktree (or the top) — round 3 F1 (Amendment A2): the launcher runs unsandboxed,
# and a planner that linked .questions, or the next file names, outside its sandbox had the launcher write there. A
# symlinked .questions or one resolving outside the root falls back to the ledger folder; the file is written in the
# ledger folder and hard-linked into place (plan_regular_place), so anything planted at the file name itself — a link
# to a file, a dangling link, a FIFO or a link to one — is refused too, and the ledger copy is the question file.
# HEF-63 (autonomy-followups FR-001): a 5th argument, the review tail, follows the summary in the staged file, so the
# whole text is written before placement and nothing opens the placed name afterwards (it could be a link by then).
plan_question_write() {
  local sd root qd qp ts name f; sd="$(spec_dir_abs "$1" "$3")"; root="$(jq -r '.worktree // empty' <<<"$1")"; root="${root:-$3}"
  ts="$(date +%s)"; name="$(jq -r .id <<<"$1").question-$ts.md"
  # the spec folder itself is checked against the root before the mkdir, so a spec folder linked outside gets no
  # .questions directory created there either (round 4 pre-review note). Physical paths by getcwd (env pwd -P), the
  # primitive plan_cwd_is compares against, so the plain path is never refused over a spelling difference (NR-002)
  if [ -n "$sd" ] && [ -n "$root" ] && [ -d "$sd" ] && root="$(cd "$root" 2>/dev/null && env pwd -P)" && qd="$(cd "$sd" 2>/dev/null && env pwd -P)" \
      && [ -n "$root" ] && [ "${qd#"$root"/}" != "$qd" ] && [ ! -L "$sd/.questions" ] && mkdir -p "$sd/.questions" 2>/dev/null; then
    qd="$(cd "$sd/.questions" 2>/dev/null && env pwd -P)"; qp="$qd"   # qp: the physical .questions checked inside the root
    { [ -n "$qd" ] && [ -n "$root" ] && [ ! -L "$sd/.questions" ] && [ "${qd#"$root"/}" != "$qd" ]; } && qd="$sd/.questions" || { qd=""; qp=""; }
  else qd=""; fi
  # the folder ignores itself (`*` matches its own .gitignore too): an untracked question file kept `git worktree
  # remove` from removing the worktree (rc 128) and could ride into the PR on a `git add -A` (verify review F3).
  # A .gitignore that is not a regular file (a link, a FIFO) is refused, and then the ledger folder is used instead
  if [ -n "$qd" ] && [ ! -e "$qd/.gitignore" ] && [ ! -L "$qd/.gitignore" ]; then
    { printf '*\n' | plan_regular_write "$4/.$name.gitignore" "$qd/.gitignore" "$qp"; } || qd=""
  fi
  [ -z "$qd" ] || { [ -f "$qd/.gitignore" ] && [ ! -L "$qd/.gitignore" ] && grep -qx '\*' "$qd/.gitignore" 2>/dev/null; } || qd=""
  f="$4/$name"
  [ ! -e "$f" ] && [ ! -L "$f" ] || return 1   # the name is ours to remove on failure only if it was absent
  # one noclobber open writes summary + tail; a failed jq is a refusal (constitution 5) and leaves no staged file.
  # FR-001's 8,000 bytes bind the summary too (HEF-63 verify F3: 2,000 four-byte characters + jq's newline were 8,001)
  # verify of rework 1, F1: the summary is read first — a failed jq still refuses — and only the write is cut. Under
  # pipefail a summary longer than head's 8,000 bytes died of SIGPIPE in jq and refused the whole question file
  # (+o pipefail explicitly: a caller's pipefail — the suite, a launcher — is inherited by the subshell)
  local qt; qt="$(jq -r '.summary // ""' <<<"$2" 2>/dev/null && printf x)" || return 1; qt="${qt%x}"
  ( set -C +o pipefail; printf '%s%s' "$qt" "${5:-}" | head -c 8000 > "$f" ) 2>/dev/null && [ -f "$f" ] && [ ! -L "$f" ] \
    || { rm -f "$f"; return 1; }
  [ -n "$qd" ] && plan_regular_place "$f" "$qd/$name" "$qp" && f="$qd/$name"
  printf '%s\n' "$f"
}
# plan_regular_place <staged file> <dest> → 0 when <dest> is now that regular file (Amendment A4, verify of rework 2 F5):
# noclobber refuses an existing regular file and a link, but opens a FIFO — or a link to one — and writes through it.
# A hard link is made by link(2), which never follows <dest> and fails when <dest> exists in any form (ln -n: a link
# to a folder is not entered); <dest> is then checked to be a regular file, and the staged name in the ledger folder
# is removed. The staged file is in the ledger folder, which a planner cannot write. 1 (nothing placed) otherwise.
# Across filesystems link(2) fails (EXDEV: the ledger under ~/.cache, the worktree on another disk), and no question
# file was ever placed there (verify of rework 3 F5): then the text is copied under an unguessable name in <dest>'s own
# folder — created by noclobber, so on a fresh name O_EXCL refuses anything planted there — and that copy is linked.
# HEF-63 (autonomy-followups FR-002..004): the folder was checked inside the root before this call, and a planner could
# swap it for a link in between — the hard link then landed outside. So the work happens in a subshell pinned to the
# checked physical folder (<3>): link(2) resolves ./<name> against the cwd's inode, which no later rename redirects.
# After the link, ./<name> must be a regular file, no link, the staged file itself (-ef), and the cwd still the checked
# folder (one moved out of the root after the cd shows here); otherwise the link it made is removed, the staged copy kept.
# The cwd is read by getcwd (env pwd -P), not bash's builtin, which re-resolves the path string remembered at the cd —
# a swap back after the chdir would fool it. T001: derived from bash's pwd -P (sh_physpath of the remembered $PWD) and
# not measured in the implementing session (its sandbox refused script runs); R7's builtin mutant settles it in tier 1.
plan_cwd_is() { [ "$(env pwd -P 2>/dev/null)" = "$1" ]; }
plan_pinned_ok() { # <staged> <./name> <physical folder> → 0 when ./name is the staged file and the cwd is still the folder
  [ -f "$2" ] && [ ! -L "$2" ] && [ "$1" -ef "$2" ] && plan_cwd_is "$3"
}
# plan_link_new <source> <./name> → 0 when ln made ./name; 2 when ./name is a folder: ln -n puts the link inside it
# (./name/<source's basename>, which rm -f ./name never removes — HEF-63 verify F2), so that link is removed; 1 otherwise.
# Checked after link(2), not before: a test first would leave the window between it and the link open.
plan_link_new() {
  local in="$2/${1##*/}"
  ln -n "$1" "$2" 2>/dev/null || return 1
  [ -d "$2" ] && [ ! -L "$2" ] || return 0
  [ "$1" -ef "$in" ] && rm -f "$in"
  return 2
}
plan_regular_place() { # <staged, absolute> <dest> <physical folder, required>
  local n="${2##*/}" rc
  [ -n "$3" ] || return 1
  ( cd "$3" 2>/dev/null && plan_cwd_is "$3" || exit 1
    plan_link_new "$1" "./$n"; rc=$?
    if [ "$rc" -eq 0 ]; then plan_pinned_ok "$1" "./$n" "$3" || { rm -f "./$n"; exit 1; }
    elif [ "$rc" -eq 1 ]; then plan_stage_link "$1" "./$n" "$3"; else exit 1; fi ) || return 1
  rm -f "$1"
}
# EXDEV: one exclusive open (noclobber on a name checked absent) under an unguessable name, linked, verified as above;
# the stage name is removed on every path, and the link made from it too when a check fails
plan_stage_link() { # <staged> <./name> <physical folder> — runs inside plan_regular_place's pinned subshell
  local s t rc; s="$(od -An -N8 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n')"
  case "$s" in *[!0-9a-f]*|'') return 1 ;; esac; [ "${#s}" -eq 16 ] || return 1   # an od failure never yields a guessable name
  t="./.stage.$s"
  [ ! -e "$2" ] && [ ! -L "$2" ] && [ ! -e "$t" ] && [ ! -L "$t" ] || return 1
  ( set -C; cat "$1" > "$t" ) 2>/dev/null && [ -f "$t" ] && [ ! -L "$t" ] && plan_link_new "$t" "$2"; rc=$?
  [ "$rc" -ne 0 ] || plan_pinned_ok "$t" "$2" "$3" || { rm -f "$2"; rc=1; }
  rm -f "$t"; return "$rc"
}
plan_regular_write() { # <staged path in the ledger folder> <dest> <physical folder> < text → 0 when <dest> holds the text
  ( set -C; cat > "$1" ) 2>/dev/null && [ -f "$1" ] && [ ! -L "$1" ] && plan_regular_place "$1" "$2" "$3" && return 0
  rm -f "$1" 2>/dev/null; return 1
}

# The item's app (FR-008): an `app:` line, parsed like the rfc: line (status-board.sh rfc_lines). Item text is
# untrusted, so only the shape is checked here; a declared-name check needs the code repository's config, which
# the ledger and the launcher have and the board (external) does not.
app_lines() { tr -d '\r' | grep -iE '^[[:space:]]*([-*][[:space:]]+)?app:' | sed -E 's/^[[:space:]]*([-*][[:space:]]+)?[Aa][Pp][Pp]:[[:space:]]*//; s/[[:space:]]+$//'; }
item_app_shape() { # $1 label for messages, $2 the item text (comments stripped) → the one app name; nothing when no line
  local n a; a="$(app_lines <<<"$2" | sed '/^$/d')" || true
  n="$(grep -c . <<<"$a")"; [ "$n" -gt 0 ] || return 0
  [ "$n" -eq 1 ] || { echo "$1: names $n apps — one item, one owning app" >&2; return 1; }
  [[ "$a" =~ ^[a-z0-9][a-z0-9-]{0,31}$ ]] \
    || { echo "$1: app '$(printf '%s' "$a" | tr -cd 'a-zA-Z0-9._-' | head -c 40)' is not a name like backend (a-z, 0-9, -)" >&2; return 1; }
  printf '%s\n' "$a"
}

# spec_armed <cwd> <edited file or ""> <marker> → the marker's path, exit 0, when it is set in the spec root of the
# cwd OR of the edited file (FR-005: fails closed — a lane whose cwd moved, or an edit in another app, still arms
# it). A relative file is the session's (joined to the cwd), never the hook process's.
spec_armed() {
  local f="$2" r
  [ -z "$f" ] || [ "${f#/}" != "$f" ] || f="$1/$f"
  for r in "$(spec_root_find "$1")" ${f:+"$(spec_root_find "$f")"}; do
    [ -f "$r/.specify/$3" ] && { printf '%s\n' "$r/.specify/$3"; return 0; }
  done
  return 1
}
spec_roots_of() { # $1 cwd, $2 edited file → the distinct spec roots of the cwd and of the file, one per line
  local f="$2" a b
  [ -z "$f" ] || [ "${f#/}" != "$f" ] || f="$1/$f"
  a="$(spec_root_find "$1")"; printf '%s\n' "$a"
  [ -z "$f" ] || { b="$(spec_root_find "$f")"; [ "$b" = "$a" ] || printf '%s\n' "$b"; }
}

# spec_epic_roots <tasks root> <repo top> <board mode> → "label<TAB>folder" per spec root the board's epics read:
# the tasks root's own (no label), then each declared app as "<app>" (FR-012). An external board's code repos
# are not walked in 9.3.0: its epics stay the board's own .specify/, as before.
spec_epic_roots() {
  local j
  printf -- '-\t%s\n' "$1"   # '-': the top, no label (a leading tab would be eaten by read as whitespace)
  [ "$3" != external ] || return 0
  j="$(spec_roots_json "$2")" || return 0   # a bad entry is named on stderr; the board shows the top only
  jq -r --arg t "$2" 'to_entries[] | "\(.key)\t\($t)/\(.value)"' <<<"$j"
}
spec_armed_json() { # $1 a hook's JSON input, $2 marker → spec_armed on its cwd and tool_input.file_path
  local c f
  c="$(jq -r '.cwd // empty' <<<"$1")"; f="$(jq -r '.tool_input.file_path // empty' <<<"$1")"
  spec_armed "$c" "$f" "$2"
}
