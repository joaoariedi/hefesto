#!/bin/bash
set -euo pipefail

# PreToolUse gate on Bash: hard denials for destructive commands.
#
# llm-security.md has always SAID "never run push --force / reset --hard / branch -D
# without explicit user request" — but prose is guidance the model can rationalize past,
# and the framework's own thesis (Defense in Depth) is that prompting is not a mechanism.
# This hook is the mechanism. Pattern borrowed from YC's QM harness, whose command policy
# hard-denies recursive deletes in every security posture.
#
# Threat model: a CARELESS or prompt-injected agent typing the destructive command in its
# obvious form. It is not a sandbox — a determined adversary can compose around a string
# match (bash -c, variables). That evasion is visible in the transcript, which is the
# same auditability bet CLAUDE_SKIP_VERIFY_GATE makes.
#
# HEF-75 (destructive-floor): the CLAUDE_ALLOW_DESTRUCTIVE=1 prefix is a PERSON's bypass, honoured only in an
# interactive session — a headless worker or a stage lane that read injected text could type it itself. The session
# kind comes from the hook's own environment and hefesto's session record, never from the command. A short floor
# (recursive rm of /, home or a repository root; a forced push to a protected branch; mkfs; dd onto a device) is
# refused in every session, prefix or not: the person runs those outside Claude Code.

