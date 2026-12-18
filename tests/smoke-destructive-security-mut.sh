# shellcheck shell=bash
# shellcheck disable=SC2016  # sed programs and commands are single-quoted on purpose
# shellcheck disable=SC2154  # bdx_t, bdx_sd, bdx_slow, BDX_* and P are set by part 24s, sourced just before
#
# destructive-floor (HEF-75) smoke checks, part 24m (SC-004, destructive-floor/FR-013): every rule of
# block-destructive-commands.sh mutated — one sed each, on a copy beside symlinks of the real helpers (the au_mut idiom,
# tests/smoke-autonomy.sh) — and the row of part 24s that must turn red named with it. A mutant that does not apply,
# or that crashes the hook instead of changing its answer, is a failure. The caught count must be 32 (plan, M1–M29).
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
bdm_fail=0; bdm_n=0; bdm_c=0; bdm_d="$bdx_t/mut"; BDM_LABEL=""
bdm() { # bdm <label> <sed program> → BDX_HOOK = the mutated hook beside symlinks of the real helpers
  local f; rm -rf -- "${bdm_d:?}"; mkdir -p "$bdm_d"
  for f in "$REPO"/hooks/*.sh; do ln -s "$f" "$bdm_d/${f##*/}"; done
  rm -f "$bdm_d/block-destructive-commands.sh"
  sed "$2" "$REPO/hooks/block-destructive-commands.sh" > "$bdm_d/block-destructive-commands.sh"
  bdm_n=$((bdm_n + 1)); BDM_LABEL="$1"; BDX_HOOK="$bdm_d/block-destructive-commands.sh"
  cmp -s "$REPO/hooks/block-destructive-commands.sh" "$BDX_HOOK" || return 0
  bad "destructive-floor mutation $1 did not apply: $2"; bdm_fail=1; BDX_HOOK="$bdm_d/none"
}
bdm_kill() { if [ "$1" = caught ]; then bdm_c=$((bdm_c + 1)); else bad "mutation survived: $BDM_LABEL — $2"; bdm_fail=1; fi; }
bdm_rc() { # <the real hook's exit> <who> <sid> <cwd> <command> → caught when the mutant answers the other way (0 ↔ 2)
  bdx "$2" "$3" "$4" "$5"
  case "$1:$BDX_RC" in 0:2|2:0) bdm_kill caught ;; *) bdm_kill alive "'$5' ($2, $3) still exits $BDX_RC" ;; esac
}
bdm_txt() { # <who> <sid> <command> <text> <absent|present in the real hook's stderr> → caught when it flips
  bdx "$1" "$2" "$BDX_R" "$3"
  if grep -qF -- "$4" <<<"$BDX_ERR"; then [ "$5" = absent ] && bdm_kill caught || bdm_kill alive "'$3' ($1, $2) still names '$4'"
  else [ "$5" = present ] && bdm_kill caught || bdm_kill alive "'$3' ($1, $2) still lacks '$4'"; fi
}
BDX_RH="$P git reset --hard HEAD~1"

