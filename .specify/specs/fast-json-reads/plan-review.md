# Plan review log — fast-json-reads
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-28 — cap 3

## Round 1 — 2026-12-28 — REVISE_PLAN
decision: no
required: 1,2,3,4,5,6
optional: 7,8,9
1. Add a process budget for SC-001: the expected (not the bound) number of started programs per row sort and for the fixed part, counted from the sketches, times the rows of the generated ledger, times the measured price. If the sum is over 3 s, move fallback 5(a) or 5(b) into the plan proper and add its files and mutants to Affected Files.
2. Correct fallback 5(c): `bj_ledger` calls `ledger.sh list` once (hooks/board-json.sh:188). Either name a real board-side saving or drop (c). For any fallback that stays, list the files it edits and reconcile "`hooks/board-json.sh` … do not change".
3. Specify in Sketch 6 which `ur_dec`/`ur_sb` calls are compared: how a call under a staged fake (`us_fake`, `us_kind_swap`) is left out and counted as skipped, and that the old copy's run neither changes the fixture nor writes `$ur_t/err`.
4. Name the checks that cite `fast-json-reads/FR-006` (the board still reads through `list` and `decisions --json`, and refuses when either refuses) and `fast-json-reads/FR-007`.
5. Settle the shape of `au_glob_any` so that Sketch 4 and the mutant table agree, and show the one line that `smoke-autonomy-security.sh:406` and `:407` edit.
6. Add `smoke-autonomy-security2.sh:124` to "Mutants that move", or state that the `<<<"$vs") || return 1` line keeps its spelling inside `au_added_kind`.
7. [OPTIONAL] Give `has_question`, and the `kind` and `irreversible` reads of Sketch 5, the `cut` of `dc_fields` (NULs out, trailing line ends off). Let `lines` split a name or protected glob at a line end instead of dropping it. Add those rows to the table of SC-004.
8. [OPTIONAL] Either keep today's answer for a `reversible`/`channels` list with a non-string value after a matching one, or record in the spec that such a list now grants nothing.
9. [OPTIONAL] Add a mutant for the empty-value guard of `au_listed`, for the `lines` filter and for `pretty`.

## Round 2 — 2026-12-28 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5
1. Define `uf_compare` and `UR_PATH0` in `tests/smoke-ui-reads.sh` beside `ur_dec` and `ur_sb` (the file has about 453 code lines, so there is room). They then exist before the first call of parts 27, 27f and 27l. Have `ur_sb` compare only its `--json` calls. Make `uf_old` red unless each ui-reads part contributed at least one `same` (a count per part, or a floor), so a part whose calls were never compared cannot pass as "not 0".
2. Move the FR-005 rows of `uf_edges` and their mutants to a file named `*-security.sh`: two grants in one shell, the planted `AU_LK`/`AU_LREV`/`AU_GK`/`AU_GPOL`, the empty last command, the number as a command, and the line-end and non-string list values. Either `tests/smoke-autonomy-security2.sh` (its `au_uclass` already sources the two hook files alone) or a new `tests/smoke-ui-reads-speed-security.sh` sourced beside the speed part. Add it to Affected Files.
3. [OPTIONAL] In `action_pick`, test `($a.scope.kind // "" | cut) | IN("merge", "train")`. Today's `$(jq -r '.scope.kind // empty')` (ledger-reads.sh:280) drops trailing line ends, so a kind of `"merge\n"` is 3 today and would go to the classifier (kind 4 without a grant). Only a hand-edited action can hold it (ledger-actions.sh:96 refuses it at request).
4. [OPTIONAL] The plan says the three `def`s keep today's answer for every grant, but two cases differ. A list that is no list (`hosts` as a string) fails `au_lists` whole, so the classifier returns 1 where today only that one check fails. A host that holds a line end matches `dig` line by line today (ledger-autonomy-cmds.sh:112) and is dropped by `lines`. Both only ask more, and `au_validate` (ledger-autonomy.sh:85-99) refuses both at preview. Either add the two rows to the SC-004 table with the new answer written out, or say in Sketch 4 that these two now ask.
5. [OPTIONAL] FR-003 says a `kubectl get` starts a fixed number of extra processes. `au_secret_resource` (ledger-autonomy-cmds.sh:99), whose spelling the plan keeps, starts two `tr` per argument. Either note that in the plan and keep `uf_commands` on commands without it, or amend FR-003's wording.

## Round 3 — 2026-12-28 — APPROVE
decision: no
required: none
optional: 1,2,3,4,5,6
1. [OPTIONAL] In `action_pick`, look the entry up with `($a.entry | cut)`, and add a hand-edited `entry` ending in a line end to `uf_edges`.
2. [OPTIONAL] State in Sketch 3 that `dc_in_spec` still returns 1 when `DC_W` and `DC_TOP` are both empty, so the refusal does not rest on `[ -n "$4" ]` alone.
3. [OPTIONAL] Have `ur_compare` write a `differ` line (part and arguments) to `$ur_t/compared` instead of calling `ur_red` inside the capture, and make `uf_old` red on any such line.
4. [OPTIONAL] Give the comparison one self-check: run one `ur_dec` with `UR_OLD_HOOKS` pointing at an `ur_mut` copy whose output differs and expect a `differ`; the same for one row of `ug_table`.
5. [OPTIONAL] In step 0, also time `ledger.sh list` and the board without its `decisions` call on the generated ledger, so the 4 s target is known to be reachable before the work.
6. [OPTIONAL] Add a mutant "the lists not preloaded in `dc_prepare`", caught by a count nearer the budget's (for example at most 5 programs for an action in `uf_rows`), or note that only the printed time guards the preload.