# Amendment A1 (HEF-75 verify round 1): every internal failure denies. Under set -u an unset HOME exited 1, and any
# exit but 2 lets the command run — so every exit but 0 (allow) and 2 (deny) becomes a denial that names this hook.
#
# HEF-75 rework (reproduced in docker bash:3.2, macOS /bin/bash 3.2.57): bash 3.2 runs this trap after a fatal error —
# an unbound variable under set -u — with $? = 0, in the main shell, so reading 0 as "allowed" let the command run.
# Status 0 therefore no longer means allowed: only allow() does, by marking the exit as planned first. An exit 0 it did
# not plan, or any exit from a subshell (T041: never 0 there, so the parent sees the failure), denies.
HOOK_ALLOWED=""
allow() { HOOK_ALLOWED=1; exit 0; }
hook_failed() {
  local s=$?
  [ "$s" = 2 ] && return 0
  [ "$s" = 0 ] && [ -n "${HOOK_ALLOWED:-}" ] && [ "${BASH_SUBSHELL:-0}" = 0 ] && return 0
  echo "Blocked: block-destructive-commands.sh failed internally (exit $s), so the command is refused rather than let through. Report the exact command and this failure." >&2
  exit 2
}
trap hook_failed EXIT
# An unset HOME: the account's own home (tilde expansion reads the password database), else / — never a crash.
if [ -z "${HOME:-}" ]; then HOME=~; case "$HOME" in /*) ;; *) HOME=/ ;; esac; fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LL_OK=""
# An unreadable or broken library must not abort the hook (exit 1 = allow): it makes the kind `unknown` (FR-011).
# shellcheck source=hooks/lane-lib.sh
if [ -r "$HERE/lane-lib.sh" ] && . "$HERE/lane-lib.sh" 2>/dev/null && declare -F hef_git_neutral session_file valid_sid >/dev/null; then
  hef_git_neutral; LL_OK=1   # git here ignores core.fsmonitor/hooksPath (lane-lib.sh)
fi

INPUT=$(cat)
# One jq read: the working folder on the first line (newlines dropped), then ":" and the command — the ":" keeps an
# empty command from being read as the folder once $( ) has dropped the trailing newline.
READ=$(echo "$INPUT" | jq -r '(.cwd // "" | gsub("\n"; "")) + "\n:" + (.tool_input.command // "")')
CWD="${READ%%$'\n'*}"; CMD="${READ#*$'\n'}"; CMD="${CMD#:}"
[ -z "$CMD" ] && allow
CWD="${CWD:-$PWD}"; PROJ="${CLAUDE_PROJECT_DIR:-$CWD}"
RAW="$CMD"

KIND=""
set_kind() { # sets KIND once: interactive | worker | stage-lane | unknown (main shell — never in $( ), the cache would be lost)
  [ -n "$KIND" ] && return 0
  if [ -n "${HEFESTO_WORKER+set}" ] && [ "$HEFESTO_WORKER" != 0 ]; then KIND=worker   # set and not 0 (spec), empty too
  elif [ -z "$LL_OK" ]; then KIND=unknown
  else
    local sid f; sid="$(jq -r '.session_id // empty' <<<"$INPUT" 2>/dev/null || true)"; f="$(session_file "$sid")"
    if valid_sid "$sid" && [ -f "$f" ]; then
      case "$(jq -r 'if .worker == true then "worker" else (.role // "") end' "$f" 2>/dev/null || true)" in
        worker) KIND=worker ;; plan|build|deploy) KIND=stage-lane ;; *) KIND=interactive ;; esac
    else KIND=interactive; fi
  fi
}

worker_text() { # $1 nonfloor | floor — never names the prefix, never offers a bypass (FR-009)
  [ "$1" = nonfloor ] && echo "If the line above names a safer form (for example --force-with-lease to an unprotected branch, or git stash), use it. Otherwise:" >&2
  echo "This command is the person's to run, not this session's (block-destructive-commands.sh). Do not retry it in another spelling: stop and report the exact command in your result." >&2
}

deny_line() { # $1 label, $2 reason → the first stderr line; a worker's never carries the prefix's name, even quoted
  set_kind
  if [ "$KIND" = interactive ]; then echo "$1: $2" >&2; else echo "$1: ${2//CLAUDE_ALLOW_DESTRUCTIVE/<the prefix>}" >&2; fi
}

deny() {
  deny_line Blocked "$1"
  if [ "$KIND" = interactive ]; then
    echo "This is a hard denial (block-destructive-commands.sh). If the user explicitly asked for this exact command, re-run it prefixed with CLAUDE_ALLOW_DESTRUCTIVE=1 — the bypass stays visible in the transcript. Otherwise ask the user first." >&2
  else worker_text nonfloor; fi
  exit 2
}

deny_floor() {
  deny_line "Blocked (floor)" "$1"
  if [ "$KIND" = interactive ]; then
    echo "This command is on the floor (block-destructive-commands.sh): refused in every session, with no bypass. If the person wants it, they run it in a terminal outside Claude Code." >&2
  else worker_text floor; fi
  exit 2
}

# --- Amendment A1 (owner decision 2026-12-14): fail closed on text the hook cannot read reliably ------------------
# Verify round 1 reproduced 12 bypasses, every one in the hand reading of shell text below (heredocs, quotes over
# several lines, escaped quotes, backslash-newline, $( )). The parser is not extended to read them: a command that is
# both HARD TEXT and FLOOR-SHAPED is refused as a floor command, in every session, prefix or not. The accepted cost:
# a legitimate command mentioning a floor command inside hard text (a heredoc commit message naming `rm -rf /`) is
# refused too, and the person runs it outside Claude Code.

# top_segments: RAW cut at the ; & | and newlines that are surely separators — outside quotes, ( ), $( ), <( ) and
# backticks, not escaped, and not the & of a redirect (2>&1, &>f) — one piece per line, inner newlines as blanks. Where
# the reading is unsure (a quote left open) nothing is cut: the piece only grows, and floor_shaped only says yes more.
top_segments() {
  printf '%s' "$RAW" | awk 'BEGIN { RS = "\001" } {
    out = ""; q = ""; d = 0; bt = 0; n = length($0)
    for (i = 1; i <= n; i++) {
      c = substr($0, i, 1)
      if (q == "'\''") { if (c == q) q = ""; out = out (c == "\n" ? " " : c); continue }
      if (c == "\\") { e = substr($0, i + 1, 1); out = out c (e == "\n" ? " " : e); i++; continue }
      if (q == "\"") { if (c == q) q = ""; out = out (c == "\n" ? " " : c); continue }
      if (c == "\"" || c == "'\''") { q = c; out = out c; continue }
      if (c == "`") bt = !bt
      else if (c == "(") d++
      else if (c == ")" && d > 0) d--
      cut = (c == ";" || c == "|" || c == "\n" || (c == "&" && substr($0, i - 1, 1) !~ /[<>]/ && substr($0, i + 1, 1) != ">"))
      if (cut && d == 0 && !bt) out = out "\n"; else out = out (c == "\n" ? " " : c)
    }
    print out }'
}

floor_shaped() { # one piece of RAW mentions rm with a recursive flag, mkfs, dd, or git push with a force/mirror option
  # Quotes and backslashes are dropped first: "r"m, r\m and "-rf" are rm -rf to the shell. Per piece (verify round 2):
  # `rm a && grep -r x "$(pwd)"` is no recursive rm, and `git push origin x && date +%F` no forced push.
  local seg s b='(^|[^A-Za-z0-9_.-])' e='([^A-Za-z0-9_.-]|$)' f='[[:space:]]'
  local pf='[[:space:]](--for|--mir|-[a-zA-Z]*f|[+][A-Za-z0-9_/.@:*${-])'   # git takes --for…/--mir… as prefixes
  local pieces
  # HEF-75 review (F1): a failure inside $( ) is lost in a here-string, and set -e is off inside an `if` condition, so
  # it read as "no floor command" and skipped this floor. Its status is tested here: exit 3 → hook_failed denies.
  pieces="$(top_segments)" || exit 3
  while IFS= read -r seg; do
    s="${seg//[\"\'\\]/}"
    [[ "$s" =~ ${b}rm${f}(.*${f})?-(-r[a-z]*|[a-zA-Z]*[rR][a-zA-Z]*) ]] && return 0
    [[ "$s" =~ ${b}mkfs ]] && return 0
    [[ "$s" =~ ${b}dd${e} ]] && return 0
    [[ "$s" =~ ${b}git${e} ]] && [[ "$s" =~ ${b}push${e} ]] && [[ "$s" =~ $pf ]] && return 0
  done <<<"$pieces"
  return 1
}

hard_text() { # RAW holds a heredoc, $( ), <( ) or >( ), a backtick, a backslash-newline, an escaped quote, eval,
  # sh -c (options before the -c too), or a quote that does not close on the line it opens
  case "$RAW" in *'<<'*|*'$('*|*'<('*|*'>('*|*'`'*|*$'\\\n'*|*'\"'*|*"\\'"*) return 0 ;; esac
  [[ "$RAW" =~ (^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$) ]] && return 0
  # verify round 2: `bash -x -c` and `bash -o errexit -c` put options before the -c
  [[ "$RAW" =~ (^|[^A-Za-z0-9_.-])(ba|z|da|k)?sh([[:space:]].*)?[[:space:]]-[a-zA-Z]*c ]] && return 0
  printf '%s\n' "$RAW" | awk '{
    q = ""; n = length($0)
    for (i = 1; i <= n; i++) {
      c = substr($0, i, 1)
      if (q == "") { if (c == "\\") i++; else if (c == "\"" || c == "'\''") q = c }
      else if (c == q) q = ""
      else if (q == "\"" && c == "\\") i++
    }
    if (q != "") open = 1
  } END { exit !open }'
}

if floor_shaped && hard_text; then
  deny_floor "the command mentions a floor command (a recursive rm, mkfs, dd, or a forced or mirror git push) inside text the hook cannot read reliably (a heredoc, a quote over several lines, a backslash-newline, an escaped quote, \$( ), a backtick, eval, or sh -c)."
fi

# Heredoc bodies are data, but sed's quote-stripping below is line-based and cannot see a
# quote span that crosses lines — so a commit-message heredoc mentioning "git reset --hard"
# was denied (measured, not imagined: this repo's own commit style is `-m "$(cat <<'EOF'`).
# Drop everything between a `<<WORD` opener and the WORD terminator line before analysing.
# HEF-75 review: a here-string `<<<word` is not an opener (it swallowed every later line), and a `<<-` body's
# terminator may be indented with tabs.
CMD=$(printf '%s\n' "$CMD" | awk '
  h { line = $0; if (dash) sub(/^\t+/, "", line); if (line == term) h = 0; next }
  match($0, /(^|[^<])<<-?[[:space:]]*["'\'']?[A-Za-z_][A-Za-z0-9_]*/) {
    term = substr($0, RSTART, RLENGTH)
    sub(/^[^<]?<</, "", term); dash = (substr(term, 1, 1) == "-")
    sub(/^-?[[:space:]]*["'\'']?/, "", term)
    h = 1; print; next
  }
  { print }')
# A backslash-newline continues the line: `rm -rf \⏎/` is one command, judged as one (HEF-75 review).
CMD="${CMD//$'\\\n'/ }"

# Quoted spans, one pass left to right (HEF-75 review: two sed passes let the apostrophe of an unquoted "don't" pair
# with the next one and delete the live command between them). Escaped quotes go first.
#   1. A whitespace-free span is UNQUOTED — "$HOME" must stay matchable as a target.
#   2. A span with whitespace becomes ONE opaque word: its blanks turn into \001 and ; & | into \002, so it is never
#      a command word or a separator. Without this, `git commit -m "docs: never git reset --hard"` is denied: data
#      read as command. (Committing THIS feature would trip its own hook — that false positive is real.) It stays a
#      word, so `rm -rf "/Users/x/My Projects/repo"` still names its target (resolve_target turns \001 back).
NORM=$(printf '%s' "$CMD" | awk '{
  gsub(/\\["'\'']/, ""); gsub(/\\ /, "\001"); out = ""; s = $0
  while (match(s, /"[^"]*"|'\''[^'\'']*'\''/)) {
    q = substr(s, RSTART + 1, RLENGTH - 2); gsub(/[[:space:]]/, "\001", q); gsub(/[;&|]/, "\002", q)
    out = out substr(s, 1, RSTART - 1) q; s = substr(s, RSTART + RLENGTH)
  }
  print out s }')

has_word() { [[ "$1" =~ (^|[[:space:]])$2([[:space:]]|$) ]]; }

check_git_segment() {
  local seg="$1"
  has_word "$seg" "git" || return 0
  if has_word "$seg" "push"; then
    # --force-with-lease is the SAFE variant — strip it before looking for --force, or
    # the safe form is denied by its own prefix. `+refspec` is force-push in disguise.
    local no_lease="${seg//--force-with-lease/}"
    if has_word "$no_lease" "-f" || has_word "$no_lease" "--force"; then
      deny "'git push --force' rewrites remote history. Use --force-with-lease to an unprotected branch, or get explicit user approval."
    fi
    if [[ "$seg" =~ (^|[[:space:]])\+[^[:space:]]+ ]]; then
      deny "'git push' with a +refspec is a force push. Use --force-with-lease to an unprotected branch, or get explicit user approval."
    fi
  fi
  if has_word "$seg" "reset" && has_word "$seg" "--hard"; then
    deny "'git reset --hard' discards uncommitted work irrecoverably."
  fi
  if has_word "$seg" "branch"; then
    if has_word "$seg" "-D" || { { has_word "$seg" "-d" || has_word "$seg" "--delete"; } && { has_word "$seg" "-f" || has_word "$seg" "--force"; }; }; then
      deny "'git branch -D' deletes a branch regardless of merge state. Use -d, or get explicit user approval."
    fi
  fi
  if has_word "$seg" "clean"; then
    if [[ "$seg" =~ (^|[[:space:]])-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$) ]] || has_word "$seg" "--force"; then
      deny "'git clean -f' deletes untracked files irrecoverably. Preview with 'git clean -n', or get explicit user approval."
    fi
  fi
}

check_rm_segment() {
  local seg="$1"
  [[ "$seg" =~ (^|[[:space:]])(sudo[[:space:]]+)?rm[[:space:]] ]] || return 0
  if [[ "$seg" =~ (^|[[:space:]])-[a-zA-Z]*[rR][a-zA-Z]*([[:space:]]|$) ]] || has_word "$seg" "--recursive"; then
    # Catastrophic targets only: root, home, cwd/parent wholesale, glob-all, repo history.
    # A bare "$VAR" target was considered and rejected: empty expansion makes rm a no-op
    # ("" is an error, not /) — the noise would outweigh the protection.
    if [[ "$seg" =~ (^|[[:space:]])(/|/\*|~|~/|~/\*|\$HOME(/\*?)?|\$\{HOME\}(/\*?)?|\.|\.\.|\./|\./\*|\.\./|\.git/?|\*)([[:space:]]|$) ]]; then   # ./* joined . ./ * here when the floor took the root by name (HEF-75 D3)
      deny "recursive rm of a catastrophic target (/, ~, ., .., *, ./*, or .git). Name the specific subdirectory instead."
    fi
  fi
}

# --- The floor (HEF-75): refused in every session kind, with or without the prefix -------------------------------

# Command position (FR-007a): SW = the segment's words from its command word on. Leading NAME=value words and the
# prefix words are skipped; sudo/env/xargs options too, and sudo -u/-g, xargs -n/-I/-P take their argument with them.
# A leading ( { $( or backtick glued to a word is stripped, so `(rm -rf /)` and `$(rm -rf /)` start with rm.
seg_words() {
  local ws=() w i=0 n opt="" dur=""
  SW=(); read -r -a ws <<<"$1" || true
  n=${#ws[@]}; [ "$n" -gt 0 ] || return 0
  # A closing ) or backtick glued to a word is dropped too: `(git push -f origin main)` pushes main, not "main)"
  # (verify review of HEF-75).
  # Verify round 1: an unquoted backslash only escapes (\rm is rm, \/ is /), and a redirect glued to a word is not part
  # of it (`git push -f origin main>/dev/null` pushes main); a word that IS a redirect (>f, 2>&1) is kept whole.
  for ((i = 0; i < n; i++)); do
    w="${ws[$i]//\\/}"; [[ "$w" =~ ^[0-9]*[\<\>] ]] || w="${w%%[<>]*}"
    while :; do case "$w" in *')'|*'`') w="${w%?}" ;; *) break ;; esac; done; ws[$i]="$w"
  done
  i=0
  while [ "$i" -lt "$n" ]; do
    w="${ws[$i]}"
    while :; do case "$w" in '$('*) w="${w#??}" ;; '('*|'{'*|'`'*) w="${w#?}" ;; *) break ;; esac; done
    ws[$i]="$w"
    case "$w" in
      '') ;;
      sudo|env|xargs|time|nice) opt="$w" ;;
      timeout) opt="$w"; dur=1 ;;   # its first plain word is the duration (HEF-75 review)
      then|do|else|'!'|exec|nohup|command|if|elif|while|until) opt="" ;;
      -*) [ -n "$opt" ] || break
          # sudo -p/-C/-D/-r/-t/-T/-U and env -C take an argument too (HEF-75 rework 2: `sudo -p x rm -rf /` hid the rm)
          case "$opt $w" in 'sudo -u'|'sudo -g'|'sudo -p'|'sudo -C'|'sudo -D'|'sudo -r'|'sudo -t'|'sudo -T'|'sudo -U'|'xargs -n'|'xargs -I'|'xargs -P'|'env -u'|'env -C'|'nice -n'|'timeout -s'|'timeout -k') i=$((i + 1)) ;; esac ;;
      *=*) # NAME=value is skipped; NAME=$(cmd …) runs cmd (`out=$(git push -f origin main)`, HEF-75 review)
          if [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*=\$\((.*)$ ]]; then ws[$i]="${BASH_REMATCH[1]}"; [ -z "${ws[$i]}" ] || break
          elif ! [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then break; fi ;;
      *) [ -n "$dur" ] || break; dur="" ;;
    esac
    i=$((i + 1))
  done
  [ "$i" -lt "$n" ] && SW=("${ws[@]:$i}")
  return 0
}

