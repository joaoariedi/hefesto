# shellcheck shell=bash
# shellcheck disable=SC2016  # sed programs and commands are single-quoted on purpose
# shellcheck disable=SC2154  # bdx_t, bdx_sd, bdx_slow, BDX_* and P are set by part 24s, sourced just before
#
# destructive-floor (HEF-75) smoke checks, part 24m (SC-004, destructive-floor/FR-013): every rule of
# block-destructive-commands.sh mutated — one sed each, on a copy beside symlinks of the real helpers (the au_mut idiom,
# tests/smoke-autonomy.sh) — and the row of part 24s that must turn red named with it. A mutant that does not apply,
# or that crashes the hook instead of changing its answer, is a failure. Each is a registered mutation block (suite-tiers).
# Then the fixture of part 24s is removed.
#
# SOURCED by tests/smoke.sh right after tests/smoke-destructive-security.sh (part 24s), whose fixture and bdx helper
# it reuses.

if [ -z "${REPO:-}" ] || [ -z "${bdx_t:-}" ] || ! declare -F ok bad head_ bdx >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-destructive-security-mut.sh: source it from tests/smoke.sh after tests/smoke-destructive-security.sh (needs its fixture and bdx)"
  else echo "tests/smoke-destructive-security-mut.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Destructive floor: mutations — each rule mutated turns its row red (HEF-75 SC-004)"
# destructive-floor/FR-013 destructive-floor/FR-001 destructive-floor/FR-002 destructive-floor/FR-003
# destructive-floor/FR-004 destructive-floor/FR-005 destructive-floor/FR-006 destructive-floor/FR-007
# destructive-floor/FR-007a destructive-floor/FR-008 destructive-floor/FR-009 destructive-floor/FR-010
# destructive-floor/FR-011
mut_fixture_of smoke-destructive-security.sh
bdm_d="$bdx_t/mut"
bdm() { # bdm <sed program> → BDX_HOOK = the mutated hook beside symlinks of the real helpers
  local f; rm -rf -- "${bdm_d:?}"; mkdir -p "$bdm_d"
  for f in "$REPO"/hooks/*.sh; do ln -s "$f" "$bdm_d/${f##*/}"; done
  rm -f "$bdm_d/block-destructive-commands.sh"
  sed "$1" "$REPO/hooks/block-destructive-commands.sh" > "$bdm_d/block-destructive-commands.sh"
  BDX_HOOK="$bdm_d/block-destructive-commands.sh"
  cmp -s "$REPO/hooks/block-destructive-commands.sh" "$BDX_HOOK" || return 0
  bad "destructive-floor mutation did not apply: $1"; BDX_HOOK="$bdm_d/none"
}
bdm_kill() { [ "$1" = caught ] || bad "mutation survived: $2"; }
bdm_rc() { # <the real hook's exit> <who> <sid> <cwd> <command> → caught when the mutant answers the other way (0 ↔ 2)
  bdx "$2" "$3" "$4" "$5"
  case "$1:$BDX_RC" in 0:2|2:0) bdm_kill caught ;; *) bdm_kill alive "'$5' ($2, $3) still exits $BDX_RC" ;; esac
}
bdm_txt() { # <who> <sid> <command> <text> <absent|present in the real hook's stderr> → caught when it flips
  bdx "$1" "$2" "$BDX_R" "$3"
  if grep -qF -- "$4" <<<"$BDX_ERR"; then [ "$5" = absent ] && bdm_kill caught || bdm_kill alive "'$3' ($1, $2) still names '$4'"
  else [ "$5" = present ] && bdm_kill caught || bdm_kill alive "'$3' ($1, $2) still lacks '$4'"; fi
}
bdm_row() { local s="$1"; shift; bdm "$s"; bdm_rc "$@"; }     # <sed program> <bdm_rc's arguments>
bdm_text() { local s="$1"; shift; bdm "$s"; bdm_txt "$@"; }   # <sed program> <bdm_txt's arguments>
mut_helper bdm_kill bdm_rc bdm_txt bdm_row bdm_text
BDX_RH="$P git reset --hard HEAD~1"