bdm M1 's/if \[ -n "\${HEFESTO_WORKER+set}" \] && \[ "\$HEFESTO_WORKER" != 0 \]; then KIND=worker/if false; then KIND=worker/'
bdm_rc 2 worker - "$BDX_R" "$BDX_RH"
bdm M2 's/if .worker == true then "worker" else/if false then "worker" else/'
bdm_rc 2 person hef75-worker-0001 "$BDX_R" "$BDX_RH"
bdm M3 's/worker) KIND=worker ;; plan|build|deploy) KIND=stage-lane ;;/worker) KIND=worker ;;/'
bdm_rc 2 person hef75-build-0001 "$BDX_R" "$BDX_RH"
bdm M4 's/if \[ "\$KIND" = interactive \]; then allow; fi/allow/'
bdm_rc 2 worker - "$BDX_R" "$BDX_RH"
bdm M5 's/if \[ "\$KIND" = interactive \]; then allow; fi/true/'
bdm_rc 0 person - "$BDX_R" "$BDX_RH"
bdm M6 's/^  floor_rm_segment "\$seg"$/  [[ "$RAW" == *CLAUDE_ALLOW_DESTRUCTIVE=1* ]] || floor_rm_segment "$seg"/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf /"
bdm M7 's/covers() { \[ "\$1" = \/ \] || /covers() { /'
bdm_rc 2 person - "$BDX_R" "$P rm -rf /*"
bdm M8 's/ROOTS_READ=1; add_root "\$HOME"/ROOTS_READ=1/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf ~"
bdm M9 's/case "\$2\/" in "\$1"\/\*) true ;; \*) false ;; esac/false/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf \$HOME/.."
bdm M10 's/elif ! \[\[ "\$w" =~/elif true || [[ "$w" =~/'
bdm_rc 2 person - "$BDX_R" "$P sudo rm -rf /"
bdm M11 's/^  \[ -n "\$LL_OK" \] || return 0$/  return 0/'
BDX_PROJ="$BDX_R" bdm_rc 2 person - "$bdx_t" "$P rm -rf $BDX_R"
bdm M12 's/\[ -n "\$cwdp" \] && {/false \&\& {/'
BDX_PROJ="$BDX_R" bdm_rc 2 person - "$BDX_L/sub" "$P rm -rf ../../repo"
bdm M13 's/\*\/.git) add_root "\${common%\/.git}" ;;/*\/.git) ;;/'
bdm_rc 2 person - "$BDX_W" "$P rm -rf $BDX_R"
bdm M14 "s/case \"\\\$w\" in .|.\\/|'\\*'|'.\\/\\*') rm_target_floor/case \"\$w\" in none-such) rm_target_floor/"
bdm_rc 0 person - "$BDX_R" "$P rm -rf ."
bdm M15 's/--force-with-lease --for/--force --for/'
bdm_rc 2 person - "$BDX_R" "$P git push --force-with-lease origin main"
bdm M16 's/-f|+?\*) return 0/-f) return 0/'
bdm_rc 2 person - "$BDX_R" "$P git push origin +staging"
bdm M17 's/d="\${d#heads\/}"/:/'
bdm_rc 2 person - "$BDX_R" "$P git push -f origin HEAD:refs/heads/dev"
bdm M18 's/\[ "\$n" -gt 0 \] || current_branch "\$PDIR"/true/'
bdm_rc 2 person - "$BDX_W" "$P git push -f origin"
bdm M19 's/if long_opt "\$w" --all --al || long_opt "\$w" --branches --br; then/if false; then/'
bdm_rc 2 person - "$BDX_D" "$P git push -f --all origin"
bdm M20 's/^  \[ -n "\$LL_OK" \] || return 1$/  return 0/'
bdm_rc 2 person - "$BDX_R" "$P git push -f origin release/1.2"
bdm M21 's/\[ "\$m" != - \] || deny_floor/true || deny_floor/'
bdm_rc 2 person - "$BDX_B" "$P git push -f origin feature/x"
bdm M22a 's/mkfs|mkfs.\*) deny_floor/mkfs-none-such) deny_floor/'
bdm_rc 2 person - "$BDX_R" "$P mkfs.ext4 /dev/sdb1"
bdm M22b 's/dd_dev_ok "\${p#\/dev\/}" || deny_floor/true || deny_floor/'
bdm_rc 2 person - "$BDX_R" "$P dd if=x of=/dev/sda"
bdm M23 's/null|zero|full|stdout|stderr|tty|shm\/\*) return 0 ;;/none-such) return 0 ;;/'
bdm_rc 0 person - "$BDX_R" 'dd if=/dev/zero of=/dev/null'
bdm M24a 's/stop and report the exact command in your result."/stop and report the exact command in your result, or use CLAUDE_ALLOW_DESTRUCTIVE=1."/'
bdm_txt worker - 'git push -f origin main' CLAUDE_ALLOW_DESTRUCTIVE absent
bdm M24b 's/re-run it prefixed with CLAUDE_ALLOW_DESTRUCTIVE=1/re-run it/'
bdm_txt person - 'git reset --hard' CLAUDE_ALLOW_DESTRUCTIVE=1 present
bdm M24c 's/they run it in a terminal outside Claude Code./they run it outside Claude Code, or with CLAUDE_ALLOW_DESTRUCTIVE=1./'
bdm_txt person - 'rm -rf /' CLAUDE_ALLOW_DESTRUCTIVE absent
bdm M25 's/KIND=unknown/KIND=interactive/'
bdm_lone="$bdx_t/mut-lone"; rm -rf -- "$bdm_lone"; mkdir -p "$bdm_lone"; cp "$BDX_HOOK" "$bdm_lone/block-destructive-commands.sh"
BDX_HOOK="$bdm_lone/block-destructive-commands.sh" bdm_rc 2 person - "$BDX_R" "$BDX_RH"
bdm M26 's/resolve_target "\$1" "\$CWD"; phys_path "\$RT"; forms=/resolve_target "$1" "$CWD"; PP=""; forms=/'
BDX_PROJ="$BDX_R" bdm_rc 2 person - "$bdx_t" "$P rm -rf $BDX_L/"
bdm M27 "s/then|do|else|'!'|exec/else|'!'|exec/"
bdm_rc 2 person - "$BDX_R" "$P if true; then rm -rf /; fi"
bdm M28 's/for m in "\$d" "\$(main_checkout_root "\$d")"; do/for m in "$d"; do/'
printf '{"branches":{"integration":"main"}}\n' > "$BDX_W/.claude/project-status.json"
bdm_rc 2 person - "$BDX_W" "$P git push -f origin release/1.2"
git -C "$BDX_W" checkout -q -- .claude/project-status.json
# the bound itself removed (BOUND_S=9 would now trip the time-limit rule of amendment A1 instead)
bdm M29 's/"\${BOUND\[@\]}" bash "\$HERE\/ledger.sh"/bash "$HERE\/ledger.sh"/'
bdm_slow="$bdx_t/mut-slow"; rm -rf -- "$bdm_slow"; mkdir -p "$bdm_slow"
cp "$BDX_HOOK" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_slow/ledger.sh" "$bdm_slow/"
BDX_HOOK="$bdm_slow/block-destructive-commands.sh" bdm_rc 2 person - "$BDX_R" "$P git push -f origin feature/x"
unset BDX_HOOK