# resolve_target <raw> <base> → RT: absolute, lexically normalised ("/" when empty). ~, $HOME, ${HOME} → home;
# $PWD, ${PWD} → the working folder; $CLAUDE_PROJECT_DIR → the project folder; a trailing /* or / dropped.
user_home() { # $1 a user name → that account's home folder, or nothing when it cannot be read
  [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] || return 0
  if [ "$1" = "$(id -un 2>/dev/null || true)" ]; then printf '%s\n' "$HOME"; return 0; fi
  if command -v getent >/dev/null 2>&1; then getent passwd "$1" 2>/dev/null | cut -d: -f6 || true
  elif command -v dscl >/dev/null 2>&1; then dscl . -read "/Users/$1" NFSHomeDirectory 2>/dev/null | sed -n 's/^NFSHomeDirectory: //p' || true; fi
}

# expand_vars <text> → EV: each $NAME, ${NAME} and ${NAME<op>…} as the shell would read it — HOME, PWD and
# CLAUDE_PROJECT_DIR as the home, working and project folders, any other name from the environment it inherited (verify
# round 2: `${HOME:?}` and `/home/$USER` named home unseen). An unset name stays as written; an operator the hook does
# not compute (${x/a/b}, ${x:1}, a pattern holding $ or a backtick) gives / — fail closed.
expand_vars() {
  local t="$1" out="" name op val w re='^([^$]*)[$]([{]([A-Za-z_][A-Za-z0-9_]*)([^}]*)[}]|([A-Za-z_][A-Za-z0-9_]*))(.*)$'
  while [[ "$t" =~ $re ]]; do
    out="$out${BASH_REMATCH[1]}"; w="${BASH_REMATCH[2]}"; name="${BASH_REMATCH[3]}${BASH_REMATCH[5]}"
    op="${BASH_REMATCH[4]}"; t="${BASH_REMATCH[6]}"
    case "$name" in
      HOME) val="$HOME" ;; PWD) val="$CWD" ;; CLAUDE_PROJECT_DIR) val="$PROJ" ;;
      *) val="$(printenv "$name" 2>/dev/null)" || { out="$out\$$w"; continue; } ;;   # the environment, not this hook's own variables
    esac
    case "$op" in
      '') ;;
      :[-=?]*|[-=?]*) if [ -z "$val" ]; then w="${op#:}"; val="${w#?}"; fi ;;
      :+*|+*) w="${op#:}"; if [ -n "$val" ]; then val="${w#?}"; fi ;;
      %*|\#*) case "$op" in %%*|\#\#*) w="${op#??}" ;; *) w="${op#?}" ;; esac
        # shellcheck disable=SC2295  # the operand is a pattern on purpose, as the shell reads it
        if [[ "$w" =~ [\$\`] ]]; then val=/
        else case "$op" in %%*) val="${val%%$w}" ;; %*) val="${val%$w}" ;; \#\#*) val="${val##$w}" ;; *) val="${val#$w}" ;; esac; fi ;;
      *) val=/ ;;
    esac
    out="$out$val"
  done
  EV="$out$t"
}

resolve_target() {
  local t="${1//$'\001'/ }" out="" part parts=() u h   # a quoted span's blanks come back (see NORM)
  # shellcheck disable=SC2088  # the literal ~ the command text holds is matched here, then expanded by hand
  case "$t" in
    '~'|'~/'*) t="$HOME${t#\~}" ;;
    '~+'|'~+/'*) t="$CWD${t#\~+}" ;;
    '~'*) # ~user (verify round 1): that account's home; one the hook cannot read is taken as / — fail closed
      u="${t#\~}"; u="${u%%/*}"; h="$(user_home "$u")"
      if [ -n "$h" ]; then t="$h${t#\~"$u"}"; else t=/; fi ;;
  esac
  expand_vars "$t"; t="$EV"
  # A brace list is a glob for this reading (verify round 1: /{home,x} names /home): covers() matches globs. ?* and
  # not *: a trailing /* is dropped below, and ./{dist,build} must not become the folder itself.
  while [[ "$t" =~ ^(.*)\{([^{}]*)\}(.*)$ ]]; do t="${BASH_REMATCH[1]}?*${BASH_REMATCH[3]}"; done
  case "$t" in /*) ;; *) t="$2/$t" ;; esac
  # After the absolute decision: "/*" → "" → "/" below. Every trailing /, /* and /** goes, so /*/ and ~/*/ are
  # judged as / and ~ (HEF-75 review).
  while :; do case "$t" in */) t="${t%/}" ;; */\*) t="${t%/\*}" ;; */\*\*) t="${t%/\*\*}" ;; *) break ;; esac; done
  IFS=/ read -r -a parts <<<"$t" || true
  for part in ${parts[@]+"${parts[@]}"}; do
    case "$part" in ''|.) ;; ..) out="${out%/*}" ;; *) out="$out/$part" ;; esac
  done
  RT="${out:-/}"
}

# glob_covers <target with * ? [> <protected path> → 0 when the glob matches that path or one of its ancestors
# (verify round 1: /hom?/x and /h* named home). Not a glob → 1, and covers() reads it literally.
glob_covers() {
  case "$1" in *[*?[]*) ;; *) return 1 ;; esac
  local a="$2"
  while [ -n "$a" ]; do
    # shellcheck disable=SC2053  # $1 is a glob on purpose
    [[ "$a" == $1 ]] && return 0
    [ "$a" = / ] && return 1
    a="${a%/*}"; [ -n "$a" ] || a=/
  done
  return 1
}

covers() { [ "$1" = / ] || [ "$1" = "$2" ] || glob_covers "$1" "$2" || case "$2/" in "$1"/*) true ;; *) false ;; esac; }  # $1 target, $2 protected path

phys_dir() { (cd -P "$1" 2>/dev/null && pwd -P) || true; }

# phys_path <absolute path> → PP: the physical form — the deepest existing folder followed through its symlinks
# (cd -P), the rest appended. Bash only: no realpath -m on macOS.
phys_path() {
  local p="$1" rest="" d
  while [ -n "$p" ] && [ ! -d "$p" ]; do rest="/${p##*/}$rest"; p="${p%/*}"; done
  d="$(phys_dir "${p:-/}")"; [ -n "$d" ] || d="${p:-/}"
  [ "$d" = / ] && d=""
  PP="$d$rest"; [ -n "$PP" ] || PP=/
}

# The protected paths of the rm floor, read once and only for a recursive rm: home and the repository roots (the
# worktree's top and the main checkout), each in its given and physical form. No git without the library.
ROOTS=""; ROOTS_READ=""
add_root() { [ -n "$1" ] || return 0; ROOTS="$ROOTS$1"$'\n'; ROOTS="$ROOTS$(phys_dir "$1")"$'\n'; }
load_roots() {
  [ -n "$ROOTS_READ" ] && return 0
  ROOTS_READ=1; add_root "$HOME"
  [ -n "$LL_OK" ] || return 0
  local top common
  top="$(git -C "$PROJ" rev-parse --show-toplevel 2>/dev/null || true)"
  add_root "$top"
  [ -n "$top" ] && [ "$(phys_dir "$PROJ")" = "$(phys_dir "$top")" ] && add_root "$PROJ"
  common="$(git -C "$PROJ" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  case "$common" in */.git) add_root "${common%/.git}" ;; esac
  return 0
}

rm_target_floor() { # $1 raw target[, $2 home] → 0 when it names /, home, a repository root, or an ancestor of one
  local forms="" f r cwdp roots
  resolve_target "$1" "$CWD"; forms="$RT"
  cwdp="$(phys_dir "$CWD")"
  [ -n "$cwdp" ] && { resolve_target "$1" "$cwdp"; forms="$forms"$'\n'"$RT"; }
  resolve_target "$1" "$CWD"; phys_path "$RT"; forms="$forms"$'\n'"$PP"
  load_roots; roots="$ROOTS"
  [ "${2:-}" = home ] && roots="$HOME"$'\n'"$(phys_dir "$HOME")"   # FR-004 only: / and home (and their ancestors)
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    while IFS= read -r r; do [ -n "$r" ] && covers "$f" "$r" && return 0; done <<<"$roots"
  done <<<"$forms"
  return 1
}

floor_rm_segment() {
  seg_words "$1"; [ "${#SW[@]}" -gt 1 ] && [ "${SW[0]}" = rm ] || return 0
  local w rec="" tg=()
  for w in "${SW[@]:1}"; do
    case "$w" in
      --r|--re|--rec|--recu|--recur|--recurs|--recursi|--recursiv|--recursive) rec=1 ;;   # GNU takes any prefix
      -*) [[ "$w" =~ ^-[a-zA-Z]*[rR] ]] && rec=1 ;;
      '<'*|'>'*|[0-9]'>'*) ;;
      *) [ -n "$w" ] && tg+=("$w") ;;
    esac
  done
  [ -n "$rec" ] || return 0
  for w in ${tg[@]+"${tg[@]}"}; do
    # D3: the folder one stands in stays with the existing prefixable rule — unless it is / or home (FR-004)
    case "$w" in .|./|'*'|'./*') rm_target_floor "$w" home && deny_floor "a recursive rm of '$w' standing in / or the home folder."; continue ;; esac
    rm_target_floor "$w" && deny_floor "a recursive rm of '$w' — /, the home folder, a repository root, or an ancestor of one."
  done
  return 0
}

# --- The push floor (FR-006): a forced push to a protected branch ------------------------------------------------
BOUND_S=3   # each ledger.sh call is cut at 3 s: two calls stay well inside the hook's own 10 s limit (spec D8)
if command -v timeout >/dev/null 2>&1; then BOUND=(timeout "$BOUND_S")
elif command -v gtimeout >/dev/null 2>&1; then BOUND=(gtimeout "$BOUND_S")
else BOUND=("$HERE/run-bounded.sh" "$BOUND_S"); fi

main_checkout_root() { # $1 a folder → the main checkout's root of its repository, or nothing
  local c; c="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  case "$c" in */.git) printf '%s\n' "${c%/.git}" ;; esac
  return 0
}

# model_dirs → the folders whose branch models are united for this push, physical, each once: where it runs (PDIR,
# required) and the session's working and project folders when they are in a repository, each with its main checkout.
# A session can write its worktree's config, or point the push elsewhere (--work-tree, GIT_DIR, export GIT_DIR=…;
# verify round 2), never shrink the list that way.
model_dirs() {
  local d m p seen=$'\n'
  for d in "$PDIR" "$CWD" "$PROJ"; do
    [ "$d" = "$PDIR" ] || git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || continue
    for m in "$d" "$(main_checkout_root "$d")"; do
      [ -n "$m" ] || continue
      p="$(phys_dir "$m")"; [ -n "$p" ] || p="$m"
      case "$seen" in *$'\n'"$p"$'\n'*) continue ;; esac
      seen="$seen$p"$'\n'; printf '%s\n' "$p"
    done
  done
}

# read_models <folder>… → one line per folder, "<folder>\t<its globs joined by \037>" or "<folder>\t-" when its model
# cannot be read. The reads run side by side, each cut at BOUND_S: one forced push costs one bound, not one per folder.
read_models() {
  local d
  for d in "$@"; do
    ( o="$(cd "$d" 2>/dev/null && "${BOUND[@]}" bash "$HERE/ledger.sh" branches 2>/dev/null </dev/null | jq -er '.protected[]' 2>/dev/null)" \
        && printf '%s\t%s\n' "$d" "${o//$'\n'/$'\037'}" || printf '%s\t-\n' "$d" ) &
  done
  wait
}

MODELS=""   # the lines read_models gave, kept for the whole command: a folder is read once (spec D8, HEF-75 review)
model_of() { # $1 folder → its globs part ("-" unreadable), or exit 1 when it was not read
  local l
  while IFS= read -r l; do [ "${l%%$'\t'*}" = "$1" ] && { printf '%s\n' "${l#*$'\t'}"; return 0; }; done <<<"$MODELS"
  return 1
}

# push_models → PL: the protected globs of every folder model_dirs names, one per line; exit 1 without lane-lib.sh
push_models() {
  PL=""
  [ -n "$LL_OK" ] || return 1
  local dirs d m need=()
  # HEF-75 review (F1/F3): push_models runs as `push_models || deny_floor`, where set -e is off — a failed $( ) here
  # would leave the protected list empty, so each status is tested (exit 3 → hook_failed denies).
  dirs="$(model_dirs)" || exit 3
  while IFS= read -r d; do [ -z "$d" ] || model_of "$d" >/dev/null || need+=("$d"); done <<<"$dirs"
  if [ "${#need[@]}" -gt 0 ]; then
    # Verify round 1: reads past the hook's own 10 s limit meet Claude Code's timeout, not a denial. A read that could
    # end after 9 s is not started: refused, as a model that cannot be read is.
    [ $((SECONDS + 2 * BOUND_S)) -le 9 ] \
      || deny_floor "the branch model of $PDIR cannot be read within the hook's time limit — a forced push is refused until it can (one repository per command)."
    m="$(read_models "${need[@]}")" || exit 3
    MODELS="$MODELS$m"$'\n'
  fi
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    m="$(model_of "$d")" || m=-
    [ "$m" != - ] || deny_floor "the branch model cannot be read (ledger.sh branches in $d: its .claude/project-status.json branches) — a forced push is refused until it can."
    PL="$PL${m//$'\037'/$'\n'}"$'\n'
  done <<<"$dirs"
}

current_branch() { [ -n "$LL_OK" ] || return 0; git -C "$1" branch --show-current 2>/dev/null || true; }

# push_args <segment> → PDIR (where the push runs) and PA (the words after `push`); exit 1 when it is not a git push
push_args() {
  seg_words "$1"; [ "${SW[0]:-}" = git ] || return 1
  local i=1 n=${#SW[@]} dir="$CWD" gd="" w ws=()
  # GIT_DIR names the repository from the environment (verify round 2: `GIT_DIR=… git -C x push` read x's model)
  read -r -a ws <<<"$1" || true
  for w in ${ws[@]+"${ws[@]}"}; do case "$w" in GIT_DIR=?*) gd="${w#GIT_DIR=}" ;; esac; done
  # --git-dir takes a separate argument like -C (verify round 1: the argument was read as the subcommand, so
  # `git --git-dir x push -f …` was no push at all). --work-tree does not name the repository (verify round 2: reading
  # its model let `--work-tree=<other>` shrink the protected list); each -C is taken from the folder before it.
  while [ "$i" -lt "$n" ]; do
    case "${SW[$i]}" in
      -C) resolve_target "${SW[$((i + 1))]:-}" "$dir"; dir="$RT"; i=$((i + 2)) ;;   # ~, $PWD, relative (HEF-75 review)
      --git-dir) gd="${SW[$((i + 1))]:-}"; i=$((i + 2)) ;;
      --git-dir=*) gd="${SW[$i]#*=}"; i=$((i + 1)) ;;
      -c|--namespace|--config-env|--work-tree) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *) break ;;
    esac
  done
  [ "${SW[$i]:-}" = push ] || return 1
  PDIR="$dir"
  if [ -n "$gd" ]; then resolve_target "$gd" "$dir"; PDIR="${RT%/.git}"; PDIR="${PDIR:-/}"; fi
  PA=(); [ $((i + 1)) -lt "$n" ] && PA=("${SW[@]:$((i + 1))}")
  return 0
}

long_opt() { # $1 a word, $2 a long option, $3 its shortest prefix git reads as it → 0 when the word spells the option:
  # git takes any unique prefix of a long option (verify round 2: --force-with-l and --mirr)
  local w="${1%%=*}"
  case "$2" in "$w"*) [ "${#w}" -ge "${#3}" ] ;; *) return 1 ;; esac
}

push_forcing() { # over PA → 0 when the push forces (--for… is a prefix of --force and of --force-with-lease alike)
  local w
  for w in ${PA[@]+"${PA[@]}"}; do
    case "$w" in -f|+?*) return 0 ;; --*) long_opt "$w" --force-with-lease --for && return 0 ;; -*f*) [[ "$w" =~ ^-[a-zA-Z]+$ ]] && return 0 ;; esac
  done
  return 1
}

# push_destinations: over PA, in PDIR → the destination branches, one per line (none for a detached HEAD). A redirect
# is not a refspec and a # ends the words; HEAD, @ and a refspec the hook cannot read ($(…), a variable) stand for the
# current branch — the usual meaning of `git push -f origin $(git branch --show-current)` (HEF-75 review).
push_destinations() {
  local w remote="" d n=0 skip=""
  for w in ${PA[@]+"${PA[@]}"}; do
    [ -z "$skip" ] || { skip=""; continue; }
    case "$w" in
      '#'*) break ;;
      '>'|'>>'|'<'|[0-9]'>'|[0-9]'>>'|'&>') skip=1; continue ;;
      -*|'<'*|'>'*|[0-9]'>'*|[0-9]'<'*|'&>'*) continue ;;
    esac
    if [ -z "$remote" ]; then remote="$w"; continue; fi
    n=$((n + 1)); d="${w#+}"; d="${d##*:}"; d="${d#refs/}"; d="${d#heads/}"
    case "$d" in ''|HEAD|@|*'$'*|*'`'*) current_branch "$PDIR" ;; *) printf '%s\n' "$d" ;; esac
  done
  [ "$n" -gt 0 ] || current_branch "$PDIR"
}

PL=""
floor_push_segment() {
  push_args "$1" || return 0
  local w d p dests pl
  # --mirror force-updates every remote ref with or without -f (HEF-75 review); --mi… is its prefix (verify round 2)
  for w in ${PA[@]+"${PA[@]}"}; do
    if long_opt "$w" --mirror --mi; then deny_floor "a mirror push overwrites every branch."; fi
  done
  push_forcing || return 0
  for w in ${PA[@]+"${PA[@]}"}; do
    if long_opt "$w" --all --al || long_opt "$w" --branches --br; then deny_floor "a forced push of every branch ($w)."; fi
  done
  dests="$(push_destinations)"
  [ -n "$dests" ] || return 0
  while IFS= read -r d; do
    case "$d" in main|master) deny_floor "a forced push to the protected branch $d." ;; *'*'*) deny_floor "a forced push to the branches $d." ;; esac
  done <<<"$dests"
  push_models || deny_floor "the branch model cannot be read (ledger.sh branches in $PDIR: its .claude/project-status.json branches) — a forced push is refused until it can."
  pl="$PL"
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      # shellcheck disable=SC2254  # $p is a glob on purpose (branches.protected, the ledger-automerge.sh idiom)
      case "$d" in $p) deny_floor "a forced push to the protected branch $d ($p)." ;; esac
    done <<<"$pl"
  done <<<"$dests"
  return 0
}

