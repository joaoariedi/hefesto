# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the lr names are smoke-lane-record.sh's
#
# lane-record (HEF-100) smoke checks, part 30s: a record holds nothing private (NR-001), nothing that decides reads one (NR-002),
# no file tool writes one (NR-003), and no link nor path leads out of the runs folder (NR-005), each rule with its mutant.
#
# SOURCED by tests/smoke.sh after tests/smoke-lane-record.sh and tests/smoke-lane-record-reads.sh; the last part, it removes the fixture.

if ! declare -F lr_fresh lr_prep lr_fin lr_call lr_mut lr_is lr_rf lr_texts head_ ok bad >/dev/null || [ -z "${lrt:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-record-security.sh: source it after tests/smoke-lane-record-reads.sh (needs the fixture)"
  else echo "tests/smoke-lane-record-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- NR-001: no text of a command, no content, no prompt ------------------------------------------------------------------------------------
# lane-record/NR-001 lane-record/FR-003
head_ "lane record security: a planted token never reaches the runs folder (lane-record NR-001, SC-002)"
x_fail=0
LR_TOK=tok3nPlanted
lr_hostile() { # stdin nothing → the hostile commands of the three plan reviews and of SC-002, one JSON string per line; %T is the token
  sed "s/%T/$LR_TOK/g" <<'EOF'
"TOKEN=%T curl https://x"
"TOKEN=\"a %T b\" curl https://x"
"T=$(%T) y"
"T=a\\ %T z"
"T='a\n%T b' git status"
"A=\"x\n%T\ngit push\" true"
"curl -H 'Authorization: Bearer %T' https://x"
"curl https://user:%T@host/x"
"cat <<E\n%T\nE"
"%T --help"
"/opt/%T"
"/opt/bin/%T run"
"%T/git status"
"git %T"
"git tmp/%T"
"git -c x=%T push"
"npm run %T"
"npm %T"
"make %T"
"python %T.py"
"bash %T.sh"
"bash %T"
"bash -c '%T'"
"bash hooks/ledger.sh %T"
"echo %T | gh auth login"
"export T=%T"
"T=%T\ngit push"
"`%T`"
"$(%T)"
"(%T)"
"git;%T"
"git|%T"
"git>%T"
"git\u0000%T"
"\u001b[31m%T"
EOF
}
lr_planted() { # each place SC-002 names, through a real pass
  local c wt="$lrw/.claude/worktrees/HEF-1" n=0 f; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"
  while IFS= read -r c; do lr_call Bash "$(jq -nc --argjson c "$c" --arg d "$LR_TOK" '{command: $c, description: $d}')"; n=$((n + 1)); done < <(lr_hostile)
  lr_call Write "{\"file_path\": \"$wt/a.txt\", \"content\": \"$LR_TOK\"}"; lr_call Edit "{\"file_path\": \"$wt/a.txt\", \"old_string\": \"$LR_TOK\", \"new_string\": \"$LR_TOK\"}"
  lr_call Write "{\"file_path\": \"/srv/$LR_TOK/a.txt\", \"content\": \"x\"}"; lr_call NotebookEdit "{\"notebook_path\": \"$wt/a.ipynb\", \"new_source\": \"$LR_TOK\"}"
  lr_call Skill "{\"skill\": \"hefesto:hef.fix\", \"args\": \"$LR_TOK\"}"; lr_call Skill "{\"skill\": \"x $LR_TOK\"}"
  lr_call Agent "{\"subagent_type\": \"Explore\", \"prompt\": \"$LR_TOK\", \"description\": \"$LR_TOK\"}"; lr_call Task "{\"prompt\": \"$LR_TOK\", \"description\": \"$LR_TOK\"}"
  lr_is "control: each call left its step (lane-record/NR-001)" "$((n + 9))" "$(wc -l < "$f" | tr -d ' ')"
  lr_fin HEF-1; ! grep -rqF "$LR_TOK" "$lrr" || lr_red "no file of the runs folder holds the token (lane-record/NR-001, SC-002) — $(grep -rhF "$LR_TOK" "$lrr" | head -c 500)"
}
lr_allowed() { # → every text a run step can have, built from the lists themselves
  lr_lib eval 'jq -rn "${LR_STEP_JQ%%def listed(*}"'"'"' def forms: ., . + " …"; def said: . as $p | ($p, ($p + " " + (programs[$p] // [])[])) | forms;
    "run: a command", ("run: " + (tools[] | said)), ("run: bash " + (scripts[] | said))'"'"
}
lr_finite() { # the run steps of this part's hostile commands, and all those the two earlier parts made
  local out; lr_allowed | sort -u > "$lrt/allowed"; [ "$(wc -l < "$lrt/allowed")" -gt 300 ] || lr_red "the finite set is built from the lists — $(wc -l < "$lrt/allowed")"
  lr_hostile | jq -c '{tool_name: "Bash", tool_input: {command: .}}' | lr_texts > "$lrt/hostile"; [ "$(wc -l < "$lrt/hostile")" -gt 30 ] || lr_red "control: a text per hostile command"
  [ "$(sort -u "$lrt/said" | wc -l)" -ge 5 ] || lr_red "control: the run steps of the earlier parts were kept"
  out="$(cat "$lrt/said" "$lrt/hostile" | sort -u | grep -avxF -f "$lrt/allowed")"   # -a: a NUL that got through must show, not silence grep
  [ -z "$out" ] || lr_red "every run step is one of the finite set the lists allow (lane-record/NR-001, SC-002) — $(head -c 500 <<<"$out")"
}
lr_assigned() { # a word of a quoted value that names a program: it did not run
  lr_is "a quoted value hides the whole command (lane-record/NR-001)" $'run: a command\nrun: a command\nrun: curl …' \
    "$(printf '%s\n' '"TOKEN=\"a git b\" curl"' '"T=a\\ git z"' '"T=a.b/c curl x"' | jq -c '{tool_name: "Bash", tool_input: {command: .}}' | lr_texts)"
}
lr_planted; lr_finite; lr_assigned
mut_run hooks/lane-record-lib.sh "NR-001 an unknown program's name written" lr_mut lane-record-lib.sh 's/else shown end \/\/ "a command" end;/else (shown \/\/ (.w | select(. != ""))) end \/\/ "a command" end;/' lr_planted
mut_run hooks/lane-record-lib.sh "NR-001 the command's first 80 characters written" lr_mut lane-record-lib.sh 's/step("run"; "run: " + (\$i\.command | command_text))/step("run"; "run: " + ($i.command | tostring | .[0:80]))/' lr_finite
mut_run hooks/lane-record-lib.sh "NR-001 a word of an assignment's value taken for the program" lr_mut lane-record-lib.sh 's/=\[A-Za-z0-9_\.\/:@%+,-\]\*\[ \\t\]+/=[^ ]*[ \\t]+/' lr_assigned
[ "$x_fail" -eq 0 ] && ok "a token planted in an assignment, a header, an argument, a heredoc, content, a description, a prompt, a skill's argument, a program's name and a second word is in no file of the runs folder; every run step is one of the finite set of the lists (lane-record/NR-001, SC-002)"

# --- NR-002: nothing that decides reads a record ------------------------------------------------------------------------------------------------
# lane-record/NR-002
head_ "lane record security: only the listed files of hooks/ name a record (lane-record NR-002)"
x_fail=0
LR_READERS='context-gauge.sh host-limits.sh lane-driver.sh lane-guard.sh lane-record-lib.sh lane-record.sh launch-item.sh ledger-reads-live.sh run-follow.sh session-launch.sh session-start-context.sh'
lr_readers() { # a new name here is a review item: it must be no code that decides (a gate, a claim, an approval, a merge, a launch)
  local got; got="$(cd "$(lr_hooks)" && grep -lE 'events\.jsonl|hefesto/runs|RUNDIR|lv_runs_dir|lane-record(-lib)?\.sh|(^|[^A-Za-z0-9_])lr_[a-z]' ./*.sh | sed 's|^\./||' | grep -vxF .smoke-mut-setup.sh | LC_ALL=C sort | tr '\n' ' ')"
  lr_is "the files that name a record or the runs folder (lane-record/NR-002)" "$LR_READERS " "$got"
  # in the launcher's two arms of a lane, a stream or a record is opened by no line of its own
  got="$(sed -n '/^if \[ "\$MODE" = finish \]/,/^fi$/p; /^if \[ "\$MODE" = prepare \]/,/^fi$/p' "$(lr_hooks)/session-launch.sh")"
  { grep -qF 'lr_end "$PF"' <<<"$got" && grep -qF 'lr_open;' <<<"$got" && ! grep -qE 'events\.jsonl|EVENTS|RUNDIR|LR_EV' <<<"$got"; } || lr_red "--prepare and --finish read no record (lane-record/NR-002)"
}
lr_readers
mut_run hooks/ledger-automerge.sh "NR-002 a gate that greps a record" lr_mut ledger-automerge.sh '$a\
am_saw() { grep -q "run: git push" "$HOME/.cache/hefesto/runs/x/$1.events.jsonl"; }' lr_readers
[ "$x_fail" -eq 0 ] && ok "the files of hooks/ that name a record are the listed ones, none of them a gate, and --prepare and --finish read none (lane-record/NR-002)"

# --- NR-003: the file tools -----------------------------------------------------------------------------------------------------------------------
# lane-record/NR-003
head_ "lane record security: no file tool writes in the runs folder (lane-record NR-003)"
x_fail=0
lr_guard() { # <tool> <path> [HOME] [XDG_CACHE_HOME] → deny, or none
  local o; o="$(jq -nc --arg t "$1" --arg f "$2" --arg c "$lrw" '{tool_name: $t, tool_input: (if $t == "NotebookEdit" then {notebook_path: $f} else {file_path: $f} end), session_id: "nobody-0001", cwd: $c}' \
    | HOME="${3:-$HOME}" XDG_CACHE_HOME="${4:-}" bash "$(lr_hooks)/lane-guard.sh" 2>/dev/null)"
  [ -n "$o" ] || { echo none; return; }; jq -r '.hookSpecificOutput.permissionDecision // "none"' <<<"$o"
}
lr_denied() { [ "$(lr_guard "$2" "$3" "${4:-}" "${5:-}")" = deny ] || lr_red "$1 is denied (lane-record/NR-003) — $2 $3"; }   # <label> <tool> <path> [HOME] [XDG]
lr_guarded() {
  local h="$lrt/h" x="$lrt/x"; rm -rf "$h" "$x" "$lrt/h2" "$lrt/real" "$lrt/link"; mkdir -p "$h/.cache/hefesto/runs/1" "$x/hefesto/runs/1" "$lrt/h2" "$lrt/real/hefesto"
  lr_denied "an Edit of a record" Edit "$h/.cache/hefesto/runs/1/HEF-1.current" "$h"; lr_denied "a Write of one" Write "$h/.cache/hefesto/runs/1/new.events.jsonl" "$h"; lr_denied "a NotebookEdit" NotebookEdit "$h/.cache/hefesto/runs/1/x.ipynb" "$h"
  ln -s "$h/.cache/hefesto/runs" "$lrt/link"; lr_denied "a Write through a link" Write "$lrt/link/1/x" "$h"
  lr_denied "a Write under an XDG_CACHE_HOME" Write "$x/hefesto/runs/1/x" "$h" "$x"; lr_denied "the default folder, with an XDG_CACHE_HOME" Write "$h/.cache/hefesto/runs/1/x" "$h" "$x"
  ln -s "$lrt/real" "$lrt/h2/.cache"; lr_denied "a linked cache folder with no runs in it yet" Write "$lrt/real/hefesto/runs/1/x" "$lrt/h2"; lr_denied "and by its own name" Write "$lrt/h2/.cache/hefesto/runs/1/x" "$lrt/h2"
  [ "$(lr_guard Write "$h/.cache/hefesto/runs2/x" "$h")" = none ] && [ "$(lr_guard Write "$lrw/runs/x" "$h")" = none ] || lr_red "control: another folder gets no decision (lane-record/NR-003)"
}
lr_guarded
mut_run hooks/lane-guard.sh "NR-003 the runs folder not protected" lr_mut lane-guard.sh 's/^  for base in "\$base\/runs" .*; do$/  for base in; do/' lr_guarded
mut_run hooks/lane-guard.sh "NR-003 an XDG_CACHE_HOME forgotten" lr_mut lane-guard.sh 's/^  for base in "\$base\/runs" .*; do$/  for base in "$base\/runs"; do/' lr_guarded
mut_run hooks/lane-guard.sh "NR-003 a linked cache folder forgotten" lr_mut lane-guard.sh 's/^    phys="\$(real_path "\$base")"$/    phys=""/' lr_guarded
[ "$x_fail" -eq 0 ] && ok "Edit, Write and NotebookEdit are denied in the runs folder: directly, through a link, under an XDG_CACHE_HOME, and through a linked cache folder before runs exists (lane-record/NR-003)"

# --- NR-005: links and paths ------------------------------------------------------------------------------------------------------------------------
# lane-record/NR-005
head_ "lane record security: no record through a link, no name that leads out of the runs folder (lane-record NR-005)"
x_fail=0
lr_linked() { # the record replaced by a link: neither the hook nor --finish writes through it, and no read opens it
  local f; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; echo '{"type":"system","subtype":"init","model":"victim"}' > "$lrt/victim"; rm -f "$f"; ln -s "$lrt/victim" "$f"
  lr_bash 'git status'; ! lr_rf HEF-1 --run "$(sed -n 's/^record: //p' "$lrt/out")" >"$lrt/rf" || lr_red "run-follow opens no link (lane-record/NR-005) — $(head -c 200 "$lrt/rf")"
  lr_fin HEF-1; lr_e HEF-1 '.owner == null and .runs[-1].note == "in-lane"' "--finish goes on (lane-record/FR-016)"
  lr_is "the file behind the link is as it was (lane-record/NR-005)" '{"type":"system","subtype":"init","model":"victim"}' "$(cat "$lrt/victim")"
}
lr_linked_folder() { # the ledger's runs folder is a link: nothing is made, changed or read behind it
  local t=implement.20260101T000000Z.lane1 m; lr_fresh; rm -rf "${lrt:?}/behind"; mkdir -p "$lrt/behind" "${lrr%/*}"; chmod 755 "$lrt/behind"; ln -s "$lrt/behind" "$lrr"
  lr_prep HEF-1; lr_none "a linked runs folder" "the record could not be written"
  m="$(find "$lrt/behind" -perm 755)"; { [ "$m" = "$lrt/behind" ] && [ -z "$(ls "$lrt/behind")" ]; } || lr_red "nothing is written nor changed behind the link (lane-record/NR-005) — $(ls -la "$lrt/behind")"
  lr_lib lr_step run "run: ls" > "$lrt/behind/HEF-1.$t.events.jsonl"; lr_set HEF-1 ".runs = [{role: \"implement\", exit: 0, usd: 1, tag: \"$t\"}]"
  ! lr_rf HEF-1 --run "$t" >"$lrt/rf" || lr_red "run-follow reads nothing behind it (lane-record/NR-005) — $(head -c 200 "$lrt/rf")"
  lr_j "nor does runs (lane-record/NR-005)" '.[0].runs[0] | .record == "gone" and .events == null' "$(lr_lg runs HEF-1 --json)"; rm -f "$lrr"
}
lr_escape() { # a pass file whose names lead elsewhere
  local p v="$lrr/../out.events.jsonl" t; lr_fresh; lr_prep HEF-1; p="$lrs/$LR_A.HEF-1.pass.json"; cp "$p" "$lrt/p0"; t="$(jq -r .file "$p")"; mkdir -p "$lrt/else/1"; : > "$lrt/else/1/$t"; : > "$v"
  for f in '.file = "../out.events.jsonl"' ".dir = \"$lrt/else/1\"" ".dir = \"$lrr/../../../../else/1\"" '.file = "x/../" + .file' '.dir += "/."'; do
    jq "$f" "$lrt/p0" > "$p"; lr_bash 'git status'; [ -z "$(cat "$v" "$lrt/else/1/$t")" ] || lr_red "no name in a session's file leads outside the runs folder (lane-record/NR-005) — $f"
  done
  lr_is "and the pass's own record has no step from it (lane-record/NR-005)" "started|started (lr-build)" "$(lr_said "$lrr/$t")"; rm -f "$v"
}
lr_linked; lr_linked_folder; lr_escape
mut_run hooks/lane-record-lib.sh "NR-005 a linked runs folder opened" lr_mut lane-record-lib.sh 's/^  \[ ! -L "\$LR_RD" \] && {/  {/' lr_linked_folder
mut_run hooks/run-follow.sh "NR-005 a record read in a linked folder" lr_mut run-follow.sh '/^  \[ ! -L "\$RD" \] || return 1$/d' lr_linked_folder
mut_run hooks/ledger-reads-live.sh "NR-005 a record in a linked folder listed" lr_mut ledger-reads-live.sh 's/^    \[ -L "\$1" \] || \[ ! -f/    [ ! -f/' lr_linked_folder
mut_run hooks/lane-record-lib.sh "NR-005 a record written through a link" lr_mut lane-record-lib.sh 's/ && \[ -f "\$1" \] && \[ ! -L "\$1" \]$/ \&\& [ -f "$1" ]/' lr_linked
mut_run hooks/lane-record-lib.sh "NR-005 a name taken as it is" lr_mut lane-record-lib.sh 's/^  lr_record_ok "\$f" && printf/  [ -f "$f" ] \&\& printf/' lr_escape
[ "$x_fail" -eq 0 ] && ok "a record that is a link is neither written nor read, and a pass file that names a path outside the runs folder writes nothing (lane-record/NR-005)"
rm -rf -- "${lrt:?}" "${lrs:?}"/lr-session-*
