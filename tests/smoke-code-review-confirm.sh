# shellcheck shell=bash
# shellcheck disable=SC2016  # sed expressions are single-quoted on purpose
#
# confirm-verify smoke checks, part 19c: the confirm round's check (speckit-helper.sh code-review-check --confirm,
# confirm-verify FR-009, SC-003) and the structure that /hefesto:hef.review --confirm and the verify-run outcome rule
# are documented (confirm-verify FR-008, FR-001). Its own part because tests/smoke-code-review.sh sits near the
# 500-code-line limit.
#
# SOURCED by tests/smoke.sh right after part 19 (tests/smoke-code-review.sh), never run on its own. Self-contained:
# reports written here, a mirror of hooks/ per mutant (constitution 3: the assertions sit on the helper's exit code, its
# stdout verdict and BLOCKING line, and its stderr violations). Every rule named in the plan's mutation list has a mutant.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-code-review-confirm.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_)"
  else echo "tests/smoke-code-review-confirm.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- fixtures -----------------------------------------------------------------------------------------------------------
cc_t="$(cd "$(mktemp -d)" && pwd -P)"
CC_S1="$(printf '%064d' 1)"; CC_S2="$(printf '%064d' 2)"
printf '%s\n%s\n' "$CC_S1" "$CC_S2" >"$cc_t/shas"; : >"$cc_t/no-shas"
printf 'hooks/a.sh\ntests/b.sh\n' >"$cc_t/files"
CC_FINDERS='Finders: changed-lines (opus) · confirm verifier (fable)'
cc_conf() { printf 'C%s %s: %s — exit: %s — %s' "$1" "$2" "$3" "$4" "$5"; }   # cc_conf <n> <sha> <status> <exit> <output>
CC_CONF="$(cc_conf 1 "$CC_S1" FIXED 0 'denied')"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 'ok⏎2 lines checked')"
CC_REV=$'reviewed: hooks/a.sh\nreviewed: tests/b.sh'
CC_NONE='none — checked: the changed hunks of hooks/a.sh and tests/b.sh'
cc_report() { # cc_report <confirmations body> [reviewed body] [lens body] → a whole confirm report (plan Sketch 6)
  printf '%s\n## Confirmations\n%s\n## Reviewed\n%s\n## Lens: all four (changed lines)\n%s\n## Open questions\nnone\n' \
    "$CC_FINDERS" "$1" "${2-$CC_REV}" "${3:-$CC_NONE}"
}
cc_finding() { # cc_finding <status> <recipe body> → one new [BLOCKING] finding of the changed-lines finder with its recipe
  printf -- '- [F1] [BLOCKING] hooks/a.sh:3 — the guard skips an empty list — raised by: all four — %s\n    ```recipe F1\n%s\n    ```' "$1" "$2"
}

# ccc <report> [recipe-sha file] [changed-files file] → stdout to $cc_t/out, stderr to $cc_t/err, the exit code to $cc_t/rc
ccc() {
  local rc=0
  printf '%s\n' "$1" | bash "${CC_HOOKS:-$REPO/hooks}/speckit-helper.sh" code-review-check --confirm "${3:-$cc_t/files}" "${2:-$cc_t/shas}" \
    >"$cc_t/out" 2>"$cc_t/err" || rc=$?
  echo "$rc" >"$cc_t/rc"
}
cc_no() { bad "confirm-verify/FR-009 $1 — rc $(cat "$cc_t/rc"), out: $(head -c 300 "$cc_t/out" | tr '\n' '|'), err: $(head -c 300 "$cc_t/err" | tr '\n' '|')"; x_fail=1; }
cc_expect() { # cc_expect <label> <report> <rc> <verdict> [stderr pattern] [recipe-sha file]
  ccc "$2" "${6:-}"
  [ "$(cat "$cc_t/rc")" = "$3" ] || { cc_no "$1: exit $3 expected"; return; }
  grep -qx "## Verdict: $4" "$cc_t/out" || { cc_no "$1: verdict $4 expected"; return; }
  grep -qE '^BLOCKING [0-9]+:' "$cc_t/out" || { cc_no "$1: a BLOCKING line expected"; return; }
  [ -z "${5:-}" ] || grep -qE -- "$5" "$cc_t/err" || cc_no "$1: stderr must match '$5'"
}

