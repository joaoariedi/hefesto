#!/bin/bash
# lane-guard.sh — PreToolUse on Bash and the file tools (lanes-interactive, 9.0). Registered with onFailure "block":
# a hook that errors or times out lets the call through otherwise (docs, 2026-10-23).
#
# File tools, every project: an Edit/Write whose real path (symlinks resolved) lies in hefesto's own state —
# ~/.cache/hefesto/{ledger,approvals,sessions,runs} — is denied. The permission rules match the literal path only, so a
# lane could reach the ledger through a symlink it made (plan review round 2).
#
# Bash, in a project hefesto-setup.sh set up (the session has a record, lane-lib.sh):
#   - a command that starts an EXCLUDED command (one setup runs outside the sandbox: the launcher, ledger.sh, gh,
#     orchestrate.unsandboxed_commands) must be one plain word list — a redirection, pipe or chain would leave the
#     sandbox with it (review round 3). The orchestrator's answer/revise/direct heredoc is the one exception.
#   - nobody sets CLAUDE_CODE_SESSION_ID on a command line: ledger.sh's own check reads it.
#   - with --lanes: a person's decision is recorded only from the orchestrator lane; an action, a directive, a note
#     or a prepare/finish is the business of the lane it names.
# Anything else: no output, exit 0 — the normal permission rules decide.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hooks/lane-lib.sh
. "$HERE/lane-lib.sh"
IN="$(cat)"
deny() { jq -nc --arg r "hefesto lane-guard: $1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'; exit 0; }
allow() { jq -nc --arg r "hefesto lane-guard: $1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "allow", permissionDecisionReason: $r}}'; exit 0; }
TOOL="$(jq -r '.tool_name // empty' <<<"$IN")"

# --- file tools ------------------------------------------------------------------------------------------------
real_path() { # $1 path → its physical path (symlinks of the file and of every ancestor resolved), or nothing
  local p="$1" n=0 d b t
  case "$p" in /*) ;; *) p="$(jq -r '.cwd // empty' <<<"$IN")/$p" ;; esac
  while [ -L "$p" ] && [ "$n" -lt 20 ]; do
    t="$(readlink "$p")"; case "$t" in /*) p="$t" ;; *) p="$(dirname "$p")/$t" ;; esac; n=$((n + 1))
  done
  d="$(dirname "$p")"; b="$(basename "$p")"
  while [ ! -d "$d" ] && [ "$d" != / ]; do b="$(basename "$d")/$b"; d="$(dirname "$d")"; done
  d="$(cd -P "$d" 2>/dev/null && pwd -P)" || return 0
  printf '%s/%s\n' "${d%/}" "$b"
}
protected() { # $1 physical path → 0 when it is hefesto's own state
  local base phys sub
  base="$(hef_cache)"; phys="$(cd -P "$base" 2>/dev/null && pwd -P)" || phys=""
  for sub in ledger approvals sessions; do
    case "$1" in "$base/$sub"|"$base/$sub/"*) return 0 ;; esac
    [ -n "$phys" ] && case "$1" in "$phys/$sub"|"$phys/$sub/"*) return 0 ;; esac
  done
  # the lanes' records and the runs' streams (lane-record NR-003): session-launch.sh keeps them under XDG_CACHE_HOME when it is
  # set. real_path of the folder, so a linked cache folder is covered before `runs` exists, and a linked `runs` too
  for base in "$base/runs" "${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs"; do
    phys="$(real_path "$base")"
    case "$1" in "$base"|"$base/"*) return 0 ;; esac
    [ -n "$phys" ] && case "$1" in "$phys"|"$phys/"*) return 0 ;; esac
  done
  return 1
}
case "$TOOL" in
  Edit|Write|MultiEdit|NotebookEdit)
    f="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$IN")"; [ -n "$f" ] || exit 0
    rp="$(real_path "$f")"
    { [ -n "$rp" ] && protected "$rp"; } && deny "$f is hefesto's own state (it resolves to $rp) — the ledger, the approvals, the session records and the runs' records are written only by hefesto's helpers"
    exit 0 ;;
  Bash) ;;
  *) exit 0 ;;
esac

# --- Bash --------------------------------------------------------------------------------------------------------
SID="$(jq -r '.session_id // empty' <<<"$IN")"
valid_sid "$SID" && [ -f "$(session_file "$SID")" ] || exit 0          # not a set-up session: nothing to say
CMD="$(jq -r '.tool_input.command // empty' <<<"$IN")"; [ -n "$CMD" ] || exit 0
REC="$(cat "$(session_file "$SID")")"
LANES="$(jq -r '.lanes' <<<"$REC")"; ROLE="$(jq -r '.role // empty' <<<"$REC")"; NAME="$(jq -r '.name // empty' <<<"$REC")"

[[ "$CMD" =~ (^|[^A-Za-z0-9_])CLAUDE_CODE_SESSION_ID= ]] && deny "a command may not set CLAUDE_CODE_SESSION_ID — hefesto's helpers read it to know which lane is asking"

# The excluded commands' first words, from the settings setup wrote (the record holds them).
re_quote() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|/]/\\&/g'; }
EXCL_HIT=""
while IFS= read -r e; do
  [ -n "$e" ] || continue
  w="${e%% *}"; q="$(re_quote "$w")"
  # (a path such as /usr/bin/gh is not matched: it does not leave the sandbox — the exclusion is the bare word — and the
  # lanes' sandbox denies api.github.com, which setup writes and --check verifies. That deny is the lanes' settings:
  # a worker's sandbox is the launcher's --settings, and orchestrate.allowed_domains may list api.github.com for it —
  # forge-setup D9; the HEF-22 live check saw the lanes' deny reach a worker in a --lanes project)
  # the word anywhere, quoted or escaped too — not only after an operator: `if :; then gh …; fi`, `! gh …`, `"gh" …`
  # and `\gh …` start with something else, so they run INSIDE the sandbox, auto-allowed (code review of PR A)
  re="(^|[^A-Za-z0-9_./-])[\\\\\"']*${q}[\"']*([^A-Za-z0-9_./-]|\$)"
  # also with every backslash removed: `g\h` is gh to the shell
  { [[ "$CMD" =~ $re ]] || [[ "${CMD//\\/}" =~ $re ]]; } && { EXCL_HIT="$w"; break; }
done < <(jq -r '.excluded[]? // empty' <<<"$REC")

words() { printf '%s' "$1" | xargs printf '%s\n' 2>/dev/null; }   # split quoted words without a shell
DDS="$(jq -r '.tool_input.dangerouslyDisableSandbox // false' <<<"$IN")"

# FR-022 (HEF-58): the review round's two helpers take a report or a recipe as a quoted heredoc, and that text names
# gh and other excluded words as data. The helpers are not excluded, so the call runs inside the sandbox. Admitted
# only in this exact shape; then nothing below reads the body (the lane-build/lane-cache deny, the plain-words rule,
# the grant and gh rules). Placed AFTER the CLAUDE_CODE_SESSION_ID deny, which stays in force for these bodies too.
# No decision is printed: the permission rules (speckit-helper.sh:*, review-repro.sh:*) still decide, and they allow
# the plugin's own path alone — a look-alike path ending in /hooks/review-repro.sh passes here and meets no allow rule.
# verify-HEF-58, rounds 2 to 5: a CR, then a FF/VT, then a U+2003 under a UTF-8 locale after the delimiter quote joined
# bash's delimiter word (`HEF_END<c>`), so a body line `HEF_END<c>` ended the heredoc early and a command after it ran
# unread. An allow-list, not the next character found: both heredoc checks match under LC_ALL=C ([[:blank:]] is space
# and tab only), and this refuses the command when its head line, or any line naming the delimiter, holds one byte
# outside printable ASCII (0x20-0x7E) or tab. tr under LC_ALL=C counts bytes on every platform; bash's own classes
# follow the caller's locale.
heredoc_bytes_ok() { # $1 delimiter word → 0 when the head line and every line containing $1 are printable ASCII or tab
  local line n=0
  while IFS= read -r line; do
    n=$((n + 1)); [ "$n" = 1 ] || [[ "$line" == *"$1"* ]] || continue
    [ -z "$(printf '%s' "$line" | LC_ALL=C tr -d '\t -~')" ] || return 1
  done <<<"$CMD"
  return 0
}
review_heredoc_ok() {
  local LC_ALL=C first last word head n=0 line
  local -a w=()
  [ "$DDS" = true ] && return 1                                        # never with the sandbox off
  first="${CMD%%$'\n'*}"; last="${CMD##*$'\n'}"; [ "$first" != "$CMD" ] || return 1
  # [[:blank:]] under LC_ALL=C, not [[:space:]]: any other blank after the quote joins bash's delimiter word (above)
  [[ "$first" =~ \<\<\'([A-Za-z_][A-Za-z0-9_]{3,40})\'[[:blank:]]*$ ]] || return 1
  word="${BASH_REMATCH[1]}"; [ "$last" = "$word" ] || return 1
  heredoc_bytes_ok "$word" || return 1
  while IFS= read -r line; do [ "$line" = "$word" ] && n=$((n + 1)); done <<<"$CMD"
  [ "$n" = 1 ] || return 1                                             # an earlier delimiter ends the heredoc early
  head="${first%<<*}"; plain_words "$head" || return 1
  while IFS= read -r line; do w+=("$line"); done < <(words "$head")   # the exact word list
  [[ "${w[0]:-}" == /* ]] || return 1                                  # an absolute path first: no word, no X=… before it
  case "${#w[@]}:${w[0]}" in                                           # the count is part of the match — no `*` over spaces
    1:*/hooks/review-repro.sh) return 0 ;;
    2:*/hooks/speckit-helper.sh) [ "${w[1]}" = code-review-check ] && return 0 ;;
  esac
  return 1
}
review_heredoc_ok && exit 0

