# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# single-lane-driver (HEF-59) smoke checks, part 20a — the ledger half: `ledger.sh reap` (FR-003), `next --skip` and its
# exit 3 for "nothing" (FR-004a), the plan/verify attempt counts in `claim` (FR-008) and their resets at every site that
# resets `.attempts` (FR-009), and the `tests` verdict gate (FR-015). Each guard has its mutant.
#
# SOURCED by tests/smoke.sh after part 19s, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-driver-ledger.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-lane-driver-ledger.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Single-lane driver, ledger half: reap, next --skip and exit 3, plan/verify attempts and their resets (single-lane-driver FR-003, FR-004a, FR-008, FR-009, FR-015)"

# --- the fixture: repos (in-repo, a reap one, an empty one, an external board + its code repo), FakeGh, runners, mutants -
ld_t="$(cd "$(mktemp -d)" && pwd -P)"; ld_w="$ld_t/w"; ld_url="https://github.com/acme/app/pull/5"
ld_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
ld_repo() { # ld_repo <path> <project-status JSON> → a git repo with one commit and that config
  git init -q -b main "$1" && ld_g "$1" commit -q --allow-empty -m init && mkdir -p "$1/.claude" && printf '%s\n' "$2" > "$1/.claude/project-status.json"
}
ld_repo "$ld_w" '{"name":"app","orchestrate":{}}'; ld_repo "$ld_t/r" '{"name":"app"}'; ld_repo "$ld_t/e" '{"name":"app"}'
ld_repo "$ld_t/kb" '{"source":"tasks-repo","root":"tasks","repos":{"app":"../app"}}'; mkdir -p "$ld_t/kb/tasks"
ld_repo "$ld_t/app" '{"board":"../kb"}'
ld_g "$ld_w" branch ld-merged   # reopen's merge evidence: the entry's branch is in main
git init -q --bare -b main "$ld_t/origin.git" && git -C "$ld_w" remote add origin "$ld_t/origin.git" && git -C "$ld_w" push -q origin main 2>/dev/null   # pr-watch.sh needs a remote
mkdir -p "$ld_t/bin" "$ld_t/spec"; printf '# Tasks\n- [ ] T001 x\n' > "$ld_t/spec/tasks.md"; printf 'WHY\n' > "$ld_t/txt.md"
# FakeGh: `pr view` answers from $ld_t/pr.json (through -q/--jq when given); `pr checks` an empty list
cat > "$ld_t/bin/gh" <<EOF
#!/bin/bash
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "pr checks") echo '[]' ;;
  "pr view") q=""; while [ \$# -gt 0 ]; do case "\$1" in -q|--jq) q="\$2"; shift ;; esac; shift; done
             if [ -n "\$q" ]; then jq -r "\$q" "$ld_t/pr.json"; else cat "$ld_t/pr.json"; fi ;;
  *) echo "FakeGh: unexpected gh \$*" >&2; exit 1 ;;