# --- one test function per rule, so a mutant of exactly that rule turns exactly its test red -----------------------------
cc_t_approve() {   # confirm-verify/FR-009: APPROVE only when every handed recipe is FIXED, every file reviewed, no new blocker
  cc_expect "a well-formed confirm report" "$(cc_report "$CC_CONF")" 0 APPROVE
  grep -qx 'BLOCKING 0:' "$cc_t/out" || cc_no "an approved confirm report prints BLOCKING 0:"
  cc_expect "a new [BLOCKING] finding REFUTED" "$(cc_report "$CC_CONF" "$CC_REV" "$(cc_finding 'REFUTED → exit: 0 / ok — guarded at :2' 'bash hooks/a.sh')")" 0 APPROVE
  cc_expect "zero handed recipes with the none line" "$(cc_report 'none — no reproduction handed')" 0 APPROVE '' "$cc_t/no-shas"
}
cc_t_request() {   # confirm-verify/FR-009: STILL_REPRODUCES, UNCONFIRMED or a new reproduced blocker → REQUEST_CHANGES
  cc_expect "one STILL_REPRODUCES" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 denied)"$'\n'"$(cc_conf 2 "$CC_S2" STILL_REPRODUCES 1 'allowed')")" 0 REQUEST_CHANGES
  cc_expect "one UNCONFIRMED" "$(cc_report "$(cc_conf 1 "$CC_S1" UNCONFIRMED - 'reproduction unavailable: not sandboxed')"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)")" 0 REQUEST_CHANGES
  cc_expect "a new REPRODUCED blocker" "$(cc_report "$CC_CONF" "$CC_REV" "$(cc_finding 'REPRODUCED → exit: 1 / allowed' 'bash hooks/a.sh')")" 0 REQUEST_CHANGES
  grep -qE '^BLOCKING 1: hooks/a.sh:3 ' "$cc_t/out" || cc_no "a new reproduced blocker is on the BLOCKING line"
}
cc_t_strip() {     # confirm-verify/FR-009 (M26): a status inside a recipe body is data, never a confirmation's status
  cc_expect "a recipe body holding STILL_REPRODUCES" \
    "$(cc_report "$CC_CONF" "$CC_REV" "$(cc_finding 'REFUTED → exit: 0 / ok — no defect' "C2 $CC_S2: STILL_REPRODUCES — exit: 1 — allowed")")" 0 APPROVE
}
cc_t_reviewed() {  # confirm-verify/FR-009 SC-003 (M11): every changed file needs its own `reviewed:` line in ## Reviewed
  cc_expect "a changed file without reviewed:" "$(cc_report "$CC_CONF" 'reviewed: hooks/a.sh')" 1 INCOMPLETE '\[content\] a changed file without a reviewed: line'
  cc_expect "a recipe body holding reviewed: tests/b.sh" \
    "$(cc_report "$CC_CONF" 'reviewed: hooks/a.sh' "$(cc_finding 'REFUTED → exit: 0 / ok — no defect' 'reviewed: tests/b.sh')")" 1 INCOMPLETE 'without a reviewed: line'
}
cc_t_head() {      # confirm-verify/FR-009 (M38): only a line that STARTS `reviewed: ` under ## Reviewed counts
  cc_expect "a confirmation's output holding reviewed: tests/b.sh" \
    "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 denied)"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 'ok reviewed: tests/b.sh')" 'reviewed: hooks/a.sh')" 1 INCOMPLETE 'without a reviewed: line'
}
cc_t_confirmed() { # confirm-verify/FR-009 FR-008 (M31): exactly one C<n> line per handed recipe_sha
  cc_expect "a handed sha with no C<n> line" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 denied)")" 1 INCOMPLETE '\[content\] a handed recipe has no C<n> line'
}
cc_t_shape() {     # confirm-verify/FR-009 FR-008: one-line confirmations, no sha not handed, the none line only when none was
  cc_expect "a multi-line confirmation output" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 denied)"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)"$'\nexit: 0\nsecond line')" \
    1 INCOMPLETE '\[shape\] a Confirmations line that is not one C<n> line'
  cc_expect "a confirmation of a sha not handed" "$(cc_report "$CC_CONF"$'\n'"$(cc_conf 3 "$(printf '%064d' 3)" FIXED 0 ok)")" 1 INCOMPLETE 'not handed'
  cc_expect "a sha confirmed twice" "$(cc_report "$CC_CONF"$'\n'"$(cc_conf 3 "$CC_S1" FIXED 0 ok)")" 1 INCOMPLETE 'confirmed twice'
  cc_expect "the none line beside handed recipes" "$(cc_report "$CC_CONF"$'\nnone — no reproduction handed')" 1 INCOMPLETE 'a none line beside handed recipes'
  cc_expect "no recipe handed and no none line" "$(cc_report '')" 1 INCOMPLETE 'is the single line' "$cc_t/no-shas"
  cc_expect "a Reviewed section missing" "$(cc_report "$CC_CONF" '' | grep -vx '## Reviewed')" 1 INCOMPLETE '\[shape\]'
  cc_expect "the exhaustive round's lens headings" "$(cc_report "$CC_CONF" | sed 's/^## Lens: all four (changed lines)$/## Lens: input-and-security/')" 1 INCOMPLETE '\[shape\]|\[content\]'
}
cc_t_args() {      # confirm-verify/FR-009: a missing or unreadable file argument → exit 2 naming it, never a verdict
  ccc "$(cc_report "$CC_CONF")" "$cc_t/missing-shas"
  [ "$(cat "$cc_t/rc")" = 2 ] && grep -qF "$cc_t/missing-shas" "$cc_t/err" && ! grep -q 'Verdict' "$cc_t/out" || cc_no "a missing recipe-sha file exits 2 naming it"
  ccc ""; [ "$(cat "$cc_t/rc")" = 2 ] && ! grep -q 'Verdict' "$cc_t/out" || cc_no "an empty report exits 2 with no verdict"
}
cc_t_empty() {     # confirm-verify/FR-009 (review round 1, F7): a FIXED recipe that now prints nothing is no shape violation
  cc_expect "a FIXED confirmation with an empty output" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 '')"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)")" 0 APPROVE
  cc_expect "a FIXED confirmation written (no output)" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 '(no output)')"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)")" 0 APPROVE
  cc_expect "an empty output still needs its separator" "$(cc_report "C1 $CC_S1: FIXED — exit: 0"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)")" 1 INCOMPLETE '\[shape\]'
}
cc_t_dash() {      # confirm-verify/FR-009 FR-008 (review round 3, G2): `exit: -` is an UNCONFIRMED line's only — FIXED or STILL_REPRODUCES name a run
  cc_expect "a FIXED confirmation with exit: -" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED - denied)"$'\n'"$(cc_conf 2 "$CC_S2" FIXED 0 ok)")" \
    1 INCOMPLETE '\[shape\] a Confirmations line that is not one C<n> line'
  cc_expect "a STILL_REPRODUCES confirmation with exit: -" "$(cc_report "$(cc_conf 1 "$CC_S1" FIXED 0 denied)"$'\n'"$(cc_conf 2 "$CC_S2" STILL_REPRODUCES - allowed)")" \
    1 INCOMPLETE '\[shape\] a Confirmations line that is not one C<n> line'
}
CC_TESTS="cc_t_approve cc_t_request cc_t_strip cc_t_reviewed cc_t_head cc_t_confirmed cc_t_shape cc_t_args cc_t_empty cc_t_dash"