# --- The disk floor (FR-007): mkfs, and dd onto a device ----------------------------------------------------------
dd_dev_ok() { # $1 the part after /dev/ → 0 for the character devices dd may write (D6: an allow-list fails closed)
  # *..* first: shm/../sda is sda (HEF-75 review)
  case "$1" in *..*) return 1 ;; null|zero|full|stdout|stderr|tty|shm/*) return 0 ;; fd/*) [[ "${1#fd/}" =~ ^[0-9]+$ ]] ;; *) return 1 ;; esac
}

floor_disk_segment() {
  seg_words "$1"
  local c="${SW[0]:-}" w p
  case "$c" in mkfs|mkfs.*) deny_floor "$c formats a device." ;; dd) ;; *) return 0 ;; esac
  # of= is normalised first (verify round 1: of=//dev/sda and of=/./dev/sda were not /dev/), then its physical form
  for w in "${SW[@]:1}"; do
    case "$w" in of=*) ;; *) continue ;; esac
    resolve_target "${w#of=}" "$CWD"; phys_path "$RT"
    for p in "$RT" "$PP"; do
      case "$p" in /dev/*) dd_dev_ok "${p#/dev/}" || deny_floor "dd onto the device ${w#of=}." ;; esac
    done
  done
  return 0
}

# Split compound commands so `cd /tmp && rm -rf /` is judged per segment, and a
# destructive command cannot hide behind a benign first half.
# The & of a redirect (2>&1, >&2, &>f) is not a separator: `git push 2>&1 -f origin main` is one push (HEF-75 rework 2).
SEGMENTS=$(printf '%s\n' "$NORM" | awk '{gsub(/>&/, ">\003"); gsub(/<&/, "<\003"); gsub(/&>/, "\003>"); gsub(/[;&|]+/, "\n"); gsub(/\003/, "\\&")} 1')

# The floor first (FR-008): no prefix, no session kind lifts it.
while IFS= read -r seg; do
  floor_rm_segment "$seg"
  floor_push_segment "$seg"
  floor_disk_segment "$seg"
done <<<"$SEGMENTS"

# Visible, auditable bypass for when the USER explicitly requested the command — the
# "explicit user request" clause of llm-security.md, made mechanical. The prefix lives in
# the command string, so using it is always on the record. Mirrors CLAUDE_SKIP_VERIFY_GATE.
# HEF-75: a person's bypass only — never a worker's or a stage lane's, which could type it from injected text.
if [[ "$RAW" == *"CLAUDE_ALLOW_DESTRUCTIVE=1"* ]]; then
  set_kind
  if [ "$KIND" = interactive ]; then allow; fi
fi

# Amendment A1, no regression against dev: the checks also read the command exactly as dev's hook did (its heredoc
# strip and its two sed passes, ab454b9), so whatever dev's hook denied this one denies. Verify round 1 measured the
# gap: a worker's `git reset --hard` after a two-line quoted string was refused on dev and let through here.
DEV_CMD=$(printf '%s\n' "$RAW" | awk '
  h { if ($0 == term) h = 0; next }
  match($0, /<<-?[[:space:]]*["'\'']?[A-Za-z_][A-Za-z0-9_]*/) {
    term = substr($0, RSTART, RLENGTH)
    sub(/<<-?[[:space:]]*["'\'']?/, "", term)
    h = 1; print; next
  }
  { print }')
DEV_NORM=$(printf '%s' "$DEV_CMD" | sed -E \
  -e 's/"([^"[:space:]]*)"/\1/g' \
  -e "s/'([^'[:space:]]*)'/\1/g" \
  -e 's/"[^"]*"//g' \
  -e "s/'[^']*'//g")
DEV_SEGMENTS=$(printf '%s\n' "$DEV_NORM" | awk '{gsub(/[;&|]+/, "\n")} 1')

while IFS= read -r seg; do
  check_git_segment "$seg"
  check_rm_segment "$seg"
done <<<"$SEGMENTS"$'\n'"$DEV_SEGMENTS"

allow