mut_run hooks/block-destructive-commands.sh "floor M1: the worker env" bdm_row 's/if \[ -n "\${HEFESTO_WORKER+set}" \] && \[ "\$HEFESTO_WORKER" != 0 \]; then KIND=worker/if false; then KIND=worker/' 2 worker - "$BDX_R" "$BDX_RH"
mut_run hooks/block-destructive-commands.sh "floor M2: the worker record" bdm_row 's/if .worker == true then "worker" else/if false then "worker" else/' 2 person hef75-worker-0001 "$BDX_R" "$BDX_RH"
mut_run hooks/block-destructive-commands.sh "floor M3: the stage lane" bdm_row 's/worker) KIND=worker ;; plan|build|deploy) KIND=stage-lane ;;/worker) KIND=worker ;;/' 2 person hef75-build-0001 "$BDX_R" "$BDX_RH"
mut_run hooks/block-destructive-commands.sh "floor M4: the kind guard of the prefix" bdm_row 's/if \[ "\$KIND" = interactive \]; then allow; fi/allow/' 2 worker - "$BDX_R" "$BDX_RH"
mut_run hooks/block-destructive-commands.sh "floor M5: the prefix itself" bdm_row 's/if \[ "\$KIND" = interactive \]; then allow; fi/true/' 0 person - "$BDX_R" "$BDX_RH"
mut_run hooks/block-destructive-commands.sh "floor M6: the floor read before the prefix" bdm_row 's/^  floor_rm_segment "\$seg"$/  [[ "$RAW" == *CLAUDE_ALLOW_DESTRUCTIVE=1* ]] || floor_rm_segment "$seg"/' 2 person - "$BDX_R" "$P rm -rf /"
mut_run hooks/block-destructive-commands.sh "floor M7: / covers everything" bdm_row 's/covers() { \[ "\$1" = \/ \] || /covers() { /' 2 person - "$BDX_R" "$P rm -rf /*"
mut_run hooks/block-destructive-commands.sh "floor M8: home is a root" bdm_row 's/ROOTS_READ=1; add_root "\$HOME"/ROOTS_READ=1/' 2 person - "$BDX_R" "$P rm -rf ~"
mut_run hooks/block-destructive-commands.sh "floor M9: an ancestor of a root" bdm_row 's/case "\$2\/" in "\$1"\/\*) true ;; \*) false ;; esac/false/' 2 person - "$BDX_R" "$P rm -rf \$HOME/.."
mut_run hooks/block-destructive-commands.sh "floor M10: command-position words" bdm_row 's/elif ! \[\[ "\$w" =~/elif true || [[ "$w" =~/' 2 person - "$BDX_R" "$P sudo rm -rf /"
BDX_PROJ="$BDX_R" mut_run hooks/block-destructive-commands.sh "floor M11: the repository roots" bdm_row 's/^  \[ -n "\$LL_OK" \] || return 0$/  return 0/' 2 person - "$bdx_t" "$P rm -rf $BDX_R"
BDX_PROJ="$BDX_R" mut_run hooks/block-destructive-commands.sh "floor M12: the physical cwd" bdm_row 's/\[ -n "\$cwdp" \] && {/false \&\& {/' 2 person - "$BDX_L/sub" "$P rm -rf ../../repo"
mut_run hooks/block-destructive-commands.sh "floor M13: the main checkout from a worktree" bdm_row 's/\*\/.git) add_root "\${common%\/.git}" ;;/*\/.git) ;;/' 2 person - "$BDX_W" "$P rm -rf $BDX_R"
mut_run hooks/block-destructive-commands.sh "floor M14: the . exception" bdm_row "s/case \"\\\$w\" in .|.\\/|'\\*'|'.\\/\\*') rm_target_floor/case \"\$w\" in none-such) rm_target_floor/" 0 person - "$BDX_R" "$P rm -rf ."
mut_run hooks/block-destructive-commands.sh "floor M15: a lease to a protected branch" bdm_row 's/--force-with-lease --for/--force --for/' 2 person - "$BDX_R" "$P git push --force-with-lease origin main"
mut_run hooks/block-destructive-commands.sh "floor M16: a +refspec" bdm_row 's/-f|+?\*) return 0/-f) return 0/' 2 person - "$BDX_R" "$P git push origin +staging"
mut_run hooks/block-destructive-commands.sh "floor M17: refs/heads/ stripped" bdm_row 's/d="\${d#heads\/}"/:/' 2 person - "$BDX_R" "$P git push -f origin HEAD:refs/heads/dev"
mut_run hooks/block-destructive-commands.sh "floor M18: no refspec, the current branch" bdm_row 's/\[ "\$n" -gt 0 \] || current_branch "\$PDIR"/true/' 2 person - "$BDX_W" "$P git push -f origin"
mut_run hooks/block-destructive-commands.sh "floor M19: --all" bdm_row 's/if long_opt "\$w" --all --al || long_opt "\$w" --branches --br; then/if false; then/' 2 person - "$BDX_D" "$P git push -f --all origin"
mut_run hooks/block-destructive-commands.sh "floor M20: the branch model of the ledger" bdm_row 's/^  \[ -n "\$LL_OK" \] || return 1$/  return 0/' 2 person - "$BDX_R" "$P git push -f origin release/1.2"
mut_run hooks/block-destructive-commands.sh "floor M21: a broken config fails closed" bdm_row 's/\[ "\$m" != - \] || deny_floor/true || deny_floor/' 2 person - "$BDX_B" "$P git push -f origin feature/x"
mut_run hooks/block-destructive-commands.sh "floor M22a: mkfs" bdm_row 's/mkfs|mkfs.\*) deny_floor/mkfs-none-such) deny_floor/' 2 person - "$BDX_R" "$P mkfs.ext4 /dev/sdb1"
mut_run hooks/block-destructive-commands.sh "floor M22b: dd onto a device" bdm_row 's/dd_dev_ok "\${p#\/dev\/}" || deny_floor/true || deny_floor/' 2 person - "$BDX_R" "$P dd if=x of=/dev/sda"
mut_run hooks/block-destructive-commands.sh "floor M23: the dd allow-list" bdm_row 's/null|zero|full|stdout|stderr|tty|shm\/\*) return 0 ;;/none-such) return 0 ;;/' 0 person - "$BDX_R" 'dd if=/dev/zero of=/dev/null'
mut_run hooks/block-destructive-commands.sh "floor M24a: the worker denial names no prefix" bdm_text 's/stop and report the exact command in your result."/stop and report the exact command in your result, or use CLAUDE_ALLOW_DESTRUCTIVE=1."/' worker - 'git push -f origin main' CLAUDE_ALLOW_DESTRUCTIVE absent
mut_run hooks/block-destructive-commands.sh "floor M24b: the interactive denial names the prefix" bdm_text 's/re-run it prefixed with CLAUDE_ALLOW_DESTRUCTIVE=1/re-run it/' person - 'git reset --hard' CLAUDE_ALLOW_DESTRUCTIVE=1 present
mut_run hooks/block-destructive-commands.sh "floor M24c: the interactive floor denial names no prefix" bdm_text 's/they run it in a terminal outside Claude Code./they run it outside Claude Code, or with CLAUDE_ALLOW_DESTRUCTIVE=1./' person - 'rm -rf /' CLAUDE_ALLOW_DESTRUCTIVE absent
if mut_begin hooks/block-destructive-commands.sh "floor M25: an unknown kind (no lane-lib.sh) is not interactive"; then
  bdm 's/KIND=unknown/KIND=interactive/'
  bdm_lone="$bdx_t/mut-lone"; rm -rf -- "$bdm_lone"; mkdir -p "$bdm_lone"; cp "$BDX_HOOK" "$bdm_lone/block-destructive-commands.sh"
  BDX_HOOK="$bdm_lone/block-destructive-commands.sh"; bdm_rc 2 person - "$BDX_R" "$BDX_RH"
  mut_end; fi