esac
EOF
chmod +x "$ld_t/bin/gh"; LD_GH="$ld_t/bin/gh"
ld_ld="$(sld "$ld_w")"; ld_rd="$(sld "$ld_t/r")"; ld_kd="$(sld "$ld_t/kb")"; mkdir -p "$ld_ld" "$ld_rd" "$ld_kd"
ld_run() { local d="$1"; shift; (cd "$d" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER HEFESTO_GH_BIN="$LD_GH" bash "${LD_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # a person / the driver
ld_ln() { local d="$1"; shift; (cd "$d" && launcher env -u HEFESTO_WORKER HEFESTO_GH_BIN="$LD_GH" bash "${LD_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # the launcher
ld_wk() { local d="$1"; shift; (cd "$d" && launcher env HEFESTO_WORKER=1 HEFESTO_GH_BIN="$LD_GH" bash "${LD_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # inside a worker
ld_put() { # ld_put <ledger dir> <id> [jq filter] → a fresh queued entry, attempts 0, unowned
  jq -n --arg id "$2" '{id: $id, item_kind: "feature", phase: "queued", owner: null, blocked_on: null, attempts: 0, runs: [], verdicts: [],
    created: "2026-11-01T00:00:00Z", updated: "2026-11-01T00:00:00Z"}' | jq "${3:-.}" > "$1/$2.json"
}
ld_set() { jq "$3" "$1/$2.json" > "$ld_t/e.tmp" && mv "$ld_t/e.tmp" "$1/$2.json"; }   # ld_set <dir> <id> <jq filter>
ld_j() { jq -e "$3" "$1/$2.json" >/dev/null 2>&1; }   # ld_j <dir> <id> <jq test>
ld_ago() { # ld_ago <seconds> → touch -t's stamp for that long ago (GNU date -d @, BSD date -r)
  local s=$(( $(date +%s) - $1 )); date -d "@$s" +%Y%m%d%H%M.%S 2>/dev/null || date -r "$s" +%Y%m%d%H%M.%S
}
ld_own() { # ld_own <dir> <id> [interactive] → owned by a launched implement claim started now (or a lane's, started long ago)
  if [ "${3:-}" = interactive ]; then ld_set "$1" "$2" '.owner = {session_name: "lane-\(.id)", role: "plan", mode: "interactive", started: "2026-01-01T00:00:00Z"}'
  else ld_set "$1" "$2" '.owner = {session_name: "impl-\(.id)", role: "implement", started: (now | todate), pid: 4242}'; fi
}
ld_mkmut() { rm -rf "$ld_t/mut"; mkdir -p "$ld_t/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$ld_t/mut/$(basename "$f")"; done; LD_LG="$ld_t/mut/ledger.sh"; }
ld_mut_add() { # ld_mut_add <hook file> <sed script>: one more file of the scratch copy mutated (0), or bad + 1
  rm -f "$ld_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$ld_t/mut/$1"; chmod +x "$ld_t/mut/$1"
  cmp -s "$REPO/hooks/$1" "$ld_t/mut/$1" && { bad "single-lane-driver mutation did not apply to $1: $2"; return 1; }; return 0
}
ld_mut() { ld_mkmut; ld_mut_add "$@"; }   # ld_mut <hook file> <sed script> → LD_LG runs the mutant
ld_unmut() { unset LD_LG; }
ld_survived() { bad "mutation survived: $1 (single-lane-driver/FR-003 single-lane-driver/FR-004a single-lane-driver/FR-008 single-lane-driver/FR-009 single-lane-driver/FR-015)"; }
mut_helper ld_survived   # suite-tiers: judges a mutant; called only inside registered blocks

# --- FR-003: ledger.sh reap — a 6-minute lease reaped, a 1-minute lease and a lane's claim not; worker refused ------------
x_fail=0
ld_reap_fx() { # three owned entries in the reap ledger: LD-R1 (lease 6 min old), LD-R2 (lease 1 min old), LD-R3 (interactive)
  rm -f "${ld_rd:?}"/*; local i; for i in LD-R1 LD-R2 LD-R3; do ld_put "$ld_rd" "$i" '.phase = "implement"'; done
  ld_own "$ld_rd" LD-R1; ld_own "$ld_rd" LD-R2; ld_own "$ld_rd" LD-R3 interactive
  : > "$ld_rd/LD-R1.lease"; touch -t "$(ld_ago 360)" "$ld_rd/LD-R1.lease"; : > "$ld_rd/LD-R2.lease"; touch -t "$(ld_ago 60)" "$ld_rd/LD-R2.lease"
}
ld_reap_fx; ld_o="$(ld_run "$ld_t/r" reap 2>"$ld_t/err")"; ld_rc=$?
{ [ "$ld_rc" -eq 0 ] && [ "$ld_o" = "reaped LD-R1" ] && ld_j "$ld_rd" LD-R1 '.owner == null and .runs[-1].kind == "reaped"' && [ ! -e "$ld_rd/LD-R1.lease" ] \
  && ld_j "$ld_rd" LD-R2 '.owner.session_name == "impl-LD-R2"' && ld_j "$ld_rd" LD-R3 '.owner.mode == "interactive"' && grep -qF 'released LD-R1' "$ld_t/err"; } \
  || { bad "reap: 'reaped LD-R1' only (6-minute lease), exit 0, recorded reaped, its lease gone; the 1-minute lease and the interactive claim kept (single-lane-driver/FR-003) — rc $ld_rc, got: $ld_o / $(head -c 300 "$ld_t/err")"; x_fail=1; }
ld_o="$(ld_run "$ld_t/r" reap 2>&1)"; ld_rc=$?
{ [ "$ld_rc" -eq 0 ] && [ -z "$ld_o" ]; } || { bad "reap with nothing to reap: exit 0, no output (single-lane-driver/FR-003) — rc $ld_rc, got: $ld_o"; x_fail=1; }
ld_reap_fx; ld_o="$(ld_wk "$ld_t/r" reap 2>&1)" && { bad "reap inside a worker must be refused (single-lane-driver/FR-003)"; x_fail=1; }
{ grep -qF 'ledger reap: never from inside a launched worker' <<<"$ld_o" && ld_j "$ld_rd" LD-R1 '.owner != null'; } \
  || { bad "reap inside a worker: refused naming the worker, nothing released (single-lane-driver/FR-003) — got: $(head -c 300 <<<"$ld_o")"; x_fail=1; }
ld_o="$(ld_run "$ld_t/r" reap LD-R1 2>&1)" && { bad "reap takes no arguments (single-lane-driver/FR-003)"; x_fail=1; }
grep -qF "ledger reap: takes no arguments (got 'LD-R1')" <<<"$ld_o" || { bad "reap with an argument names it (single-lane-driver/FR-003) — got: $(head -c 200 <<<"$ld_o")"; x_fail=1; }
# SC-015: a failed release write → exit 1 naming the id, the others still released (fault injected in write_entry)
ld_fail_w='s/^  local f="\$DIR\/\$1.json" t$/&; [ "$1" != LD-R1 ] || die "ledger: cannot write $f (fault injected)"/'
ld_reap_fx; touch -t "$(ld_ago 360)" "$ld_rd/LD-R2.lease"
if ld_mut ledger.sh "$ld_fail_w"; then
  ld_o="$(ld_run "$ld_t/r" reap 2>"$ld_t/err")"; ld_rc=$?
  { [ "$ld_rc" -eq 1 ] && [ "$ld_o" = "reaped LD-R2" ] && grep -qF 'ledger reap: could not release LD-R1 — the entry write failed' "$ld_t/err" \
    && ld_j "$ld_rd" LD-R1 '.owner != null' && [ -e "$ld_rd/LD-R1.lease" ] && ld_j "$ld_rd" LD-R2 '.owner == null'; } \
    || { bad "reap whose release write fails: exit 1 naming LD-R1, LD-R1 still owned with its lease, LD-R2 released and printed (single-lane-driver/FR-003 SC-015) — rc $ld_rc, got: $ld_o / $(head -c 300 "$ld_t/err")"; x_fail=1; }
else x_fail=1; fi; ld_unmut
# suite-tiers: the mutant re-applies the fault injection itself, so it runs whether or not the behaviour check above did
if mut_begin hooks/ledger-lanes.sh "reap: the failed-write check dropped"; then
  ld_reap_fx; touch -t "$(ld_ago 360)" "$ld_rd/LD-R2.lease"
  ld_mut ledger.sh "$ld_fail_w" && ld_mut_add ledger-lanes.sh '/ledger reap: could not release/s/|| die/|| true/' \
    && { ld_run "$ld_t/r" reap >/dev/null 2>&1 || ld_survived "the failed-write check dropped, yet reap exited non-zero"; }
  ld_unmut; mut_end; fi
if mut_begin hooks/ledger-lanes.sh "reap: the worker refusal dropped"; then
  ld_reap_fx; ld_mut ledger-lanes.sh '/ledger reap: never from inside a launched worker/s/|| die/|| true/' \
    && { ld_wk "$ld_t/r" reap >/dev/null 2>&1 || ld_survived "reap's worker refusal dropped, yet a worker's reap was refused"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger-lanes.sh "reap: the reaped list never printed"; then
  ld_reap_fx; ld_mut ledger-lanes.sh 's/^  for i in \$REAPED_IDS; do echo "reaped \$i"; done$/  :/' \
    && { [ "$(ld_run "$ld_t/r" reap 2>/dev/null)" = "reaped LD-R1" ] && ld_survived "the reaped list never printed, yet reap printed it"; }; ld_unmut
  mut_end; fi
# code review B2: a 6-minute lease whose launcher is alive (a host suspend: the heartbeat renews it on its next tick) is
# not reaped; once that launcher is gone, it is. FakeLauncher: a script named session-launch.sh that only sleeps.
printf 'sleep 30\n' > "$ld_t/session-launch.sh"
ld_live() { ld_reap_fx; bash "$ld_t/session-launch.sh" implement "${1:-LD-R1}" & ld_lp=$!; ld_set "$ld_rd" LD-R1 ".owner.pid = $ld_lp"; }   # [launched id] → ld_lp
ld_live; ld_o="$(ld_run "$ld_t/r" reap 2>"$ld_t/err")"; ld_rc=$?
{ [ "$ld_rc" -eq 0 ] && [ -z "$ld_o" ] && ld_j "$ld_rd" LD-R1 ".owner.pid == $ld_lp and .runs == []" && [ -e "$ld_rd/LD-R1.lease" ]; } \
  || { bad "reap: a 6-minute lease whose owner.pid is a live session-launch.sh is kept — owned, no reaped run, its lease kept (single-lane-driver/FR-003) — rc $ld_rc, got: $ld_o / $(head -c 300 "$ld_t/err")"; x_fail=1; }
kill "$ld_lp" 2>/dev/null; wait "$ld_lp" 2>/dev/null
[ "$(ld_run "$ld_t/r" reap 2>/dev/null)" = "reaped LD-R1" ] && ld_j "$ld_rd" LD-R1 '.owner == null and .runs[-1].kind == "reaped"' \
  || { bad "reap: once the launcher is gone, the same 6-minute lease is reaped (single-lane-driver/FR-003)"; x_fail=1; }
if mut_begin hooks/ledger-lanes.sh "reap: the live-launcher skip dropped"; then
  ld_live; ld_mut ledger-lanes.sh '/^    launcher_alive "\$f" && continue/d' \
    && { [ "$(ld_run "$ld_t/r" reap 2>/dev/null)" = "reaped LD-R1" ] || ld_survived "the live-launcher skip dropped, yet the live run's claim was kept"; }; ld_unmut
  kill "$ld_lp" 2>/dev/null; wait "$ld_lp" 2>/dev/null
  mut_end; fi
# review round 2 S2: a live launcher of ANOTHER item (session-launch.sh implement LD-R12 — a reused pid) keeps nothing
ld_live LD-R12; [ "$(ld_run "$ld_t/r" reap 2>/dev/null)" = "reaped LD-R1" ] && ld_j "$ld_rd" LD-R1 '.owner == null' \
  || { bad "reap: a stale lease whose owner.pid is a live session-launch.sh for a DIFFERENT id (implement LD-R12) is reaped (single-lane-driver/FR-003)"; x_fail=1; }
kill "$ld_lp" 2>/dev/null; wait "$ld_lp" 2>/dev/null
if mut_begin hooks/ledger-lanes.sh "reap: launcher_alive matching any session-launch.sh"; then
  ld_live LD-R12; ld_mut ledger-lanes.sh 's/^  case " \$c " in \*"\/session-launch.sh \$r \$id "\*|\*" session-launch.sh \$r \$id "\*)/  case "$c" in *session-launch.sh*)/' \
    && { [ "$(ld_run "$ld_t/r" reap 2>/dev/null)" = "reaped LD-R1" ] && ld_survived "launcher_alive matching any session-launch.sh, yet another item's launcher did not keep the claim"; }; ld_unmut
  kill "$ld_lp" 2>/dev/null; wait "$ld_lp" 2>/dev/null
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "ledger.sh reap prints 'reaped <id>' for a 6-minute lease only (a 1-minute lease and a lane's claim kept), exit 0 with nothing to reap, refused inside a worker and with an argument, exit 1 naming the entry when its release write fails (the rest released); a stale lease whose launcher is alive kept, then reaped once it is gone, and reaped when the live launcher is another item's (single-lane-driver/FR-003)"

# --- FR-004a: next --skip, exit 3 on every "nothing" path, 1 on an error, 2 on a bad --skip id ------------------------------
head_ "Single-lane driver: ledger.sh next --skip never returns a listed id; nothing → exit 3, an error → 1 (single-lane-driver FR-004a)"
x_fail=0
ld_rc() { "$@" >"$ld_t/out" 2>"$ld_t/err"; echo $?; }   # ld_rc <command…> → its exit code; stdout/stderr kept in files
ld_next_ok() { # ld_next_ok <label> <expected rc> <expected stdout> <runner> <dir> <next args…>
  local l="$1" rc="$2" out="$3" r; shift 3; r="$(ld_rc "$@")"
  { [ "$r" = "$rc" ] && [ "$(cat "$ld_t/out")" = "$out" ]; } || { bad "next $l: exit $rc with '$out' (single-lane-driver/FR-004a) — got exit $r, '$(cat "$ld_t/out")' / $(head -c 200 "$ld_t/err")"; x_fail=1; }
}
ld_next_ok "on an empty ledger" 3 "" ld_run "$ld_t/e" next
for ld_i in LD-N1 LD-N2 LD-N12; do ld_put "$ld_ld" "$ld_i"; done
ld_put "$ld_ld" LD-N0 '.blocked_on = {kind: "stall", since: "2026-11-01T00:00:00Z", question_path: null}'
ld_next_ok "with no --skip" 0 LD-N1 ld_run "$ld_w" next --stage build
ld_next_ok "--skip LD-N1" 0 LD-N2 ld_run "$ld_w" next --stage build --skip LD-N1
ld_next_ok "--skip LD-N1,LD-N2" 0 LD-N12 ld_run "$ld_w" next --skip LD-N1,LD-N2
ld_next_ok "--skip ''" 0 LD-N1 ld_run "$ld_w" next --skip ""
ld_next_ok "--skip LD-N (no prefix match)" 0 LD-N1 ld_run "$ld_w" next --skip LD-N
ld_next_ok "with every candidate skipped (nothing dispatchable)" 3 "" ld_run "$ld_w" next --stage build --skip LD-N1,LD-N2,LD-N12
ld_next_ok "--stage plan --skip LD-N1" 0 LD-N2 ld_run "$ld_w" next --stage plan --skip LD-N1
ld_next_ok "--skip 'x;y' (a bad id)" 2 "" ld_run "$ld_w" next --skip 'LD-N1,x;y'
grep -qF "ledger next: --skip takes <id>[,<id>…], each [A-Za-z][A-Za-z0-9_-]* (got 'x;y' in 'LD-N1,x;y')" "$ld_t/err" || { bad "a bad --skip id is named with the expected shape (single-lane-driver/FR-004a) — got: $(head -c 200 "$ld_t/err")"; x_fail=1; }
# review round 2 S3: a newline (or another control character) in --skip is refused whole — the ids after it were unread
for ld_v in $'LD-N1\nLD-N2' $'LD-N1\nx;y' $'LD-N1\tLD-N2'; do
  ld_next_ok "--skip with a control character ($(printf '%q' "$ld_v"))" 2 "" ld_run "$ld_w" next --stage build --skip "$ld_v"
  grep -qF 'ledger next: --skip takes one line, <id>[,<id>…] with no newline or other control character' "$ld_t/err" \
    || { bad "a --skip value with a control character is refused naming the shape (single-lane-driver/FR-004a) — got: $(head -c 200 "$ld_t/err")"; x_fail=1; }
done
if mut_begin hooks/ledger.sh "next: the control-character refusal dropped"; then
  ld_mut ledger.sh 's/^  \[\[ "\$1" != \*\[\[:cntrl:\]\]\* \]\] || {.*}; IFS=, read/  IFS=, read/' \
    && { [ "$(ld_rc ld_run "$ld_w" next --stage build --skip $'LD-N1\nLD-N2')" = 2 ] && ld_survived "the control-character refusal dropped, yet the newline --skip exited 2"; }; ld_unmut
  mut_end; fi
printf '{' > "$ld_ld/LD-NX.json"; ld_next_ok "with an invalid entry" 1 "" ld_run "$ld_w" next; rm -f "$ld_ld/LD-NX.json"
# the external board: no candidate, every candidate's repo busy (3); an entry that records no repo (1)
ld_put "$ld_kd" LD-X1 '.repo = "app" | .blocked_on = {kind: "stall", since: "2026-11-01T00:00:00Z", question_path: null}'
ld_next_ok "on an external board with no candidate" 3 "" ld_run "$ld_t/app" next
ld_put "$ld_kd" LD-X2 '.repo = "app"'; ld_put "$ld_kd" LD-X3 '.repo = "app" | .phase = "implement"'; ld_own "$ld_kd" LD-X3
ld_next_ok "on an external board with every repo busy" 3 "" ld_run "$ld_t/app" next
grep -qF "every candidate's repo is busy" "$ld_t/err" || { bad "the busy path still says why on stderr (single-lane-driver/FR-004a) — got: $(head -c 200 "$ld_t/err")"; x_fail=1; }
ld_set "$ld_kd" LD-X3 '.owner = null'; ld_next_ok "external --skip LD-X2" 0 LD-X3 ld_run "$ld_t/app" next --skip LD-X2
ld_put "$ld_kd" LD-X4; ld_next_ok "on an external board with an entry that records no repo" 1 "" ld_run "$ld_t/app" next; rm -f "$ld_kd/LD-X4.json"
# mutations: 3 mapped as 1 (empty ledger, nothing dispatchable, external busy); --skip ignored
if mut_begin hooks/ledger.sh "next: exit 3 mapped as 1 on an empty ledger"; then
  ld_mut ledger.sh 's/>&2; exit 3/>\&2; exit 1/g' \
    && { [ "$(ld_rc ld_run "$ld_t/e" next)" = 3 ] && ld_survived "next's 3 mapped as 1, yet the empty ledger exited 3"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger.sh "next: exit 3 mapped as 1 with nothing dispatchable"; then
  ld_mut ledger.sh 's/>&2; exit 3/>\&2; exit 1/g' \
    && { [ "$(ld_rc ld_run "$ld_w" next --skip LD-N1,LD-N2,LD-N12)" = 3 ] && ld_survived "next's 3 mapped as 1, yet nothing dispatchable exited 3"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger.sh "next: exit 3 mapped as 1 with every repo busy"; then
  ld_mut ledger.sh 's/>&2; exit 3/>\&2; exit 1/g' \
    && { ld_own "$ld_kd" LD-X3; [ "$(ld_rc ld_run "$ld_t/app" next)" = 3 ] && ld_survived "next's 3 mapped as 1, yet every repo busy exited 3"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger.sh "next: --skip ignored"; then
  ld_mut ledger.sh '/SKIPJ: ids checked/d' && { [ "$(ld_run "$ld_w" next --skip LD-N1 2>/dev/null)" = LD-N2 ] && ld_survived "--skip ignored, yet LD-N1 was skipped"; }; ld_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "next --skip never returns a listed id (exact ids, '' skips nothing, every candidate skipped → 3), a bad id → 2 naming it, a newline or tab in the value → 2 naming the one-line shape; exit 3 on an empty ledger, nothing dispatchable, an external board with no candidate or every repo busy; 1 on an invalid entry and an entry with no repo (single-lane-driver/FR-004a)"

# --- FR-008: plan and verify claims count in .role_attempts; the 4th is a stall, never over a person's block ---------------
head_ "Single-lane driver: the 4th plan claim and the 4th verify claim record a stall; implement keeps its own count (single-lane-driver FR-008)"
x_fail=0
ld_claims() { # ld_claims <id> <role> [claim args…] → three claims (each counted, the owner cleared after), the 4th's output/rc
  local i id="$1" r="$2"; shift 2
  for i in 1 2 3; do
    ld_ln "$ld_w" claim "$id" --session "s-$i" --role "$r" "$@" >/dev/null 2>&1 && ld_j "$ld_ld" "$id" ".owner != null and .role_attempts.$r == $i" \
      || { bad "$r claim $i on $id must pass and count .role_attempts.$r = $i (single-lane-driver/FR-008) — got: $(jq -c '{owner, role_attempts, blocked_on}' "$ld_ld/$id.json")"; x_fail=1; }
    ld_set "$ld_ld" "$id" '.owner = null'
  done
  ld_o="$(ld_ln "$ld_w" claim "$id" --session s-4 --role "$r" "$@" 2>&1)"; ld_rc=$?
}
ld_stalled() { # ld_stalled <id> <role>: the 4th claim refused, blocked stall with no reason, unowned, the count kept at 3
  { [ "$ld_rc" -ne 0 ] && grep -qF "ledger claim $1: $2 attempt 4 exceeds 3 — blocked_on: stall" <<<"$ld_o" \
    && ld_j "$ld_ld" "$1" ".blocked_on.kind == \"stall\" and (.blocked_on | has(\"reason\") | not) and .owner == null and .role_attempts.$2 == 3"; } \
    || { bad "the 4th $2 claim on $1 must exit non-zero and record blocked_on stall with no reason (single-lane-driver/FR-008) — rc $ld_rc, got: $(head -c 300 <<<"$ld_o") / $(jq -c '{owner, blocked_on, role_attempts}' "$ld_ld/$1.json")"; x_fail=1; }
}
ld_put "$ld_ld" LD-A1 '.phase = "intake"'; ld_claims LD-A1 plan --pid "$$"; ld_stalled LD-A1 plan
ld_put "$ld_ld" LD-A2 '.phase = "verify"'; ld_claims LD-A2 verify --mode interactive; ld_stalled LD-A2 verify   # a lane's claim counts too
ld_put "$ld_ld" LD-A3 '.phase = "verify" | .role_attempts = {verify: 3} | .blocked_on = {kind: "human:merge", since: "2026-11-01T00:00:00Z", question_path: null}'
ld_o="$(ld_ln "$ld_w" claim LD-A3 --session s-4 --role verify --pid "$$" 2>&1)" && { bad "the 4th verify claim over human:merge must still be refused (single-lane-driver/FR-008)"; x_fail=1; }
{ grep -qF "ledger claim LD-A3: verify attempt 4 exceeds 3 — it stays blocked on human:merge (a person's block is never overwritten by a stall)" <<<"$ld_o" \
  && ld_j "$ld_ld" LD-A3 '.blocked_on.kind == "human:merge" and .owner == null'; } \
  || { bad "a human:* block is kept over the stall, with the 'never overwritten' message (single-lane-driver/FR-008) — got: $(head -c 300 <<<"$ld_o") / $(jq -c .blocked_on "$ld_ld/LD-A3.json")"; x_fail=1; }
# review round 3 S1 (SC-009): a verdict block (the verify-rounds cap a person decides) is never replaced by the stall
ld_verdict4() { ld_put "$ld_ld" "$1" '.phase = "verify" | .role_attempts = {verify: 3} | .blocked_on = {kind: "verdict", since: "2026-11-01T00:00:00Z", question_path: null}'
  ld_o="$(ld_ln "$ld_w" claim "$1" --session s-4 --role verify --pid "$$" 2>&1)"; ld_rc=$?; }
ld_verdict4 LD-A6
{ [ "$ld_rc" -ne 0 ] && grep -qF "ledger claim LD-A6: verify attempt 4 exceeds 3 — it stays blocked on verdict (an existing block is never overwritten by a stall)" <<<"$ld_o" \
  && ld_j "$ld_ld" LD-A6 '.blocked_on.kind == "verdict" and .owner == null'; } \
  || { bad "the 4th verify claim over a verdict block exits non-zero, the block stays verdict, the message names it (single-lane-driver/FR-008) — rc $ld_rc, got: $(head -c 300 <<<"$ld_o") / $(jq -c .blocked_on "$ld_ld/LD-A6.json")"; x_fail=1; }
if mut_begin hooks/ledger.sh "claim: the stall over any non-human block restored"; then
  ld_mut ledger.sh "s/      jq 'if .blocked_on != null then . else .blocked_on = {kind: \"stall\"/      jq 'if ((.blocked_on.kind \/\/ \"\") | startswith(\"human:\")) then . else .blocked_on = {kind: \"stall\"/" \
    && { ld_verdict4 LD-A7; ld_j "$ld_ld" LD-A7 '.blocked_on.kind == "verdict"' && ld_survived "the stall over any non-human block restored, yet the verdict block was kept"; }; ld_unmut
  mut_end; fi
ld_put "$ld_ld" LD-A4 '.phase = "implement"'
ld_ln "$ld_w" claim LD-A4 --session s-1 --role implement --pid "$$" >/dev/null 2>&1 && ld_j "$ld_ld" LD-A4 '.attempts == 1 and (has("role_attempts") | not)' \
  || { bad "an implement claim counts .attempts and never touches .role_attempts (single-lane-driver/FR-008) — got: $(jq -c '{attempts, role_attempts}' "$ld_ld/LD-A4.json")"; x_fail=1; }
ld_set "$ld_ld" LD-A4 '.owner = null'
if mut_begin hooks/ledger.sh "claim: no role count"; then
  ld_put "$ld_ld" LD-A5 '.phase = "intake" | .role_attempts = {plan: 3}'
  ld_mut ledger.sh 's/^    RA=0; case "\$ROLE" in plan|verify) RA=.*$/    RA=0/' \
    && { ld_ln "$ld_w" claim LD-A5 --session s-4 --role plan --pid "$$" >/dev/null 2>&1 || ld_survived "no role count, yet the 4th plan claim was refused"; }; ld_unmut
  ld_set "$ld_ld" LD-A5 '.owner = null'
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "claim counts plan and verify claims in .role_attempts (a lane's interactive claim too); the 4th of either exits non-zero recording blocked_on stall with no reason, a human:merge block is kept with the 'never overwritten' message, and so is a verdict block (SC-009); implement claims never touch .role_attempts (single-lane-driver/FR-008)"

# --- FR-009: every .attempts reset clears .role_attempts — one fixture per site, plus the static line check ----------------
head_ "Single-lane driver: unblock, intake clear, answer, revise, the plan approval, rework, forward and reopen each clear .role_attempts (single-lane-driver FR-009)"
x_fail=0
ld_ra='.attempts = 2 | .role_attempts = {plan: 2, verify: 3}'
ld_blk() { printf '.blocked_on = {kind: "%s", since: "2026-11-01T00:00:00Z", question_path: null}' "$1"; }
ld_pr='.pr = {url: "https://github.com/acme/app/pull/5", number: 5} | .prs = [{url: "https://github.com/acme/app/pull/5", number: 5}]'
ld_reset() { # ld_reset <label> <id>: the site reset .attempts and cleared .role_attempts (ld_o: the command's output)
  ld_j "$ld_ld" "$2" '.role_attempts == {} and .attempts == 0' \
    || { bad "$1 must clear .role_attempts with .attempts (single-lane-driver/FR-009) — got: $(head -c 200 <<<"$ld_o") / $(jq -c '{attempts, role_attempts, blocked_on, phase}' "$ld_ld/$2.json" | head -c 300)"; x_fail=1; }
}
ld_put "$ld_ld" LD-S1 "$ld_ra | .phase = \"implement\" | $(ld_blk stall)"; ld_o="$(ld_run "$ld_w" unblock LD-S1 2>&1)"; ld_reset "unblock (a person's Retry on a stall)" LD-S1
ld_put "$ld_ld" LD-S2 "$ld_ra | $(ld_blk human:intake)"; ld_o="$(ld_run "$ld_w" unblock LD-S2 --reviewed-by-human --by Ana 2>&1)"; ld_reset "the intake clear" LD-S2
ld_put "$ld_ld" LD-S3 "$ld_ra | .phase = \"intake\" | $(ld_blk human:clarify)"; ld_o="$(ld_run "$ld_w" answer LD-S3 --reviewed-by-human --by Ana --file "$ld_t/txt.md" 2>&1)"; ld_reset "answer" LD-S3
ld_put "$ld_ld" LD-S4 "$ld_ra | .phase = \"plan-review\" | $(ld_blk human:plan-approval)"; ld_o="$(ld_run "$ld_w" revise LD-S4 --reviewed-by-human --by Ana --notes-file "$ld_t/txt.md" 2>&1)"; ld_reset "revise" LD-S4
ld_put "$ld_ld" LD-S5 "$ld_ra | .phase = \"plan-review\" | .spec_dir = \"$ld_t/spec\" | $(ld_blk human:plan-approval)"; ld_o="$(ld_run "$ld_w" unblock LD-S5 --reviewed-by-human --by Ana 2>&1)"; ld_reset "the person's plan approval" LD-S5
ld_put "$ld_ld" LD-S6 "$ld_ra | $ld_pr | .phase = \"verify\" | .route = \"full\" | .branch = \"b-LD-S6\" | .verdicts = [{gate: \"review\", verdict: \"FAIL\", by: \"verify-LD-S6\", at: \"2026-11-10T00:00:01Z\", evidence: \"EV\"}]"
ld_o="$(ld_ln "$ld_w" rework LD-S6 2>&1)"; ld_reset "rework" LD-S6
git -C "$ld_w" worktree add -q "$ld_w/.claude/worktrees/LD-S7" -b feat-s7 main >/dev/null 2>&1 && ld_g "$ld_w/.claude/worktrees/LD-S7" commit -q --allow-empty -m s7 >/dev/null 2>&1
jq -n --arg o "$(git -C "$ld_w/.claude/worktrees/LD-S7" rev-parse HEAD)" --arg u "$ld_url" '{number: 5, url: $u, state: "OPEN", isDraft: false, mergeable: "MERGEABLE",
  mergeStateStatus: "BEHIND", reviewDecision: "", headRefName: "feat-s7", baseRefName: "main", headRefOid: $o}' > "$ld_t/pr.json"
ld_put "$ld_ld" LD-S7 "$ld_ra | $ld_pr | .phase = \"pr\" | .route = \"full\" | $(ld_blk human:merge)"; ld_o="$(ld_run "$ld_w" forward LD-S7 --verdict behind 2>&1)"; ld_reset "forward" LD-S7
ld_put "$ld_ld" LD-S8 "$ld_ra | $ld_pr | .phase = \"merged\" | .branch = \"ld-merged\""; ld_o="$(ld_run "$ld_w" reopen LD-S8 --reason-file "$ld_t/txt.md" --reviewed-by-human --by Ana 2>&1)"; ld_reset "reopen" LD-S8   # HEF-61: reopen is person-only (autonomy-policy/FR-001)
ld_reset_lines() { # ld_reset_lines <hooks dir> → nothing when each ledger file's lines holding `attempts = 0` are those holding `role_attempts = {}`, 8 in all
  local f a b n=0
  for f in ledger.sh ledger-lanes.sh ledger-lifecycle.sh ledger-rework.sh; do
    a="$(grep -n 'attempts = 0' "$1/$f" | cut -d: -f1 | tr '\n' ' ')"; b="$(grep -n 'role_attempts = {}' "$1/$f" | cut -d: -f1 | tr '\n' ' ')"
    [ "$a" = "$b" ] || echo "$f: attempts = 0 on lines [$a], role_attempts = {} on [$b]"
    n=$(( n + $(grep -c 'attempts = 0' "$1/$f") ))
  done
  [ "$n" -eq 8 ] || echo "expected 8 reset lines across the four ledger files, found $n"
}
ld_o="$(ld_reset_lines "$REPO/hooks")"; [ -z "$ld_o" ] || { bad "every line resetting .attempts must clear .role_attempts (single-lane-driver/FR-009): $ld_o"; x_fail=1; }
if mut_begin hooks/ledger-rework.sh "reset: a site without role_attempts = {} (static check)"; then
  ld_mut ledger-rework.sh 's/ | \.role_attempts = {}//' && { [ -n "$(ld_reset_lines "$ld_t/mut")" ] || ld_survived "a reset site without role_attempts = {}, yet the static check stayed green"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger.sh "reset: unblock's role reset dropped (behaviour)"; then
  ld_put "$ld_ld" LD-S1 "$ld_ra | .phase = \"implement\" | $(ld_blk stall)"
  ld_mut ledger.sh 's/; RESET="\$RESET | \.role_attempts = {}"//' && { ld_run "$ld_w" unblock LD-S1 >/dev/null 2>&1; ld_j "$ld_ld" LD-S1 '.role_attempts == {}' && ld_survived "unblock's role reset dropped, yet .role_attempts was cleared"; }; ld_unmut
  mut_end; fi
if mut_begin hooks/ledger.sh "reset: unblock's role reset dropped (static check)"; then
  ld_mut ledger.sh 's/; RESET="\$RESET | \.role_attempts = {}"//' && { [ -n "$(ld_reset_lines "$ld_t/mut")" ] || ld_survived "unblock's role reset dropped, yet the static check stayed green"; }; ld_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "the eight .attempts resets (a person's unblock, the intake clear, answer, revise, the plan approval, rework, forward, reopen) each clear .role_attempts; the static check pairs every attempts = 0 line with role_attempts = {} (single-lane-driver/FR-009)"

# --- FR-015: tests is a verdict gate ---------------------------------------------------------------------------------------
head_ "Single-lane driver: ledger.sh verdict --gate tests is accepted (single-lane-driver FR-015)"
x_fail=0
ld_put "$ld_ld" LD-V1 '.phase = "verify"'
ld_o="$(ld_run "$ld_w" verdict LD-V1 --gate tests --verdict FAIL --by verify-LD-V1 --evidence 'suite red' 2>&1)" && ld_j "$ld_ld" LD-V1 '.verdicts[-1] | .gate == "tests" and .verdict == "FAIL" and .evidence == "suite red"' \
  || { bad "verdict --gate tests must be recorded (single-lane-driver/FR-015) — got: $(head -c 300 <<<"$ld_o")"; x_fail=1; }
if mut_begin hooks/ledger.sh "verdict: tests dropped from GATES"; then
  ld_mut ledger.sh 's/ incident vulnerability tests"/ incident vulnerability"/' && { ld_run "$ld_w" verdict LD-V1 --gate tests --verdict PASS --by v >/dev/null 2>&1 && ld_survived "tests dropped from GATES, yet the verdict was recorded"; }; ld_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "ledger.sh verdict --gate tests --verdict FAIL is recorded with its evidence (single-lane-driver/FR-015)"

# --- cleanup: the fixture repos and their ledgers -----------------------------------------------------------------------------
rm -rf -- "${ld_ld:?}" "${ld_rd:?}" "${ld_kd:?}" "$(sld "$ld_t/e")" "${ld_t:?}"
# ld_survived stays defined: a mut_helper is checked at the end of the run (suite-tiers D15)
unset -f ld_g ld_repo ld_run ld_ln ld_wk ld_put ld_set ld_j ld_ago ld_own ld_mkmut ld_mut_add ld_mut ld_unmut ld_reap_fx ld_live \
  ld_rc ld_next_ok ld_claims ld_stalled ld_verdict4 ld_blk ld_reset ld_reset_lines