# Amendment A3 (HEF-58, eval probe 2): review-repro.sh also takes its recipe as ONE single-quoted argument, because the
# eval sandbox cannot create a heredoc's temporary file. Admitted only as the exact two words: an absolute path (plain
# path characters) ending in /hooks/review-repro.sh, one space, then one single-quoted string with no `'` inside — a
# single-quoted string is literal to the shell, so nothing in it runs or expands, and with no `'` inside it cannot be
# closed early to append a command. Same rules as above: never with the sandbox off, after the CLAUDE_CODE_SESSION_ID
# deny, no decision printed (the review-repro.sh:* allow rule still decides).
review_arg_ok() {
  local re="^/[A-Za-z0-9_.+@:/-]*/hooks/review-repro\\.sh '[^']*'[[:space:]]*\$"
  [ "$DDS" = true ] && return 1                                        # never with the sandbox off
  [[ "$CMD" =~ $re ]]                                                  # anchored at both ends: nothing before or after
}
review_arg_ok && exit 0

# #162: the lanes' build cache is written by sandboxed commands, so nothing that runs outside the sandbox may build with
# it or run its wrapper — an excluded command (an approved action's included: this comes before any grant) or a retry
# with the sandbox disabled. "lane-cache" as a substring catches a relative spelling of the path too.
LCMD="$(printf '%s' "$CMD" | tr '[:upper:]' '[:lower:]')"   # a macOS volume ignores case: LANE-CACHE is the same folder
if { [ -n "$EXCL_HIT" ] || [ "$DDS" = true ]; } && [[ "$LCMD" == *lane-build* || "$LCMD" == *lane-cache* ]]; then
  deny "this command runs outside the sandbox and names the lane build cache or lane-build.sh — they are for sandboxed commands only (#162). Run the build sandboxed: <hooks>/lane-build.sh <command>. If the words only appear in text (a PR title, say), reword it."