# Amendment A1 (T033): verify round 1's bypasses — each rule mutated lets its row through again.
bdm A1a "s/\\*'<<'\\*|//"                                   # a heredoc is hard text
bdm_rc 2 person - "$BDX_R" "$BDX_A1_HEREDOC"
bdm A1b "s/\\*'<<'\\*|//"
bdm_rc 2 person - "$BDX_R" "$BDX_A1_DELIM"
bdm A1c 's/^DEV_SEGMENTS=\$(.*$/DEV_SEGMENTS=""/'           # dev's reading of the command
bdm_rc 2 worker - "$BDX_R" "$BDX_A1_TWOLINE"
bdm A1d "s/|\\*\"\\\\\\\\'\"\\*)/)/"                         # an escaped quote is hard text
bdm_rc 2 person - "$BDX_R" "$BDX_A1_ESCQ"
bdm A1e 's/|| w="\${w%%\[<>\]\*}"/|| true/'                  # a glued redirect is cut from the word
bdm_rc 2 person - "$BDX_R" "$BDX_A1_REDIR"
bdm A1f "s/\\*'\\\$('\\*|//"                                 # \$( is hard text
bdm_rc 2 person - "$BDX_R" "$BDX_A1_SUBST"
bdm A1g 's/^      --git-dir) gd=/      --git-dir-none) gd=/'
bdm_rc 2 person - "$BDX_R" "$BDX_A1_GITDIR"
bdm A1h 's/resolve_target "\${w#of=}" "\$CWD"; phys_path "\$RT"/RT="${w#of=}"; PP="$RT"/'
bdm_rc 2 person - "$BDX_R" "$BDX_A1_DD"
bdm A1i 's/if \[ -n "\$h" \]; then t=.*; else t=\/; fi/:/'
bdm_rc 2 person - "$BDX_R" "$BDX_A1_TUSER"
bdm A1j 's/w="\${ws\[\$i\]\/\/\\\\\/}"/w="${ws[$i]}"/'
bdm_rc 2 person - "$BDX_R" "$BDX_A1_BSL"
bdm A1k 's/case "\$1" in \*\[\*?\[\]\*) ;; \*) return 1 ;; esac/return 1/'
bdm_rc 2 person - "$BDX_R" "$BDX_A1_GLOB"
bdm A1l 's/^if \[ -z "\${HOME:-}" \]; then HOME=~;.*$/:/'   # HOME defaulted
BDX_NOHOME=1 bdm_rc 0 person - "$BDX_R" "$P rm -rf sub"
bdm A1m 's/if (q != "") open = 1/open = 0/'                  # a quote left open at the line's end
bdm_rc 2 person - "$BDX_R" "$BDX_A1_QUOTE"
bdm A1n 's/(ba|z|da|k)?sh/(ba|z|da|k)?shnone/'             # sh -c is hard text
bdm_rc 2 person - "$BDX_R" "$BDX_A1_SHC"
bdm A1o 's/\[ \$((SECONDS + 2 \* BOUND_S)) -le 9 \]/true/'  # the time limit
bdm_three="$bdx_t/mut-three"; rm -rf -- "$bdm_three"; mkdir -p "$bdm_three"
cp "$BDX_HOOK" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_three/ledger.sh" "$bdm_three/"
BDX_HOOK="$bdm_three/block-destructive-commands.sh" bdm_rc 2 person - "$BDX_R" "$BDX_A1_THREE"
bdm A1p 's/^trap hook_failed EXIT$/:/'                       # every internal failure denies
bdm_e="$(printf 'not json\n' | env -u HEFESTO_WORKER bash "$BDX_HOOK" 2>/dev/null)"; bdm_e=$?
if [ "$bdm_e" != 2 ]; then bdm_kill caught; else bdm_kill alive "unreadable input still exits 2"; fi
# Rework T040: only allow() allows — an unplanned exit 0 (what bash 3.2 makes of a fatal error) denies. The mutant reads
# status 0 as allowed again; the fault is an unplanned exit 0 at the head of the rm floor check.
bdm A1q 's/^  \[ "\$s" = 0 \] && \[ -n "\${HOOK_ALLOWED:-}" \] && /  [ "$s" = 0 ] \&\& /; s/^floor_rm_segment() {$/floor_rm_segment() { exit 0;/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf sub"
# Review F1/F3: a failed $( ) in floor_shaped and push_models is tested — each test turned off, with the fault injected
bdm A1r 's/pieces="\$(top_segments)" || exit 3/pieces="$(top_segments)" || true/; s/^top_segments() {$/top_segments() { exit 3;/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf sub"
bdm A1s 's/dirs="\$(model_dirs)" || exit 3/dirs="$(model_dirs)" || true/; s/^model_dirs() {$/model_dirs() { exit 3;/'
bdm_rc 2 person - "$BDX_R" "$P git push -f origin feature/x"