BDX_PROJ="$BDX_R" mut_run hooks/block-destructive-commands.sh "floor M26: the physical target" bdm_row 's/resolve_target "\$1" "\$CWD"; phys_path "\$RT"; forms=/resolve_target "$1" "$CWD"; PP=""; forms=/' 2 person - "$bdx_t" "$P rm -rf $BDX_L/"
mut_run hooks/block-destructive-commands.sh "floor M27: then and do before a command" bdm_row "s/then|do|else|'!'|exec/else|'!'|exec/" 2 person - "$BDX_R" "$P if true; then rm -rf /; fi"
if mut_begin hooks/block-destructive-commands.sh "floor M28: the main checkout's model united in"; then
  bdm 's/for m in "\$d" "\$(main_checkout_root "\$d")"; do/for m in "$d"; do/'
  printf '{"branches":{"integration":"main"}}\n' > "$BDX_W/.claude/project-status.json"
  bdm_rc 2 person - "$BDX_W" "$P git push -f origin release/1.2"
  git -C "$BDX_W" checkout -q -- .claude/project-status.json
  mut_end; fi
# the bound itself removed (BOUND_S=9 would now trip the time-limit rule of amendment A1 instead)
if mut_begin hooks/block-destructive-commands.sh "floor M29: the 3 s bound on the ledger"; then
  bdm 's/"\${BOUND\[@\]}" bash "\$HERE\/ledger.sh"/bash "$HERE\/ledger.sh"/'
  bdm_slow="$bdx_t/mut-slow"; rm -rf -- "$bdm_slow"; mkdir -p "$bdm_slow"
  cp "$BDX_HOOK" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_slow/ledger.sh" "$bdm_slow/"
  BDX_HOOK="$bdm_slow/block-destructive-commands.sh"; bdm_rc 2 person - "$BDX_R" "$P git push -f origin feature/x"
  mut_end; fi