fi

# The orchestrator's person-only heredoc: `<ledger.sh> answer|revise|direct … <<'WORD'`, the body, then WORD alone.
heredoc_ok() {
  local LC_ALL=C first last word head n=0 line
  first="${CMD%%$'\n'*}"; last="${CMD##*$'\n'}"
  [[ "$first" =~ \<\<\'([A-Za-z_][A-Za-z0-9_]{3,40})\'[[:blank:]]*$ ]] || return 1   # LC_ALL=C [[:blank:]]: heredoc_bytes_ok
  word="${BASH_REMATCH[1]}"; [ "$last" = "$word" ] || return 1
  heredoc_bytes_ok "$word" || return 1
  while IFS= read -r line; do [ "$line" = "$word" ] && n=$((n + 1)); done <<<"$CMD"
  [ "$n" = 1 ] || return 1                     # an earlier delimiter ends the heredoc early (verify-HEF-58 scan, :139)
  head="${first%<<*}"; plain_words "$head" || return 1
  starts_bare "$head" || return 1
  case "$EXCL_HIT" in */ledger.sh) ;; *) return 1 ;; esac
  case "$(words "$head" | sed -n 2p)" in answer|revise|direct) ;; *) return 1 ;; esac   # all person-only: the
  # --lanes rule below then lets only the orchestrator through
}