# Verify round 2: each fix mutated lets its row through again (F9: the mkfs and dd clauses of floor_shaped included).
bdm V2a 's/sh(\[\[:space:\]\]\.\*)?/sh/'                     # options before sh's -c
bdm_rc 2 person - "$BDX_R" "$BDX_V2_SHX"
bdm V2b "s/|\\*'<('\\*|\\*'>('\\*//"                          # <( ) is hard text
bdm_rc 2 person - "$BDX_R" "$BDX_V2_PSUB"
bdm V2c 's/case "\$2" in "\$w"\*)/case "$2" in "$w")/'        # a long option's prefix
bdm_rc 2 person - "$BDX_R" "$BDX_V2_ABBR"
bdm V2d 's/^  while \[\[ "\$t" =~ \$re \]\]; do$/  while false; do/'   # variables in a target
bdm_rc 2 person - "$BDX_R" "$BDX_V2_HOMEQ"
bdm V2e 's/GIT_DIR=?\*) gd=/GIT_DIR_NONE=?*) gd=/'           # GIT_DIR names the repository
BDX_PROJ="$BDX_O" bdm_rc 2 person - "$BDX_O" "$BDX_V2_GITDIR"
bdm V2f 's/for d in "\$PDIR" "\$CWD" "\$PROJ"; do/for d in "$PDIR"; do/'   # the session's own model is united in
bdm_rc 2 person - "$BDX_R" "$BDX_V2_ELSE"
bdm V2g 's/if (cut && d == 0/if (0 \&\& cut \&\& d == 0/'    # floor_shaped reads one piece at a time
bdm_rc 0 person - "$BDX_R" "$BDX_V2_OVER"
bdm V2h 's/{b}mkfs ]]/{b}mkfsnone ]]/'                       # F9: floor_shaped's mkfs clause
bdm_rc 2 person - "$BDX_R" "$BDX_V2_MKFS"
bdm V2i 's/{b}dd\${e} ]]/{b}ddnone${e} ]]/'                  # F9: floor_shaped's dd clause
bdm_rc 2 person - "$BDX_R" "$BDX_V2_DD"
bdm V2j "s/'sudo -p'|//"                                     # sudo -p takes its argument
bdm_rc 2 person - "$BDX_R" "$P sudo -p x rm -rf /"
bdm V2k 's/gsub(\/>&\/,/gsub(\/>\&NONE\/,/'                  # the & of 2>&1 is no separator
bdm_rc 2 person - "$BDX_R" "$P git push 2>&1 -f origin main"
unset BDX_HOOK