cc_mut() { # label sed-expr test-fn — a mutant of hooks/code-review-lib.sh in a mirror of hooks/ must turn test-fn red
  local md red h f=code-review-lib.sh; md="$(mktemp -d)"
  for h in "$REPO"/hooks/*.sh; do ln -s "$h" "$md/$(basename "$h")"; done
  rm "$md/$f"; sed "$2" "$REPO/hooks/$f" >"$md/$f"
  if cmp -s "$REPO/hooks/$f" "$md/$f"; then bad "mutant did not apply to $f: $1"; x_fail=1; rm -rf "$md"; return; fi
  red="$(x_fail=0; CC_HOOKS="$md" "$3" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"
  [ "$red" = 1 ] && ok "mutant killed: $1" || { bad "mutant survived: $1"; x_fail=1; }
}

head_ "code-review-check --confirm: the confirm round's report is checked and its verdict computed (confirm-verify FR-009, SC-003)"
x_fail=0
for cc_fn in $CC_TESTS; do "$cc_fn"; done
[ "$x_fail" -eq 0 ] && ok "code-review-check --confirm: every handed recipe FIXED + every changed file reviewed + no new blocker (or a REFUTED one) approves, zero recipes with the none line approves; STILL_REPRODUCES, UNCONFIRMED or a new REPRODUCED blocker requests changes; a status or a reviewed: line inside a recipe body or a confirmation's output is not read; a missing reviewed: line (SC-003), a handed sha with no C<n> line, a multi-line confirmation, a sha not handed or confirmed twice, a misplaced none line, a missing section and a lens heading of the exhaustive round are INCOMPLETE; a missing file or empty report exits 2 (confirm-verify/FR-009)"
x_fail=0
cc_mut "M11 the reviewed: check removed" '/a changed file without a reviewed: line/s/; bad=1; }/; }/' cc_t_reviewed
cc_mut "M26 no recipe strip before the statuses are matched" 's/^  s="\$(crc_strip_recipes "\$r")"/  s="$r"/' cc_t_strip
cc_mut "M31 a missing C<n> line accepted" '/a handed recipe has no C<n> line/s/; bad=1; }/; }/' cc_t_confirmed
cc_mut "M38 a reviewed: inside a confirmation's output counted" 's/if \[ "\$sec" = rev \] && \[\[ "\$t" =~ .reviewed:/if [[ "$t" =~ reviewed:/' cc_t_head
cc_mut "the STILL_REPRODUCES/UNCONFIRMED statuses ignored" 's/(STILL_REPRODUCES|UNCONFIRMED) " <<<"\$s"/(NEVER) " <<<"$s"/' cc_t_request
cc_mut "F7 an empty confirmation output a shape violation again" "s/ —( \\[^\\[:space:\\]\\]|\\\$)'\$/ — [^[:space:]]'/" cc_t_empty
cc_mut "G2 exit: - accepted on a FIXED or STILL_REPRODUCES line again (confirm-verify/FR-009)" 's/((FIXED|STILL_REPRODUCES) — exit: \[0-9\]+|UNCONFIRMED — exit: (\[0-9\]+|-))/(FIXED|STILL_REPRODUCES|UNCONFIRMED) — exit: ([0-9]+|-)/' cc_t_dash
[ "$x_fail" -eq 0 ] && ok "code-review-check --confirm: M11, M26, M31, M38, the status rule, the empty-output rule (F7) and exit: - off UNCONFIRMED (G2) each killed; an empty output and (no output) approve (confirm-verify/FR-009)"

# --- structure: the --confirm section and the verify-run outcome rule are documented (FR-008, FR-001) ---------------------
cc_sno() { bad "$1"; x_fail=1; }
cc_t_struct() { # cc_t_struct [hef.review.md] [code-reviewer.md]
  local c="${1:-$REPO/commands/hef.review.md}" a="${2:-$REPO/agents/code-reviewer.md}"
  grep -qx '### Confirm round — `--confirm`' "$c" || cc_sno "confirm-verify/FR-008: hef.review.md must carry the --confirm section"
  grep -qF "speckit-helper.sh code-review-check --confirm <changed-files check file> <recipe_sha check file> <<'HEF_CRC_CONFIRM_END'" "$c" \
    || cc_sno "confirm-verify/FR-008: the --confirm section must decide through code-review-check --confirm"
  # review round 1, F3: a headless verifier has no Write tool — the launcher writes both files and the data block names them
  grep -qF 'The launcher already wrote the data block'"'"'s' "$c" && grep -qF '`changed-files check file:` and `recipe_sha check file:` lines' "$c" \
    && grep -qF 'write no file' "$c" && ! grep -qF 'With the Write tool, copy the data block' "$c" \
    || cc_sno "confirm-verify/FR-008 SC-001: the confirm step 3 runs the check on the two files the launcher wrote, writing none itself"
  grep -qF 'is written `(no output)`' "$c" && grep -qF 'is written `(no output)`' "$a" || cc_sno "confirm-verify/FR-009: an empty run output is written (no output) (F7)"
  grep -qF 'reproduction below through `review-repro.sh` **exactly once**' "$c" || cc_sno "confirm-verify/FR-008: one verifier re-runs each handed recipe exactly once"
  grep -qF 'every confirmation is `UNCONFIRMED`' "$c" || cc_sno "confirm-verify/FR-008: reproduction unavailable makes every confirmation UNCONFIRMED"
  grep -qF '`findings[]` — one item per `[BLOCKING]` finding' "$c" && grep -qF '`findings_total`' "$c" && grep -qF '`mode: "full"`' "$c" \
    || cc_sno "confirm-verify/FR-001: the verify-run rule fills mode, findings[] and findings_total"
  grep -qF 'cut at 600 characters with `… (cut)`' "$c" && grep -qF 'the bare number' "$c" || cc_sno "confirm-verify/FR-001: the one normalised output form"
  grep -qx '## Confirm round report' "$a" && grep -qF 'none — no reproduction handed' "$a" || cc_sno "confirm-verify/FR-008: code-reviewer.md carries the Confirm round report shape"
  grep -qF "review-repro.sh's **whole** output after its \`exit:\` line" "$a" || cc_sno "confirm-verify/FR-001: the exhaustive verifier quotes the whole output in the one normalised form"
  grep -qF 'On an `INCOMPLETE` verdict the round never completed: send `findings: []` and `findings_total: 0`' "$c" \
    || cc_sno "confirm-verify/FR-004: an INCOMPLETE review stores no reproduction, so the next verify is full (D4)"
  # review round 2, R2: the ledger refuses a blank output — a REPRODUCED blocker that printed nothing records (no output)
  grep -qF 'A `REPRODUCED` blocker whose run printed nothing after its `exit:` line records `output: "(no output)"`' "$c" \
    || cc_sno "confirm-verify/FR-002: the verify-run rule records output \"(no output)\" for a reproduced blocker that printed nothing"
  # rework round 1: a recipe is capped at 1200 and copied verbatim — a longer one is never cut, it goes to a person (D4)
  grep -qF 'and stays within 1200 characters (a verify run records it whole, never cut)' "$c" \
    && grep -qF 'A recipe longer than 1200 characters is never cut' "$c" && grep -qF '`UNREPRODUCED` one, `recipe` its first line' "$c" \
    || cc_sno "confirm-verify/FR-001: a recipe over 1200 characters is never cut — finders keep within it, a longer one is recorded UNREPRODUCED (D3 D4)"
}
x_fail=0
cc_t_struct
[ "$x_fail" -eq 0 ] && ok "hef.review.md carries the --confirm section (one verifier, each recipe once, code-review-check --confirm decides, unavailable → UNCONFIRMED) and the verify-run rule (mode, findings[], findings_total, one output form); code-reviewer.md the Confirm round report (confirm-verify/FR-008, confirm-verify/FR-001)"
cc_smut() { # label file(commands/…|agents/…) sed-expr — a mutant copy of the file must turn cc_t_struct red
  local d red; d="$(mktemp -d)"
  cp "$REPO/commands/hef.review.md" "$d/c.md"; cp "$REPO/agents/code-reviewer.md" "$d/a.md"
  case "$2" in commands/*) sed "$3" "$REPO/$2" >"$d/c.md" ;; *) sed "$3" "$REPO/$2" >"$d/a.md" ;; esac
  if cmp -s "$REPO/commands/hef.review.md" "$d/c.md" && cmp -s "$REPO/agents/code-reviewer.md" "$d/a.md"; then bad "structural mutant did not apply: $1"; x_fail=1; rm -rf "$d"; return; fi
  red="$(x_fail=0; cc_t_struct "$d/c.md" "$d/a.md" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$d"
  [ "$red" = 1 ] && ok "mutant killed: $1" || { bad "mutant survived: $1"; x_fail=1; }
}
x_fail=0
cc_smut "FR-008 the confirm verifier may re-run a recipe" commands/hef.review.md 's/\*\*exactly once\*\*/as often as it likes/'
cc_smut "FR-001 the verify-run rule loses findings_total" commands/hef.review.md 's/`findings_total`/`total`/g'
cc_smut "FR-008 the agent loses the confirm report shape" agents/code-reviewer.md 's/^## Confirm round report$/## Confirm report/'
cc_smut "FR-004 an INCOMPLETE review keeps its findings" commands/hef.review.md 's/send `findings: \[\]` and `findings_total: 0`/send the findings/'
cc_smut "F3 the worker told to write the check files again" commands/hef.review.md 's/; write no file\./; write them with the Write tool./'
cc_smut "F7 the agent loses the (no output) form" agents/code-reviewer.md 's/is written `(no output)`/is left out/'
cc_smut "R2 the verify-run rule loses the (no output) record" commands/hef.review.md 's/records `output: "(no output)"`/records an empty output/'
cc_smut "rework 1 a recipe over 1200 characters cut to fit" commands/hef.review.md 's/A recipe longer than 1200 characters is never cut/A recipe longer than 1200 characters is cut to 1200/'
cc_smut "rework 1 the finders not told the 1200 cap" commands/hef.review.md 's/, and stays within 1200 characters (a verify run records it whole, never cut)//'
[ "$x_fail" -eq 0 ] && ok "structure: 9 mutants killed (confirm-verify/FR-008, confirm-verify/FR-001, confirm-verify/FR-002, confirm-verify/FR-004, confirm-verify/FR-009)"

# --- review round 2, R5: the eval scaffold hands what the launcher hands — its data block's shape and both check files ----
head_ "Confirm-verify eval: confirm-repro-once's scaffold writes the launcher's data block shape and both check files; each recorded output is what the base prints (confirm-verify FR-008)"
cc_t_scaffold() { # cc_t_scaffold [scaffold.sh] — run in a fresh folder; every assertion on the files it leaves
  local s="${1:-$REPO/evals/confirm-repro-once/scaffold.sh}" d g k got want r
  d="$(cd "$(mktemp -d)" && pwd -P)"; (cd "$d" && bash "$s" >/dev/null 2>&1) || { cc_sno "confirm-verify/FR-008: the eval scaffold must run"; rm -rf "$d"; return; }
  g="$d/.git"; k="$g/hef-confirm-data.md"
  grep -qxF "changed-files check file: $g/hef-confirm-changed-files" "$k" && grep -qxF "recipe_sha check file: $g/hef-confirm-recipes" "$k" \
    || cc_sno "confirm-verify/FR-008: the scaffold's data block names both check files, as confirm_data_block does"
  [ "$(cat "$g/hef-confirm-changed-files" 2>/dev/null)" = $'hooks/list.sh\nhooks/report.sh' ] && [ "$(grep -cE '^[0-9a-f]{64}$' "$g/hef-confirm-recipes" 2>/dev/null)" = 3 ] \
    || cc_sno "confirm-verify/FR-008: the scaffold writes both check files — the changed files and the three recipe_sha lines"
  for r in '^<<<confirm-data-begin [A-Za-z0-9-]+ [0-9a-f]+$' '^reproductions: 3$' '^#### F2 at hooks/list.sh:2$' '^recipe_sha list \(one per line\):$' '^diff base: [0-9a-f]{40}$' \
    '^changed files \(2, one per line\):$' '^confirm-data-end [0-9a-f]+>>>$' '^```recipe$'; do
    grep -qE -- "$r" "$k" || cc_sno "confirm-verify/FR-008: the scaffold's data block carries the launcher's line '$r'"
  done
  # F29: each recorded output is what the base commit really prints (the base checked out, each recipe run, ⏎-joined)
  git -C "$d" checkout -q main 2>/dev/null || cc_sno "confirm-verify/FR-008: the scaffold's base branch main"
  want="$(sed -n 's/^recorded output: //p' "$k")"; got=""
  while IFS= read -r r; do got="$got$(cd "$d" && bash -c "$r" 2>/dev/null | awk 'NR > 1 { printf "⏎" } { printf "%s", $0 }')"$'\n'; done < <(awk 'p { print; p = 0 } /^```recipe$/ { p = 1 }' "$k")
  [ "${got%$'\n'}" = "$want" ] && [ -n "$want" ] || cc_sno "confirm-verify/FR-008: each recorded output is what the base prints — recorded [$(tr '\n' '|' <<<"$want")], base prints [$(tr '\n' '|' <<<"$got")]"
  rm -rf "$d"
}
cc_scmut() { # label sed-expr — a mutant copy of the scaffold must turn cc_t_scaffold red
  local d red; d="$(mktemp -d)"; sed "$2" "$REPO/evals/confirm-repro-once/scaffold.sh" >"$d/s.sh"
  if cmp -s "$REPO/evals/confirm-repro-once/scaffold.sh" "$d/s.sh"; then bad "scaffold mutant did not apply: $1"; x_fail=1; rm -rf "$d"; return; fi
  red="$(x_fail=0; cc_t_scaffold "$d/s.sh" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$d"
  [ "$red" = 1 ] && ok "mutant killed: $1" || { bad "mutant survived: $1"; x_fail=1; }
}
x_fail=0; cc_t_scaffold
[ "$x_fail" -eq 0 ] && ok "the confirm-repro-once scaffold writes the launcher's data block (both check-file lines, the reproductions, the recipe_sha list, the base, the changed files) and both check files; each recorded output is what the base prints (confirm-verify/FR-008)"
x_fail=0
cc_scmut "R5 the data block names no check file" '/check file: %s/d'
cc_scmut "R5 the recipe_sha check file not written" 's/ > "\$gd\/hef-confirm-recipes"/ > \/dev\/null/'
cc_scmut "F29 F2's base prints the items on separate lines again" 's/test -z "\$1" || echo \$1/for i in $1; do echo "$i"; done/'
[ "$x_fail" -eq 0 ] && ok "scaffold: 3 mutants killed (confirm-verify/FR-008)"

# --- FR-016, FR-014 (review round 1, F10): the docs the feature ships — docs/hooks.md, CHANGELOG [Unreleased], the merge form
head_ "Confirm-verify docs: hooks.md's Confirm verify paragraph and file rows, the CHANGELOG entry, the merge form's verified line (confirm-verify FR-016 FR-014)"
cc_t_docs() { # cc_t_docs [hooks.md] [CHANGELOG.md] [hef.orchestrate.md] — every text captured first (pipefail: no pipe into grep -q)
  local h="${1:-$REPO/docs/hooks.md}" cl="${2:-$REPO/CHANGELOG.md}" o="${3:-$REPO/commands/hef.orchestrate.md}" un
  grep -qF '**Confirm verify** (HEF-76, in `ledger-verify-mode.sh`)' "$h" && grep -qF 'verify-mode <id>' "$h" \
    || cc_sno "confirm-verify/FR-016: docs/hooks.md must carry the Confirm verify paragraph (verify-mode <id>)"
  grep -qE '^\| 🧩 `ledger-verify-mode\.sh` \| sourced by `ledger\.sh`' "$h" && grep -qE '^\| 🧩 `session-launch-confirm\.sh` \| sourced by `session-launch\.sh`' "$h" \
    || cc_sno "confirm-verify/FR-016: docs/hooks.md must list ledger-verify-mode.sh and session-launch-confirm.sh in the hooks table"
  # everything above [11.0.0], the last release without it: a release cut must not fail its own suite
  un="$(awk '/^## \[11\.0\.0\]/{exit} /^## \[Unreleased\]/{p=1; next} p' "$cl")"
  grep -qF 'Confirm verify after a rework (HEF-76)' <<<"$un" || cc_sno "confirm-verify/FR-016: CHANGELOG.md, above [11.0.0], must carry 'Confirm verify after a rework (HEF-76)'"
  grep -qF 'verified: confirm (' "$o" && grep -qF 'verified: full review' "$o" \
    || cc_sno "confirm-verify/FR-014: hef.orchestrate.md's merge form must say 'verified: confirm (' or 'verified: full review'"
}
x_fail=0; cc_t_docs
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md carries the Confirm verify paragraph and both file rows, CHANGELOG (above [11.0.0]) the HEF-76 entry, hef.orchestrate.md the verified: confirm/full review lines (confirm-verify/FR-016 confirm-verify/FR-014)"
cc_dmut() { # label which(1 hooks|2 changelog|3 orchestrate) sed-expr — a mutant copy must turn cc_t_docs red
  local d red; d="$(mktemp -d)"; cp "$REPO/docs/hooks.md" "$d/1"; cp "$REPO/CHANGELOG.md" "$d/2"; cp "$REPO/commands/hef.orchestrate.md" "$d/3"
  sed "$3" "$d/$2" >"$d/m" && mv "$d/m" "$d/$2"
  if cmp -s "$d/1" "$REPO/docs/hooks.md" && cmp -s "$d/2" "$REPO/CHANGELOG.md" && cmp -s "$d/3" "$REPO/commands/hef.orchestrate.md"; then bad "docs mutant did not apply: $1"; x_fail=1; rm -rf "$d"; return; fi
  red="$(x_fail=0; cc_t_docs "$d/1" "$d/2" "$d/3" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$d"
  [ "$red" = 1 ] && ok "mutant killed: $1" || { bad "mutant survived: $1"; x_fail=1; }
}
x_fail=0
cc_dmut "FR-016 the Confirm verify paragraph dropped" 1 's/\*\*Confirm verify\*\* (HEF-76/**Confirm** (HEF-76/'
cc_dmut "FR-016 the session-launch-confirm.sh row dropped" 1 '/^| 🧩 `session-launch-confirm\.sh` |/d'
cc_dmut "FR-016 the CHANGELOG entry moved out of [Unreleased]" 2 's/Confirm verify after a rework (HEF-76)/Confirm verify (HEF-76)/'
cc_dmut "FR-014 the merge form's confirm line dropped" 3 's/verified: confirm (/verified: (/g'
[ "$x_fail" -eq 0 ] && ok "docs: 4 mutants killed (confirm-verify/FR-016 confirm-verify/FR-014)"
rm -rf "$cc_t"