if [ -n "$EXCL_HIT" ]; then
  # the bare word first, exactly as the sandbox exclusion matches it: `"gh" …` or `\gh …` would run inside the sandbox
  starts_bare() { local q; q="$(re_quote "$EXCL_HIT")"; [[ "$1" =~ ^[[:space:]]*${q}([[:space:]]|$) ]]; }
  if ! { plain_words "$CMD" && starts_bare "$CMD"; } && ! heredoc_ok; then
    case "$EXCL_HIT" in
      gh) deny "gh runs outside the sandbox in this project, so a command naming it must be exactly one plain gh command — no pipe, redirect, chain, \$(…), keyword or wrapper around it. Use gh's own --jq/-q to filter, the Write tool to save output, and the Grep tool to search for the word. A multi-line --body or --title goes in a file: write it with the Write tool and pass --body-file <f>" ;;
      *) deny "$EXCL_HIT runs outside the sandbox in this project, so the call must be one plain word list exactly as the guide writes it — no pipe, redirect, chain, \$(…), wrapper or leading assignment (pass text with a file argument)" ;;
    esac
  fi
fi

# FR-007 (HEF-27, amended 2026-11-09 on the code review's blocker): a signature's ask rule matches the literal text
# ` --merge-sha`, so `"--merge-sha"`, `--merge-\sha`, `--reviewed-by-"human"` or a tab before the flag match no ask
# rule — and `unblock:*` / `record:*` / `release:*` / `pr-watch.sh:*` are allow rules, so the person would never see
# the dialog. In every set-up project and every lane, the orchestrator included: a signature the shell reads (quotes,
# escapes, line continuations removed) must also be written plain, after a space, or the call is denied.
# --past-cap (merge-forward FR-018): the forward past the cap is a signature, while plain forward is an allow rule
# HEF-61: --merge-sha and --rfc are no signatures by themselves any more — each takes a decider form, and the person's
# form of both is --reviewed-by-human, still listed here, so its quoted spelling is still denied
# HEF-66: record --repo (the re-file) asks even unsigned (`record * --repo*`), so its quoted spelling is denied too
SIGN_FLAGS=(--reviewed-by-human --body-file --body-from-board --past-cap --repo)
shell_read() { # $1 text → its words roughly as the shell reads them: continuations joined, quotes and escapes gone, one space between
  local s="${1//$'\\\n'/}"
  s="${s//\$\'/\'}"; s="${s//\$\"/\"}"
  printf '%s' "$s" | tr -d "\"'\\\\" | tr -s ' \t' '  '
}
sign_spelling_check() {
  local text="$CMD" read_ f verb
  # only a call OF the helper — a command that merely names it (`grep -- '--rfc' hooks/ledger.sh`, a commit message)
  # is no signature (stage-1 review); a helper in any other spelling matches no allow rule, so nothing is lost
  case "$EXCL_HIT" in */ledger.sh|*/pr-watch.sh) ;; *) return 0 ;; esac
  heredoc_ok 2>/dev/null && text="${CMD%%$'\n'*}"     # the orchestrator's heredoc body is the person's text, not flags
  read_="$(shell_read "$text")"
  # pr-watch's signature is its verb — the command's own second word, never text later on (code review round 2: a
  # quoted file name `pr-watch.sh comment b.md` satisfied an unanchored test)
  case "$EXCL_HIT" in */pr-watch.sh) verb="$(words "$text" | sed -n 2p)" ;; esac
  if [[ "${verb:-}" =~ ^(reply|comment)$ ]]; then
    # the ask rule `reply:*` is a PREFIX: the bare helper, one space, the verb, then a space or nothing — a tab
    # there would match no ask and get the `pr-watch.sh:*` allow (code review B1)
    [[ "$text" =~ ^[[:space:]]*$(re_quote "$EXCL_HIT")\ (reply|comment)(\ |$) ]] \
      || deny "pr-watch.sh $verb writes to GitHub and asks the person: spell it plain — pr-watch.sh $verb …, unquoted, one space — so its permission dialog matches"
  fi
  [[ "$read_" =~ (^|[[:space:]/])(ledger|pr-watch)\.sh([[:space:]]|$) ]] || return 0
  # an older root's ledger (no ledger-autonomy.sh beside it) has no decider gate: setup keeps its `unblock * --merge-sha*`
  # and `record * --rfc*` asks, so their quoted spellings are denied there as before HEF-61 (round 2 F17)
  local -a flags=("${SIGN_FLAGS[@]}")
  case "$EXCL_HIT" in */ledger.sh) [ -f "${EXCL_HIT%/ledger.sh}/ledger-autonomy.sh" ] || flags+=(--merge-sha --rfc) ;; esac
  for f in "${flags[@]}"; do
    [[ "$read_" =~ (^|[[:space:]])${f}([[:space:]=]|$) ]] || continue
    [[ "$text" =~ \ ${f}([[:space:]=]|$) ]] \
      || deny "$f is a person's signature and asks for a dialog: spell it plain — ' $f', unquoted and unescaped, after a single space — so the ask rule matches; this command quotes, escapes or tab-separates it"
  done
}
sign_spelling_check