# Amendment A1 (T033): verify round 1's bypasses — each rule mutated lets its row through again.
mut_run hooks/block-destructive-commands.sh "floor A1a: a heredoc is hard text (a quoted opener)" bdm_row "s/\\*'<<'\\*|//" 2 person - "$BDX_R" "$BDX_A1_HEREDOC"
mut_run hooks/block-destructive-commands.sh "floor A1b: a heredoc is hard text (a short delimiter)" bdm_row "s/\\*'<<'\\*|//" 2 person - "$BDX_R" "$BDX_A1_DELIM"
mut_run hooks/block-destructive-commands.sh "floor A1c: dev's reading of the command" bdm_row 's/^DEV_SEGMENTS=\$(.*$/DEV_SEGMENTS=""/' 2 worker - "$BDX_R" "$BDX_A1_TWOLINE"
mut_run hooks/block-destructive-commands.sh "floor A1d: an escaped quote is hard text" bdm_row "s/|\\*\"\\\\\\\\'\"\\*)/)/" 2 person - "$BDX_R" "$BDX_A1_ESCQ"
mut_run hooks/block-destructive-commands.sh "floor A1e: a glued redirect is cut from the word" bdm_row 's/|| w="\${w%%\[<>\]\*}"/|| true/' 2 person - "$BDX_R" "$BDX_A1_REDIR"
mut_run hooks/block-destructive-commands.sh "floor A1f: a command substitution is hard text" bdm_row "s/\\*'\\\$('\\*|//" 2 person - "$BDX_R" "$BDX_A1_SUBST"
mut_run hooks/block-destructive-commands.sh "floor A1g: --git-dir" bdm_row 's/^      --git-dir) gd=/      --git-dir-none) gd=/' 2 person - "$BDX_R" "$BDX_A1_GITDIR"
mut_run hooks/block-destructive-commands.sh "floor A1h: the dd target normalised" bdm_row 's/resolve_target "\${w#of=}" "\$CWD"; phys_path "\$RT"/RT="${w#of=}"; PP="$RT"/' 2 person - "$BDX_R" "$BDX_A1_DD"
mut_run hooks/block-destructive-commands.sh "floor A1i: ~user" bdm_row 's/if \[ -n "\$h" \]; then t=.*; else t=\/; fi/:/' 2 person - "$BDX_R" "$BDX_A1_TUSER"
mut_run hooks/block-destructive-commands.sh "floor A1j: a backslash in a word" bdm_row 's/w="\${ws\[\$i\]\/\/\\\\\/}"/w="${ws[$i]}"/' 2 person - "$BDX_R" "$BDX_A1_BSL"
mut_run hooks/block-destructive-commands.sh "floor A1k: a glob naming a root" bdm_row 's/case "\$1" in \*\[\*?\[\]\*) ;; \*) return 1 ;; esac/return 1/' 2 person - "$BDX_R" "$BDX_A1_GLOB"
BDX_NOHOME=1 mut_run hooks/block-destructive-commands.sh "floor A1l: HOME defaulted" bdm_row 's/^if \[ -z "\${HOME:-}" \]; then HOME=~;.*$/:/' 0 person - "$BDX_R" "$P rm -rf sub"
mut_run hooks/block-destructive-commands.sh "floor A1m: a quote left open at the end of a line" bdm_row 's/if (q != "") open = 1/open = 0/' 2 person - "$BDX_R" "$BDX_A1_QUOTE"
mut_run hooks/block-destructive-commands.sh "floor A1n: sh -c is hard text" bdm_row 's/(ba|z|da|k)?sh/(ba|z|da|k)?shnone/' 2 person - "$BDX_R" "$BDX_A1_SHC"
if mut_begin hooks/block-destructive-commands.sh "floor A1o: the time limit"; then
  bdm 's/\[ \$((SECONDS + 2 \* BOUND_S)) -le 9 \]/true/'
  bdm_three="$bdx_t/mut-three"; rm -rf -- "$bdm_three"; mkdir -p "$bdm_three"
  cp "$BDX_HOOK" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_three/ledger.sh" "$bdm_three/"
  BDX_HOOK="$bdm_three/block-destructive-commands.sh"; bdm_rc 2 person - "$BDX_R" "$BDX_A1_THREE"
  mut_end; fi