[ "$bdm_n" -eq 62 ] && [ "$bdm_c" -eq 62 ] && [ "$bdm_fail" -eq 0 ] \
  && ok "SC-004: 62 of 62 mutants caught — worker env/record, stage lane, the prefix's kind guard and the prefix itself, floor before prefix, /, home, ancestors, command-position words, repository roots (physical cwd, main checkout, physical target), the . exception, lease/+refspec/refs/heads/no refspec/--all/the ledger/fail closed/main-checkout union/the 3 s bound, mkfs, dd and its allow-list, the three denial texts, the unknown kind; amendment A1: heredoc (×2), dev's reading, escaped quote, glued redirect, \$( ), --git-dir, dd normalised, ~user, backslash, glob, HOME default, open quote, sh -c, the time limit, the exit trap, an unplanned exit 0, a failed \$( ) in floor_shaped and push_models; verify round 2: sh options, <( ), long-option prefixes, variables, GIT_DIR, the session's model, one piece at a time, floor_shaped's mkfs and dd, sudo -p, 2>&1 (destructive-floor/FR-013)" \
  || bad "SC-004: $bdm_c of $bdm_n mutants caught, want 62 of 62 (destructive-floor/FR-013)"

# The fixture of part 24s, and its session records, go.
git -C "$BDX_R" worktree remove --force "$BDX_W" 2>/dev/null; git -C "$BDX_R" worktree remove --force "$BDX_D" 2>/dev/null
rm -rf -- "${bdx_t:?}"
rm -f -- "$bdx_sd"/hef75-*-0001.json