# --- with --lanes: who may record what, then the grants ---------------------------------------------------------
[ "$LANES" = true ] || exit 0
if [ -n "$EXCL_HIT" ]; then case "$EXCL_HIT" in */ledger.sh|*/session-launch.sh)
W="$(words "${CMD%%$'\n'*}")"; SUB="$(sed -n 2p <<<"$W")"; ARGS=" $(tr '\n' ' ' <<<"$W")"
case "$EXCL_HIT" in
  */session-launch.sh)
    case "$ARGS" in *" --prepare "*|*" --finish "*)
      L="$(awk 'p {print; exit} $0 == "--lane" {p = 1}' <<<"$W")"
      [ -n "$NAME" ] && [ "$L" = "$NAME" ] || deny "--prepare/--finish run only in the lane they name, as --lane <its own name> (this session is '${NAME:-not a lane}', the call names '${L:-no lane}')" ;;
    esac ;;
  *)
    IFS=$'\n' read -r -d '' -a WA <<<"$W" || true
    is_launcher_sub "${WA[@]:1}" && deny "'ledger.sh $SUB' is the launcher's own record (session-launch.sh writes it) — a lane uses --prepare/--finish, a person ledger.sh release"
    is_person_sub "${WA[@]:1}" && [ "$ROLE" != orchestrator ] && deny "'ledger.sh $SUB' records a person's decision, so it runs only in the orchestrator lane (this session is the ${ROLE:-unnamed} lane '${NAME:-$(jq -r .title <<<"$REC")}') — decisions are made there, as a form"
    case "$SUB" in
      action|directive|note)
        target=""; ID3="$(sed -n 3p <<<"$W")"; ID4="$(sed -n 4p <<<"$W")"; LD="$(jq -r '.ledger // empty' <<<"$REC")"
        case "$SUB" in
          action) [ "$ID3" = show ] && exit 0
                  [[ "$ID4" =~ ^[A-Za-z][A-Za-z0-9_-]*-A[0-9]+$ ]] && target="$(jq -r '.to // empty' "$LD/actions/$ID4.json" 2>/dev/null)" ;;
          directive) [[ "$ID3" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] && [[ "$ID4" =~ ^[0-9]+$ ]] \
                       && target="$(jq -r --argjson n "$ID4" '.directives[]? | select(.n == $n) | .to // empty' "$LD/$ID3.json" 2>/dev/null)" ;;
          note) [[ "$ID3" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] && target="$(jq -r '.owner.session_name // empty' "$LD/$ID3.json" 2>/dev/null)" ;;
        esac
        [ -n "$target" ] && [ -n "$NAME" ] && [ "$target" = "$NAME" ] \
          || deny "'ledger.sh $SUB' acts for one lane — '${target:-unknown}' — and this session is '${NAME:-not a lane}'" ;;
    esac ;;
esac
exit 0 ;; esac; fi

# Grants (FR-011, #138): a command of an action this lane has taken runs without a dialog in its pane — only while
# the approval in the store is valid (same hash, this lane, not used up) and, for a scope with heads, the heads were
# checked since the take (and within 30 minutes). A pattern is literal text; its `*` matches no shell operator.
glob_re() { # $1 pattern → an anchored ERE
  local out="" ch i
  for ((i = 0; i < ${#1}; i++)); do ch="${1:i:1}"
    case "$ch" in '*') out+='[^;&|`$()<>{}]*' ;; [][\\.^\$+?\(\)\{\}\|]) out+="\\$ch" ;; *) out+="$ch" ;; esac
  done; printf '^%s$' "$out"
}
# Sketch 14: a command {cmd, after_step: k} is grantable only once step k is in steps_done; a pre-9.1 bare string is
# {cmd, after_step: null} (note 8), so an action taken before the upgrade keeps its grant. Every step 1..k must be
# recorded, not k alone: the ledger records steps in order, and this holds even when steps_done does not (FR-023).
granted_cmds() { # action JSON on stdin → the command patterns grantable now, one per line
  jq -r '[.steps_done[]?.n] as $done | .scope.commands[]?
    | if type == "string" then {cmd: ., after_step: null} else . end
    | select(.after_step as $k | $k == null or all(range(1; $k + 1); . as $i | $done | index($i) != null)) | .cmd // empty | strings'
}
# Round 3 F3 (Amendment A2): the approve classifier asks a push wherever push.default upstream|tracking or
# remote.origin.push remaps it, but it reads the config once, at approve time. The lane holding an approved
# `git push origin <b>` could set push.default and an upstream afterwards and run the exact approved text, moving a
# guarded branch — so the same check runs here, in the directory the command runs in, and a remapped push gets no grant.
push_remapped_here() { # → 0 when CMD is a git push and the cwd's repository config would send it elsewhere
  local d v w; local -a ws; read -r -a ws <<<"$CMD"
  for w in ${ws[@]+"${ws[@]}"}; do [ "${w##*/}" = git ] && break; done
  [ "${w##*/}" = git ] && [[ " $CMD " == *" push "* ]] || return 1
  d="$(jq -r '.cwd // empty' <<<"$IN")"; [ -n "$d" ] || d=.
  v="$(git -C "$d" config --get push.default 2>/dev/null | tr '[:upper:]' '[:lower:]')"
  case "$v" in upstream|tracking) return 0 ;; esac
  [ -z "$(git -C "$d" config --get-all remote.origin.push 2>/dev/null)" ] || return 0
  # a branch made a symbolic ref (`git symbolic-ref refs/heads/<b> refs/heads/main`) names another branch's commits
  # under a harmless name — asked, as at approve time (au_push_symref)
  w="${ws[${#ws[@]}-1]}"; w="${w#+}"
  git -C "$d" symbolic-ref -q "refs/heads/$w" >/dev/null 2>&1
}
try_grant() { # → allow (and exit) when CMD is a command of an action this lane holds; else return
  local LD a aid st h pat re
  [ -n "$NAME" ] || return 0
  [[ "$CMD" == *$'\n'* ]] && return 0
  LD="$(jq -r '.ledger // empty' <<<"$REC")"; [ -d "$LD/actions" ] || return 0
  set -- "$LD"/actions/*.json; [ -f "$1" ] || return 0
  while IFS= read -r a; do
    aid="$(jq -r .aid <<<"$a")"; st="$(cat "$(hef_cache)/approvals/$(basename "$LD")/$aid.json" 2>/dev/null)" || continue
    h="$(jq -cS '{entry, to, scope}' <<<"$a" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64)"
    [ "$h" = "$(jq -r .sha256 <<<"$a")" ] && [ "$h" = "$(jq -r '.sha256 // empty' <<<"$st")" ] || continue
    [ "$(jq -r '.to // empty' <<<"$st")" = "$NAME" ] && [ -z "$(jq -r '.consumed_at // empty' <<<"$st")" ] || continue
    if [ "$(jq -r '.scope.heads | length' <<<"$a")" -gt 0 ]; then
      jq -e '(.heads_ok_at // "") as $h | $h != "" and $h >= .taken_at and (now - ($h | fromdateiso8601)) < 1800' <<<"$a" >/dev/null 2>&1 || continue
    fi
    while IFS= read -r pat; do
      [ -n "$pat" ] || continue; re="$(glob_re "$pat")"
      [[ "$CMD" =~ $re ]] || continue
      push_remapped_here && continue   # round 3 F3: the remap is read again at run time, not only at approve time
      allow "approved action $aid ($(jq -r .scope.title <<<"$a" | cut -c1-80)), approved by $(jq -r .by <<<"$st")"
    done < <(granted_cmds <<<"$a")
  done < <(jq -c --arg n "$NAME" 'select(.to == $n and .status == "taken")' "$@" 2>/dev/null)
  return 0
}
try_grant

# FR-015 (Sketch 6): every other excluded command runs only when granted — try_grant above exits on a grant. gh keeps
# its own rule below (reads stay free); hefesto's helpers keep their role rules. Helpers are known by basename, never by
# this hook's directory: setup points the record at ${CLAUDE_PLUGIN_ROOT:-clone}/hooks, which differs from the
# per-profile plugin cache this hook may run from (plan change 1).
# lane-driver.sh (single-lane-driver FR-016, code review B3): the launcher's loop, so exactly the launcher's treatment
is_hefesto_helper() { case "$1" in */ledger.sh|*/session-launch.sh|*/lane-driver.sh|*/pr-watch.sh|*/status-board.sh) return 0 ;; *) return 1 ;; esac; }
if [ -n "$EXCL_HIT" ] && [ "$EXCL_HIT" != gh ] && ! is_hefesto_helper "$EXCL_HIT"; then
  # every command here starts with the bare word: one that names it elsewhere was denied by the plain-words rule above
  what="$EXCL_HIT runs outside the sandbox, so in a --lanes project it"
  if [ -n "$NAME" ]; then deny "$what runs only as an approved action — ask the orchestrator for one (a recipe run, a train, or a merge; the person approves it as a form)"
  else deny "$what runs only as an approved action of a lane — this session is no lane, so it cannot hold one"; fi