if mut_begin hooks/block-destructive-commands.sh "floor A1p: every internal failure denies (the exit trap)"; then
  bdm 's/^trap hook_failed EXIT$/:/'
  bdm_e="$(printf 'not json\n' | env -u HEFESTO_WORKER bash "$BDX_HOOK" 2>/dev/null)"; bdm_e=$?
  if [ "$bdm_e" != 2 ]; then bdm_kill caught; else bdm_kill alive "unreadable input still exits 2"; fi
  mut_end; fi
# Rework T040: only allow() allows — an unplanned exit 0 (what bash 3.2 makes of a fatal error) denies. The mutant reads
# status 0 as allowed again; the fault is an unplanned exit 0 at the head of the rm floor check.
mut_run hooks/block-destructive-commands.sh "floor A1q: an unplanned exit 0 denies" bdm_row 's/^  \[ "\$s" = 0 \] && \[ -n "\${HOOK_ALLOWED:-}" \] && /  [ "$s" = 0 ] \&\& /; s/^floor_rm_segment() {$/floor_rm_segment() { exit 0;/' 2 person - "$BDX_R" "$P rm -rf sub"
# Review F1/F3: a failed $( ) in floor_shaped and push_models is tested — each test turned off, with the fault injected
mut_run hooks/block-destructive-commands.sh "floor A1r: a failed substitution in floor_shaped" bdm_row 's/pieces="\$(top_segments)" || exit 3/pieces="$(top_segments)" || true/; s/^top_segments() {$/top_segments() { exit 3;/' 2 person - "$BDX_R" "$P rm -rf sub"
mut_run hooks/block-destructive-commands.sh "floor A1s: a failed substitution in push_models" bdm_row 's/dirs="\$(model_dirs)" || exit 3/dirs="$(model_dirs)" || true/; s/^model_dirs() {$/model_dirs() { exit 3;/' 2 person - "$BDX_R" "$P git push -f origin feature/x"

