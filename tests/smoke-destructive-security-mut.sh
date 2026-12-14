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

bdm M1 's/if \[ -n "\${HEFESTO_WORKER:-}" \] && \[ "\$HEFESTO_WORKER" != 0 \]; then KIND=worker/if false; then KIND=worker/'
bdm_rc 2 worker - "$BDX_R" "$BDX_RH"
bdm M2 's/if .worker == true then "worker" else/if false then "worker" else/'
bdm_rc 2 person hef75-worker-0001 "$BDX_R" "$BDX_RH"
bdm M3 's/worker) KIND=worker ;; plan|build|deploy) KIND=stage-lane ;;/worker) KIND=worker ;;/'
bdm_rc 2 person hef75-build-0001 "$BDX_R" "$BDX_RH"
bdm M4 's/if \[ "\$KIND" = interactive \]; then exit 0; fi/exit 0/'
bdm_rc 2 worker - "$BDX_R" "$BDX_RH"
bdm M5 's/if \[ "\$KIND" = interactive \]; then exit 0; fi/true/'
bdm_rc 0 person - "$BDX_R" "$BDX_RH"
bdm M6 's/^  floor_rm_segment "\$seg"$/  [[ "$RAW" == *CLAUDE_ALLOW_DESTRUCTIVE=1* ]] || floor_rm_segment "$seg"/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf /"
bdm M7 's/covers() { \[ "\$1" = \/ \] || /covers() { /'
bdm_rc 2 person - "$BDX_R" "$P rm -rf /*"
bdm M8 's/ROOTS_READ=1; add_root "\$HOME"/ROOTS_READ=1/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf ~"
bdm M9 's/case "\$2\/" in "\$1"\/\*) true ;; \*) false ;; esac/false/'
bdm_rc 2 person - "$BDX_R" "$P rm -rf \$HOME/.."
bdm M10 's/\*=\*) \[\[/*=*) break; [[/'
bdm_rc 2 person - "$BDX_R" "$P sudo rm -rf /"
bdm M11 's/^  \[ -n "\$LL_OK" \] || return 0$/  return 0/'
BDX_PROJ="$BDX_R" bdm_rc 2 person - "$bdx_t" "$P rm -rf $BDX_R"
bdm M12 's/\[ -n "\$cwdp" \] && {/false \&\& {/'
BDX_PROJ="$BDX_R" bdm_rc 2 person - "$BDX_L/sub" "$P rm -rf ../../repo"
bdm M13 's/\*\/.git) add_root "\${common%\/.git}" ;;/*\/.git) ;;/'
bdm_rc 2 person - "$BDX_W" "$P rm -rf $BDX_R"
bdm M14 "s/case \"\\\$w\" in .|.\\/|'\\*'|'.\\/\\*') continue ;; esac/:/"
bdm_rc 0 person - "$BDX_R" "$P rm -rf ."
bdm M15 's/-f|--force|--force-with-lease\*|+?\*) return 0/-f|--force|+?*) return 0/'
bdm_rc 2 person - "$BDX_R" "$P git push --force-with-lease origin main"
bdm M16 's/--force-with-lease\*|+?\*) return 0/--force-with-lease*) return 0/'
bdm_rc 2 person - "$BDX_R" "$P git push origin +staging"
bdm M17 's/d="\${d#refs\/heads\/}"/:/'
bdm_rc 2 person - "$BDX_R" "$P git push -f origin HEAD:refs/heads/dev"
bdm M18 's/\[ "\$n" -gt 0 \] || current_branch "\$PDIR"/true/'
bdm_rc 2 person - "$BDX_W" "$P git push -f origin"
bdm M19 's/--all|--mirror) deny_floor/--none-such) deny_floor/'
bdm_rc 2 person - "$BDX_D" "$P git push -f --all origin"
bdm M20 's/^  \[ -n "\$LL_OK" \] || return 1$/  return 0/'
bdm_rc 2 person - "$BDX_R" "$P git push -f origin release/1.2"
bdm M21 's/pl="\$(protected_list "\$PDIR")" || deny_floor/pl="$(protected_list "$PDIR")" || true; : deny_floor/'
bdm_rc 2 person - "$BDX_B" "$P git push -f origin feature/x"
bdm M22a 's/mkfs|mkfs.\*) deny_floor/mkfs-none-such) deny_floor/'
bdm_rc 2 person - "$BDX_R" "$P mkfs.ext4 /dev/sdb1"
bdm M22b 's/dd_dev_ok "\${w#of=\/dev\/}" || deny_floor/true || deny_floor/'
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
bdm M27 "s/then|do|else|'!'|time|exec|nohup|command) opt=\"\" ;;/else|'!'|time|exec|nohup|command) opt=\"\" ;;/"
bdm_rc 2 person - "$BDX_R" "$P if true; then rm -rf /; fi"
bdm M28 's/for d in "\$1" \${main_root:+"\$main_root"}; do/for d in "$1"; do/'
printf '{"branches":{"integration":"main"}}\n' > "$BDX_W/.claude/project-status.json"
bdm_rc 2 person - "$BDX_W" "$P git push -f origin release/1.2"
git -C "$BDX_W" checkout -q -- .claude/project-status.json
bdm M29 's/^BOUND_S=3 /BOUND_S=9 /'
bdm_slow="$bdx_t/mut-slow"; rm -rf -- "$bdm_slow"; mkdir -p "$bdm_slow"
cp "$BDX_HOOK" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_slow/ledger.sh" "$bdm_slow/"
BDX_HOOK="$bdm_slow/block-destructive-commands.sh" bdm_rc 2 person - "$BDX_R" "$P git push -f origin feature/x"
unset BDX_HOOK

[ "$bdm_n" -eq 32 ] && [ "$bdm_c" -eq 32 ] && [ "$bdm_fail" -eq 0 ] \
  && ok "SC-004: 32 of 32 mutants caught — worker env/record, stage lane, the prefix's kind guard and the prefix itself, floor before prefix, /, home, ancestors, command-position words, repository roots (physical cwd, main checkout, physical target), the . exception, lease/+refspec/refs/heads/no refspec/--all/the ledger/fail closed/main-checkout union/the 3 s bound, mkfs, dd and its allow-list, the three denial texts, the unknown kind (destructive-floor/FR-013)" \
  || bad "SC-004: $bdm_c of $bdm_n mutants caught, want 32 of 32 (destructive-floor/FR-013)"

# The fixture of part 24s, and its session records, go.
git -C "$BDX_R" worktree remove --force "$BDX_W" 2>/dev/null; git -C "$BDX_R" worktree remove --force "$BDX_D" 2>/dev/null
rm -rf -- "${bdx_t:?}"
rm -f -- "$bdx_sd"/hef75-*-0001.json