fi

# gh in a --lanes project (9.0.1, live check 6): a gh that is not a read form, a PR creation or a granted command is
# DENIED here, not left to the permission rules — in auto mode a command no rule matches is the classifier's call, and
# the classifier let a lane's `gh pr merge` run with no one asked. A deny holds in every permission mode; an ask rule
# could not do this (it beats a hook's allow, so an approved merge would ask too).
# Not admitted, though they look like reads (review of 9.0.1): `gh pr checkout … --worktree <path>` writes anywhere on the
# host (gh runs unsandboxed), and `gh auth status --show-token` prints the person's token — `auth status` only bare.
GH_READ='^[[:space:]]*gh[[:space:]]+((pr[[:space:]]+(view|list|checks|diff|status|create)|issue[[:space:]]+(view|list|status)|run[[:space:]]+(view|list|watch)|repo[[:space:]]+view|release[[:space:]]+(view|list)|workflow[[:space:]]+(view|list)|label[[:space:]]+list|search|--version|version|help)([[:space:]]|$)|auth[[:space:]]+status[[:space:]]*$)'
if [ "$EXCL_HIT" = gh ] && ! [[ "$CMD" =~ $GH_READ ]]; then
  if [ -n "$NAME" ]; then deny "in a --lanes project a gh command that writes to GitHub runs only as an approved action — ask the orchestrator for one (the person approves it as a form); reads (gh pr view/list/checks/diff, gh run view, …) and gh pr create are fine"
  else deny "in a --lanes project a gh command that writes to GitHub runs only as an approved action of a lane — this session is no lane, so it cannot hold one; do it on GitHub, or from a lane through the orchestrator"; fi
fi
exit 0