# Verify round 2: each fix mutated lets its row through again (F9: the mkfs and dd clauses of floor_shaped included).
mut_run hooks/block-destructive-commands.sh "floor V2a: options before the -c of sh" bdm_row 's/sh(\[\[:space:\]\]\.\*)?/sh/' 2 person - "$BDX_R" "$BDX_V2_SHX"
mut_run hooks/block-destructive-commands.sh "floor V2b: a process substitution is hard text" bdm_row "s/|\\*'<('\\*|\\*'>('\\*//" 2 person - "$BDX_R" "$BDX_V2_PSUB"
mut_run hooks/block-destructive-commands.sh "floor V2c: a prefix of a long option" bdm_row 's/case "\$2" in "\$w"\*)/case "$2" in "$w")/' 2 person - "$BDX_R" "$BDX_V2_ABBR"
mut_run hooks/block-destructive-commands.sh "floor V2d: variables in a target" bdm_row 's/^  while \[\[ "\$t" =~ \$re \]\]; do$/  while false; do/' 2 person - "$BDX_R" "$BDX_V2_HOMEQ"
BDX_PROJ="$BDX_O" mut_run hooks/block-destructive-commands.sh "floor V2e: GIT_DIR names the repository" bdm_row 's/GIT_DIR=?\*) gd=/GIT_DIR_NONE=?*) gd=/' 2 person - "$BDX_O" "$BDX_V2_GITDIR"
mut_run hooks/block-destructive-commands.sh "floor V2f: the session's own model united in" bdm_row 's/for d in "\$PDIR" "\$CWD" "\$PROJ"; do/for d in "$PDIR"; do/' 2 person - "$BDX_R" "$BDX_V2_ELSE"
mut_run hooks/block-destructive-commands.sh "floor V2g: floor_shaped reads one piece at a time" bdm_row 's/if (cut && d == 0/if (0 \&\& cut \&\& d == 0/' 0 person - "$BDX_R" "$BDX_V2_OVER"
mut_run hooks/block-destructive-commands.sh "floor V2h: the mkfs clause of floor_shaped (F9)" bdm_row 's/{b}mkfs ]]/{b}mkfsnone ]]/' 2 person - "$BDX_R" "$BDX_V2_MKFS"
mut_run hooks/block-destructive-commands.sh "floor V2i: the dd clause of floor_shaped (F9)" bdm_row 's/{b}dd\${e} ]]/{b}ddnone${e} ]]/' 2 person - "$BDX_R" "$BDX_V2_DD"
mut_run hooks/block-destructive-commands.sh "floor V2j: sudo -p takes its argument" bdm_row "s/'sudo -p'|//" 2 person - "$BDX_R" "$P sudo -p x rm -rf /"
mut_run hooks/block-destructive-commands.sh "floor V2k: the ampersand of 2>&1 is no separator" bdm_row 's/gsub(\/>&\/,/gsub(\/>\&NONE\/,/' 2 person - "$BDX_R" "$P git push 2>&1 -f origin main"
unset BDX_HOOK

# The fixture of part 24s, and its session records, go.
git -C "$BDX_R" worktree remove --force "$BDX_W" 2>/dev/null; git -C "$BDX_R" worktree remove --force "$BDX_D" 2>/dev/null
rm -rf -- "${bdx_t:?}"
rm -f -- "$bdx_sd"/hef75-*-0001.json
