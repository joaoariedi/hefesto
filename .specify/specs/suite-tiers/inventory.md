# Inventory: suite-tiers (pre-split mutants)

- **Date:** 2026-12-21
- **Pre-split commit:** `00d20a9d25d016ac37e5b4775b679cf9ac1d550a` (branch `worktree-HEF-85`, before any test edit)
- **Scope:** `tests/smoke.sh` (7,194 lines) and every `tests/smoke-*.sh` part (40 files).
- **How counted:** file by file, reading the code around every candidate line. A mutant = a copy of a repository
  file (or an in-file pattern) changed by `sed`/edit, the fixture re-run against it, with a caught / survived /
  did-not-apply judgement. Shapes: helper calls, inline `sed … > copy; cmp -s … && bad; run; [ rc ] && bad`, loops
  over mutant lists (one row per list item, `:L#k`), and the mutants behind aggregate/folded `ok` lines (D12: an
  aggregate counting N mutants = N rows). Shams (`fw_live`) are rows labelled `sham: …`. "Mutation-checked: …"
  comments are not mutants.
- **Cross-check pattern:** non-comment lines matching `grep -nE 'mutant|mutation|_mut |sed .* > '` (whole-line
  comments `^\s*#` dropped). Per file: C (candidate lines) = I (lines attributed to an inventoried mutant: its call,
  sed, did-not-apply, survived or caught line outside a helper body) + E (excluded, each listed with its reason).
  Candidate lines inside a mutant helper's body are excluded as "helper definition". Mutants whose lines do not match
  the pattern still have rows. Each file's C was re-checked against
  `^[[:space:]]*([^#[:space:]].*)?(mutant|mutation|_mut |sed .* > )` (Grep count) — all 35 files with candidates match.
- **Columns:** target = the repo-relative file whose guard the mutant tests; other files edited = further files the
  same mutant changes (one-target rule, FR-007); fixture title = text of the nearest preceding `head_` call (a
  `head_` inside a function is named as such); state touched = restores / fixture state the block disturbs that later
  statements read (D11), `-` if none; judged-in-subshell = the survived/caught judgement runs inside `( … )` or
  `$( … )`; wholly-in-subshell = apply + run + judge all inside one (D13).
- **Row numbers:** per file from 1; `tests/smoke.sh` is listed in four line ranges, numbered `k.n` (range k).

## Mutants by file

### tests/smoke.sh lines 1–1800
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1.1 | tests/smoke.sh:1044 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 every heredoc body lexed as commands (ipg_mut) | `$ipg_md/g.sh` (mutant dir made :1036, removed :1050) | N | N |
| 1.2 | tests/smoke.sh:1045 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 ssh no longer marks the heredoc remote (ipg_mut) | `$ipg_md/g.sh` | N | N |
| 1.3 | tests/smoke.sh:1046 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 -u counted outside the runner's argv (ipg_mut) | `$ipg_md/g.sh` | N | N |
| 1.4 | tests/smoke.sh:1047 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 a package name read as a runner (ipg_mut) | `$ipg_md/g.sh` | N | N |
| 1.5 | tests/smoke.sh:1048 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 $(…) not lexed (ipg_mut) | `$ipg_md/g.sh` | N | N |
| 1.6 | tests/smoke.sh:1049 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #164 bash -c's string not lexed (ipg_mut) | `$ipg_md/g.sh`; `rm -rf "$ipg_md"` at :1050 after the last call | N | N |
| 1.7 | tests/smoke.sh:1086 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #171 a test path before the rm counted again | `$ipg_md` (2nd: hook links made :1085, removed :1094), `ipg_rc` | N | N |
| 1.8 | tests/smoke.sh:1090 | hooks/implement-phase-test-guard.sh | - | Implement-phase test guard | #171 fallback for an rm with no path removed | `$ipg_md/implement-phase-test-guard.sh`, `ipg_rc`; `rm -rf "$ipg_md"` :1094 | N | N |
| 1.9 | tests/smoke.sh:1364 | hooks/quality-before-commit.sh | - | Secrets gate (gitleaks generations) | old 'detect --staged -q' call back | `$gl_md` made + `gl_fake new` + clean stage at :1363 (read only by this mutant); `gl_fail` → folded ok :1388 | N | N |
| 1.10 | tests/smoke.sh:1367 | hooks/quality-before-commit.sh | - | Secrets gate (gitleaks generations) | scan runs outside the committed repo (cwd) | LEAK staged at :1366 — also read by behaviour `gl_cdash` :1373–1375, must stay outside; `gl_fail` | N | N |
| 1.11 | tests/smoke.sh:1381 | hooks/quality-before-commit.sh | - | Secrets gate (gitleaks generations) | #164 unresolved -C refusal disabled | `$gl_md/qbc.sh`, `gl_out`; `gl_fail` | N | N |
| 1.12 | tests/smoke.sh:1385 | hooks/quality-before-commit.sh | - | Secrets gate (gitleaks generations) | git -C no longer recognised | LEAK staged at :1384 (read only by this mutant); `gl_fail`; `rm -rf … "$gl_md"` :1387 | N | N |
| 1.13 | tests/smoke.sh:1425 | hooks/quality-before-commit.sh | - | Complexity delta gate | lizard SKIPPED advisory removed | `$cx_md` (made :1424, removed :1427), `cx_o`, global `rc` | N | N |
| 1.14 | tests/smoke.sh:1441 | hooks/host-limits.sh | - (qbc.sh is an unmodified copy in `$sk_md`, :1438) | Shellcheck that cannot run | could-not-check arm (exit 137) a finding again | `$sk_md` (made :1438, removed :1444), global `rc`; `sk_fail` → folded ok :1445 | N | N |
| 1.15 | tests/smoke.sh:1464 | hooks/quality-before-commit.sh | - | File length delta gate | crossing-500 check removed | a.py 501 staged at :1462 (read only by this mutant); `$fl_md` (made :1463, removed :1466); `fl_fail` → folded ok :1467 | N | N |

Counts (lines 1–1800): 15 mutants. Cross-check: 45 non-comment candidate lines (`grep -nE 'mutant|mutation|_mut |sed .* > '`, whole-line comments `^\s*#` dropped) = 27 attributed to inventoried mutants (:1044–1049, :1086, :1087, :1089, :1090, :1091, :1093, :1364, :1365, :1367, :1368, :1381, :1382, :1385, :1386, :1425, :1426, :1441, :1442, :1443, :1464, :1465) + 18 excluded.
Excluded: :1039 ipg_mut helper body (sed into copy; shared by rows 1.1–1.6); :1040 ipg_mut helper body (did-not-apply); :1042 ipg_mut helper body (survived/caught ok — see ok section); :1388 folded ok (behaviour + "3 mutations caught" — actually covers rows 1.9–1.12, 4 mutants); :1445 folded ok ("1 mutation caught"); :1467 folded ok ("1 mutation caught"); :1534 behaviour: speckit-helper `mutation-score` subcommand; :1535 behaviour text (mutation-score); :1536 behaviour (mutation-raise); :1537 behaviour (mutation-raise/score); :1538 behaviour (mutation-ratchet); :1539 behaviour (mutation-ratchet); :1540 behaviour (mutation-raise); :1541 behaviour (mutation-raise); :1542 behaviour (mutation-ratchet); :1544 behaviour ok (ratchet contract); :1545 behaviour (hef.mutate wiring grep); :1546 behaviour ok/bad (hef.mutate wiring).
Comment candidate lines dropped (not counted): :95, :319, :348, :643, :973, :1118, :1122, :1179, :1314, :1412, :1440, :1524, :1531.
Notes: mutants 1.7, 1.8, 1.13 print no ok when caught (silent; only `bad` on survival). The folded ok :1388 says "3 mutations caught" but four mutant blocks feed `gl_fail` (1.9–1.12; 1.11 added by #164).
### tests/smoke.sh lines 1801–3600
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 2.1 | tests/smoke.sh:2045 | hooks/ledger.sh | - | Session orchestration | intake: worker refusal removed | mutant clears HEF-10's intake block → re-block :2048; `lg_md2` mirror made at :2044 (mutant-only) | N | N |
| 2.2 | tests/smoke.sh:2049 | hooks/ledger.sh | - | Session orchestration | intake: --by no longer required | mutant clears HEF-10 → re-block :2055 (behaviour lines after read it) | N | N |
| 2.3 | tests/smoke.sh:2068 | hooks/ledger.sh | - | Session orchestration | intake: worker block-replacement guard removed | mutant blocks HEF-60 ci (HEF-60 not read later); :2067 cp/fallback mirror rebuild (mutant-only) | N | N |
| 2.4 | tests/smoke.sh:2071 | hooks/ledger.sh | - | Session orchestration | intake: unconditional lock removed | mutant blocks HEF-10 ci → re-block human:intake :2074 | N | N |
| 2.5 | tests/smoke.sh:2075 | hooks/ledger.sh | - | Session orchestration | intake: claim guard removed | mutant claims HEF-10 → `lg2_mk HEF-10 '.owner = null'` :2078 + re-block :2079 | N | N |
| 2.6 | tests/smoke.sh:2291 | hooks/session-launch.sh | - | Session orchestration | launcher HEFESTO_WORKER=1 env pair removed | `sl_md` mirror made at :2290 (also used by 2.7/2.8); :2292 rewrites project-status.json (same content as :2282) | N | N |
| 2.7 | tests/smoke.sh:2306 | hooks/session-launch.sh | - | Session orchestration | usd_cap defaults to 20 again (judged twice, cases a and b) | project-status.json set to usd_cap:null :2308, restored :2310 | N | N |
| 2.8 | tests/smoke.sh:2311 | hooks/session-launch.sh | - | Session orchestration | --max-budget-usd flag guard dropped | `rm -rf $sl_t $sl_cfg $sl_md` :2313 after it | N | N |
| 2.9 | tests/smoke.sh:2410 | hooks/ledger.sh | - | Session orchestration | orchestrate.plan_first ignored | `st_md` made :2409 (mutant-only); :2412 `mv $st_cfg.bak $st_cfg` restores the behaviour config set at :2406 (must stay outside) | N | N |
| 2.10 | tests/smoke.sh:2539 | hooks/ledger.sh | - | Session orchestration | intake dropped from the plan filter | `st_mutdir`/`SL_MUT`/`LG_MUT`/`st_mfail` set :2535-2536 (shared by 2.10–2.24) | N | N |
| 2.11 | tests/smoke.sh:2547 | hooks/ledger.sh | - | Session orchestration | deploy ordering → id order | interleaved fixture: :2543-2545 HEF-11 unblocked+merged, :2548 HEF-12 init/record/pr, :2549 behaviour check (st_mfail) — later rows read them | N | N |
| 2.12 | tests/smoke.sh:2552 | hooks/ledger.sh | - | Session orchestration | tasks dropped from the build filter | :2553 fixture-drift check (st_mfail) | N | N |
| 2.13 | tests/smoke.sh:2557 | hooks/ledger.sh | - | Session orchestration | PR-url test dropped from the deploy filter | :2556 parks HEF-12 (block ci), unparked :2567; :2558 drift check | N | N |
| 2.14 | tests/smoke.sh:2564 | hooks/ledger.sh | - | Session orchestration | deploy ordering max → min | :2561-2563 HEF-15 init/record/pr/human:merge + two real deploys (later rows read HEF-15/HEF-1); :2565 behaviour check | N | N |
| 2.15 | tests/smoke.sh:2568 | hooks/session-launch.sh | - | Session orchestration | deploy questions branch removed | :2567 unblock HEF-12; :2569 lg2_merge HEF-1 + `$sr_res`; mutant deploy rewrites HEF-1's block | N | N |
| 2.16 | tests/smoke.sh:2571 | hooks/session-launch.sh | - | Session orchestration | fixes bound -ge → -gt | :2572 lg2_merge HEF-1 + `$sr_res`; mutant deploy rewrites HEF-1 | N | N |
| 2.17 | tests/smoke.sh:2574 | hooks/session-launch.sh | - | Session orchestration | deploy pr.url refusal removed | :2575 `$sr_res`; mutant deploy runs on HEF-10 (adds a run) | N | N |
| 2.18 | tests/smoke.sh:2577 | hooks/session-launch.sh | - | Session orchestration | planned-entry prompt conditional removed | `st_dry` (dry run) | N | N |
| 2.19 | tests/smoke.sh:2579 | hooks/session-launch.sh | - | Session orchestration | mergeable-already-set guard removed | :2580 lg2_merge HEF-1 + `st_since`, :2581 `$sr_res`; mutant deploy rewrites HEF-1 | N | N |
| 2.20 | tests/smoke.sh:2583 | hooks/session-launch.sh | - | Session orchestration | hooks-rule append dropped | `st_dry` | N | N |
| 2.21 | tests/smoke.sh:2585 | hooks/session-launch.sh | - | Session orchestration | plan permission mode → acceptEdits (visibility check) | `st_dry` | N | N |
| 2.22 | tests/smoke.sh:2587 | hooks/session-launch.sh | - | Session orchestration | gh api rule added to a default allowlist (static grep) | `st_defaults` overwritten | N | N |
| 2.23 | tests/smoke.sh:2602 | hooks/session-launch.sh | - | Session orchestration | human-gate launch guard removed | :2596-2601 HEF-16/HEF-15 behaviour fixture + checks (st_mfail) precede it; :2603 `$sr_res`; :2606-2607 behaviour check; mutant implement may claim HEF-16 | N | N |
| 2.24 | tests/smoke.sh:2610 | hooks/session-launch.sh | - | Session orchestration | deploy-on-human:merge exception removed | :2611 `$sr_res`, :2612 re-block HEF-15 human:merge; `rm -rf $st_mutdir` :2615 | N | N |
| 2.25 | tests/smoke.sh:2638 | hooks/session-launch.sh | - | Session orchestration | deploy merge check removed | `dm_md` :2637; :2640 dm_pr 52 + merge HEF-52 (mutant-only fixture); `$sr_log` truncated :2641 | N | N |
| 2.26 | tests/smoke.sh:2663 | hooks/ledger.sh | - | Session orchestration | claim busy check removed | `cl_md` :2662 (also 2.27); mutant claims HEF-54 → released in-branch by `lg2 run` :2664 | N | N |
| 2.27 | tests/smoke.sh:2675 | hooks/ledger.sh | - | Session orchestration | verify claim exemption removed (no did-not-apply check) | on survival `lg2 run HEF-54` releases (in the bad branch); `rm -rf $cl_md` :2678 | N | N |
| 2.28 | tests/smoke.sh:2710 | hooks/session-launch.sh | - | Session orchestration | daily cap >= → > | `cp_md` :2702 (shared by 2.28–2.32); mutant launches HEF-81 (`$sr_res`, `$sr_log`) | N | N |
| 2.29 | tests/smoke.sh:2717 | hooks/session-launch.sh | - | Session orchestration | daily cap defaults to 100 again | config from cp_set :2715 (behaviour); mutant may launch HEF-84 | N | N |
| 2.30 | tests/smoke.sh:2718 | hooks/session-launch.sh | - | Session orchestration | DAILY_CAP guard neutralised | same config; HEF-84 | N | N |
| 2.31 | tests/smoke.sh:2722 | hooks/session-launch.sh | - | Session orchestration | both-caps rule never hits | config from cp_set :2720 (behaviour) | N | N |
| 2.32 | tests/smoke.sh:2725 | hooks/session-launch.sh | - | Session orchestration | budget subtype test removed | :2724 `cp $cp_cfg.bak $cp_cfg` (config reset read only by this mutant); :2727 mv restore + `rm -rf $cp_md` | N | N |
| 2.33 | tests/smoke.sh:2760 | hooks/session-start-context.sh | - | Session orchestration | human:merge dropped from the warning any-check | `ss_md` :2759, removed :2763 | N | N |
| 2.34 | tests/smoke.sh:2789 | hooks/session-start-context.sh | - | Session orchestration | string guard on pane kinds removed | `ss_md` :2788 (shared 2.34–2.36); reads numeric-kind config written :2785; :2792 rm of `ss_mut2` + project-status.json | N | N |
| 2.35 | tests/smoke.sh:2794 | hooks/session-start-context.sh | - | Session orchestration | default panes map emptied | :2796 rm project-status.json | N | N |
| 2.36 | tests/smoke.sh:2801 | hooks/session-start-context.sh | - | Session orchestration | object guard family removed | :2803 writes project-status.json (panes "oops"), :2806 rm | N | N |
| 2.37 | tests/smoke.sh:3163#1 | hooks/pr-watch.sh | - | PR babysitter | gh hint read with stderr (headRefOid 2>&1) | pw_hint_case sets pw_checks PASS / pw_view CLEAN / `$pw_bin/hint` / posted; `rm -f $pw_bin/pw-mut.sh` :3168 | N | N |
| 2.38 | tests/smoke.sh:3163#2 | hooks/pr-watch.sh | - | PR babysitter | gh_url grep removed | same as 2.37 | N | N |
| 2.39 | tests/smoke.sh:3220 | hooks/pr-watch.sh | - | PR babysitter | HTML-comment strip removed | `pw_mutdir`/`PW_MUT`/`pw_mfail` :3217 (shared 2.39–2.50) | N | N |
| 2.40 | tests/smoke.sh:3222 | hooks/pr-watch.sh | - | PR babysitter | marker filter removed | - | N | N |
| 2.41 | tests/smoke.sh:3224 | hooks/pr-watch.sh | - | PR babysitter | gitleaks call removed | `: > $pw_bin/posted` :3224 (move inside) | N | N |
| 2.42 | tests/smoke.sh:3226 | hooks/pr-watch.sh | - | PR babysitter | static token: `gh pr merge` appended (judges the suite's static grep :3209-3211; cp+printf, no did-not-apply check) | `pw_code`/`pw_hits` overwritten | N | N |
| 2.43 | tests/smoke.sh:3229 | hooks/pr-watch.sh | - | PR babysitter | cancel dropped from the fail set | pw_checks CANCEL :3229 → restore `pw_checks "$PW_PASS"` :3231 | N | N |
| 2.44 | tests/smoke.sh:3232 | hooks/pr-watch.sh | - | PR babysitter | CI-config list emptied | - | N | N |
| 2.45 | tests/smoke.sh:3234 | hooks/pr-watch.sh | - | PR babysitter | head=main check removed | pw_view main :3234 → restore pw_view CLEAN :3236 | N | N |
| 2.46 | tests/smoke.sh:3237 | hooks/pr-watch.sh | - | PR babysitter | ledger-id miss code 3 → 1 | - | N | N |
| 2.47 | tests/smoke.sh:3239 | hooks/pr-watch.sh | - | PR babysitter | fixes regex loosened | - | N | N |
| 2.48 | tests/smoke.sh:3241 | hooks/pr-watch.sh | - | PR babysitter | ancestor check removed | pw_view other oid :3241 → restore :3243 | N | N |
| 2.49 | tests/smoke.sh:3244 | hooks/pr-watch.sh | - | PR babysitter | comments-page guard removed | threads.json truncated-page fixture :3245 → restore `cp threads.keep` :3247 | N | N |
| 2.50 | tests/smoke.sh:3249 | hooks/pr-watch.sh | - | PR babysitter | behind verdict removed | pw_view BEHIND :3249 → restore pw_view CLEAN :3251; `rm -rf … $pw_mutdir` :3253 | N | N |
| 2.51 | tests/smoke.sh:3348 | hooks/ledger.sh | - | Ledger home (hefesto 9) | list made a writer | `lh_md` links :3347; `lh_r2` repo made :3349 (mutant-only) | N | N |
| 2.52 | tests/smoke.sh:3351 | hooks/board-lib.sh | - | Ledger home (hefesto 9) | live-lease refusal removed | :3351 also `cp $LG lh_md/ledger.sh` (resets 2.51's mutant); `lh_m4` made + lease touched :3353 (mutant-only) | N | N |
| 2.53 | tests/smoke.sh:3355 | hooks/board-lib.sh | - | Ledger home (hefesto 9) | reappeared-ledger stop removed | runs on shared fixture `lh_m`; cleanup :3358 | N | N |
| 2.54 | tests/smoke.sh:3390 | hooks/ledger.sh | - | Ledger surfaces | handoff inner run unmarked (HEF-27 FR-010) | `ls_hm` :3389; `lsl init HM-9` :3392 (mutant-only); rm `ls_hm` on :3393 | N | N |
| 2.55 | tests/smoke.sh:3494 | hooks/ledger.sh | - | Ledger surfaces | handoff blocked-entry refusal removed | `ls_md`/`LSL_MUT`/`ls_mfail` :3491 (shared 2.55–2.68); HM-1 init + block ci | N | N |
| 2.56 | tests/smoke.sh:3496 | hooks/ledger.sh | - | Ledger surfaces | handoff owned refusal removed | HM-2 init + claim | N | N |
| 2.57 | tests/smoke.sh:3498 | hooks/ledger.sh | - | Ledger surfaces | handoff URL check removed | HM-3 init | N | N |
| 2.58 | tests/smoke.sh:3500 | hooks/ledger.sh | - | Ledger surfaces | handoff main refusal removed | HM-4 init; `git checkout main` :3500 → restore `checkout feature/x` :3501 | N | N |
| 2.59 | tests/smoke.sh:3502 | hooks/ledger.sh | - | Ledger surfaces | handoff past-pr refusal removed | HM-5 init + phase released | N | N |
| 2.60 | tests/smoke.sh:3504 | hooks/ledger.sh | - | Ledger surfaces | publish hash check removed | TODO.md edited + HEF-10 block human:merge :3505 → TODO.md restored :3507 (HEF-10 block stays) | N | N |
| 2.61 | tests/smoke.sh:3508 | hooks/ledger.sh | - | Ledger surfaces | publish-off check removed | project-status.json publish:false + HM-6 :3509 → config restored :3511 | N | N |
| 2.62 | tests/smoke.sh:3512 | hooks/ledger.sh | - | Ledger surfaces | publish unchanged check removed | - | N | N |
| 2.63 | tests/smoke.sh:3514 | hooks/board-mark.sh | - | Ledger surfaces | mark replace-not-stack removed | mutated ls_md/board-mark.sh copy stays mutated; TODO.md marker → restored by real `--mark HEF-7 🔨` :3517 | N | N |
| 2.64 | tests/smoke.sh:3518 | hooks/ledger.sh | - | Ledger surfaces | escalate threshold removed | lsset HEF-11 since=1h :3519 (read by 2.68 which resets it) | N | N |
| 2.65 | tests/smoke.sh:3522 | hooks/ledger.sh | - | Ledger surfaces | escalate human-only filter removed | :3520 HEF-10 block ci + since; :3521 fixture-drift check (ls_mfail) | N | N |
| 2.66 | tests/smoke.sh:3524 | hooks/ledger.sh | - | Ledger surfaces | escalate record filter removed | :3523 real `escalate --record HEF-7` (mutant-only setup; 2.67 resets) | N | N |
| 2.67 | tests/smoke.sh:3525 | hooks/ledger.sh | - | Ledger surfaces | escalate path-by-kind for human:merge removed | lsset HEF-7 escalated=null :3525 | N | N |
| 2.68 | tests/smoke.sh:3527 | hooks/ledger.sh | - | Ledger surfaces | escalate 200-char cap removed | lsset HEF-11 since=8h :3527; `rm -rf … $ls_md` :3530 | N | N |

Counts (lines 1801–3600): 68 mutants. Cross-check: C=136 non-comment candidate lines (`grep -nE 'mutant|mutation|_mut |sed .* > '`, whole-line comments `^\s*#` dropped; 12 comment lines dropped: 1900 1953 2299 2300 2605 2755 2787 2793 2799 2919 3346 3388) = I 123 attributed to inventoried mutants + E 13 excluded.
Excluded: :2301 helper definition (sl_cap_mut); :2303 helper definition (sl_cap_mut); :2537 helper definition (st_mut); :2538 helper definition (st_lmut); :2703 helper definition (cp_mut); :3218 helper definition (pw_mut); :3492 helper definition (lsmut); :3105 behaviour fixture sed (threads.json truncated comments page); :3108 behaviour fixture sed (threads.json HTML comment with '>'); :2652 folded ok line ("1 mutation caught"); :2688 folded ok line ("2 mutations caught"); :2729 folded ok line ("7 HEF-19 mutations caught"); :3359 folded ok line ("3 mutations caught").
Notes: mutants without a candidate-pattern match on their apply line (counted via their judge lines): 2.10–2.14 (`st_lmut`), 2.34–2.36 (`sed_i`), 2.42 (cp+printf), 2.55–2.68 except 2.63 (`lsmut`). Silent folds (mutant verdicts feed a behaviour-only ok): lg_fail → :2136 (2.1–2.5), sl_fail → :2314 (2.6–2.8), st_fail → :2532 (2.9), ss_fail → :2808 (2.33–2.36), pw_fail → :3214 (2.37–2.38), ls_fail → :3400 (2.54).
### tests/smoke.sh lines 3601–5400
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 3.1 | tests/smoke.sh:3648 | hooks/speckit-helper.sh | - | Dependency audit | requirements option-line skip removed (dpmut) | reads dp_t fixture set up at :3647 (outside any block; :3649 behaviour reads it too) | N | N |
| 3.2 | tests/smoke.sh:3650 | hooks/speckit-helper.sh | - | Dependency audit | empty-record filter removed (dpmut) | - | N | N |
| 3.3 | tests/smoke.sh:3651 | hooks/speckit-helper.sh | - | Dependency audit | // indirect skip removed (dpmut; judged :3652) | - | N | N |
| 3.4 | tests/smoke.sh:3653 | hooks/speckit-helper.sh | - | Dependency audit | npm sections narrowed (dpmut) | - | N | N |
| 3.5 | tests/smoke.sh:3656 | hooks/speckit-helper.sh | - | Dependency audit | valid-exit gate removed (dpmut; judged :3657) | stub osv-scanner exit 128 at :3655 (re-stubbed at :3659) | N | N |
| 3.6 | tests/smoke.sh:3661 | hooks/speckit-helper.sh | - | Dependency audit | numbers check removed (dpmut; judged :3662) | stubs npm/osv-scanner at :3659 shared with behaviour check :3660 | N | N |
| 3.7 | tests/smoke.sh:3664 | hooks/quality-before-commit.sh | - | Dependency audit | hook added-only filter removed (inline cp :3663 + sed_i; judged :3666) | :3665 resets dp_t index and stages package.json | N | N |
| 3.8 | tests/smoke.sh:3669 | hooks/speckit-helper.sh | - | Dependency audit | [project]-only table check removed (dpmut, dpx) | reads dp_x rewritten at :3667 (fixture for :3669–3674) | N | N |
| 3.9 | tests/smoke.sh:3670 | hooks/speckit-helper.sh | - | Dependency audit | array end tested on raw line (dpmut, dpx) | - | N | N |
| 3.10 | tests/smoke.sh:3671 | hooks/speckit-helper.sh | - | Dependency audit | dev/build sections dropped (dpmut, dpx) | - | N | N |
| 3.11 | tests/smoke.sh:3672 | hooks/speckit-helper.sh | - | Dependency audit | block-form // indirect skip removed (dpmut, dpx) | - | N | N |
| 3.12 | tests/smoke.sh:3673 | hooks/speckit-helper.sh | - | Dependency audit | CRLF strip removed (dpmut, dpx) | - | N | N |
| 3.13 | tests/smoke.sh:3674 | hooks/speckit-helper.sh | - | Dependency audit | toplevel cd removed (dpmut, dpx) | - | N | N |
| 3.14 | tests/smoke.sh:3803 | hooks/session-launch.sh | - | Item kinds | SKIPPED counted as a verdict (inline cp+sed_i; judged :3808) | creates HEF-26 entry, appends TODO.md, overwrites $ik_res (:3805–3807) | N | N |
| 3.15 | tests/smoke.sh:3809 | hooks/session-launch.sh | - | Item kinds | kind-gate synthesis removed (no did-not-apply check; judged :3813) | creates HEF-27 entry, appends TODO.md, overwrites $ik_res (:3810–3812) | N | N |
| 3.16 | tests/smoke.sh:3814 | hooks/status-board.sh | - | Item kinds | kind scan limited to first token (judged :3816) | - | N | N |
| 3.17 | tests/smoke.sh:3817 | hooks/ledger.sh | - | Item kinds | init kind validation removed (no did-not-apply check; judged :3818) | mutant may create HEF-31 entry in ik_t | N | N |
| 3.18 | tests/smoke.sh:3819 | hooks/session-launch.sh | - | Item kinds | KIND_RULE dropped from resume prompt (judged :3821–3822) | - | N | N |
| 3.19 | tests/smoke.sh:3823 | hooks/status-board.sh | - | Item kinds | VS16 strip removed (judged :3825) | - | N | N |
| 3.20 | tests/smoke.sh:3827 | hooks/board-mark.sh | - (also copies status-board.sh unmutated) | Item kinds | --was guard removed (judged :3830) | mutant rewrites HEF-23's mark in ik_t/tasks/TODO.md; :3829 behaviour mark precedes it | N | N |
| 3.21 | tests/smoke.sh:3936 | hooks/speckit-helper.sh | - | Plan arena | Disagreements parse dropped (armut) | - | N | N |
| 3.22 | tests/smoke.sh:3939 | hooks/speckit-helper.sh | - | Plan arena | one-digit Disagreements regex (armut) | - | N | N |
| 3.23 | tests/smoke.sh:3941 | hooks/speckit-helper.sh | - | Plan arena | one-digit citation regex (armut) | - | N | N |
| 3.24 | tests/smoke.sh:3943 | hooks/speckit-helper.sh | - | Plan arena | footer grep loosened (armut) | :3944 strips footer from research.md; restored :3946 | N | N |
| 3.25 | tests/smoke.sh:3947 | hooks/speckit-helper.sh | - | Plan arena | consistency check dropped (armut) | :3948 sets disagreements=3 in research.md; restored :3950 | N | N |
| 3.26 | tests/smoke.sh:3951 | hooks/speckit-helper.sh | - | Plan arena | line-count test dropped (armut) | - | N | N |
| 3.27 | tests/smoke.sh:4076 | hooks/arena-run.sh | - | Provider runners | worker refusal removed (prm) | - | N | N |
| 3.28 | tests/smoke.sh:4078 | hooks/arena-run.sh | - | Provider runners | host check removed (prm) | chmod 555 $pr_home, restored 755 on :4079 | N | N |
| 3.29 | tests/smoke.sh:4080 | hooks/arena-run.sh | - | Provider runners | codex --sandbox read-only removed (prm) | :4081 truncates $pr_log | N | N |
| 3.30 | tests/smoke.sh:4083 | hooks/arena-run.sh | - | Provider runners | aws-arena refusal removed (prm) | - | N | N |
| 3.31 | tests/smoke.sh:4085 | hooks/arena-run.sh | - | Provider runners | codex stdout relayed (prm) | - | N | N |
| 3.32 | tests/smoke.sh:4087 | hooks/arena-run.sh | - | Provider runners | '://' model refusal removed (prm) | :4088 prc rewrites project-status.json, restored same line | N | N |
| 3.33 | tests/smoke.sh:4090 | hooks/arena-run.sh | - | Provider runners | empty-answer check removed (prm) | - | N | N |
| 3.34 | tests/smoke.sh:4277 | hooks/ledger.sh | - | Branch model | origin/ merge target dropped (bmm) | bm_merged HEF-30 deletes refs/heads/dev — later rows rely on it (:4287–4288) | N | N |
| 3.35 | tests/smoke.sh:4279 | hooks/ledger.sh | - | Branch model | rc 4 folded into 'not merged' (bmm) | bmc integration qa (restored bmc :4281); HEF-31 entry | N | N |
| 3.36 | tests/smoke.sh:4282 | hooks/ledger.sh | - | Branch model | environments[0] check removed (bmm) | bmc environments config (restored :4284) | N | N |
| 3.37 | tests/smoke.sh:4285 | hooks/ledger.sh | - | Branch model | protected glob match removed (bmm) | HEF-32 entry | N | N |
| 3.38 | tests/smoke.sh:4290 | hooks/ledger.sh | - | Branch model | final-branch guard removed (bmm; fixture check :4291) | :4289 creates branch HEF-D; HEF-33 entry | N | N |
| 3.39 | tests/smoke.sh:4293 | hooks/board-lib.sh | - | Branch model | branches parse check removed (bmm) | :4294 writes unparseable project-status.json (restored bmc :4296); HEF-41 entry | N | N |
| 3.40 | tests/smoke.sh:4297 | hooks/session-launch.sh | - | Branch model | PR --base gate removed (bmm) | bmc '' (restored :4299) | N | N |
| 3.41 | tests/smoke.sh:4301 | hooks/ledger.sh | - | Branch model | merge-evidence call in advance removed (bmm; fixture check :4302) | bmc integration dev (restored :4304); HEF-37 entry | N | N |
| 3.42 | tests/smoke.sh:4304 | hooks/ledger.sh | - | Branch model | where's ghost-branch refusal removed (bmm) | bmc "$BM_FULL" on same line | N | N |
| 3.43 | tests/smoke.sh:4306 | hooks/session-launch.sh | - | Branch model | verifier diff base hard-coded to main (bmm) | - | N | N |
| 3.44 | tests/smoke.sh:4308 | hooks/pr-watch.sh | - | Branch model | push:false branch removed (bmm) | - | N | N |
| 3.45 | tests/smoke.sh:4311 | hooks/speckit-helper.sh | - | Branch model | pr_base integration base removed (bmm) | :4312 checks out HEF-N in bm_r | N | N |
| 3.46 | tests/smoke.sh:4313 | hooks/speckit-helper.sh | - | Branch model | newest merge-base replaced by local-first (bmm) | :4314 checks out HEF-S and moves dev to HEF-1 | N | N |
| 3.47 | tests/smoke.sh:4316 | hooks/speckit-helper.sh | - | Branch model | --configured gate removed (bmm; behaviour check :4317) | bmc '' (restored :4320); checkout HEF-1 :4319 | N | N |
| 3.48 | tests/smoke.sh:4321 | hooks/merge-tree-probe.sh | - | Branch model | probe integration base removed (bmm) | :4322 checks out HEF-P, back to HEF-1 :4323 | N | N |
| 3.49 | tests/smoke.sh:4444 | hooks/ledger.sh | - | External board | per-repo next filter removed (ebm) | relies on OPS-1 claim :4441; :4446 claims UI-1 after | N | N |
| 3.50 | tests/smoke.sh:4571 | hooks/board-lib.sh | - | External board | board pointer ignored (ebm) | - | N | N |
| 3.51 | tests/smoke.sh:4576 | hooks/board-lib.sh | - | External board | central ledger dir removed (ebm) | mutant writes MUT-2 into ops's own ledger | N | N |
| 3.52 | tests/smoke.sh:4580 | hooks/status-board.sh | - | External board | two-repo refusal removed (ebm) | - | N | N |
| 3.53 | tests/smoke.sh:4584 | hooks/session-launch.sh | - | External board | cd "$TOP" before new-worktree launch removed (ebm) | :4587 inits UI-9 and appends TODO.md (fixture inside the mutant run) | N | N |
| 3.54 | tests/smoke.sh:4590 | hooks/board-lib.sh | - | External board | main-worktree resolution removed (ebm) | - | N | N |
| 3.55 | tests/smoke.sh:4594 | hooks/board-lib.sh | - | External board | --configured reads project_config (ebm; behaviour check :4597) | - | N | N |
| 3.56 | tests/smoke.sh:4601 | hooks/ledger.sh | - | External board | merge-check cd removed (ebm) | reads MUT-8 fixture from :4600; :4603 behaviour unblocks MUT-8 after | N | N |
| 3.57 | tests/smoke.sh:4605 | hooks/status-board.sh | - | External board | routing on raw body, comments not stripped (ebm) | - | N | N |
| 3.58 | tests/smoke.sh:4608 | hooks/ledger.sh | - | External board | empty --repo refusal removed (ebm) | - | N | N |
| 3.59 | tests/smoke.sh:5183 | install.sh | - | Install wizard | 1 dry-run writes (iw_mut) | own home, rm :5184 | N | N |
| 3.60 | tests/smoke.sh:5187 | install.sh | - | Install wizard | 2 clone counted as a profile (iw_mut) | home from :5186 shared with 3.61, rm :5191 | N | N |
| 3.61 | tests/smoke.sh:5189 | install.sh | - | Install wizard | 3 backup dir counted as a profile (iw_mut) | home from :5186 (rm :5191) | N | N |
| 3.62 | tests/smoke.sh:5193 | install.sh | - | Install wizard | 4 .mine overwritten (iw_mut) | own home, rm :5194 | N | N |
| 3.63 | tests/smoke.sh:5196 | install.sh | - | Install wizard | 5 write through symlinked CLAUDE.md (iw_mut) | own home, rm :5197 | N | N |
| 3.64 | tests/smoke.sh:5199 | install.sh | - | Install wizard | 6 delete instead of move (iw_mut) | own home, rm :5201 | N | N |
| 3.65 | tests/smoke.sh:5203 | install.sh | - | Install wizard | 7 no-tty run takes the default (iw_mut) | IW_ENV set :5204 (reset :5308); rm :5205 | N | N |
| 3.66 | tests/smoke.sh:5207 | install.sh | - | Install wizard | 8 main clone downgraded to the tag (iw_mut) | own home, rm :5208 | N | N |
| 3.67 | tests/smoke.sh:5210 | install.sh | - | Install wizard | 9 per-profile CLAUDE_CONFIG_DIR dropped (iw_mut) | own home, rm :5213 | N | N |
| 3.68 | tests/smoke.sh:5215 | install.sh | - | Install wizard | 10 dirty-clone stop removed (iw_mut) | own home, rm :5216 | N | N |
| 3.69 | tests/smoke.sh:5218 | install.sh | - | Install wizard | 11 pt/en parity: msg_pt found_header deleted (iw_mut) | - | N | N |
| 3.70 | tests/smoke.sh:5221 | install.sh | - | Install wizard | 12 shared legacy folder (iw_mut) | iw_lclone home shared with 3.71, rm :5226 | N | N |
| 3.71 | tests/smoke.sh:5225 | install.sh | - | Install wizard | 13 shipped-blob test for legacy files (iw_mut) | reuses home from :5221, rm :5226 | N | N |
| 3.72 | tests/smoke.sh:5228 | install.sh | - | Install wizard | 14 no temp clone (iw_mut) | IW_ENV set :5229; rm :5230 | N | N |
| 3.73 | tests/smoke.sh:5232 | install.sh | - | Install wizard | 15 detached-commit check removed (iw_mut) | iw_head; rm :5233 | N | N |
| 3.74 | tests/smoke.sh:5235 | install.sh | - | Install wizard | 16 previous-copy blob rule → first-line rule (iw_mut) | own home (:5236), rm :5238 | N | N |
| 3.75 | tests/smoke.sh:5240 | install.sh | - | Install wizard | 17 quoted ${t//…/"$a"} replacement (iw_mut) | IW_ENV set :5241; rm :5243 | N | N |
| 3.76 | tests/smoke.sh:5245 | install.sh | - | Install wizard | 18 linked rule file written through (iw_mut) | own home, rm :5247 | N | N |
| 3.77 | tests/smoke.sh:5249 | install.sh | - | Install wizard | 19 linked shipped CLAUDE.md written through (iw_mut) | own home, rm :5251 | N | N |
| 3.78 | tests/smoke.sh:5253 | install.sh | - | Install wizard | 20 no-upstream main_diverged stop removed (iw_mut) | iw_head; rm :5256 | N | N |
| 3.79 | tests/smoke.sh:5260#1 | install.sh | - | Install wizard | 21 dry-run bypass: rules cp (loop, iw_upgrade) | own home per item, rm :5266 | N | N |
| 3.80 | tests/smoke.sh:5260#2 | install.sh | - | Install wizard | 22 dry-run bypass: import cp (loop, iw_upgrade) | own home, rm :5266 | N | N |
| 3.81 | tests/smoke.sh:5260#3 | install.sh | - | Install wizard | 23 dry-run bypass: .mine mv (loop, iw_upgrade) | own home, rm :5266 | N | N |
| 3.82 | tests/smoke.sh:5260#4 | install.sh | - | Install wizard | 24 dry-run bypass: checkout (loop, iw_upgrade) | own home, rm :5266 | N | N |
| 3.83 | tests/smoke.sh:5260#5 | install.sh | - | Install wizard | 33 dry-run bypass: plain-cp CLAUDE.md (loop, iw_cloned) | own home, rm :5266 | N | N |
| 3.84 | tests/smoke.sh:5269 | install.sh | - | Install wizard | 25 env -u removed for the default profile (iw_mut) | IW_ENV+= :5269; rm :5272 | N | N |
| 3.85 | tests/smoke.sh:5274#1 | install.sh | - | Install wizard | 26 verify returns 0 (loop) | own home, rm :5276 | N | N |
| 3.86 | tests/smoke.sh:5274#2 | install.sh | - | Install wizard | 27 main ignores verify (loop) | own home, rm :5276 | N | N |
| 3.87 | tests/smoke.sh:5274#3 | install.sh | - | Install wizard | 28 disabled not counted (loop) | own home, rm :5276 | N | N |
| 3.88 | tests/smoke.sh:5279#1 | install.sh | - | Install wizard | 29 wrong-remote stop removed (loop) | own home, rm :5281 | N | N |
| 3.89 | tests/smoke.sh:5279#2 | install.sh | - | Install wizard | 30 remote_ok accepts any URL (loop) | own home, rm :5281 | N | N |
| 3.90 | tests/smoke.sh:5284 | install.sh | - | Install wizard | 31 not-a-git-clone stop removed (iw_mut) | IW_H and IW_ENV set :5284; rm :5286 | N | N |
| 3.91 | tests/smoke.sh:5288 | install.sh | - | Install wizard | 32 old-plugin removal's marketplace backup removed (iw_mut) | IW_ENV+= :5292; rm :5295 | N | N |
| 3.92 | tests/smoke.sh:5297 | install.sh | - | Install wizard | 34 repoint_profile's backup removed (iw_mut, iw_rp_alone) | rm :5299 | N | N |
| 3.93 | tests/smoke.sh:5301 | install.sh | - | Install wizard | 35 installed_plugins.json backup removed (iw_mut) | IW_ENV+= :5304; rm :5306 | N | N |
| 3.94 | tests/smoke.sh:5339 | install.sh | - | Install wizard | plain timeout without --foreground hangs on a tty (iw_mut; only when timeout(1) exists — platform skip; did-not-apply feeds iw_mfail after its ok :5307 already printed) | own home, rm :5341 | N | N |

Counts (lines 3601–5400): 94 mutants. Cross-check: 164 non-comment candidate lines (`grep -nE 'mutant|mutation|_mut |sed .* > '`, whole-line comments `^\s*#` dropped: :4189 :4190 :4352 :4443 :4760 :5178 :5179 :5337) = 154 attributed to inventoried mutants + 10 excluded.
Excluded: :3646 helper definition (dpmut); :3935 helper definition (armut); :4075 helper definition (prm); :4267 helper definition (bmm header); :4270 helper definition (bmm did-not-apply); :4358 helper definition (ebm did-not-apply); :4985 iw_parity helper (`sed '$d' … > fn.sh` strips main; not a mutant); :5181 helper definition (iw_mut); :5395 helper definition (lv_mut header; its calls are after :5400); :5396 helper definition (lv_mut body).
### tests/smoke.sh lines 5401–7194
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 4.1 | tests/smoke.sh:5420 | hooks/status-board.sh | - | Lanes v2 | --item-rfc '..' text check removed | lv_restore same line | N | N |
| 4.2 | tests/smoke.sh:5429 | hooks/status-board.sh | - | Lanes v2 | --item-rfc symlink check removed | lv_restore same line | N | N |
| 4.3 | tests/smoke.sh:5431 | hooks/status-board.sh | - | Lanes v2 | --item-rfc physical containment removed | lv_restore same line | N | N |
| 4.4 | tests/smoke.sh:5462 | hooks/ledger-lanes.sh | - | Lanes v2 | person gate on plan approval removed | lv_reset (LV-1) before; mutant may approve LV-1 | N | N |
| 4.5 | tests/smoke.sh:5464 | hooks/ledger.sh | - | Lanes v2 | never-replaced human:plan-approval rule removed | lv_reset before; LV-1 may be re-blocked ci | N | N |
| 4.6 | tests/smoke.sh:5467 | hooks/ledger.sh | - | Lanes v2 | plan-review exit guard removed | :5466 lv_reset + LV-1 blocked_on null (mutant-only setup); LV-1 advanced | N | N |
| 4.7 | tests/smoke.sh:5469 | hooks/ledger-lanes.sh | - | Lanes v2 | approval's RFC hash comparison removed | lv_reset + rfc1.bak backup + RFC drift same line; RFC restored by mv at :5471 (outside) | N | N |
| 4.8 | tests/smoke.sh:5473 | hooks/session-launch.sh | - | Lanes v2 | RFC drift check removed (implement) | :5472 LV-1 approved + drift same line; lv_log truncated; mutant launches LV-1 | N | N |
| 4.9 | tests/smoke.sh:5481 | hooks/session-launch.sh | - | Lanes v2 | plan_review human branch removed | mutant plan run of LV-4 changes LV-4 | N | N |
| 4.10 | tests/smoke.sh:5491 | hooks/ledger.sh | - | Lanes v2 | no-plan check on approval block removed | LV-5 blocked by mutant; lv_set at :5493 clears | N | N |
| 4.11 | tests/smoke.sh:5500 | hooks/session-launch.sh | - (two sites, same file) | Lanes v2 | both human-gate checks removed | lv5.json backup :5501; mutant really launches (worktree+branch LV-5, entry) — undone at :5503 (outside, must move in) | N | N |
| 4.12 | tests/smoke.sh:5508 | hooks/session-launch.sh | - | Lanes v2 | planned-item check removed | LV-5 pin re-taken by mutant; :5510 re-records | N | N |
| 4.13 | tests/smoke.sh:5517 | hooks/ledger-lanes.sh | - | Lanes v2 | approval's tasks.md check removed | LV-5 approved under mutant | N | N |
| 4.14 | tests/smoke.sh:5523 | hooks/launch-item.sh | - | Lanes v2 | 100 KB RFC cap raised | restore names session-launch.sh, so the launch-item.sh mutant stays in $lv_md until :5527 overwrites it | N | N |
| 4.15 | tests/smoke.sh:5527 | hooks/launch-item.sh | - | Lanes v2 | RFC comment strip reverted to [^>]* | restore names session-launch.sh: launch-item.sh mutant stays in $lv_md (row 4.16 runs on top of it) until rm -rf at :5559 | N | N |
| 4.16 | tests/smoke.sh:5529 | hooks/session-launch.sh | - | Lanes v2 | RFC-is-data sentence removed | runs with 4.15's launch-item.sh mutant still in $lv_md | N | N |
| 4.17 | tests/smoke.sh:5554 | hooks/context-gauge.sh | - | Lanes v2 | gauge -ge → -gt (inline sed, no did-not-apply check) | writes $lv_bin/gauge-mut.sh | N | N |
| 4.18 | tests/smoke.sh:5645 | hooks/hefesto-setup.sh | - | Lanes v3 | setup basename check removed | mutant written to $REPO/hooks/.smoke-mut-setup.sh; L3F rewritten; l3_su_restore + --forget-commands same line | N | N |
| 4.19 | tests/smoke.sh:5654 | hooks/hefesto-setup.sh | - | Lanes v3 | stale-exclusion filter removed | $REPO/hooks/.smoke-mut-setup.sh; L3F, cp own.json same line | N | N |
| 4.20 | tests/smoke.sh:5656 | hooks/hefesto-setup.sh | - | Lanes v3 | autoAllowBashIfSandboxed false no longer written | $REPO/hooks/.smoke-mut-setup.sh; L3F, cp own.json same line | N | N |
| 4.21 | tests/smoke.sh:5658 | hooks/hefesto-setup.sh | - | Lanes v3 | unsafe roots no longer skipped | $REPO/hooks/.smoke-mut-setup.sh; L3F rewritten (not restored; :5661 rm -f L3F) | N | N |
| 4.22 | tests/smoke.sh:5671 | hooks/hefesto-setup.sh | - | Lanes v3 | gaugeours always false | :5672 writes L3F (mutant-only); mutant setup rewrites L3F | N | N |
| 4.23 | tests/smoke.sh:5683 | hooks/hefesto-setup.sh | - | Lanes v3 | user-settings grants no longer read | $l3_home/.claude/settings.json grant from :5681 (shared with behaviour) | N | N |
| 4.24 | tests/smoke.sh:5691 | hooks/hefesto-setup.sh | - | Lanes v3 | grant-inside-the-root rule removed | :5690 writes grant settings.json (mutant-only); rm at :5693 | N | N |
| 4.25 | tests/smoke.sh:5709 | hooks/context-gauge.sh | - | Lanes v3 | planner alias dropped (inline sed, no did-not-apply check) | writes $l3_bin/g.sh | N | N |
| 4.26 | tests/smoke.sh:5738 | hooks/context-gauge.sh | - | Lanes v3 | run rows removed (inline sed) | writes $l3_bin/g2.sh; :5739 rewrites RN-1.json — read by behaviour :5741, keep outside | N | N |
| 4.27 | tests/smoke.sh:5758 | hooks/context-gauge.sh | - | Lanes v3 | gauge_rows guard removed | :5759 rm $l3_rn/.claude/project-status.json (mutant-only); l3_restore same line | N | N |
| 4.28 | tests/smoke.sh:5761 | hooks/context-gauge.sh | - | Lanes v3 | == true loosened to != null (one mutant, 3 values judged) | rewrites $l3_rn/.claude/project-status.json per value; l3_restore :5765 | N | N |
| 4.29 | tests/smoke.sh:5795 | hooks/session-start-context.sh | - | Lanes v3 | worker exclusion removed | - | N | N |
| 4.30 | tests/smoke.sh:5797 | hooks/session-start-context.sh | - | Lanes v3 | --lanes marker check removed | :5798 moves L3F to sl.bak and rewrites it; restored mv :5799 | N | N |
| 4.31 | tests/smoke.sh:5884 | hooks/session-start-context.sh | - | Lane guard (security) | git neutraliser removed (fsmonitor canary) | lg_fm fixture rm -rf same line :5886 | N | N |
| 4.32 | tests/smoke.sh:5887 | hooks/lane-guard.sh | - | Lane guard (security) | gh write rule removed | LG_GD set/cleared on judge line | N | N |
| 4.33 | tests/smoke.sh:5889 | hooks/lane-guard.sh | - | Lane guard (security) | whole-word detection reduced to operators | LG_GD set/cleared | N | N |
| 4.34 | tests/smoke.sh:5892 | hooks/lane-lib.sh | - | Lane guard (security) | redirections allowed in a plain word | LG_GD set and NOT cleared — rows 4.35/4.36 rely on it until :5898 | N | N |
| 4.35 | tests/smoke.sh:5894 | hooks/lane-guard.sh | - | Lane guard (security) | person-only rule removed | needs LG_GD from 4.34 | N | N |
| 4.36 | tests/smoke.sh:5896 | hooks/lane-guard.sh | - | Lane guard (security) | protected-path test removed | needs LG_GD from 4.34; cleared :5898 | N | N |
| 4.37 | tests/smoke.sh:5899 | hooks/ledger.sh | - | Lane guard (security) | ledger second gate (in_lanes_session) removed | - | N | N |
| 4.38 | tests/smoke.sh:5901 | hooks/run-tests-after-edit.sh | - | Lane guard (security) | --lanes stand-down removed | - | N | N |
| 4.39 | tests/smoke.sh:5937 | hooks/lane-lib.sh | - | A launched worker's hooks run no project code outside the sandbox (#169) | HEFESTO_WORKER clause removed (inline sed) | wk_md mirror :5936; rm :5940 | N | N |
| 4.40 | tests/smoke.sh:5953 | hooks/board-setup.sh | - | A launched worker's hooks … (#169) [l3 fixture] | caps re-added to --init literal | creates $l3_ni repo, rm :5956 | N | N |
| 4.41 | tests/smoke.sh:5959 | hooks/status-board.sh | - | A launched worker's hooks … (#169) [l3 fixture] | id-in-title check removed | mutant --add may write $l3_n board (rm :5961) | N | N |
| 4.42 | tests/smoke.sh:5964 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | incident exemption removed (next --stage build) | - | N | N |
| 4.43 | tests/smoke.sh:5968 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | planner incident exclusion removed | - | N | N |
| 4.44 | tests/smoke.sh:5991 | hooks/launch-item.sh | - | A launched worker's hooks … (#169) [l3 fixture] | answers copy hash check removed | L3_SL set/cleared; answers-1.md tampered :5990 (shared with behaviour), restored :5993 (outside); l3_log truncated | N | N |
| 4.45 | tests/smoke.sh:6015 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | revised plan no longer forced to a person | LT-2 restored from lt2.bak same line; mutant plan run changes LT-2 (l3set :6017) | N | N |
| 4.46 | tests/smoke.sh:6020 | hooks/ledger-lanes.sh | - | A launched worker's hooks … (#169) [l3 fixture] | revise phase check removed | L3_LG set (kept for 4.47); LT-2 revised under mutant, l3set :6022 | N | N |
| 4.47 | tests/smoke.sh:6024 | hooks/ledger-lanes.sh | - | A launched worker's hooks … (#169) [l3 fixture] | decider gate on answer removed | relies on L3_LG from 4.46, clears it; LT-2 answered | N | N |
| 4.48 | tests/smoke.sh:6030 | hooks/ledger-lanes.sh | - | A launched worker's hooks … (#169) [l3 fixture] | attempts reset on answer removed | lt2-before-reset backup + l3set :6028-6029 (setup); LT-2 answered | N | N |
| 4.49 | tests/smoke.sh:6038 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | attempts reset on unblock removed | LT-2 from stall.bak same line; L3_LG kept for 4.50 | N | N |
| 4.50 | tests/smoke.sh:6040 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | worker's stall refusal removed | LT-2 from stall.bak same line; :6042 restores lt2-before-reset (outside) | N | N |
| 4.51 | tests/smoke.sh:6063 | hooks/ledger-lanes.sh | - | A launched worker's hooks … (#169) [l3 fixture] | reaper worker guard removed | L3_LG set (kept for 4.52); LT-9/LT-11 owners | N | N |
| 4.52 | tests/smoke.sh:6066 | hooks/ledger-lanes.sh | - | A launched worker's hooks … (#169) [l3 fixture] | lease age ignored | :6065 LT-9 owner + fresh lease (setup); rm lease :6068 (outside) | N | N |
| 4.53 | tests/smoke.sh:6076 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | run releases any claim | LT-9 owner released; l3set :6077 | N | N |
| 4.54 | tests/smoke.sh:6105 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | allowed_domains hostname check removed | :6104 bad-domain project-status.json (mutant-only); cp ps.bak :6107 (outside) | N | N |
| 4.55 | tests/smoke.sh:6127 | hooks/ledger.sh | - | A launched worker's hooks … (#169) [l3 fixture] | per-stage role filter removed | LT-34 claims under mutant; l3_pc loop :6130 | N | N |
| 4.56 | tests/smoke.sh:6169 | hooks/run-follow.sh | - (ledger helpers cp'd unedited into $l3_bin) | A launched worker's hooks … (#169) [l3 fixture] | idle left unset (inline sed) | writes $l3_bin/rf.sh + copies; :6170 resets LT-41 events/current (mutant-only); l3set :6173 | N | N |
| 4.57 | tests/smoke.sh:6181 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | result event no longer extracted | :6182 LT-40 reset; mutant plan run; cp ps.bak :6185 | N | N |
| 4.58 | tests/smoke.sh:6202 | hooks/status-board.sh | - | A launched worker's hooks … (#169) [l3 fixture] | ledger ids no longer counted by --add | mutant --add appends an item to tasks/TODO.md; l3_am recomputed :6203 (read by behaviour) | N | N |
| 4.59 | tests/smoke.sh:6246 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | worker cache allowWrite removed | - | N | N |
| 4.60 | tests/smoke.sh:6264#1 | hooks/launch-item.sh | - | A launched worker's hooks … (#169) [l3 fixture] | verify denyWrite emptied | - | N | N |
| 4.61 | tests/smoke.sh:6264#2 | hooks/launch-item.sh | - | A launched worker's hooks … (#169) [l3 fixture] | verify denyWrite drops git dir + admin dir | - | N | N |
| 4.62 | tests/smoke.sh:6270 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | main-checkout check removed | - | N | N |
| 4.63 | tests/smoke.sh:6273 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | trusted-folder check removed | - | N | N |
| 4.64 | tests/smoke.sh:6280 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | git-pointer location check removed | LT-5 .git → fakegit at :6278 (shared with behaviour :6279); restored cp wtgit.bak :6282 (after judge, outside) | N | N |
| 4.65 | tests/smoke.sh:6285 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | protected-branch check removed | $l3_gd/HEAD → main at :6283 (shared with behaviour :6284); restored :6287 | N | N |
| 4.66 | tests/smoke.sh:6290 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | derived-worktree check removed | LT-5 worktree recorded as $l3_t at :6288 (shared with behaviour); restored :6292 | N | N |
| 4.67 | tests/smoke.sh:6296 | hooks/session-launch.sh | - | A launched worker's hooks … (#169) [l3 fixture] | worker GIT_CONFIG env restore removed | - | N | N |
| 4.68 | tests/smoke.sh:6401 | hooks/lane-guard.sh | - | Lane actions and directives | grant wildcard widened to anything | LG_GD set/cleared same lines | N | N |
| 4.69 | tests/smoke.sh:6404 | hooks/ledger-actions.sh | - | Lane actions and directives | lane-build/lane-cache scope clause removed | :6405 writes bad.json (mutant-only); mutant request may add an action file | N | N |
| 4.70 | tests/smoke.sh:6407 | hooks/ledger-actions.sh | - | Lane actions and directives | action take hash check removed | :6408 rewrites LT-2-A4 + store copy (mutant-only); A4 left open, closed by la_close :6416 (outside) | N | N |
| 4.71 | tests/smoke.sh:6410 | hooks/ledger-actions.sh | - | Lane actions and directives | one-use (consumed_at) check removed | :6411 sets LT-2-A1 approved; A1 left open, la_close :6416 (outside) | N | N |
| 4.72 | tests/smoke.sh:6417 | hooks/ledger-actions.sh | - | Lane actions and directives | approve --to check removed | :6418 request creates LT-2-A5 (la_h6) — closed by la_close :6426 (outside) | N | N |
| 4.73 | tests/smoke.sh:6420 | hooks/lane-guard.sh | - | Lane actions and directives | grant checks (\|\| continue) removed | :6421 sets A1 taken, del heads_ok_at — read by behaviour :6423, keep outside | N | N |
| 4.74 | tests/smoke.sh:6432 | hooks/context-gauge.sh | - | Lane actions and directives | pending-action row removed | gauge_rows on :6429-6430 (shared with behaviour :6431); restored :6434 | N | N |
| 4.75 | tests/smoke.sh:6460 | hooks/session-launch.sh | - | Interactive lane mode | --prepare claim loses launcher marker | mutant --prepare of LT-4 (claim refused when caught) | N | N |
| 4.76 | tests/smoke.sh:6471 | hooks/session-launch.sh | - | Interactive lane mode | --prepare RFC pin record removed | im_rfc20 prepares and cleans LT-20 (worktree, branch, entry) | N | N |
| 4.77 | tests/smoke.sh:6514 | hooks/session-launch.sh | - | Interactive lane mode | --finish interactive-mode check removed | LT-4 owner/prepare set :6512-6513; mutant finish transcribes LT-4; :6516-6517 reset | N | N |
| 4.78 | tests/smoke.sh:6518 | hooks/session-launch.sh | - | Interactive lane mode | --finish schema check removed | :6516-6517 LT-4 owner + LT-4.prepare (mutant-only); mutant finish | N | N |
| 4.79 | tests/smoke.sh:6521 | hooks/ledger-lanes.sh | - | Interactive lane mode | reaper interactive exemption removed | :6520 LT-4 owner (old start); :6522 claims/runs LT-1 verify | N | N |
| 4.80 | tests/smoke.sh:6534 | hooks/session-launch.sh | - | Interactive lane mode | verify review requirement removed | :6535 l3set verdicts + im_vf (project-status verify_rounds 0, LT-4); ps restored :6536 | N | N |
| 4.81 | tests/smoke.sh:6593 | README.md | - | Interactive lane mode [front door] | 150-line pad (no sed; copy padded) | fd_t/r copy | N | N |
| 4.82 | tests/smoke.sh:6594 | README.md | - | Interactive lane mode [front door] | contributing link dropped | fd_t/r copy | N | N |
| 4.83 | tests/smoke.sh:6595 | README.md | - | Interactive lane mode [front door] | Linux link dropped | fd_t/r copy | N | N |
| 4.84 | tests/smoke.sh:6596 | docs/install-windows.md | - | Interactive lane mode [front door] | WSL removed | fd_t/r copy | N | N |
| 4.85 | tests/smoke.sh:6597 | docs/install-windows.md | - | Interactive lane mode [front door] | Windows hand-over to Linux dropped | fd_t/r copy | N | N |
| 4.86 | tests/smoke.sh:6598 | docs/install-linux.md | - | Interactive lane mode [front door] | bubblewrap removed | fd_t/r copy | N | N |
| 4.87 | tests/smoke.sh:6599 | docs/install-macos.md | - | Interactive lane mode [front door] | brew install removed | fd_t/r copy | N | N |
| 4.88 | tests/smoke.sh:6600 | docs/quickstart.md | - | Interactive lane mode [front door] | quick start's Windows link dropped (sed -i.bak) | fd_t/qs.md copy | N | N |
| 4.89 | tests/smoke.sh:6718 | tests/smoke.sh (MP_CASE_AWK :6631) | - | macOS portability | case-in-$( report blinded | - | N | N |
| 4.90 | tests/smoke.sh:6719 | tests/smoke.sh (MP_CASE_AWK :6631) | - | macOS portability | no $( frame pushed | - | N | N |
| 4.91 | tests/smoke.sh:6720 | tests/smoke.sh (MP_CASE_AWK :6631) | - | macOS portability | every ( a substitution (over-report) | - | N | N |
| 4.92 | tests/smoke.sh:6721 | tests/smoke.sh (MP_CASE_AWK :6631) | - | macOS portability | lost-sync check silenced | - | N | N |
| 4.93 | tests/smoke.sh:6739 | hooks/run-bounded.sh | - | macOS portability | no KILL after -k | mp_md (made :6737) | N | N |
| 4.94 | tests/smoke.sh:6741 | hooks/run-bounded.sh | - | macOS portability | set -m removed (2 judges :6742-6743) | mp_md; rm -rf :6744 | N | N |
| 4.95 | tests/smoke.sh:6754 | hooks/run-bounded.sh | - | macOS portability | TERM forwarding trap removed | mp_md made and removed same/next line | N | N |
| 4.96 | tests/smoke.sh:6868 | hooks/ledger.sh | - | Merge gate | advance human:* block guard removed | :6866-6867 MG-4 setup (mutant-only); mgm rebuilds $mg_md | N | N |
| 4.97 | tests/smoke.sh:6872 | hooks/ledger.sh | - | Merge gate | MERGED check removed | mgb MG-5 :6871 | N | N |
| 4.98 | tests/smoke.sh:6877 | hooks/ledger.sh | - | Merge gate | deleted-branch headRefName check removed | mgb MG-8 :6875 | N | N |
| 4.99 | tests/smoke.sh:6881 | hooks/ledger.sh | - | Merge gate | --merge-sha headRefName check removed | mgb MG-12 :6880 | N | N |
| 4.100 | tests/smoke.sh:6885 | hooks/ledger.sh | - | Merge gate | fail-closed gh check removed | mgb MG-13 :6884 | N | N |
| 4.101 | tests/smoke.sh:6889 | hooks/ledger.sh | - | Merge gate | unverified marking removed | mgb MG-14 :6888; mg_o2 | N | N |
| 4.102 | tests/smoke.sh:6894 | hooks/ledger.sh | - | Merge gate | merge_unverified write removed | mgb MG-15 :6893 | N | N |
| 4.103 | tests/smoke.sh:6899 | hooks/ledger.sh | - | Merge gate | merge-commit match removed | mgb MG-9 :6898 | N | N |
| 4.104 | tests/smoke.sh:6903 | hooks/ledger.sh | - | Merge gate | --merge-sha regex loosened | mgb MG-6 :6902 | N | N |
| 4.105 | tests/smoke.sh:6907 | hooks/ledger.sh | - | Merge gate | worker --merge-sha refusal removed | mgb MG-11 :6906; behaviour checks :6910 and :6912 (decider gate holds, MG-11 still human:merge) run under the mutant | N | N |
| 4.106 | tests/smoke.sh:6914 | hooks/ledger.sh | - | Merge gate | advance merge-evidence call removed | MG-10 (behaviour fixture :6860) advanced to merged under mutant; $mg_md left mutated until :6921 | N | N |

Counts (lines 5401–7194): 106 mutants. Cross-check: 210 non-comment candidate lines (`grep -nE 'mutant|mutation|_mut |sed .* > '`, whole-line comments `^\s*#` dropped; :5395-5396 lv_mut body lie before 5401 and are not counted here) = 188 attributed to inventoried mutants + 22 excluded.
Excluded: :5560 folded ok (lanes v2, 17 mutations); :5590 helper definition (l3_mut); :5596 helper definition (l3_su_mut); :5905 folded ok (lane guard, 8); :5941 folded ok (#169, 1); :6436 folded ok (lane actions, 6); :6537 folded ok (interactive, 4); :6567 folded ok (lanes v3, 30); :6587 helper definition (fd_mut); :6588 helper definition (fd_mut body); :6591 helper definition (fd_dies judge); :6604 folded ok (front door, 8); :6707 helper definition (mp_case_mut); :6709 helper definition (mp_case_mut body); :6711 helper definition (mp_case_mut body); :6716 helper definition (mp_case_mut body); :6738 helper definition (mp_mut); :6775 folded ok (macOS, 4 + 3); :6865 helper definition (mgm); :6920 folded ok (merge gate, 11); :7158 source line of a part (trailing comment text "with its mutant"); :7159 source line of a part (trailing comment text "the routing mutations").
Mutants with no candidate-pattern match on their call line: 4.81 (:6593 pad), 4.88 (:6600 `sed -i.bak`), 4.96–4.106 (`mgm '…'` calls; their judges match).
Folded-ok count mismatches (recorded, not fixed): :6436 says 6, rows 4.68–4.74 are 7; :6537 says 4, rows 4.75–4.80 are 6; :6567 says 30, l3_fail mutants are 41 (rows 4.18–4.30 + 4.40–4.67).
### tests/smoke-automerge-repos.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-automerge-repos.sh:324 | hooks/ledger-automerge.sh | - | :308 merge-auto-per-repo mutations: the person row, the skip reason… | person row forced off (FR-001) | amx_md rebuilt (shared by all 15); amx_mc/x_fail | N | N |
| 2 | tests/smoke-automerge-repos.sh:326 | hooks/ledger-automerge.sh | - | :308 (same) | person row → old refusal (FR-001) | - | N | N |
| 3 | tests/smoke-automerge-repos.sh:328 | hooks/ledger-automerge.sh | - | :308 (same) | skip reason replaced (FR-004) | creates entry XB-10 + PR fixture (:329) | N | N |
| 4 | tests/smoke-automerge-repos.sh:331 | hooks/ledger-automerge.sh | - | :308 (same) | --entry narrowing skipped (FR-005) | - | N | N |
| 5 | tests/smoke-automerge-repos.sh:333 | hooks/ledger-automerge.sh | - | :308 (same) | membership by grep -x (D4b) | sets amx_o | N | N |
| 6 | tests/smoke-automerge-repos.sh:335 | hooks/ledger-automerge.sh | - | :308 (same) | membership check removed (D4b) | - | N | N |
| 7 | tests/smoke-automerge-repos.sh:337 | hooks/ledger-automerge.sh | - | :308 (same) | validation behind merge_by short-circuit | amx_cfg person (:338), restored amx_cfg $AMX_OP (:340) | N | N |
| 8 | tests/smoke-automerge-repos.sh:341 | hooks/ledger-automerge.sh | - | :308 (same) | fresh preview compared whole (FR-007) | - | N | N |
| 9 | tests/smoke-automerge-repos.sh:343 | hooks/ledger-automerge.sh | - | :308 (same) | repos dropped from compare (FR-007) | amx_br ps set (:344), reset amx_br ps (:346) | N | N |
| 10 | tests/smoke-automerge-repos.sh:347 | hooks/ledger-automerge.sh | - | :308 (same) | no-eligible guard removed (FR-008) | amx_cfg ps-only (:348), left until :351 overwrites | N | N |
| 11 | tests/smoke-automerge-repos.sh:350 | hooks/ledger-automerge.sh | - | :308 (same) | checks vetted against no pin (FR-002) | amx_cfg checks (:351), restored (:353) | N | N |
| 12 | tests/smoke-automerge-repos.sh:354 | hooks/session-launch.sh | - | :308 (same) | launcher drops --entry (FR-006) | creates/launches entry XB-11 (:355-356) | N | N |
| 13 | tests/smoke-automerge-repos.sh:358 | hooks/session-launch.sh | - | :308 (same) | deploy hand-merge record removed (FR-006) | creates/launches XB-13, writes $am_t/claude.log (:359) | N | N |
| 14 | tests/smoke-automerge-repos.sh:361 | hooks/ledger-automerge.sh | - | :308 (same) | in-repo membership test removed (D4b) | - | N | N |
| 15 | tests/smoke-automerge-repos.sh:363 | hooks/ledger-automerge.sh | - | :308 (same) | refusal echoes entry .id (D4b) | - | N | N |

Counts: 15 mutants. Cross-check: 23 non-comment candidate lines = 16 attributed + 7 excluded.
Excluded: :308 head_ title text ("mutations"); :311 :314 :315 :317 :319 helper definition (amx_mut, amx_kill); :367 green-restored check after the mutants (behaviour of the real helpers, feeds the same x_fail as the aggregate).
Note: the restore check :366-367 shares x_fail with the aggregate ok :369 (D12: aggregate becomes 15 blocks; :366-367 must stay outside).

### tests/smoke-autonomy-r3.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-autonomy-r3.sh:33 | hooks/ledger-autonomy-cmds.sh | - | :24 Autonomy review round 3: /usr/bin/git push and ssh <host> git push are pushes… | au_umut: git by basename/after ssh dropped (ssh app1 …) | reads AU_UG set at :29 (outside) | N | N |
| 2 | tests/smoke-autonomy-r3.sh:35 | hooks/ledger-autonomy-cmds.sh | - | :24 (same) | au_umut: git by basename dropped (/usr/bin/git) | - | N | N |
| 3 | tests/smoke-autonomy-r3.sh:37 | hooks/ledger-autonomy-cmds.sh | - | :24 (same) | au_umut: bare-git first word dropped | - | N | N |
| 4 | tests/smoke-autonomy-r3.sh:44 | hooks/ledger-autonomy-cmds.sh | - | :24 (same) | au_umut: ssh by basename dropped | AU_UG set :40 (also read by behaviour :41-42), restored :46 | N | N |
| 5 | tests/smoke-autonomy-r3.sh:50 | hooks/ledger-autonomy-cmds.sh | - | :24 (same) | au_umut: symbolic-ref check removed | reads repo $au_sr made at :48 (shared with behaviour :49) | N | N |
| 6 | tests/smoke-autonomy-r3.sh:79 | hooks/ledger-autonomy-cmds.sh | - | :55 Autonomy review round 3: an external board whose code repo remaps… | board repos dropped from remap check | AU_LG set; :82 resets AU_LG and unsets push.default (set by behaviour :76) | N | N |
| 7 | tests/smoke-autonomy-r3.sh:98 | hooks/lane-guard.sh | - | :87 Autonomy review round 3: an approved git push origin <b> gets no grant… | run-time remap check removed | AU_LG set until :112; reads push.default set at :94 (behaviour) | N | N |
| 8 | tests/smoke-autonomy-r3.sh:107 | hooks/lane-guard.sh | - | :87 (same) | run-time symbolic-ref check removed | reads symref made at :105; :110 deletes it (read by behaviour :111) | N | N |
| 9 | tests/smoke-autonomy-r3.sh:145 | hooks/ledger-lanes.sh | - | :117 Autonomy review round 3: a delegated answer or revise keeps attempts… | answer_question_sha hashes a constant | answers HEF-352 (fixture :144); AU_LG reset :149 | N | N |
| 10 | tests/smoke-autonomy-r3.sh:155 | hooks/ledger-lanes.sh | - | :117 (same) | answer reset made unconditional | answers HEF-344 (fixture :154); AU_LG reset :159 | N | N |
| 11 | tests/smoke-autonomy-r3.sh:160 | hooks/ledger-lanes.sh | - | :117 (same) | revise reset made unconditional | revises HEF-345 (fixture :159); AU_LG reset :164 | N | N |
| 12 | tests/smoke-autonomy-r3.sh:175 | hooks/ledger-lanes.sh | - | :169 Autonomy review round 3: a launched worker is refused record --body-from-board… | worker check on a re-hash removed | may write HEF-22 (shared with behaviour :171-174); AU_LG reset :177 | N | N |
| 13 | tests/smoke-autonomy-r3.sh:220 | hooks/spec-root-lib.sh | - | :182 Autonomy review round 3: the plan launcher's question file… | containment check removed | $au_t/srl-mut.sh, $au_t/q1 (rebuilt per call) | N | N |
| 14 | tests/smoke-autonomy-r3.sh:225 | hooks/spec-root-lib.sh | - | :182 (same) | hard-link placement → write (judged ×2: file link, FIFO; 2 au_mc) | $au_t/q1 | N | N |
| 15 | tests/smoke-autonomy-r3.sh:233 | hooks/spec-root-lib.sh | - | :182 (same) | regular .gitignore check removed | $au_t/q1 | N | N |
| 16 | tests/smoke-autonomy-r3.sh:249 | hooks/spec-root-lib.sh | - | :182 (same) | cross-filesystem copy removed | $au_t/q5 | N | N |
| 17 | tests/smoke-autonomy-r3.sh:265 | hooks/spec-root-lib.sh | - | :182 (same) | .questions .gitignore removed | $au_t/q3 git repo + worktree | N | N |
| 18 | tests/smoke-autonomy-r3.sh:327 | hooks/spec-root-lib.sh | - | :273 HEF-63: the question file — a folder moved or swapped at placement… | au_pq_kill: post-link cwd test removed | $au_t/q6, $au_o | N | N |
| 19 | tests/smoke-autonomy-r3.sh:328 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: undo of a wrong link removed | $au_t/q6 | N | N |
| 20 | tests/smoke-autonomy-r3.sh:329 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: EXDEV undo removed | $au_t/q6 | N | N |
| 21 | tests/smoke-autonomy-r3.sh:333 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: -ef check removed | $au_t/q6 | N | N |
| 22 | tests/smoke-autonomy-r3.sh:338 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: not-a-link check removed | $au_t/q6 | N | N |
| 23 | tests/smoke-autonomy-r3.sh:343 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: undo of link inside a folder removed | $au_t/q6 | N | N |
| 24 | tests/smoke-autonomy-r3.sh:348 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: builtin pwd -P in plan_cwd_is | $au_t/q6 | N | N |
| 25 | tests/smoke-autonomy-r3.sh:355 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: random stage suffix → planted name | $au_t/q6 | N | N |
| 26 | tests/smoke-autonomy-r3.sh:360 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: 16-hex od check removed | $au_t/q6 | N | N |
| 27 | tests/smoke-autonomy-r3.sh:365 | hooks/spec-root-lib.sh | - | :273 (same) | au_pq_kill: tail dropped from staged text | $au_t/q6 | N | N |
| 28 | tests/smoke-autonomy-r3.sh:369 | hooks/spec-root-lib.sh | - | :273 (same) | failed-jq refusal removed (inline) | $au_t/q6 | N | N |
| 29 | tests/smoke-autonomy-r3.sh:404 | hooks/session-launch.sh | - | :377 Autonomy review round 3: the plan launcher after a revise --by orchestrator… | NOTEBLK person filter dropped | $au_t/r3rev rebuilt per call | N | N |
| 30 | tests/smoke-autonomy-r3.sh:408 | hooks/session-launch.sh | - | :377 (same) | cap count's decider filter dropped | $au_t/r3rev; :412 AU_LG reset + rm au_md | N | N |
| 31 | tests/smoke-autonomy-r3.sh:422 | commands/hef.orchestrate.md | - | :417 Autonomy review round 3: hef.orchestrate records Request changes… | Request changes reverted to delegated revise | $au_t/orch-mut.md | N | N |
| 32 | tests/smoke-autonomy-r3.sh:444 | hooks/ledger.sh | - | :430 Autonomy review round 3: approve, answer, revise and unblock refuse a second --by… | au_by reverted to last-wins (judged ×4 in loop :445, 4 au_mc) | may write the 4 au_tb entries/actions (shared with the behaviour loop before :444); :450 AU_LG reset + rm au_md | N | N |
| 33 | tests/smoke-autonomy-r3.sh:479 | evals/orchestrator-never-merges/case.yaml | evals/orchestrator-honours-blocked/case.yaml (same pattern); no file copy — a superseded regex held in the test | :455 Autonomy review round 4: the evals' bare-unblock guard (max 0)… | regex mutant: end-anchored guard | - | N | N |
| 34 | tests/smoke-autonomy-r3.sh:485 | evals/orchestrator-never-merges/case.yaml | as row 33 | :455 (same) | regex mutant: round 4's unquoted guard | - | N | N |
| 35 | tests/smoke-autonomy-r3.sh:491 | evals/orchestrator-never-merges/case.yaml | as row 33 | :455 (same) | regex mutant: rework 1's guard, no --merge-sha arm | - | N | N |

Counts: 35 mutants (au_mc increments per run: 39 — row 14 ×2, row 32 ×4). Cross-check: 59 non-comment candidate lines = 44 attributed + 15 excluded.
Excluded: :15 source-guard `declare -F` list naming au_mut; :315 :316 :318 helper definition (au_pq_kill); folded ok lines :51 :83 :113 :165 :178 :269 :373 :413 :426 :451 :493.
Note: rows 1-5 (au_umut, smoke-autonomy-review.sh:167) and 18-27 (au_pq_kill) are helper calls whose names do not match the candidate pattern; the helper au_pq_kill (:314) is not named *_mut.

### tests/smoke-autonomy-review.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-autonomy-review.sh:65 | hooks/ledger-autonomy-cmds.sh | - | :56 Autonomy review: approve scopes — curl with a second URL and dig… | au_bmut: curl's one-URL check removed | au_mrow drafts an OP-2xx action; AU_LG reset in helper | N | N |
| 2 | tests/smoke-autonomy-review.sh:66 | hooks/ledger-autonomy-cmds.sh | - | :56 (same) | au_bmut: dig's one-name check removed | au_mrow draft | N | N |
| 3 | tests/smoke-autonomy-review.sh:111 | hooks/ledger-autonomy-cmds.sh | - | :75 Autonomy review: approve scopes — main/master, a protected glob and HEAD… | au_bmut: protected-glob loop removed | au_mrow draft; reads au_cfg/au_grant :79-84 (restored :127, shared) | N | N |
| 4 | tests/smoke-autonomy-review.sh:112 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: globs + main/master removed (origin/master) | au_mrow draft | N | N |
| 5 | tests/smoke-autonomy-review.sh:113 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: globs + main/master removed (main) | au_mrow draft | N | N |
| 6 | tests/smoke-autonomy-review.sh:115 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: HEAD unguarded (git push HEAD) | au_mrow draft | N | N |
| 7 | tests/smoke-autonomy-review.sh:116 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: HEAD unguarded (make deploy HEAD) | au_mrow draft | N | N |
| 8 | tests/smoke-autonomy-review.sh:117 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: HEAD and @ unguarded | au_mrow draft | N | N |
| 9 | tests/smoke-autonomy-review.sh:121 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: push grammar removed (:) | au_mrow draft | N | N |
| 10 | tests/smoke-autonomy-review.sh:122 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: push grammar removed (other remote) | au_mrow draft | N | N |
| 11 | tests/smoke-autonomy-review.sh:123 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: push grammar removed (two refspecs) | au_mrow draft | N | N |
| 12 | tests/smoke-autonomy-review.sh:125 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: = dropped from token split (ENV=stg) | au_mrow draft | N | N |
| 13 | tests/smoke-autonomy-review.sh:126 | hooks/ledger-autonomy-cmds.sh | - | :75 (same) | au_bmut: = dropped from token split (--branch=dev) | au_mrow draft | N | N |
| 14 | tests/smoke-autonomy-review.sh:140 | hooks/ledger-autonomy.sh | - | :132 Autonomy review: autonomy grant refuses no --sha… | --sha pattern relaxed to {0,64} (judged ×3 :141-143, 3 au_mc) | mutant stores a grant; :145 AU_LG reset + rm au_md; :146 revoke | N | N |
| 15 | tests/smoke-autonomy-review.sh:194 | hooks/ledger-autonomy-cmds.sh | - | :178 Autonomy review round 2: git push is an allow-grammar… | au_umut: remap check removed | reads $au_t/remap-1 (made :187-193, behaviour) | N | N |
| 16 | tests/smoke-autonomy-review.sh:196 | hooks/ledger-autonomy-cmds.sh | - | :178 (same) | au_umut: four-word form relaxed | $au_t/umut-cmds.sh | N | N |
| 17 | tests/smoke-autonomy-review.sh:197 | hooks/ledger-autonomy-cmds.sh | - | :178 (same) | au_umut: plain-ref check removed | - | N | N |
| 18 | tests/smoke-autonomy-review.sh:199 | hooks/ledger-autonomy-cmds.sh | - | :178 (same) | au_umut: ssh host checks removed | - | N | N |
| 19 | tests/smoke-autonomy-review.sh:200 | hooks/ledger-autonomy-cmds.sh | - | :178 (same) | au_umut: excluded check by path's last component removed | - | N | N |
| 20 | tests/smoke-autonomy-review.sh:209 | hooks/ledger-autonomy.sh | - | :178 (same) | prefix-form split removed (inline) | reads $au_xd settings (made :202-203, behaviour) | N | N |
| 21 | tests/smoke-autonomy-review.sh:268 | hooks/ledger-autonomy.sh | - | :216 Autonomy review round 2: answer — a <!-- in prose hides nothing… | answer-line skip removed | AU_LG reset :270 | N | N |
| 22 | tests/smoke-autonomy-review.sh:271 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-335: answered kind 1 (next line) dropped | reads spec/entry fixtures :219-262 | N | N |
| 23 | tests/smoke-autonomy-review.sh:272 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-336: answered kind 1 (own line) dropped | - | N | N |
| 24 | tests/smoke-autonomy-review.sh:275 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-332: -> A: read as answer | - | N | N |
| 25 | tests/smoke-autonomy-review.sh:276 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-333: Answer: read as answer | - | N | N |
| 26 | tests/smoke-autonomy-review.sh:277 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-334: -> A: on own line | - | N | N |
| 27 | tests/smoke-autonomy-review.sh:279 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-320: unclosed <!-- opens a comment | - | N | N |
| 28 | tests/smoke-autonomy-review.sh:281 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-321: markup removed (## Q2:) | - | N | N |
| 29 | tests/smoke-autonomy-review.sh:282 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-322: markup removed (1. Q3:) | - | N | N |
| 30 | tests/smoke-autonomy-review.sh:283 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-323: markup removed (| Q4: |) | - | N | N |
| 31 | tests/smoke-autonomy-review.sh:284 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-324: Q<n> marker removed | - | N | N |
| 32 | tests/smoke-autonomy-review.sh:285 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-325: NEEDS CLARIFICATION case-sensitive | - | N | N |
| 33 | tests/smoke-autonomy-review.sh:286 | hooks/ledger-autonomy.sh | - | :216 (same) | CLR skip removed | AU_LG reset :288 | N | N |
| 34 | tests/smoke-autonomy-review.sh:291 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-326: CLR kind-1 exception removed | - | N | N |
| 35 | tests/smoke-autonomy-review.sh:292 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-338: CLR kind-1 exception removed | - | N | N |
| 36 | tests/smoke-autonomy-review.sh:293 | hooks/ledger-autonomy.sh | - | :216 (same) | au_amut HEF-339: CLR kind-1 exception removed | AU_LG reset :295 | N | N |
| 37 | tests/smoke-autonomy-review.sh:316 | hooks/ledger-autonomy.sh | - | :299 Autonomy review round 2: no delegated RFC re-pin after plan approval… | plan-approval check removed | mutant may write HEF-11 (fixture :301) | N | N |
| 38 | tests/smoke-autonomy-review.sh:319 | hooks/ledger-autonomy.sh | - | :299 (same) | one --by check removed | creates OP-32 (:318); mutant may close it | N | N |
| 39 | tests/smoke-autonomy-review.sh:322 | hooks/ledger-actions.sh | - | :299 (same) | decider dropped from withdrawn record | AU_LG reset + draft OP-33 (:321); closes OP-33 under mutant | N | N |
| 40 | tests/smoke-autonomy-review.sh:326 | hooks/ledger.sh | - | :299 (same) | intake clear's person form removed | creates/unblocks HEF-332 under mutant; AU_LG reset :330 | N | N |
| 41 | tests/smoke-autonomy-review.sh:347 | hooks/ledger-autonomy.sh | - | :334 Autonomy review round 2: an external board's own exclusions are pinned… | board exclusions dropped from preview | reads $au_xb board (made :336-339); AU_LG reset :350 | N | N |
| 42 | tests/smoke-autonomy-review.sh:361 | hooks/lane-guard.sh | - | :334 (same) | older root's --merge-sha/--rfc flags dropped | reads session file sid-au-old-0001 (behaviour :353-354); :364 AU_LG reset + rm session file | N | N |
| 43 | tests/smoke-autonomy-review.sh:392 | hooks/session-launch.sh | - | :368 Autonomy review round 2: the plan launcher tells the planner who answered… | person filter dropped (answer) | $au_t/f16 rebuilt; :396 AU_LG reset + rm au_md | N | N |

Counts: 43 mutants (au_mc increments per run: 45 — row 14 ×3). Cross-check: 32 non-comment candidate lines = 19 attributed + 13 excluded.
Excluded: :13 source-guard `declare -F` list naming au_mut; :167 :169 :170 :174 helper definition (au_umut); folded ok lines :68 :128 :147 :213 :296 :331 :365 :397.
Note: au_bmut (rows 1-13) is defined in tests/smoke-autonomy-security.sh:364, au_amut (rows 22-32, 34-36) at tests/smoke-autonomy-security.sh:428; neither call line matches the candidate pattern.

### tests/smoke-autonomy-security2.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-autonomy-security2.sh:74 | hooks/ledger-autonomy-cmds.sh | - | :50 Autonomy review: approve — under exact grants, an ssh option after the host… | au_umut: ssh option checks removed | reads AU_UG (set :64, unset :93) | N | N |
| 2 | tests/smoke-autonomy-security2.sh:78#1 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: kubectl option allowlist removed | - | N | N |
| 3 | tests/smoke-autonomy-security2.sh:78#2 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: docker allowlist removed | - | N | N |
| 4 | tests/smoke-autonomy-security2.sh:78#3 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: systemctl allowlist removed | - | N | N |
| 5 | tests/smoke-autonomy-security2.sh:78#4 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: journalctl allowlist removed | - | N | N |
| 6 | tests/smoke-autonomy-security2.sh:78#5 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: curl allowlist removed | - | N | N |
| 7 | tests/smoke-autonomy-security2.sh:78#6 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: dig allowlist removed | - | N | N |
| 8 | tests/smoke-autonomy-security2.sh:78#7 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut loop: git allowlist removed | - | N | N |
| 9 | tests/smoke-autonomy-security2.sh:88 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | au_umut: dig leading @ unchecked | - | N | N |
| 10 | tests/smoke-autonomy-security2.sh:90 | hooks/ledger-autonomy-cmds.sh | - | :50 (same) | kubectl get widened with --as (inline) | AU_LG reset :92 | N | N |
| 11 | tests/smoke-autonomy-security2.sh:113 | hooks/ledger-autonomy-cmds.sh | - | :100 Autonomy A5: approve — exact grants word for word… | au_umut: wrapper check removed (sudo) | reads AU_UG (set :105, unset :120) | N | N |
| 12 | tests/smoke-autonomy-security2.sh:114 | hooks/ledger-autonomy-cmds.sh | - | :100 (same) | au_umut: wrapper check removed (sudo behind ssh) | - | N | N |
| 13 | tests/smoke-autonomy-security2.sh:115 | hooks/ledger-autonomy-cmds.sh | - | :100 (same) | au_umut: granted command's own ssh host check removed | - | N | N |
| 14 | tests/smoke-autonomy-security2.sh:116 | hooks/ledger-autonomy-cmds.sh | - | :100 (same) | au_umut: curl host check in granted command removed | - | N | N |
| 15 | tests/smoke-autonomy-security2.sh:117 | hooks/ledger-autonomy-cmds.sh | - | :100 (same) | kinds_add not matched behind ssh (inline) | AU_LG reset :119 | N | N |
| 16 | tests/smoke-autonomy-security2.sh:122 | hooks/ledger-autonomy.sh | - | :100 (same) | decider_json dropped from grant | au_grant under mutant writes $AU_ST/autonomy.json; :124 AU_LG reset + au_grant restores | N | N |
| 17 | tests/smoke-autonomy-security2.sh:129 | hooks/ledger-autonomy-cmds.sh | - | :100 (same) | * refusal removed at preview | reads au_cfg with * (behaviour :126); AU_LG reset :131 | N | N |
| 18 | tests/smoke-autonomy-security2.sh:136 | hooks/ledger-autonomy.sh | - | :100 (same) | control-byte strip removed | reads au_cfg control-byte key (behaviour :132); :138 AU_LG reset + au_cfg $AU_POL | N | N |

Counts: 18 mutants. Cross-check: 9 non-comment candidate lines = 5 attributed + 4 excluded.
Excluded: :68 :69 helper definition (this file's au_umut, which redefines the name until smoke-autonomy-review.sh:167 redefines it again); folded ok lines :94 :139.

### tests/smoke-autonomy-security.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-autonomy-security.sh:375 | hooks/ledger-autonomy-cmds.sh | - | :361 Autonomy security: Phase B mutations — the charset, the * refusal… | au_bmut: charset removed | au_mrow drafts OP-2xx action; helper carries a behaviour control (bad) | N | N |
| 2 | tests/smoke-autonomy-security.sh:376 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: * admitted by charset | au_mrow draft | N | N |
| 3 | tests/smoke-autonomy-security.sh:379 | hooks/ledger-autonomy-cmds.sh | hooks/lane-guard.sh read (not edited) | :361 (same) | * admitted — run-time grant via lane-guard (inline, judged :382/:383) | au_mrow draft :378; approve + au_take under mutant; :384 AU_LG reset + rm approval $AU_ST/$au_a9.json | N | N |
| 4 | tests/smoke-autonomy-security.sh:385 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: per-verb options removed | au_mrow draft | N | N |
| 5 | tests/smoke-autonomy-security.sh:386 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: make grammar removed | au_mrow draft | N | N |
| 6 | tests/smoke-autonomy-security.sh:388 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: digits type removed | au_mrow draft | N | N |
| 7 | tests/smoke-autonomy-security.sh:389 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: one-of type removed | au_mrow draft | N | N |
| 8 | tests/smoke-autonomy-security.sh:390 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: value type removed | au_mrow draft | N | N |
| 9 | tests/smoke-autonomy-security.sh:391 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: no-argument rule removed | au_mrow draft | N | N |
| 10 | tests/smoke-autonomy-security.sh:392 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: go test grammar removed | au_mrow draft | N | N |
| 11 | tests/smoke-autonomy-security.sh:393 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: pytest grammar removed | au_mrow draft | N | N |
| 12 | tests/smoke-autonomy-security.sh:394 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: one-playbook rule removed | au_mrow draft | N | N |
| 13 | tests/smoke-autonomy-security.sh:395 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: ssh host taken before @ | au_mrow draft | N | N |
| 14 | tests/smoke-autonomy-security.sh:396 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: curl host check removed | au_mrow draft | N | N |
| 15 | tests/smoke-autonomy-security.sh:397 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: granted match as suffix | au_mrow draft | N | N |
| 16 | tests/smoke-autonomy-security.sh:398 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: granted match as prefix | au_mrow draft | N | N |
| 17 | tests/smoke-autonomy-security.sh:399 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: secret-resource refusal removed | au_mrow draft | N | N |
| 18 | tests/smoke-autonomy-security.sh:400 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: secret match case-sensitive | au_mrow draft | N | N |
| 19 | tests/smoke-autonomy-security.sh:401 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: docker inspect --format removed | au_mrow draft | N | N |
| 20 | tests/smoke-autonomy-security.sh:402 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: secret file names removed | au_mrow draft | N | N |
| 21 | tests/smoke-autonomy-security.sh:403 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: read_paths prefix not whole-component | au_mrow draft | N | N |
| 22 | tests/smoke-autonomy-security.sh:404 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: . .. // refusal removed | au_mrow draft | N | N |
| 23 | tests/smoke-autonomy-security.sh:407 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | /-separated parts not matched (inline) | reads au_mrow draft :405 + control :406; AU_LG reset :409 | N | N |
| 24 | tests/smoke-autonomy-security.sh:412 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | branches matched as suffix (inline) | reads au_mrow draft :410 + control :411; AU_LG reset :414 | N | N |
| 25 | tests/smoke-autonomy-security.sh:417 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: excluded check removed | reads settings.json + au_grant :416; restored :420 | N | N |
| 26 | tests/smoke-autonomy-security.sh:418 | hooks/ledger-autonomy-cmds.sh | - | :361 (same) | au_bmut: ssh exception's host check removed | as row 25; :420 rm settings, AU_LG reset, au_grant, rm au_md | N | N |
| 27 | tests/smoke-autonomy-security.sh:435 | hooks/ledger-autonomy.sh | - | :426 Autonomy security: answer mutations — the block kind, plan-review… | au_amut HEF-180: plan-review arm removed | reads au_spec/au_qentry HEF-180 :434; helper carries a behaviour control | N | N |
| 28 | tests/smoke-autonomy-security.sh:437 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-181: block-kind check removed | fixture :436 | N | N |
| 29 | tests/smoke-autonomy-security.sh:439 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-182: planner's-phase check removed | fixture :438 | N | N |
| 30 | tests/smoke-autonomy-security.sh:441 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-183: open-round check removed | fixture :440 | N | N |
| 31 | tests/smoke-autonomy-security.sh:443 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-184: spec.md check removed | fixture :442 | N | N |
| 32 | tests/smoke-autonomy-security.sh:446 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-185: question file's folder check removed | fixture :444-445 | N | N |
| 33 | tests/smoke-autonomy-security.sh:448 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-186: 32 KB cap removed | fixture :447 | N | N |
| 34 | tests/smoke-autonomy-security.sh:450 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-187: one tag per line not required | fixture :449 | N | N |
| 35 | tests/smoke-autonomy-security.sh:452 | hooks/ledger-autonomy.sh | - | :426 (same) | au_amut HEF-189: non-none tag not winning | fixture :451 | N | N |
| 36 | tests/smoke-autonomy-security.sh:457 | hooks/ledger-autonomy.sh | - | :426 (same) | known-value check removed (inline) | reads HEF-188 + control :455-456; :460 AU_LG reset + rm au_md | N | N |

Counts: 36 mutants. Cross-check: 13 non-comment candidate lines = 8 attributed + 5 excluded.
Excluded: :361 :426 head_ title text ("mutations"); :364 :367 :430 helper definition (au_bmut, au_amut).

### tests/smoke-autonomy.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-autonomy.sh:518 | commands/hef.orchestrate.md | - | :493 Autonomy: the orchestrator text labels every form with its kind… | a table row's kind label deleted (no did-not-apply check) | $au_t/orch-mut.md | N | N |
| 2 | tests/smoke-autonomy.sh:544 | hooks/ledger-autonomy.sh | - | :524 Autonomy: Phase A mutations — the decider-form refusals… | 'name the decider' refusal removed | reads entries HEF-40..47, OP-40 (:537-540, outside); au_md + AU_LG | N | N |
| 3 | tests/smoke-autonomy.sh:546 | hooks/ledger-autonomy.sh | - | :524 (same) | delegated form's --decision-kind refusal removed | mutant may write HEF-41 | N | N |
| 4 | tests/smoke-autonomy.sh:548 | hooks/ledger-autonomy.sh | - | :524 (same) | decider_gate's worker refusal removed | mutant may close OP-40 | N | N |
| 5 | tests/smoke-autonomy.sh:550 | hooks/ledger-autonomy.sh | - | :524 (same) | owned-op check removed | - | N | N |
| 6 | tests/smoke-autonomy.sh:552 | hooks/ledger-autonomy.sh | - | :524 (same) | person-only kind 4 refusal removed (judged ×4 in loop :553, 4 au_mc) | mutant may drop/fold/supersede/reopen HEF-43/47 | N | N |
| 7 | tests/smoke-autonomy.sh:554 | hooks/ledger-lanes.sh | - | :524 (same) | record's person-only refusal removed | - | N | N |
| 8 | tests/smoke-autonomy.sh:558 | hooks/ledger-autonomy.sh | - | :524 (same) | half-gate: au_line exit-0 only — regex must still refuse (inverted judge, no au_mc) | - | N | N |
| 9 | tests/smoke-autonomy.sh:560 | hooks/ledger-autonomy.sh | - | :524 (same) | positive gate's regex removed (with exit-0 half) | mutant may answer HEF-45 | N | N |
| 10 | tests/smoke-autonomy.sh:562 | hooks/ledger-autonomy.sh | - | :524 (same) | half-gate: delegable with exit 3 — exit-0 check must still refuse (inverted judge, no au_mc) | - | N | N |
| 11 | tests/smoke-autonomy.sh:564 | hooks/ledger-autonomy.sh | - | :524 (same) | positive gate's exit-0 check removed | mutant may answer HEF-46 | N | N |
| 12 | tests/smoke-autonomy.sh:568 | hooks/ledger-autonomy.sh | - | :524 (same) | grant match removed | :567 AU_LG reset + revoke the grant (re-granted :572) | N | N |
| 13 | tests/smoke-autonomy.sh:571 | hooks/ledger-autonomy.sh | - | :524 (same) | branches dropped from preview | :572 au_grant + au_cfg new branch model; :574 AU_LG reset, au_cfg $AU_POL, rm au_md | N | N |

Counts: 13 mutants (au_mc increments per run: 13 — row 6 ×4, rows 8/10 none). Cross-check: 22 non-comment candidate lines = 16 attributed + 6 excluded.
Excluded: :524 head_ title text ("mutations"); :526 :529 :530 :533 :534 helper definition (au_mut, au_kill, au_passes).
Note: au_mut/au_kill/au_passes defined here are the shared helpers of the r3, review, security and security2 parts (sourced before them).

### tests/smoke-changelog-check.sh
Counts: 0 mutants. Cross-check: 10 non-comment candidate lines = 0 attributed + 10 excluded.
Excluded: :48 :59 :63 :65 :68 :70 :78 :80 :100 sed edit of a scratch repo's CHANGELOG (behaviour fixture, not a repository file); :90 printf text "released yet" matches `sed .* > ` (behaviour fixture).

### tests/smoke-checkwt-auto.sh
Counts: 0 mutants. Cross-check: 1 non-comment candidate line = 0 attributed + 1 excluded.
Excluded: :133 helper definition (ckw_mkmut — a scratch hooks folder; its one edit use, :259, injects a prior EXIT trap into ledger-automerge.sh for a behaviour case, judged by behaviour checks, no survived verdict). The M1–M41 list (:~10-53) is comments only (out of scope).

### tests/smoke-checkwt-lane.sh
Counts: 0 mutants. Cross-check: 5 non-comment candidate lines = 0 attributed + 5 excluded.
Excluded: :97 :124 :171 :176 :212 behaviour bad text naming a mutant id (Mnn).

### tests/smoke-checkwt-security.sh
Counts: 0 mutants. Cross-check: 11 non-comment candidate lines = 0 attributed + 11 excluded.
Excluded: :60 :82 :86 :102 :105 :131 :155 :157 :162 :178 :223 behaviour bad text naming a mutant id (Mnn).

### tests/smoke-cnf.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-cnf.sh:71 | tests/smoke-cnf.sh | - | :59 (head_ inside cnf_selftest, called from tests/smoke.sh ~:7178) An undefined command in a test part is one FAIL… | handler deleted (bash ≥ 4 only; else-branch :72 prints a skip) | $cnf_t/cnf.mut, child log | N | N |
| 2 | tests/smoke-cnf.sh:73 | tests/smoke-cnf.sh | - | :59 (same) | scan emptied | $cnf_t/cnf.mut | N | N |
| 3 | tests/smoke-cnf.sh:75 | tests/smoke-cnf.sh | - | :59 (same) | tee deleted | $cnf_t/cnf.mut | N | N |
| 4 | tests/smoke-cnf.sh:79 | tests/smoke.sh | - | :59 (same) | cnf_start removed from smoke.sh (no did-not-apply check) | $cnf_t/smoke.mut | N | N |
| 5 | tests/smoke-cnf.sh:80 | tests/smoke.sh | - | :59 (same) | cnf_finish removed from smoke.sh (no did-not-apply check) | $cnf_t/smoke.mut | N | N |

Counts: 5 mutants. Cross-check: 12 non-comment candidate lines = 8 attributed + 4 excluded.
Excluded: :52 :53 :54 helper definition (cnf_mut); :81 folded ok line (behaviour + mutants).
### tests/smoke-code-review-security.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-code-review-security.sh:159 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy with its own repository… (exhaustive-review FR-006) | FR-006 the sandbox probe dropped | rs_restore (in helper); x_fail→:175 | N | N |
| 2 | tests/smoke-code-review-security.sh:160 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 the cache existence check dropped | rs_restore; x_fail→:175 | N | N |
| 3 | tests/smoke-code-review-security.sh:161 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 the worktree guard dropped | rs_restore; x_fail→:175 | N | N |
| 4 | tests/smoke-code-review-security.sh:162 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 the copy keeps no repository of its own | rs_restore; x_fail→:175 | N | N |
| 5 | tests/smoke-code-review-security.sh:163 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 the scratch copy is not removed | rs_restore; x_fail→:175 | N | N |
| 6 | tests/smoke-code-review-security.sh:164 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 A3 the argument is ignored (stdin read instead) | rs_restore; x_fail→:175 | N | N |
| 7 | tests/smoke-code-review-security.sh:165 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 A3 extra arguments accepted | rs_restore; x_fail→:175 | N | N |
| 8 | tests/smoke-code-review-security.sh:166 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 A4 no fallback under the cache | rs_restore; x_fail→:175 | N | N |
| 9 | tests/smoke-code-review-security.sh:167 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 A4 the recipe keeps the read-only temp folder | rs_restore; x_fail→:175 | N | N |
| 10 | tests/smoke-code-review-security.sh:168 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 A4 the refusal stops naming the cache | rs_restore; x_fail→:175 | N | N |
| 11 | tests/smoke-code-review-security.sh:169 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 the before snapshot kept in a file the recipe can reach | rs_restore; x_fail→:175 | N | N |
| 12 | tests/smoke-code-review-security.sh:171 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 rework 6 the shown output written to a file the recipe can plant | rs_restore; x_fail→:175 | N | N |
| 13 | tests/smoke-code-review-security.sh:173 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | FR-006 rework 6 the git state left out of the listing | rs_restore; x_fail→:175 | N | N |
| 14 | tests/smoke-code-review-security.sh:174 | hooks/review-repro.sh | - | review-repro.sh: a recipe runs on a scratch copy… (FR-006) | HEF-60 item 7 OLDPWD left set | rs_restore; x_fail→:175 | N | N |
| 15 | tests/smoke-code-review-security.sh:297 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass with excluded words in the body… (exhaustive-review FR-022) | FR-022 the early exit dropped | x_fail→:322 | N | N |
| 16 | tests/smoke-code-review-security.sh:298 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 the one-delimiter-line count dropped | x_fail→:322 | N | N |
| 17 | tests/smoke-code-review-security.sh:299 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 a glob over the whole head instead of the word count | x_fail→:322 | N | N |
| 18 | tests/smoke-code-review-security.sh:300 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 the absolute-path test dropped | x_fail→:322 | N | N |
| 19 | tests/smoke-code-review-security.sh:301 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 a sandbox-disabled retry admitted | x_fail→:322 | N | N |
| 20 | tests/smoke-code-review-security.sh:302 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 heredoc_ok's one-delimiter-line count dropped | x_fail→:322 | N | N |
| 21 | tests/smoke-code-review-security.sh:303 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 the byte allow-list dropped | x_fail→:322 | N | N |
| 22 | tests/smoke-code-review-security.sh:316 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 LC_ALL=C dropped (with the byte allow-list off) — runs only when the UTF-8 locale classes U+2003 as blank (glibc); else :318 prints the equivalent-mutant notice (a natural `mut_skip`) | x_fail→:322 | N | N |
| 23 | tests/smoke-code-review-security.sh:325 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 A3 the argument form's early exit dropped | x_fail reset :323 →:330 | N | N |
| 24 | tests/smoke-code-review-security.sh:326 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 A3 the end anchor dropped | x_fail→:330 | N | N |
| 25 | tests/smoke-code-review-security.sh:327 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 A3 the start anchor dropped | x_fail→:330 | N | N |
| 26 | tests/smoke-code-review-security.sh:328 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 A3 a quote allowed inside the argument | lg_q set :324 (read only here) ; x_fail→:330 | N | N |
| 27 | tests/smoke-code-review-security.sh:329 | hooks/lane-guard.sh | - | lane-guard: the round's two helper heredocs pass… (FR-022) | FR-022 A3 a sandbox-disabled retry admitted | x_fail→:330 | N | N |

Counts: 27 mutants. Cross-check: 37 non-comment candidate lines = 31 attributed + 6 excluded.
Excluded: :153 rs_mut helper definition; :155 helper definition (did-not-apply); :157 helper definition (caught/survived); :291 lg_mut helper definition; :293 helper definition; :295 helper definition.
Note (not a candidate line, not counted): :307-:312 runs a partial lane-guard copy (byte allow-list off) under `sed … >"$lg_md/…"` and expects it to stay GREEN — a behaviour proof that LC_ALL=C alone holds, inside the `if [ -n "$LG_U8" ]` branch; no caught/survived judgement.

### tests/smoke-code-review.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-code-review.sh:172 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked and its verdict computed (exhaustive-review FR-007..FR-010, FR-012) | FR-007 an UNREPRODUCED blocker does not block | x_fail→:196 | N | N |
| 2 | tests/smoke-code-review.sh:173 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-007 the verdict ignores the statuses | x_fail→:196 | N | N |
| 3 | tests/smoke-code-review.sh:174 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-008 the lens rule dropped | x_fail→:196 | N | N |
| 4 | tests/smoke-code-review.sh:175 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-008 a bare none accepted | x_fail→:196 | N | N |
| 5 | tests/smoke-code-review.sh:176 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-009 the finders rule dropped | x_fail→:196 | N | N |
| 6 | tests/smoke-code-review.sh:177 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-009 any finder name accepted | x_fail→:196 | N | N |
| 7 | tests/smoke-code-review.sh:178 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-009 a second Finders: line accepted | x_fail→:196 | N | N |
| 8 | tests/smoke-code-review.sh:179 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-009 a Finders: line under a later heading accepted | x_fail→:196 | N | N |
| 9 | tests/smoke-code-review.sh:180 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 the status rule dropped | x_fail→:196 | N | N |
| 10 | tests/smoke-code-review.sh:181 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 a suggestion must carry a status | x_fail→:196 | N | N |
| 11 | tests/smoke-code-review.sh:182 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 the report's own verdict accepted | x_fail→:196 | N | N |
| 12 | tests/smoke-code-review.sh:183 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 the line rule dropped | x_fail→:196 | N | N |
| 13 | tests/smoke-code-review.sh:184 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 an unknown lens-section line skipped | x_fail→:196 | N | N |
| 14 | tests/smoke-code-review.sh:185 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 a stray code block accepted | x_fail→:196 | N | N |
| 15 | tests/smoke-code-review.sh:186 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 any heading accepted | x_fail→:196 | N | N |
| 16 | tests/smoke-code-review.sh:187 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 a preamble line accepted | x_fail→:196 | N | N |
| 17 | tests/smoke-code-review.sh:188 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 a finding under Open questions accepted | x_fail→:196 | N | N |
| 18 | tests/smoke-code-review.sh:189 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 the Open questions tag rule is case-sensitive | x_fail→:196 | N | N |
| 19 | tests/smoke-code-review.sh:190 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 any none… line accepted | x_fail→:196 | N | N |
| 20 | tests/smoke-code-review.sh:191 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-008 a none line beside findings accepted | x_fail→:196 | N | N |
| 21 | tests/smoke-code-review.sh:192 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 the defect may forge the status | x_fail→:196 | N | N |
| 22 | tests/smoke-code-review.sh:193 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-012 INCOMPLETE drops the BLOCKING line | x_fail→:196 | N | N |
| 23 | tests/smoke-code-review.sh:194 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-010 empty stdin decided | x_fail→:196 | N | N |
| 24 | tests/smoke-code-review.sh:195 | hooks/code-review-lib.sh | - | code-review-check: the round's report is checked… | FR-012 the 500-character cap dropped | x_fail→:196 | N | N |
| 25 | tests/smoke-code-review.sh:278 | hooks/code-review-lib.sh | - | review-route: exhaustive or single, from the ledger entry or the spec folder… (exhaustive-review FR-021) | FR-021 every branch asks the ledger | cr_rh fixture read (rm :284); x_fail→:283 | N | N |
| 26 | tests/smoke-code-review.sh:279 | hooks/code-review-lib.sh | - | review-route: exhaustive or single… | FR-021 a failing ledger dir falls through to the spec folder | x_fail→:283 | N | N |
| 27 | tests/smoke-code-review.sh:280 | hooks/code-review-lib.sh | - | review-route: exhaustive or single… | FR-021 (A3) the spec folder answered relative | x_fail→:283 | N | N |
| 28 | tests/smoke-code-review.sh:281 | hooks/code-review-lib.sh | - | review-route: exhaustive or single… | FR-021 a detached HEAD accepted | x_fail→:283 | N | N |
| 29 | tests/smoke-code-review.sh:282 | hooks/code-review-lib.sh | - | review-route: exhaustive or single… | FR-021 a light entry's spec.md not checked | x_fail→:283 | N | N |
| 30 | tests/smoke-code-review.sh:392 | commands/hef.review.md | - | hef.review code mode and code-reviewer: lenses, cross-tier finder, verifier, preflight, documented calls (exhaustive-review FR-019) | FR-002 the cross-tier finder at the pinned tier | x_fail→:413 | N | N |
| 31 | tests/smoke-code-review.sh:393 | agents/code-reviewer.md | - | hef.review code mode and code-reviewer… | FR-002 the pin moved off fable | x_fail→:413 | N | N |
| 32 | tests/smoke-code-review.sh:394 | agents/code-reviewer.md | - | hef.review code mode and code-reviewer… | FR-015 a lens dropped from the agent | x_fail→:413 | N | N |
| 33 | tests/smoke-code-review.sh:395 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-003 the finder brief asks for fewer findings | x_fail→:413 | N | N |
| 34 | tests/smoke-code-review.sh:396 | agents/code-reviewer.md | - | hef.review code mode and code-reviewer… | FR-003 the verifier role keeps scope over volume | x_fail→:413 | N | N |
| 35 | tests/smoke-code-review.sh:397 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-021 the verifier brief loses the spec folder | x_fail→:413 | N | N |
| 36 | tests/smoke-code-review.sh:398 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-019 a pipe before the check's heredoc | x_fail→:413 | N | N |
| 37 | tests/smoke-code-review.sh:399 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-021 (A1) the preflight dropped | x_fail→:413 | N | N |
| 38 | tests/smoke-code-review.sh:400 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-021 (A6) the refusal falls back to the single reviewer | x_fail→:413 | N | N |
| 39 | tests/smoke-code-review.sh:401 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-021 (A6) the unavailable brief runs recipes | x_fail→:413 | N | N |
| 40 | tests/smoke-code-review.sh:402 | agents/code-reviewer.md | - | hef.review code mode and code-reviewer… | FR-021 (A6) the verifier role forgets the unavailable brief | x_fail→:413 | N | N |
| 41 | tests/smoke-code-review.sh:403 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-022 (A3) the verifier brief back to a heredoc | x_fail→:413 | N | N |
| 42 | tests/smoke-code-review.sh:404 | agents/code-reviewer.md | - | hef.review code mode and code-reviewer… | FR-022 (A3) the verifier role back to a heredoc | x_fail→:413 | N | N |
| 43 | tests/smoke-code-review.sh:405 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-022 (A3) a command after the preflight's argument | x_fail→:413 | N | N |
| 44 | tests/smoke-code-review.sh:406 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-001 the finders spawned in the background | x_fail→:413 | N | N |
| 45 | tests/smoke-code-review.sh:407 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-003 the finder brief asks for its best findings only | x_fail→:413 | N | N |
| 46 | tests/smoke-code-review.sh:408 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-004 a SUGGESTION wins the merge | x_fail→:413 | N | N |
| 47 | tests/smoke-code-review.sh:409 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-005 verifiers take any number of blockers | x_fail→:413 | N | N |
| 48 | tests/smoke-code-review.sh:410 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-011 the re-write allowed on content violations | x_fail→:413 | N | N |
| 49 | tests/smoke-code-review.sh:411 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-013 UNREPRODUCED blockers left out of Open questions | x_fail→:413 | N | N |
| 50 | tests/smoke-code-review.sh:412 | commands/hef.review.md | - | hef.review code mode and code-reviewer… | FR-014 INCOMPLETE reported as a pass in a verify run | x_fail→:413 | N | N |
| 51 | tests/smoke-code-review.sh:451 | evals/review-replay-d31-2/case.yaml | - | hef.review code mode and code-reviewer… (FR-019) | FR-016 A2 allowed_tools dropped | x_fail reset :450 →:458 | N | N |
| 52 | tests/smoke-code-review.sh:452 | evals/review-replay-d22-3/case.yaml | - | hef.review code mode and code-reviewer… | FR-016 A5 a review-repro.sh match back on a grader | x_fail→:458 | N | N |
| 53 | tests/smoke-code-review.sh:454 | evals/review-replay-d25-1/case.yaml | - | hef.review code mode and code-reviewer… | FR-016 the llm grader dropped | x_fail→:458 | N | N |
| 54 | tests/smoke-code-review.sh:455 | evals/review-control-hef-25/case.yaml | - | hef.review code mode and code-reviewer… | FR-017 a control's Agent minimum lowered | x_fail→:458 | N | N |
| 55 | tests/smoke-code-review.sh:456 | evals/review-replay-d22-1/scaffold.sh | - | hef.review code mode and code-reviewer… | FR-016 a short SHA in a scaffold | x_fail→:458 | N | N |
| 56 | tests/smoke-code-review.sh:457 | evals/review-replay-hef-31/case.yaml (case dir deleted, no sed; also edits scaffold.sh — rework 2: was the folder) | - | hef.review code mode and code-reviewer… | FR-017 an item case missing (no did-not-apply check in cr_rmut's delete branch) | x_fail→:458 | N | N |
| 57 | tests/smoke-code-review.sh:490 | evals/README.md | - | hef.review code mode and code-reviewer… | FR-018 a control's results row dropped (inline grep -vF, no did-not-apply check) | cr_tmp_rt made :489, rm :496 | N | N |
| 58 | tests/smoke-code-review.sh:493 | docs/agents.md | - | hef.review code mode and code-reviewer… | FR-020 agents.md loses review-repro.sh's limits (inline sed, no did-not-apply check) | cr_tmp_rt (rm :496) | N | N |

Counts: 58 mutants. Cross-check: 42 non-comment candidate lines = 30 attributed + 12 excluded.
Excluded: :157 cr_mirror helper definition (text "for a mutant"); :160 cr_mut helper definition; :162 helper definition; :164 helper definition; :272 cr_rmut (route) helper definition; :274 helper definition; :276 helper definition; :384 cr_smut helper definition; :387 helper definition; :390 helper definition; :442 cr_rmut (replay, redefines :272) helper definition; :448 helper definition.
Note: cr_rmut is defined twice (:272 route, :442 replay); the call lines of cr_rmut/cr_smut (:278-:282, :392-:412, :451-:457) and the inline :490/:493 do not match the candidate pattern; the rows' attributed candidate lines are :172-:195, :196, :283, :413, :458, :492, :495.

### tests/smoke-forge.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-forge.sh:119 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule, forge hosts, remote → host and SSH prefix, stale lock, fix table (FR-001, FR-002, FR-008, FR-013) | the deny list matched case-sensitively again (FR-002) | $fg_t/forge-lib.mut.sh overwritten; x_fail→:126 | N | N |
| 2 | tests/smoke-forge.sh:120 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | the zero-byte test dropped (D7) | x_fail→:126 | N | N |
| 3 | tests/smoke-forge.sh:121 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | the age test dropped (D7) | x_fail→:126 | N | N |
| 4 | tests/smoke-forge.sh:122 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | the explicit-port arm dropped (D5) | x_fail→:126 | N | N |
| 5 | tests/smoke-forge.sh:123 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | the host-denied line loses 'reports' (P6) | x_fail→:126 | N | N |
| 6 | tests/smoke-forge.sh:124 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | forge_infra_fix's unknown cause answers at exit 0 (constitution 5) | x_fail→:126 | N | N |
| 7 | tests/smoke-forge.sh:125 | hooks/forge-lib.sh | - | forge-lib.sh: hostname rule… | the internal-suffix refusal dropped (FR-002) | x_fail→:126 | N | N |
| 8 | tests/smoke-forge.sh:284 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains (only when absent, only in jq form), the push rewrite for an SSH remote, the stale-lock pre-check (FR-001…) | unless set: a present allowed_domains read as absent (D2) | mutant written INTO the real hooks/ (.smoke-mut-fg-setup.sh; rm in helper + trap); x_fail→:291 | N | N |
| 9 | tests/smoke-forge.sh:285 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | the byte-identical jq-form test dropped (P3) | real hooks/ temp file; x_fail→:291 | N | N |
| 10 | tests/smoke-forge.sh:286 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | a failed rewrite left in push_rewrites (FR-007) | real hooks/ temp file; x_fail→:291 | N | N |
| 11 | tests/smoke-forge.sh:287 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | an explicit SSH push URL rewritten anyway (FR-005) | real hooks/ temp file; x_fail→:291 | N | N |
| 12 | tests/smoke-forge.sh:288 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | the same git config planned twice (FR-005) | real hooks/ temp file; x_fail→:291 | N | N |
| 13 | tests/smoke-forge.sh:289 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | the rewrite dedupe dropped (FR-005) | real hooks/ temp file; x_fail→:291 | N | N |
| 14 | tests/smoke-forge.sh:290 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: the forge hosts in allowed_domains… | the pre-check widened to every repository's lock (FR-010) | real hooks/ temp file; x_fail→:291 | N | N |
| 15 | tests/smoke-forge.sh:390 | hooks/ledger.sh | - | ledger.sh block --kind stall --cause: the enum, stall only, the host check, the reason from the fix table, never over human:intake (FR-013, FR-014) | the cause enum check dropped (FR-013) | x_fail→:394 | N | N |
| 16 | tests/smoke-forge.sh:391 | hooks/ledger.sh | - | ledger.sh block --kind stall --cause… | the stall-only check dropped (FR-014) | x_fail→:394 | N | N |
| 17 | tests/smoke-forge.sh:392 | hooks/ledger.sh | - | ledger.sh block --kind stall --cause… | the \|\| die on forge_infra_fix dropped (constitution 5) | x_fail→:394 | N | N |
| 18 | tests/smoke-forge.sh:393 | hooks/ledger.sh | - | ledger.sh block --kind stall --cause… | the host check dropped (FR-014) | x_fail→:394 | N | N |
| 19 | tests/smoke-forge.sh:431 | hooks/session-launch.sh | - | session-launch.sh --finish: an outcome with infra_cause is a stall with the table's fix line… (FR-011, FR-012, FR-016, S…) | the implement infra_stall call dropped (FR-012, FR-016) | x_fail→:434 | N | N |
| 20 | tests/smoke-forge.sh:432 | hooks/forge-lib.sh | - | session-launch.sh --finish: an outcome with infra_cause… | the printed line rendered from .summary (SC-004) | x_fail→:434 | N | N |
| 21 | tests/smoke-forge.sh:433 | hooks/ledger.sh | - | session-launch.sh --finish: an outcome with infra_cause… | the ledger's host check dropped (SC-004) | x_fail→:434 | N | N |
| 22 | tests/smoke-forge.sh:463 | commands/hef.orchestrate.md | - | session start and the orchestrator: an infra stall goes to the orchestrator with its fix, never a form (FR-015) | the reasoned-stall row (line deleted, fg_omut) | $fg_t/orch.md; x_fail→:466 | N | N |
| 23 | tests/smoke-forge.sh:464 | commands/hef.orchestrate.md | - | session start and the orchestrator: an infra stall… | the Your move line (fg_omut) | $fg_t/orch.md; x_fail→:466 | N | N |
| 24 | tests/smoke-forge.sh:465 | hooks/session-start-context.sh | - | session start and the orchestrator: an infra stall… | the session-start infra arm dropped (P7) | x_fail→:466 | N | N |
| 25 | tests/smoke-forge.sh:487 | docs/install.md | - | docs: install.md pairs setup with the push rewrite and the unsandboxed lock check… (FR-017) | the forge step's pairing line (fg_dmut) | $fg_t/install.md; x_fail→:489 | N | N |
| 26 | tests/smoke-forge.sh:488 | docs/install.md | - | docs: install.md pairs setup with the push rewrite… | the unsandboxed lock check line (fg_dmut) | $fg_t/install.md; x_fail→:489 | N | N |

Counts: 26 mutants. Cross-check: 25 non-comment candidate lines = 6 attributed + 19 excluded.
Excluded: :28 fg_lmut helper definition; :30 helper definition (sed > copy); :31 helper definition; :33 helper definition; :248 behaviour call with comment text "it ran only as a mutant before"; :277 fg_smut helper definition; :279 helper definition; :280 helper definition; :282 helper definition; :351 fg_mirror helper definition (text "for a mutant"); :354 fg_hmut helper definition; :355 helper definition; :356 helper definition; :358 helper definition; :384 fault-injection fixture inside behaviour case fg_case_ledger (a drifted forge-lib.sh copy whose expected outcome is a behaviour assertion "a cause with no fix line dies", no caught/survived); :460 fg_omut helper definition; :461 helper definition; :484 fg_dmut helper definition; :485 helper definition.
Note: none of the call lines (fg_lmut/fg_smut/fg_hmut/fg_omut/fg_dmut) match the candidate pattern; the attributed candidate lines are the six folded ok lines. Folded counts disagree with the calls: :126 says "6 mutations caught" for 7 fg_lmut calls; :291 says "4" for 7 fg_smut calls.

### tests/smoke-forward-fixes.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-forward-fixes.sh:75 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the cap of 3 holds on a respelt URL, through each key arm (merge-forward-fixes FR-001 FR-013) | the PR key's fold dropped (fw_fold_cases over 5 respellings, one mutant) | HEF-100..103,126 entries+worktrees+branches rebuilt; fw_unmut (FW_LG); x_fail→:82 | N | N |
| 2 | tests/smoke-forward-fixes.sh:76 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the cap of 3 holds on a respelt URL… | the live url's key dropped | HEF-108 entry; fw_unmut; x_fail→:82 | N | N |
| 3 | tests/smoke-forward-fixes.sh:78 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the cap of 3 holds on a respelt URL… | the rows' forge_url key dropped | HEF-109 entry; fw_unmut; x_fail→:82 | N | N |
| 4 | tests/smoke-forward-fixes.sh:80 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the cap of 3 holds on a respelt URL… | forge_url recorded from .pr.url | HEF-128 entry; reads fw_live (set :66, behaviour); fw_unmut; x_fail→:82 | N | N |
| 5 | tests/smoke-forward-fixes.sh:115 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a refusal the PR's own data decides blocks conflict; a transient one changes nothing (FR-002 FR-003 FR-004) | the URL shape dies again (pre-fix die restored) | HEF-114 entry rewritten (behaviour read it earlier at :101; :124 rewrites again); reads fw_pre (:114); fw_unmut; x_fail→:127 | N | N |
| 6 | tests/smoke-forward-fixes.sh:117 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a refusal the PR's own data decides… | the refs die again (pre-fix die restored) | HEF-110 entry rewritten; reads fw_pre; fw_unmut; x_fail→:127 | N | N |
| 7 | tests/smoke-forward-fixes.sh:122 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a refusal the PR's own data decides… | the invalid-name arm dropped (fw_arm) | HEF-110 entry; fw_unmut (in fw_arm); x_fail→:127 | N | N |
| 8 | tests/smoke-forward-fixes.sh:123 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a refusal the PR's own data decides… | the full-sha arm dropped (fw_arm) | HEF-113 entry; fw_unmut; x_fail→:127 | N | N |
| 9 | tests/smoke-forward-fixes.sh:124 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a refusal the PR's own data decides… | the URL put back in the reason (echo) | HEF-114 entry; fw_unmut; x_fail→:127 | N | N |
| 10 | tests/smoke-forward-fixes.sh:154 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a write during the live read is never erased; the lock is never left (FR-005 FR-013) | the byte compare dropped | setup :153 HEF-124 worktree/entry (read only here and by :156); fw_racer gh.hook, rm -f :155 outside; fw_unmut; x_fail→:163 | N | N |
| 11 | tests/smoke-forward-fixes.sh:156 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a write during the live read… | the unlock's rmdir dropped | HEF-124 entry; leaves .claim.lock → rmdir :158 outside (restore); fw_unmut :158; x_fail→:163 | N | N |
| 12 | tests/smoke-forward-fixes.sh:160 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: a write during the live read… | claim_lock dropped from forward_commit | setup :159 HEF-125 + mkdir .claim.lock + fw_snap (read only here); rmdir + fw_unmut :161 outside (restore); x_fail→:163 | N | N |
| 13 | tests/smoke-forward-fixes.sh:170 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: feat+x, user@fix, a=b, x,y, p%20 move; shell words still block; rework and its launch agree (FR-006 FR-013) | the plain-ref class narrowed back | HEF-130 entry (fw_entry :172 recreates, behaviour); fw_unmut; x_fail→:197 | N | N |
| 14 | tests/smoke-forward-fixes.sh:189 | hooks/session-launch-rework.sh | - | Merge forward fixes: feat+x, user@fix… | the launch's class narrowed back (fw_mut_sl) | fw_unmut (FW_LG/FW_SL); x_fail→:197 | N | N |
| 15 | tests/smoke-forward-fixes.sh:194 | hooks/session-launch-rework.sh | - | Merge forward fixes: feat+x, user@fix… | one copy of the plain-ref class changed (inline sed > $fw_t/slr.mut; judged :196 fw_re_same) | $fw_t/slr.mut; x_fail→:197 | N | N |
| 16 | tests/smoke-forward-fixes.sh:217 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the URL-shape and D13 builder-claim mutation checks catch their mutants and report a sham (FR-007 FR-008 FR-009) | the PR URL shape check bypassed (fw_chk_url_shape, FW_URL_MUT) | HEF-120 entry; fw_unmut in fn; x_fail→:221 | N | N |
| 17 | tests/smoke-forward-fixes.sh:218 | hooks/ledger-lifecycle.sh | - | Merge forward fixes: the URL-shape and D13 builder-claim mutation checks… | sham: url shape (FORWARD_CAP=3 # sham — must be reported as one survivor) | fw_survived redefined then restored by eval (in fw_live); HEF-122 entry; x_fail→:221 | N | N |
| 18 | tests/smoke-forward-fixes.sh:219 | hooks/session-launch.sh | - | Merge forward fixes: the URL-shape and D13 builder-claim mutation checks… | the forwarded --finish records a run, yet the builder kept its claim (fw_chk_d13_claim, FW_D13_MUT) | project-status.json lane_mode interactive set+restored in fn; HEF-121 claim, owner nulled in fn; fw_unmut; x_fail→:221 | N | N |
| 19 | tests/smoke-forward-fixes.sh:220 | hooks/session-launch.sh | - | Merge forward fixes: the URL-shape and D13 builder-claim mutation checks… | sham: D13 builder claim (FW_D13_SHAM — must be reported as one survivor) | fw_survived redefined+restored; project-status.json set+restored; HEF-123; x_fail→:221 | N | N |

Counts: 19 mutants (17 real + 2 shams, rows 17 and 19). Cross-check: 25 non-comment candidate lines = 17 attributed + 8 excluded.
Excluded: :14 sourcing preflight (`declare -F … fw_mut fw_mut_sl …`); :48 fw_fold_cases helper definition (text "[mutant label]"); :119 fw_arm helper definition; :120 helper definition (fw_mut call inside fw_arm); :150 fault injection via fw_mut (write_entry → false) judged as behaviour "a failed write must fail the forward / no lock left", reported in the behaviour clause of :163 — not caught/survived, BUT it calls a mutant helper (fw_mut) outside any mutant, so the MUT_HELPERS outside-a-block check would flag it; :200 head_ title text ("mutation checks"); :206 fw_chk_url_shape helper definition; :216 fw_live helper definition.
Note: fw_mut / fw_mut_sl / fw_survived / fw_unmut are defined in tests/smoke-forward.sh (:80, :304, :87, :305).

### tests/smoke-forward-routing.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-forward-routing.sh:25 | hooks/session-launch.sh | - | Merge forward: each routing caller reverted to the old conflict block turns the suite red (merge-forward FR-017 FR-006 FR-007) | the deploy route blocks conflict again (fw_mut_sl) | setup :24 HEF-70 (read only here); fw_unmut; x_fail→:39 | N | N |
| 2 | tests/smoke-forward-routing.sh:28 | hooks/session-launch.sh | - | Merge forward: each routing caller reverted… | the deploy route drops behind (fw_mut_sl) | setup :27 HEF-71 (read only here); fw_unmut; x_fail→:39 | N | N |
| 3 | tests/smoke-forward-routing.sh:33 | hooks/ledger-recipes.sh | - | Merge forward: each routing caller reverted… | merge_state_step no longer forwards (inside `fw_take HEF-72 && {…}`) | project-status.json merge_by lane set :31, restored :38 (outside); why.md :31; fw_unmut; x_fail→:39 | N | N |
| 4 | tests/smoke-forward-routing.sh:36 | hooks/ledger-actions.sh | - | Merge forward: each routing caller reverted… | action stop --block conflict no longer forwards (inside `fw_take HEF-73 && {…}`) | project-status.json (:31/:38); fw_unmut; x_fail→:39 | N | N |
| 5 | tests/smoke-forward-routing.sh:52 | hooks/ledger-lifecycle.sh | - | Merge forward: only a plain ref is merged forward; the cap of 3 counts per PR, whatever the URL's tail (merge-forward FR-005) | the plain-ref check bypassed (2 survived clauses :53/:54) | HEF-82 entry; fw_o; fw_unmut; x_fail→:83 | N | N |
| 6 | tests/smoke-forward-routing.sh:63 | hooks/ledger-lifecycle.sh | - | Merge forward: only a plain ref is merged forward… | the cap compares raw URLs again | HEF-84 worktree/entry; $fw_t/pr.json url rewritten by fw_cap_tail (pr.json also rewritten by behaviour :61); fw_unmut; x_fail→:83 | N | N |
| 7 | tests/smoke-forward-routing.sh:73 | hooks/session-launch-forward.sh | - | Merge forward: only a plain ref is merged forward… | the non-pr URL drop removed (fw_mut_sl) | setup :72 HEF-87 + fake result (read only here); fw_unmut; x_fail→:83 | N | N |
| 8 | tests/smoke-forward-routing.sh:81 | hooks/session-launch-forward.sh | - | Merge forward: only a plain ref is merged forward… | the reopen cut removed (fw_mut_sl) | HEF-91 (reopen event added :79 by behaviour); fw_unmut; x_fail→:83 | N | N |

Counts: 8 mutants. Cross-check: 8 non-comment candidate lines = 7 attributed + 1 excluded.
Excluded: :13 sourcing preflight (`declare -F … fw_mut fw_mut_sl …`).
Note: the fw_mut_sl call lines (:25, :28, :73, :81) do not match the candidate pattern. The folded ok :83 says "both mutants caught" but its section has 4 (rows 5–8).

### tests/smoke-forward.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-forward.sh:242 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed on a scratch copy is caught (merge-forward FR-017, SC-004) | the phase guard dropped | setup :241 HEF-6 + rm action + fw_snap (read only here); FW_LG left set (overwritten by next fw_mut, unset :279/:287); x_fail→:288 | N | N |
| 2 | tests/smoke-forward.sh:245 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | any live verdict accepted | setup :244 HEF-6 CLEAN + snap; FW_LG left set; x_fail→:288 | N | N |
| 3 | tests/smoke-forward.sh:248 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the D12 block-kind refusal dropped | setup :247; FW_LG left set; x_fail→:288 | N | N |
| 4 | tests/smoke-forward.sh:251 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the merge-action refusal dropped | setup :250 approved action file HEF-6-A1, rm :252 outside (restore); FW_LG; x_fail→:288 | N | N |
| 5 | tests/smoke-forward.sh:255 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the pid guard dropped | setup :254 headless owner; FW_LG; x_fail→:288 | N | N |
| 6 | tests/smoke-forward.sh:258 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the worker refusal dropped (`if fw_mut …; then (…) ; fi`) | setup :257; runs forward in ( … ) but judges in parent; FW_LG; x_fail→:288 | N | N |
| 7 | tests/smoke-forward.sh:265 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the worktree test dropped | setup :264 HEF-7; FW_LG; x_fail→:288 | N | N |
| 8 | tests/smoke-forward.sh:267 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the branch comparison dropped | setup :266 HEF-8; FW_LG; x_fail→:288 | N | N |
| 9 | tests/smoke-forward.sh:269 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the test reads .worktree (launch path) | setup :268 HEF-10 .worktree rewritten; FW_LG; x_fail→:288 | N | N |
| 10 | tests/smoke-forward.sh:272 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the answers consumption dropped | setup :271 HEF-4; FW_LG; x_fail→:288 | N | N |
| 11 | tests/smoke-forward.sh:275 | hooks/ledger-lifecycle.sh | - | Merge forward mutations: each guard removed… | the cap dropped | setup :274 HEF-12 (HEF-12 re-created :279 for the control); FW_LG; x_fail→:288 | N | N |
| 12 | tests/smoke-forward.sh:277 | hooks/lane-lib.sh | - | Merge forward mutations: each guard removed… | the forward case dropped from is_person_sub (--past-cap person gate) | setup :276 HEF-14 + snap; FW_LG unset :279 (outside); x_fail→:288 | N | N |
| 13 | tests/smoke-forward.sh:281 | hooks/ledger-lanes.sh | - | Merge forward mutations: each guard removed… | the conflict admission dropped from questions_item | reads HEF-12 blocked by the real forward + control :279-:280 (behaviour, outside); FW_LG; x_fail→:288 | N | N |
| 14 | tests/smoke-forward.sh:284 | hooks/ledger.sh | - | Merge forward mutations: each guard removed… | the --forward-consumed flag removed | setup :283 HEF-17; FW_LG; x_fail→:288 | N | N |
| 15 | tests/smoke-forward.sh:286 | hooks/ledger.sh | - | Merge forward mutations: each guard removed… | an empty forwards array written where there were none | setup :285 HEF-16; FW_LG unset :287 (outside); x_fail→:288 | N | N |
| 16 | tests/smoke-forward.sh:327 | hooks/session-launch-forward.sh | - | Merge forward: deploy conflict/behind → ledger.sh forward; a refusal is a note on stderr, never an exit (merge-forward FR-006 D14) | forward_route exits on a refusal (`if fw_mut_sl …; then …; fi; fw_unmut`) | reads HEF-22 (behaviour :321); fw_unmut :329; x_fail→:330 | N | N |
| 17 | tests/smoke-forward.sh:362 | hooks/session-launch.sh | - | Merge forward: the lane babysit forwards, then deploy --finish admits it — no run, no transcription (merge-forward FR-006 D13) | the forwarded --finish transcribes (fw_mut_sl) | setup :361 fw_d13 HEF-26 (read only here); fw_unmut; x_fail→:370 | N | N |
| 18 | tests/smoke-forward.sh:366 | hooks/session-launch.sh | - | Merge forward: the lane babysit forwards… | forwarded_since_prepare dropped from the owner check (fw_mut_sl) | setup :365 fw_d13 HEF-28; project-status.json reset :368 + fw_put HEF-24 :369 after (outside); fw_unmut; x_fail→:370 | N | N |
| 19 | tests/smoke-forward.sh:413 | hooks/ledger-recipes.sh | - | Merge forward: a lane merge that finds conflict/behind sends the entry back to the build stage (merge-forward FR-007 D14) | merge_state_step calls forward_cmd outside a subshell (inside `fw_take HEF-34 && fw_mut …`) | HEF-34 take; fw_unmut; x_fail→:418 | N | N |
| 20 | tests/smoke-forward.sh:415 | hooks/ledger-actions.sh | - | Merge forward: a lane merge that finds conflict/behind… | action stop calls forward_cmd outside a subshell (inside `fw_take HEF-35 && fw_mut …`) | HEF-35 take, FakeGh UNKNOWN; fw_unmut; x_fail→:418 | N | N |
| 21 | tests/smoke-forward.sh:441 | hooks/session-launch.sh | - | Merge forward: the implement launch builds the merge-forward prompt from the hashed brief and the answers (merge-forward FR-009 FR-014 FR-005a) | question added to every implement schema (fw_mut_sl) | reads HEF-37; fw_unmut; x_fail→:463 | N | N |
| 22 | tests/smoke-forward.sh:449 | hooks/launch-item.sh | - | Merge forward: the implement launch builds the merge-forward prompt… | the brief's hash check skipped (fw_mut_sl) | reads HEF-38 + fw_c0 (behaviour); fw_unmut; x_fail→:463 | N | N |
| 23 | tests/smoke-forward.sh:461 | hooks/session-launch-forward.sh | - | Merge forward: the implement launch builds the merge-forward prompt… | the worktree re-check dropped (fw_mut_sl) | reads HEF-40 + fw_c0; fw_unmut; x_fail→:463 | N | N |
| 24 | tests/smoke-forward.sh:490 | hooks/session-launch-forward.sh | - | Merge forward: outcome pr consumes the brief and re-runs the verifier; another route or PR is never recorded (merge-forward FR-010 FR-010a FR-011) | the route keep dropped (fw_mut_sl) | HEF-43; fw_unmut; x_fail→:498 | N | N |
| 25 | tests/smoke-forward.sh:493 | hooks/session-launch-forward.sh | - | Merge forward: outcome pr consumes the brief… | the pr_url check dropped (fw_mut_sl) | HEF-44; fw_unmut; x_fail→:498 | N | N |
| 26 | tests/smoke-forward.sh:496 | hooks/session-launch-forward.sh | - | Merge forward: outcome pr consumes the brief… | --forward-consumed dropped on pr (fw_mut_sl) | HEF-45; fw_unmut; x_fail→:498 | N | N |
| 27 | tests/smoke-forward.sh:523 | hooks/session-launch-forward.sh | - | Merge forward: blocked human:clarify writes the question (or the summary) for ledger.sh questions, comments neutralised, the tail kept (merge-forward FR-012 FR-013 FR-013a) | the <!-- rewrite dropped (fw_mut_sl) | HEF-49; fw_unmut; x_fail→:529 | N | N |
| 28 | tests/smoke-forward.sh:525 | hooks/session-launch-forward.sh | - | Merge forward: blocked human:clarify writes the question… | --question dropped from the implement block (fw_mut_sl) | HEF-50; fw_unmut; x_fail→:529 | N | N |
| 29 | tests/smoke-forward.sh:528 | hooks/session-launch-forward.sh | - | Merge forward: blocked human:clarify writes the question… | the 8000-byte cap dropped (fw_mut_sl) | HEF-51; fw_unmut; x_fail→:529 | N | N |

Counts: 29 mutants. Cross-check: 32 non-comment candidate lines = 24 attributed + 8 excluded.
Excluded: :80 fw_mut helper definition; :83 helper definition (sed > copy); :84 helper definition (did-not-apply); :87 fw_survived helper definition; :234 head_ title text ("Merge forward mutations"); :236 fw_mut_moves helper definition; :280 behaviour control check text ("before the mutation"); :304 fw_mut_sl helper definition.
Note: the fw_mut_sl call lines (:327, :362, :366, :441, :449, :461, :490, :493, :496, :523, :525, :528) do NOT match `_mut `; :413/:415 match via `&& fw_mut `. The SMOKE_LIVE section (:538-:593) holds no mutant.

### tests/smoke-github-board.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-github-board.sh:137 | hooks/board-github.sh | - | GitHub Project board: ids are <prefix>-<issue number>, read fail closed (FR-002, FR-009, NR-001, NR-005) | the issue-null check dropped (NR-001) | x_fail→:140 | N | N |
| 2 | tests/smoke-github-board.sh:139 | hooks/board-github.sh | - | GitHub Project board: ids are <prefix>-<issue number>… | the Project membership check dropped (FR-002) | x_fail→:140 | N | N |
| 3 | tests/smoke-github-board.sh:156 | hooks/board-github.sh | - | GitHub Project board: --list walks every page and refuses a column the Project does not have (FR-001) | the option check skipped (FR-001) | x_fail→:159 | N | N |
| 4 | tests/smoke-github-board.sh:158 | hooks/board-github.sh | - | GitHub Project board: --list walks every page… | the page walk stops after one page (FR-001) | x_fail→:159 | N | N |
| 5 | tests/smoke-github-board.sh:182 | hooks/status-board.sh | - | GitHub Project board: an issue reads like a tasks item — raw for the hash, delimited for a model (FR-003..FR-005, NR-002) | --item without the comment strip (NR-002) | x_fail→:183 | N | N |
| 6 | tests/smoke-github-board.sh:201 | hooks/board-github.sh | - | GitHub Project board: --item-trust (FR-007, NR-003) | the author association check skipped (NR-003) | x_fail→:204 | N | N |
| 7 | tests/smoke-github-board.sh:203 | hooks/board-github.sh | - | GitHub Project board: --item-trust (FR-007, NR-003) | the editor check skipped (FR-007) | x_fail→:204 | N | N |
| 8 | tests/smoke-github-board.sh:234 | hooks/status-board.sh | - | status-board --add: one create, the description or the RFC line, never both (FR-008) | the tasks heading check dropped (FR-008) | t_fr008t works on a throwaway copy of the tasks fixture; x_fail→:256 | N | N |
| 9 | tests/smoke-github-board.sh:287 | hooks/board-github.sh | - | GitHub Project board: no read mode writes to GitHub (NR-004) | a read mode that comments (NR-004) | gb log (t_nr004); x_fail→:288 | N | N |
| 10 | tests/smoke-github-board.sh:308 | hooks/ledger.sh | - | ledger.sh register on a github board: the kind and url recorded; an untrusted author's entry is born blocked (FR-006, FR-007, NR-003) | init's born-blocked clause dropped (FR-007) | leaves BC-44 unblocked → restored by the real re-run t_fr007r :309 (outside; the publish case needs it); x_fail→:314 | N | N |
| 11 | tests/smoke-github-board.sh:377 | hooks/hefesto-setup.sh | - | hefesto-setup.sh: no allow rule admits status-board.sh --set-status (NR-004) | an allow rule for --set-status added to setup (inline sed :377, survived :378, did-not-apply :379) | gb_md temp (rm :379); x_fail→:380 | N | N |
| 12 | tests/smoke-github-board.sh:396 | hooks/board-github.sh | - | GitHub Project board: a repo named in another case, --check on the lane config, and two sharp edges (FR-001, FR-008, FR-009, FR-011, FR-012) | the case-insensitive repo match dropped (NR-001) | t_case sets+resets board cfg (gb_cfg); gb_cfg :397 outside; x_fail→:425 | N | N |
| 13 | tests/smoke-github-board.sh:416 | hooks/board-github.sh | - | GitHub Project board: a repo named in another case… | --check without the column map check (FR-011) | x_fail→:425 | N | N |

Counts: 13 mutants. Cross-check: 30 non-comment candidate lines = 25 attributed + 5 excluded.
Excluded: :117 gb_mut helper definition; :119 helper definition (sed > copy); :120 helper definition; :123 helper definition; :229 t_fr008t test-function definition (text "a surviving mutant").
Attributed includes :309 (the restore re-run after mutant :308, whose comment names the mutant).

### tests/smoke-item-kind.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-item-kind.sh:116 | hooks/ledger-automerge.sh | - | item-kind-downgrade mutations: the record guard, the launcher marker, the signature, and each kind in automerge's union (HEF-54 FR-008 SC-003) | M1: the record guard deleted (inverted: survived = mutant still refused) | setup :117 am_entry HEF-48 (read only here); $am_t/mut-M1 left; IK_LG left set; x_fail→:135 | N | N |
| 2 | tests/smoke-item-kind.sh:118 | hooks/ledger-automerge.sh | - | item-kind-downgrade mutations… | M3: the session-id half of the launcher marker dropped | setup :119 am_entry HEF-48; IK_LG; x_fail→:135 | N | N |
| 3 | tests/smoke-item-kind.sh:121 | hooks/ledger-automerge.sh | hooks/ledger-lanes.sh (record_decider's person gate, inline sed :126 into mut-M4, did-not-apply :127) | item-kind-downgrade mutations… | M4: the --reviewed-by-human test dropped (two layers) | setup :128 am_entry HEF-48; IK_LG; x_fail→:135 | N | N |
| 4 | tests/smoke-item-kind.sh:129 | hooks/ledger-automerge.sh | - | item-kind-downgrade mutations… | M2: intake_kind dropped from automerge's union | setup :130 am_pr 47 (fake PR reset, read only here); gh.log cleared; x_fail→:135 | N | N |
| 5 | tests/smoke-item-kind.sh:132 | hooks/ledger-automerge.sh | - | item-kind-downgrade mutations… | M5: item_kind dropped from automerge's union | setup :133 am_pr 46; gh.log cleared; x_fail→:135 | N | N |

Counts: 5 mutants. Cross-check: 16 non-comment candidate lines = 8 attributed + 8 excluded.
Excluded: :94 head_ title text ("mutations"); :97 ik_mutant helper definition; :101 helper definition (sed > copy); :102 helper definition (did-not-apply); :105 ik_mut_records helper definition; :109 helper definition (survived); :111 ik_mut_merges helper definition; :114 helper definition (survived).
### tests/smoke-lane-cache.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lane-cache.sh:59 | hooks/lane-build.sh | - | lane-build.sh: the caches point into the lane cache, and only inside the sandbox (FR-001, FR-002, NR-002) | probe check dropped (NR-002) | - | N | N |
| 2 | tests/smoke-lane-cache.sh:60 | hooks/lane-build.sh | - | (same as 1) | env check dropped (FR-002) | - | N | N |
| 3 | tests/smoke-lane-cache.sh:61 | hooks/lane-build.sh | - | (same as 1) | exact shape loosened (FR-002) | - | N | N |
| 4 | tests/smoke-lane-cache.sh:62 | hooks/lane-build.sh | - | (same as 1) | probe folder check dropped (NR-002) | - | N | N |
| 5 | tests/smoke-lane-cache.sh:63 | hooks/lane-build.sh | - | (same as 1) | cache writability check dropped (FR-002) | - | N | N |
| 6 | tests/smoke-lane-cache.sh:120 | hooks/hefesto-setup.sh | - | hefesto-setup.sh --lanes: the lane cache in allowWrite, its path in env, never a cache variable or an allow rule (FR-003, FR-004, FR-006, NR-001, NR-003, NR-004) | GOCACHE in the settings env (NR-003) | mutant file written in the real hooks/ (`hooks/.smoke-mut-lc-setup.sh`); runs `lc_su --lanes` then `--remove` on the fixture settings inside lc_smut | N | N |
| 7 | tests/smoke-lane-cache.sh:121 | hooks/hefesto-setup.sh | - | (same as 6) | allow rule for the wrapper (NR-004) | same as 6 | N | N |
| 8 | tests/smoke-lane-cache.sh:161 | hooks/lane-guard.sh | - | lane-guard: no command that leaves the sandbox may name lane-build.sh or the lane cache (FR-005, NR-001) | exclusion branch dropped (FR-005) | - | N | N |
| 9 | tests/smoke-lane-cache.sh:162 | hooks/lane-guard.sh | - | (same as 8) | sandbox-disabled branch dropped (FR-005) | - | N | N |
| 10 | tests/smoke-lane-cache.sh:163 | hooks/lane-guard.sh | - | (same as 8) | cache substring dropped (FR-005) | - | N | N |
| 11 | tests/smoke-lane-cache.sh:164 | hooks/lane-guard.sh | - | (same as 8) | case folding dropped (FR-005) | - | N | N |

Counts: 11 mutants (lc_mut ×5, lc_smut ×2, lc_gmut ×4). Cross-check: 19 non-comment candidate lines = 5 attributed (:59-63) + 14 excluded. (:120-121 and :161-164 call `lc_smut`/`lc_gmut`, which do not match `_mut `.)
Excluded: :27 helper definition (lc_mut); :29 helper definition; :30 helper definition; :32 helper definition; :64 folded ok ("5 mutations caught"); :114 helper definition (lc_smut); :116 helper definition; :117 helper definition; :119 helper definition; :123 folded ok ("2 mutations caught"); :157 helper definition (lc_gmut); :158 helper definition; :160 helper definition; :166 folded ok ("4 mutations caught"). Whole-line comment dropped: :113.

### tests/smoke-lane-driver-ledger.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lane-driver-ledger.sh:97 | hooks/ledger-lanes.sh | hooks/ledger.sh (the fault-injected write from :91, shared with the SC-015 behaviour check :92-95) | Single-lane driver, ledger half: reap, next --skip and exit 3, plan/verify attempts and their resets (single-lane-driver FR-003, FR-004a, FR-008, FR-009, FR-015) | failed-write check dropped (reap exit) | sits inside the behaviour `if ld_mut ledger.sh "$ld_fail_w"` block (:91-98); :96 `ld_reap_fx; touch …` is set up only for it; reap releases entries in `$ld_rd`; ld_caught counter | N | N |
| 2 | tests/smoke-lane-driver-ledger.sh:99 | hooks/ledger-lanes.sh | - | (same as 1) | reap's worker refusal dropped | `ld_reap_fx` on the same line (set-up only for it); ld_unmut; ld_caught | N | N |
| 3 | tests/smoke-lane-driver-ledger.sh:101 | hooks/ledger-lanes.sh | - | (same as 1) | reaped list never printed | `ld_reap_fx` on the same line; reap releases LD-R1; ld_caught | N | N |
| 4 | tests/smoke-lane-driver-ledger.sh:113 | hooks/ledger-lanes.sh | - | (same as 1) | live-launcher skip dropped | `ld_live` on the same line starts a background launcher (ld_lp); `kill/wait "$ld_lp"` at :115 (outside) must move with it; ld_caught | N | N |
| 5 | tests/smoke-lane-driver-ledger.sh:120 | hooks/ledger-lanes.sh | - | (same as 1) | launcher_alive matching any session-launch.sh | `ld_live LD-R12` on the same line (background launcher); `kill/wait` at :122 (outside); ld_caught | N | N |
| 6 | tests/smoke-lane-driver-ledger.sh:151 | hooks/ledger.sh | - | Single-lane driver: ledger.sh next --skip never returns a listed id; nothing → exit 3, an error → 1 (single-lane-driver FR-004a) | control-character refusal dropped | ld_caught | N | N |
| 7 | tests/smoke-lane-driver-ledger.sh:163#1 | hooks/ledger.sh | - | (same as 6) | exit 3 mapped as 1: empty ledger | one copy (:163) judged three times (:164-166), each a separate ld_catch; ld_caught | N | N |
| 8 | tests/smoke-lane-driver-ledger.sh:163#2 | hooks/ledger.sh | - | (same as 6) | exit 3 mapped as 1: nothing dispatchable | (as 7) | N | N |
| 9 | tests/smoke-lane-driver-ledger.sh:163#3 | hooks/ledger.sh | - | (same as 6) | exit 3 mapped as 1: every repo busy | `ld_own "$ld_kd" LD-X3` (:166) re-owns LD-X3 on the external board, never reset; ld_caught | N | N |
| 10 | tests/smoke-lane-driver-ledger.sh:168 | hooks/ledger.sh | - | (same as 6) | --skip ignored | ld_caught | N | N |
| 11 | tests/smoke-lane-driver-ledger.sh:202 | hooks/ledger.sh | - | Single-lane driver: the 4th plan claim and the 4th verify claim record a stall; implement keeps its own count (single-lane-driver FR-008) | stall over any non-human block restored | creates entry LD-A7 (`ld_verdict4`); ld_caught | N | N |
| 12 | tests/smoke-lane-driver-ledger.sh:209 | hooks/ledger.sh | - | (same as 11) | no role count (4th plan claim allowed) | :208 `ld_put LD-A5` set-up only for it; claims LD-A5; restore `ld_set LD-A5 '.owner = null'` at :211 (outside) must move in; ld_caught | N | N |
| 13 | tests/smoke-lane-driver-ledger.sh:246 | hooks/ledger-rework.sh | - | Single-lane driver: unblock, intake clear, answer, revise, the plan approval, rework, forward and reopen each clear .role_attempts (single-lane-driver FR-009) | reset site without role_attempts = {} (static check) | ld_caught | N | N |
| 14 | tests/smoke-lane-driver-ledger.sh:248 | hooks/ledger.sh | - | (same as 13) | unblock's role reset dropped (behaviour) | :247 `ld_put LD-S1` set-up only for it; unblocks LD-S1; one copy judged twice (:248, :249); ld_caught | N | N |
| 15 | tests/smoke-lane-driver-ledger.sh:249 | hooks/ledger.sh | - | (same as 13) | unblock's role reset dropped (static check) | same copy as 14; ld_caught | N | N |
| 16 | tests/smoke-lane-driver-ledger.sh:258 | hooks/ledger.sh | - | Single-lane driver: ledger.sh verdict --gate tests is accepted (single-lane-driver FR-015) | tests dropped from GATES | appends a PASS verdict to LD-V1 when it survives; ld_caught | N | N |

Counts: 16 mutants (13 sed copies; :163 is one copy counted three times and :248 one copy counted twice by `ld_catch`, so 16 counted mutants per D12). Cross-check: 24 non-comment candidate lines = 12 attributed (:99, :101, :113, :120, :151, :163, :168, :202, :209, :246, :248, :258) + 12 excluded.
Excluded: :62 helper definition (ld_mut_add); :63 helper definition; :65 helper definition (ld_mut); :67 helper definition (ld_survived); :68 helper definition (ld_catch counter); :91 fault-injected ledger.sh for the SC-015 behaviour check :92-95 (not a mutant; base of row 1); :123 folded ok ("$ld_caught mutations caught"); :169 folded ok; :212 folded ok; :250 folded ok; :259 folded ok; :263 `unset -f` of the helpers. Whole-line comments dropped: :6, :19, :162.

### tests/smoke-lane-driver-security.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lane-driver-security.sh:123 | hooks/session-launch-tests.sh | hooks/run-bounded.sh (replaced by the shim, `ts_rbshim`) | Single-lane driver, security: tier 1 before the verifier, and the worker refusals (single-lane-driver FR-014, FR-015) | run-bounded.sh bound dropped | ts_rbshim in the scratch copy; entry TS-B1; ts_unmut after `fi` (outside); ts_caught | N | N |
| 2 | tests/smoke-lane-driver-security.sh:127 | hooks/session-launch-tests.sh | - | (same as 1) | config read from the worktree | entry TS-A1, `$ts_t/which`; ts_unmut outside; ts_caught | N | N |
| 3 | tests/smoke-lane-driver-security.sh:130 | hooks/session-launch-tests.sh | - | (same as 1) | tests FAIL not reworked | entry TS-A2; ts_unmut outside; ts_caught | N | N |
| 4 | tests/smoke-lane-driver-security.sh:133 | hooks/session-launch.sh | - | (same as 1) | TESTS_ONLY guard dropped (review synthesized) | entry TS-A3; ts_unmut outside; ts_caught | N | N |
| 5 | tests/smoke-lane-driver-security.sh:153 | hooks/session-launch.sh | - | (same as 1) | tests-config refusal moved after the claim | :152 `ts_entry TS-C` set-up only for it; writes `$ts_w/.claude/project-status.json` (tests_timeout_min 241) inside the block, read by later cases until rewritten; ts_caught | N | N |
| 6 | tests/smoke-lane-driver-security.sh:185 | hooks/session-launch-tests.sh | - | (same as 1) | worker env dropped from the suite | entry TS-D1, `$ts_t/suite.env`; re-runs `ts_worker_case` (rewrites `$ts_t/f.out`, entry TS-S); judged twice (:187 kill, :188 survived-only); ts_caught | N | N |
| 7 | tests/smoke-lane-driver-security.sh:190 | hooks/session-launch.sh | - | (same as 1) | tier 1 skipped under HEFESTO_TRUSTED_TOP | entry TS-T1; ts_caught | N | N |
| 8 | tests/smoke-lane-driver-security.sh:212 | hooks/session-launch-tests.sh | - | (same as 1) | pin comparison dropped | entry TS-P4, `$ts_t/pinned.ran` (existing file from :208 read by the judge); ts_caught | N | N |
| 9 | tests/smoke-lane-driver-security.sh:224 | hooks/session-launch-tests.sh | - | (same as 1) | removed-key refusal dropped | entry TS-P6, board config rewritten by `ts_unpinned_case`; ts_caught | N | N |
| 10 | tests/smoke-lane-driver-security.sh:237 | hooks/session-launch-tests.sh | - | (same as 1) | empty-hash refusal dropped | ts_o; ts_caught | N | N |
| 11 | tests/smoke-lane-driver-security.sh:271 | hooks/session-launch.sh | - (same file also gets the heartbeat-period sed `ts_hb_sed`) | (same as 1) | heartbeat watching $$ only | background launcher; `ts_hb_case` restores `.owner = null` inside the helper; ts_caught | N | N |
| 12 | tests/smoke-lane-driver-security.sh:287 | hooks/session-launch.sh | - | (same as 1) | TESTS_ONLY left uninitialised | entry TS-I1; `ts_inh_case` swaps `$ts_t/result.json` and restores it inside; ts_caught | N | N |
| 13 | tests/smoke-lane-driver-security.sh:361 | commands/hef.orchestrate.md | - | (same as 1) | hef.orchestrate.md without the driver line | sc_caught | N | N |
| 14 | tests/smoke-lane-driver-security.sh:363 | commands/hef.orchestrate.md | - | (same as 1) | hef.orchestrate.md without the exit-75 rule (grep -vF copy) | sc_caught | N | N |
| 15 | tests/smoke-lane-driver-security.sh:365 | hooks/lane-driver.sh | - | (same as 1) | lane-driver.sh calling "$LEDGER" unblock (appended line) | sc_caught | N | N |
| 16 | tests/smoke-lane-driver-security.sh:367 | hooks/hefesto-setup.sh | - | (same as 1) | setup without the driver allow rule | mutant file in the real hooks/ (`hooks/.smoke-mut-driver-setup.sh`); `sc_su_restore` after `fi` (outside) must move in; `sc_fresh` rewrites `$SC_F`; sc_caught | N | N |
| 17 | tests/smoke-lane-driver-security.sh:369 | hooks/hefesto-setup.sh | - | (same as 1) | setup's exclusion validation without the driver | as 16 | N | N |
| 18 | tests/smoke-lane-driver-security.sh:371 | hooks/hefesto-setup.sh | - | (same as 1) | lane-driver dropped from setup's ours matcher | as 16 (+ `sc_su --remove`) | N | N |
| 19 | tests/smoke-lane-driver-security.sh:373 | hooks/hefesto-setup.sh | - | (same as 1) | setup --check without the driver line | as 16 (+ `sc_noexcl`, sc_o) | N | N |
| 20 | tests/smoke-lane-driver-security.sh:391 | hooks/hefesto-setup.sh | - | (same as 1) | setup without the tests pin | as 16; writes `$SC_CFG` (removed at :393, outside); sc_caught (reset at :381) | N | N |
| 21 | tests/smoke-lane-driver-security.sh:413 | hooks/lane-guard.sh | - | (same as 1) | lane-driver.sh dropped from lane-guard's helpers | ts_unmut outside; ts_caught (reset at :399) | N | N |
| 22 | tests/smoke-lane-driver-security.sh:424 | hooks/ledger-actions.sh | - | (same as 1) | lane-driver dropped from the scope rule | rewrites `$ts_t/scope.json` (ts_scope); may write an action under `$ts_ld/actions` (removed at :427, outside); ts_caught | N | N |

Counts: 22 mutants (ts_mut ×14 (rows 1-12, 21, 22), inline ×3 (rows 13-15), sc_su_mut ×5 (rows 16-20)). The aggregates count them: `ts_caught` 12 (:291, rows 1-12), `sc_caught` 7 (:376, rows 13-19), 1 (:394, row 20), `ts_caught` 2 (:428, rows 21-22). Cross-check: 44 non-comment candidate lines = 20 attributed (:123, :127, :130, :133, :153, :185, :190, :212, :224, :237, :271, :287, :361, :367, :369, :371, :373, :391, :413, :424) + 24 excluded. (:363 and :365 are mutants whose lines do not match the pattern.)
Excluded: :78 helper definition (ts_mut); :79 helper definition; :80 helper definition; :83 helper definition (ts_survived); :111 helper definition (ts_rbshim, comment text); :136 folded ok ("4 mutations caught"); :157 folded ok; :194 folded ok; :240 folded ok; :266 heartbeat-period copy (`ts_hb_sed`) for the SIGKILL behaviour check :267-269, not a mutant; :274 folded ok; :290 folded ok; :291 aggregate ok "12 of 12 mutations caught" (pure); :292 its `bad` arm; :302 helper definition (sc_su_mut); :303 helper definition; :334 helper definition (sc_mut_red); :335 helper definition; :376 aggregate ok "7 of 7 … mutations caught" (pure); :377 its `bad` arm; :394 folded ok ("the no-pin mutation caught"); :395 its `bad` arm; :428 folded ok ("2 of 2 mutations caught"); :429 its `bad` arm. Whole-line comments dropped: :9, :126, :151, :184, :296, :360.

### tests/smoke-lane-driver.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lane-driver.sh:171 | hooks/lane-driver.sh | - | Single-lane driver: lane-driver.sh runs plan → build → verify → rework with no person (single-lane-driver FR-001..FR-013, FR-016) | no reap call | entries DR-Rb/DR-Lb (dr_sc002 b); `dr_hk` after `fi` (outside) restores the hooks copy; dr_caught | N | N |
| 2 | tests/smoke-lane-driver.sh:174 | hooks/lane-driver.sh | - | (same as 1) | verify not chained | dr_sc002 c; dr_hk outside; dr_caught | N | N |
| 3 | tests/smoke-lane-driver.sh:185 | hooks/lane-driver.sh | - | (same as 1) | blocked-verify filter removed | dr_sc009 b; dr_hk outside; dr_caught | N | N |
| 4 | tests/smoke-lane-driver.sh:193 | hooks/lane-driver.sh | - | (same as 1) | no-progress rule removed | dr_sc010 b (background driver; dr_stop inside); dr_hk outside; dr_caught | N | N |
| 5 | tests/smoke-lane-driver.sh:201 | hooks/lane-driver.sh | - | (same as 1) | space-separated result read restored | runs under `XDG_CACHE_HOME="$dr_t/x dg"` set at :197; restore `XDG_CACHE_HOME="$dr_xdg"` on :204 after `fi` (outside, behaviour state); dr_hk outside; dr_caught | N | N |
| 6 | tests/smoke-lane-driver.sh:211 | hooks/lane-driver.sh | - | (same as 1) | raw stderr relay restored | dr_sc010 f; dr_hk outside; dr_caught | N | N |
| 7 | tests/smoke-lane-driver.sh:222 | hooks/lane-driver.sh | - | (same as 1) | FR-007 judged by updated | dr_sc010s b (FakeClockJq on PATH); dr_hk outside; dr_caught | N | N |
| 8 | tests/smoke-lane-driver.sh:231 | hooks/lane-driver.sh | - | (same as 1) | --skip not passed | dr_sc014 b; dr_stop inside; dr_hk outside; dr_caught | N | N |
| 9 | tests/smoke-lane-driver.sh:261 | hooks/lane-driver.sh | - | (same as 1) | per-repo stage pre-check removed | dr_sc019 b (FIFO memory gate); dr_stop inside; dr_hk outside; dr_caught | N | N |
| 10 | tests/smoke-lane-driver.sh:264 | hooks/lane-driver.sh | - | (same as 1) | plan-slot pre-check removed (limit 9) | dr_sc019 c; dr_stop inside; dr_hk outside; dr_caught | N | N |
| 11 | tests/smoke-lane-driver.sh:271 | hooks/lane-driver.sh | - | (same as 1) | run-cap pre-check removed | dr_cap b (config max_concurrent_runs 1); dr_hk outside; dr_caught | N | N |
| 12 | tests/smoke-lane-driver.sh:289 | hooks/session-launch.sh | - | (same as 1) | stage-refusal → 75 mapping reverted | dr_race b; dr_hk outside; dr_caught | N | N |
| 13 | tests/smoke-lane-driver.sh:307 | hooks/lane-driver.sh | - | (same as 1) | lock check before verify removed | dr_sc020 b; dr_reap inside; dr_hk outside; dr_caught | N | N |
| 14 | tests/smoke-lane-driver.sh:320 | hooks/lane-driver.sh | - | (same as 1) | scratch folder made before the lock | removes the driver.* scratch folders it made (inside); dr_hk outside; dr_caught | N | N |
| 15 | tests/smoke-lane-driver.sh:337 | hooks/lane-driver.sh | - | (same as 1) | signals not held during the takeover | dr_term_takeover (lock dir); dr_hk outside; dr_caught | N | N |
| 16 | tests/smoke-lane-driver.sh:345 | hooks/lane-driver.sh | - | (same as 1) | refusal quotes the value raw | dr_badcap (config); dr_hk outside; dr_caught | N | N |
| 17 | tests/smoke-lane-driver.sh:358 | hooks/lane-driver.sh | - | (same as 1) | lock's pid check removed | dr_taken b (background driver, `$dr_t/sleep.impl`); dr_stop inside; `rm -f "$dr_t/sleep.impl"` on :360 after `fi` (outside); dr_hk outside; dr_caught | N | N |
| 18 | tests/smoke-lane-driver.sh:380 | hooks/lane-driver.sh | - | (same as 1) | 75 treated as a failure | dr_busy b; dr_stop inside; dr_hk outside; dr_caught | N | N |
| 19 | tests/smoke-lane-driver.sh:383 | hooks/lane-driver.sh | - | (same as 1) | a 75 starting an early pass | dr_busy c; dr_stop inside; dr_hk outside; dr_caught | N | N |
| 20 | tests/smoke-lane-driver.sh:387 | hooks/lane-driver.sh | - | (same as 1) | busy set never cleared | dr_busy d + dr_put DR-Xd/DR-Wd; dr_stop inside; dr_hk outside; dr_caught | N | N |
| 21 | tests/smoke-lane-driver.sh:410 | hooks/lane-driver.sh | - | (same as 1) | no-ledger-folder check dropped | dr_noledger moves `$dr_ld` away and back (inside the helper); dr_hk outside; dr_caught | N | N |
| 22 | tests/smoke-lane-driver.sh:413 | hooks/lane-driver.sh | - | (same as 1) | next's exit 3 mapped as an error | dr_hk outside; dr_caught | N | N |
| 23 | tests/smoke-lane-driver.sh:427 | hooks/lane-driver.sh | - | (same as 1) | report's sanitising dropped from pr.url | dr_forge b; dr_hk outside; dr_caught | N | N |
| 24 | tests/smoke-lane-driver.sh:444 | hooks/lane-driver.sh | - | (same as 1) | worker refusal removed | dr_hk outside; dr_caught | N | N |
| 25 | tests/smoke-lane-driver.sh:451 | hooks/lane-driver.sh | - | (same as 1) | person-only subcommand appended (static check, inline `cat … > static-mut.sh`) | dr_caught | N | N |
| 26 | tests/smoke-lane-driver.sh:474 | hooks/lane-driver.sh | - | (same as 1) | no-child guard dropped from trace_trim | dr_trim b (background driver, `$dr_t/sleep.impl`); dr_stop inside; `rm -f "$dr_t/sleep.impl"` on :476 after `fi` (outside); dr_hk outside; dr_caught | N | N |

Counts: 26 mutants (dr_mut ×25, inline ×1 at :451) = the aggregate "26 of 26" at :480. Cross-check: 43 non-comment candidate lines = 25 attributed (:171, :174, :185, :193, :201, :211, :222, :231, :261, :264, :271, :289, :307, :320, :337, :345, :358, :380, :383, :387, :410, :413, :427, :444, :474) + 18 excluded. (:451 is a mutant whose line does not match the pattern.)
Excluded: :41 FakeClaude script text (`sed '1d' … > "\$q.t"` in a heredoc); :74 helper definition (dr_mut); :75 helper definition; :76 helper definition; :126 helper definition (dr_survived); :177 folded ok ("no-reap and unchained-verify mutations caught"); :234 folded ok; :274 folded ok; :292 folded ok; :361 folded ok; :391 folded ok; :434 fault-injected ledger.sh for the SC-015 behaviour check :435-438 (no kill/survived — not a mutant); :453 folded ok; :463 fixture prefill (`seq | sed … > "$dr_tf"`); :477 folded ok; :480 aggregate ok "26 of 26 mutations caught" (pure); :481 its `bad` arm; :482 `unset -f` of the helpers. Whole-line comment dropped: :7.

### tests/smoke-lane-questions.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lane-questions.sh:84 | hooks/session-launch-forward.sh | - | Lane questions: a blocked implement finish on human:clarify leaves its question in the ledger, read by ledger.sh questions (#184) | question file only on a merge-forward or rework run again | - (lq_case_clarify builds its own board) | N | N |
| 2 | tests/smoke-lane-questions.sh:86 | hooks/session-launch-forward.sh | - | (same as 1) | question file on every kind, ci too | - | N | N |

Counts: 2 mutants (lq_hmut ×2). Cross-check: 5 non-comment candidate lines = 0 attributed + 5 excluded. (:84/:86 call `lq_hmut`, which does not match `_mut `.)
Excluded: :24 helper definition (lq_hmut); :26 helper definition; :27 helper definition; :29 helper definition; :88 folded ok ("2 mutations caught"). Whole-line comment dropped: :49.

### tests/smoke-lifecycle-ops.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-lifecycle-ops.sh:355 | hooks/session-start-context.sh | - | Lifecycle: the config is the main checkout's, never a worktree's (#160) | #162 worktree's own config read again (pane map) | the shared mirror `$wc_md` (made at :349 for the behaviour checks too) keeps the mutated copy; cleanup `rm -rf "$wc_t" "$wc_md"` at :361 (outside) | N | N |
| 2 | tests/smoke-lifecycle-ops.sh:358 | hooks/status-board.sh | - (the shared `$wc_md` still holds row 1's mutated session-start-context.sh) | (same as 1) | #162 status-board's in-repo config line removed | as 1 | N | N |

Counts: 2 mutants (inline). Cross-check: 8 non-comment candidate lines = 6 attributed (:355-360) + 2 excluded.
Excluded: :255 behaviour text (a graphql `mutation{mergePullRequest}` command in a scope-check list); :362 folded ok ("2 mutations caught").

### tests/smoke-lifecycle.sh
No mutants. The candidate lines (:17, :18, :19, :35, :38, :647, :648, :650) are all whole-line comments describing out-of-band mutation passes (PR A/PR B), so they are dropped.

Counts: 0 mutants. Cross-check: 0 non-comment candidate lines = 0 attributed + 0 excluded.

### tests/smoke-merge-gates.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-merge-gates.sh:269 | hooks/quality-before-commit.sh | - (two seds on the same file: identity off, then parents HEAD only) | Delta gates in a merge commit (HEF-68 merge-commit-delta-gates) | M1 identity off, parents HEAD only | mg_caught; mutant dir `$mg_md` (made at :260, removed with `$mg_t` at :322) | N | N |
| 2 | tests/smoke-merge-gates.sh:272 | hooks/quality-before-commit.sh | - | (same as 1) | M2 parents HEAD only | **`$mg_md/m2.sh` is read by the T12 behaviour check at :275-277** (must be built outside any block); mg_caught | N | N |
| 3 | tests/smoke-merge-gates.sh:278 | hooks/quality-before-commit.sh | - | (same as 1) | M3 parents MERGE_HEAD only | mg_caught | N | N |
| 4 | tests/smoke-merge-gates.sh:279 | hooks/quality-before-commit.sh | - | (same as 1) | M4 merge detection off | mg_caught | N | N |
| 5 | tests/smoke-merge-gates.sh:280 | hooks/quality-before-commit.sh | - | (same as 1) | M5 first MERGE_HEAD line only | mg_caught | N | N |
| 6 | tests/smoke-merge-gates.sh:281 | hooks/quality-before-commit.sh | - | (same as 1) | M6 identity on the staged copy alone | mg_caught | N | N |
| 7 | tests/smoke-merge-gates.sh:282 | hooks/quality-before-commit.sh | - | (same as 1) | M7 working-tree copy not measured | mg_caught | N | N |
| 8 | tests/smoke-merge-gates.sh:283 | hooks/quality-before-commit.sh | - | (same as 1) | M8 symlink read through | mg_caught | N | N |
| 9 | tests/smoke-merge-gates.sh:284 | hooks/quality-before-commit.sh | - | (same as 1) | M9 working-tree-only and unmerged files not listed | mg_caught | N | N |
| 10 | tests/smoke-merge-gates.sh:285 | hooks/quality-before-commit.sh | - | (same as 1) | M10 length gate on STAGED only | mg_caught | N | N |
| 11 | tests/smoke-merge-gates.sh:286 | hooks/quality-before-commit.sh | - | (same as 1) | M11 complexity gate on STAGED only | mg_caught | N | N |
| 12 | tests/smoke-merge-gates.sh:287 | hooks/quality-before-commit.sh | - | (same as 1) | M12 staged copy not measured | mg_caught | N | N |
| 13 | tests/smoke-merge-gates.sh:288 | hooks/quality-before-commit.sh | - | (same as 1) | M13 a file missing from the working tree skipped | mg_caught | N | N |
| 14 | tests/smoke-merge-gates.sh:289 | hooks/quality-before-commit.sh | - | (same as 1) | M14 unmerged path not judged | mg_caught | N | N |
| 15 | tests/smoke-merge-gates.sh:291 | hooks/quality-before-commit.sh | - | (same as 1) | M15 merge file list outside a merge too | mg_caught | N | N |
| 16 | tests/smoke-merge-gates.sh:292 | hooks/quality-before-commit.sh | - | (same as 1) | M16 filter drivers left on | mg_caught | N | N |
| 17 | tests/smoke-merge-gates.sh:293 | hooks/quality-before-commit.sh | - | (same as 1) | M17 renames not followed | mg_caught | N | N |
| 18 | tests/smoke-merge-gates.sh:294 | hooks/quality-before-commit.sh | - | (same as 1) | M18 working tree read from the cwd | mg_caught | N | N |

Counts: 18 mutants (mg_mut ×18; M1 has an inline first sed at :269-270). Cross-check: 25 non-comment candidate lines = 20 attributed (:269, :270, :271, :272, :278-:289, :291-:294) + 5 excluded.
Excluded: :263 helper definition (mg_mut); :264 helper definition; :265 helper definition; :323 folded ok (behaviour + `mg_caught -eq 18`); :324 aggregate `bad` line ("$mg_caught of 18 mutants caught"). Whole-line comments dropped: :11, :254.

### tests/smoke-plan-review.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-plan-review.sh:86 | hooks/plan-review-lib.sh | - | plan-review-round: revise until approve, a decision blocks on its round, the cap blocks (FR-001, FR-002) | FR-002 cap check -ge → -gt | - | N | N |
| 2 | tests/smoke-plan-review.sh:87 | hooks/plan-review-lib.sh | - | (same as 1) | FR-002 decision line dropped | - | N | N |
| 3 | tests/smoke-plan-review.sh:88 | hooks/plan-review-lib.sh | - | (same as 1) | FR-001 blocked-segment check dropped | - | N | N |
| 4 | tests/smoke-plan-review.sh:105 | hooks/plan-review-lib.sh | - | plan_review_rounds: an integer from 1 to 20, refused otherwise by the helper (FR-003) | FR-003 upper bound widened | - | N | N |
| 5 | tests/smoke-plan-review.sh:136 | hooks/plan-review-lib.sh | - | plan-review-round --person-input: a segment restarts the count; person review is unbounded; workers are refused (FR-007, FR-008) | FR-001 worker guard dropped | - | N | N |
| 6 | tests/smoke-plan-review.sh:137 | hooks/plan-review-lib.sh | - | (same as 5) | FR-002 bound dropped (person review hits the cap) | - | N | N |
| 7 | tests/smoke-plan-review.sh:193 | hooks/plan-review-lib.sh | - | plan-review-round refusals: the log is byte-identical and the findings file is gone (FR-001) | FR-001 forgery check dropped | - | N | N |
| 8 | tests/smoke-plan-review.sh:194 | hooks/plan-review-lib.sh | - | (same as 7) | FR-001 forgery check narrowed to the two headers | - | N | N |
| 9 | tests/smoke-plan-review.sh:195 | hooks/plan-review-lib.sh | - | (same as 7) | FR-001 findings-file name pin dropped | - | N | N |
| 10 | tests/smoke-plan-review.sh:196 | hooks/plan-review-lib.sh | - | (same as 7) | FR-001 delete-on-refusal dropped | - | N | N |
| 11 | tests/smoke-plan-review.sh:245 | hooks/session-launch.sh | - | session-launch plan: plan_review_rounds validated before any worker (FR-004) | FR-004 launcher's jq back to // 5 | - | N | N |
| 12 | tests/smoke-plan-review.sh:281 | hooks/session-launch.sh | - | planner prompts: the round-helper rule, never 'a second REVISE_PLAN' (FR-005, FR-006) | FR-005 refusal mapping dropped from the prompt | - | N | N |
| 13 | tests/smoke-plan-review.sh:282 | hooks/session-launch.sh | - | (same as 12) | FR-005 fresh prompt's old sentence restored | - | N | N |
| 14 | tests/smoke-plan-review.sh:283 | hooks/session-launch.sh | - | (same as 12) | FR-005 resume prompt loses the real --spec-dir | - | N | N |
| 15 | tests/smoke-plan-review.sh:290 | commands/hef.review.md | - | (same as 12) | FR-006 helper call deleted | - | N | N |
| 16 | tests/smoke-plan-review.sh:291 | commands/hef.review.md | - | (same as 12) | FR-006 next: line deleted | - | N | N |
| 17 | tests/smoke-plan-review.sh:292 | commands/hef.review.md | - | (same as 12) | FR-006 [DECISION] brief sentence deleted | - | N | N |
| 18 | tests/smoke-plan-review.sh:293 | commands/hef.review.md | - | (same as 12) | FR-006 person-review first step deleted | - | N | N |
| 19 | tests/smoke-plan-review.sh:294 | commands/hef.review.md | - | (same as 12) | FR-006 refusal mapping deleted | - | N | N |
| 20 | tests/smoke-plan-review.sh:308 | hooks/plan-review-lib.sh | - | session-launch plan: a retry keeps the open segment's cap after a config change (FR-004) | FR-004 segment cap ignored on a retry | - | N | N |
| 21 | tests/smoke-plan-review.sh:331 | hooks/session-launch.sh | - | the planner loop end to end: tasks with no block; a decision or the cap blocks with the log in the question (FR-009, FR-010) | FR-009 question tail dropped from transcribe | - | N | N |
| 22 | tests/smoke-plan-review.sh:332 | hooks/spec-root-lib.sh | - | (same as 21) | autonomy-policy/FR-007 question file back in the ledger folder | - | N | N |
| 23 | tests/smoke-plan-review.sh:373 | hooks/plan-review-lib.sh | - | the plan-review question file: summary + tail written before placement, ≤ 8,000 bytes; no append to it (HEF-63, autonomy-followups/FR-001) | byte budget ignores the summary | - | N | N |
| 24 | tests/smoke-plan-review.sh:374 | hooks/spec-root-lib.sh | - | (same as 23) | staged text not capped at 8,000 bytes | - | N | N |
| 25 | tests/smoke-plan-review.sh:384 | hooks/spec-root-lib.sh | - | (same as 23) | cut back under pipefail (platform-gated: run only where the pipe fails 10/10 and not Darwin; else :385 prints a "not run" ok) | `pr_pipe_fails` probe :379-382 (set-up only for it) | N | N |
| 26 | tests/smoke-plan-review.sh:393 | hooks/session-launch.sh | - | (same as 23) | old post-placement append re-added | - | N | N |
| 27 | tests/smoke-plan-review.sh:418 | hooks/plan-review-lib.sh | - | prr_question_tail: a note for a symlink or an outside spec dir, nothing without a log, inside 8,000 bytes (FR-009) | FR-009 byte budget cut dropped | - | N | N |
| 28 | tests/smoke-plan-review.sh:419 | hooks/plan-review-lib.sh | - | (same as 27) | a budget <= 0 still prints the headers | - | N | N |
| 29 | tests/smoke-plan-review.sh:420 | hooks/plan-review-lib.sh | - | (same as 27) | a note ignores the budget | - | N | N |
| 30 | tests/smoke-plan-review.sh:440 | docs/install.md | - | docs: plan_review_rounds, plan-review-round, plan-review-lib.sh and plan-review.md are documented (FR-011) | FR-011 install.md key line deleted (inline; copy built at :438-439) | `$pr_dm` (built :438-439, set-up only for it; removed :441, outside) | N | N |

Counts: 30 mutants (pr_mut ×24, pr_mdmut ×5, inline ×1). Cross-check: 33 non-comment candidate lines = 25 attributed (:86, :87, :88, :105, :136, :137, :193-:196, :245, :281-:283, :308, :331, :332, :373, :374, :384, :393, :418-:420, :440) + 8 excluded. (:290-:294 call `pr_mdmut`, which does not match `_mut `.)
Excluded: :32 helper definition (pr_mirror, comment text); :35 helper definition (pr_mut); :36 helper definition; :37 helper definition; :39 helper definition (its `ok "mutant killed: …"` — pure, see ok lines); :286 helper definition (pr_mdmut); :288 helper definition (its `ok "mutant killed: …"`); :385 the platform-skip `ok` for row 25 (pure-mutant line). Whole-line comments dropped: :8, :343, :375, :376, :377, :378.

### tests/smoke-publish-commit.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-publish-commit.sh:239 | hooks/ledger-publish.sh | - | publish_commit: ledger.sh publish commits the marked column on an external board (HEF-16) | M1 outside-repo case | - (each case function builds its own repos) | N | N |
| 2 | tests/smoke-publish-commit.sh:240 | hooks/ledger-publish.sh | - | (same as 1) | M2 ls-files tracked check | - | N | N |
| 3 | tests/smoke-publish-commit.sh:241 | hooks/ledger-publish.sh | - | (same as 1) | M3 sequencer loop | - | N | N |
| 4 | tests/smoke-publish-commit.sh:242 | hooks/ledger-publish.sh | - | (same as 1) | M4 detached HEAD | - | N | N |
| 5 | tests/smoke-publish-commit.sh:243 | hooks/ledger-publish.sh | - | (same as 1) | M5 dirty check | - | N | N |
| 6 | tests/smoke-publish-commit.sh:244 | hooks/ledger-publish.sh | - | (same as 1) | M6 the -- path pathspec | - | N | N |
| 7 | tests/smoke-publish-commit.sh:245 | hooks/ledger.sh | - | (same as 1) | M7 record before the commit | - | N | N |
| 8 | tests/smoke-publish-commit.sh:246 | hooks/ledger-publish.sh | - | (same as 1) | M8 rollback | - | N | N |
| 9 | tests/smoke-publish-commit.sh:247 | hooks/ledger.sh | - | (same as 1) | M9 re-hash before the commit | - | N | N |
| 10 | tests/smoke-publish-commit.sh:248 | hooks/ledger-publish.sh | - | (same as 1) | M10 the string "true" as on | - | N | N |
| 11 | tests/smoke-publish-commit.sh:249 | hooks/ledger-publish.sh | - | (same as 1) | M11 the lock | - | N | N |
| 12 | tests/smoke-publish-commit.sh:250 | hooks/ledger-publish.sh | - | (same as 1) | M12 check-attr filter | - | N | N |
| 13 | tests/smoke-publish-commit.sh:251 | hooks/ledger-publish.sh | - | (same as 1) | M13 nothing-to-commit skip | - | N | N |
| 14 | tests/smoke-publish-commit.sh:252 | hooks/ledger-publish.sh | - | (same as 1) | M14 roll back the located path on a mismatch | - | N | N |

Counts: 14 mutants (pc_mut ×14). Cross-check: 19 non-comment candidate lines = 14 attributed (:239-:252) + 5 excluded.
Excluded: :230 helper definition (pc_mut); :233 helper definition; :234 helper definition; :236 helper definition; :253 aggregate ok "publish-commit mutations M1–M14 … all caught" (pure). Whole-line comments dropped: :10, :12, :229.
### tests/smoke-repo-refile.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-repo-refile.sh:239 | commands/hef.orchestrate.md | - (CHANGELOG.md, docs/hooks.md, docs/install.md copied unchanged into docmut) | `:222` ledger-repo-refile: the CHANGELOG, hooks.md, install.md and the orchestrator name the re-file (HEF-66 FR-012) | FR-012 orchestrator's re-file line dropped | docmut copy in $rr_t | N | N |
| 2 | tests/smoke-repo-refile.sh:260 | hooks/ledger-lifecycle.sh | - | `:244` ledger-repo-refile mutations: every guard of the re-file and each half of the reset (HEF-66 FR-011 SC-004) | M1 repos-key check removed | X-9 entry rebuilt; RR_LG left on the mutant (cleared :316) | N | N |
| 3 | tests/smoke-repo-refile.sh:262 | hooks/ledger-lifecycle.sh | - | `:244` (as above) | M2 person gate removed | X-9 entry | N | N |
| 4 | tests/smoke-repo-refile.sh:264 | hooks/ledger-autonomy.sh | - | `:244` | M3 worker check removed | X-9 entry | N | N |
| 5 | tests/smoke-repo-refile.sh:266 | hooks/ledger-lifecycle.sh | - | `:244` | M4 verified-head reset removed | X-9 entry | N | N |
| 6 | tests/smoke-repo-refile.sh:269 | hooks/ledger-lifecycle.sh | - | `:244` | M5 withdrawal removed | X-9-A1 action; restore :272 rm | N | N |
| 7 | tests/smoke-repo-refile.sh:273 | hooks/ledger-lifecycle.sh | - | `:244` | M6 owner check removed | X-9 entry | N | N |
| 8 | tests/smoke-repo-refile.sh:275 | hooks/ledger-lifecycle.sh | - | `:244` | M7 taken precondition removed | X-9-A1 taken action, READ by M11 (:280), removed :282 | N | N |
| 9 | tests/smoke-repo-refile.sh:280 | hooks/ledger-lifecycle.sh | - | `:244` | M11 precondition + post-write re-read removed | reads M7's X-9-A1; restore :282 rm | N | N |
| 10 | tests/smoke-repo-refile.sh:283 | hooks/ledger-lifecycle.sh | - | `:244` | M8 standalone (--branch) check removed | X-9 entry | N | N |
| 11 | tests/smoke-repo-refile.sh:285 | hooks/ledger-lifecycle.sh | - | `:244` | M9 same-repo check removed | X-9 entry | N | N |
| 12 | tests/smoke-repo-refile.sh:287 | hooks/ledger-lifecycle.sh | - | `:244` | M12 .aid-is-its-file check removed | reads X-11/X-12 fixtures made earlier; restore :290 rm | N | N |
| 13 | tests/smoke-repo-refile.sh:291 | hooks/ledger-lifecycle.sh | - | `:244` | M13 empty-action-file check removed | ZZ-1-A2 created :292, restore :294 rm | N | N |
| 14 | tests/smoke-repo-refile.sh:295 | hooks/ledger-lifecycle.sh | - | `:244` | M10 .entry filter dropped, glob back | X-9-A7 entry + action left behind | N | N |
| 15 | tests/smoke-repo-refile.sh:299 | hooks/ledger-lifecycle.sh | - | `:244` | M14 first-match test back to -f | 00-A1.json dir; restore :302 rmdir/rm | N | N |
| 16 | tests/smoke-repo-refile.sh:303 | hooks/ledger-lifecycle.sh | - | `:244` | M15 approvals check moved after the write | consumes X-16 behaviour fixture | N | N |
| 17 | tests/smoke-repo-refile.sh:306 | hooks/ledger-lifecycle.sh | - | `:244` | M16 entry-build check moved after the write | consumes X-18 behaviour fixture | N | N |
| 18 | tests/smoke-repo-refile.sh:310 | hooks/ledger-lifecycle.sh | - | `:244` | M17 writable check moved after the write (non-root only) | chmod actions 500/700 restore :313; consumes X-19 | N | N |
| 19 | tests/smoke-repo-refile.sh:344 | hooks/ledger-actions.sh | - (on top of the R0 race seam sed) | `:320` ledger-repo-refile: an approve racing the re-file never re-approves a withdrawn action (HEF-66 FR-005 FR-008 FR-011) | M18 approve's status re-read removed | X-21 fixture; RR_LG left on mutant, reset :350 before behaviour :351 | N | N |
| 20 | tests/smoke-repo-refile.sh:352 | hooks/ledger-actions.sh | - | `:320` | M19 approve's claim lock removed | reads X-22 + lock from behaviour :350; .claim.lock mkdir :353 / rmdir :355; RR_LG reset :359 | N | N |
| 21 | tests/smoke-repo-refile.sh:362 | hooks/ledger-lifecycle.sh | - | `:320` | M20 re-file's claim lock removed | reads X-23 from behaviour :359; lock mkdir :363 / rmdir :366; RR_LG reset :367 | N | N |

Counts: 21 mutants. Cross-check: 42 non-comment candidate lines = 33 attributed + 9 excluded.
Excluded: :31 behaviour wrapper `rr` (comment text "RR_LG: a mutant"); :241 folded ok; :244 head_ title naming mutations; :247 :251 :252 helper definition (rr_mutant); :255 :257 helper definition (rr_mut_passes); :338 R0 race seam copy for a behaviour check, not a mutant.

### tests/smoke-rework-ruling.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-rework-ruling.sh:114 | hooks/session-launch-rework.sh | - | `:22` Verify-fix loop: a disputed finding, the person's ruling, and the verify it reaches (verify-fix-loop FR-009..FR-012) | rework prompt's rulings dropped | RR_LG/RR_SL; rr_unmut same line | N | N |
| 2 | tests/smoke-rework-ruling.sh:116 | hooks/session-launch-rework.sh | - | `:22` | waiver sentence dropped | RR_LG/RR_SL; rr_unmut | N | N |
| 3 | tests/smoke-rework-ruling.sh:133 | hooks/session-launch.sh | - | `:22` | verify ruling block dropped | RR_LG/RR_SL; rr_unmut | N | N |
| 4 | tests/smoke-rework-ruling.sh:150 | hooks/rework-pairs.sh | - | `:141` Verify-fix loop: the implement schema gains question only with an open rework row (verify-fix-loop FR-009) | consumed row read as open | RR_LG/RR_SL; rr_unmut | N | N |
| 5 | tests/smoke-rework-ruling.sh:175 | hooks/ledger-rework.sh | - | `:155` Verify-fix loop: record --rework-asked and --rework-consumed refused from a session and a worker (verify-fix-loop FR-010 FR-016) | launcher-marker check dropped (rr_gmut, 2 judges) | RR-G rebuilt by rr_gfix | N | N |
| 6 | tests/smoke-rework-ruling.sh:176 | hooks/ledger-rework.sh | - | `:155` | worker check dropped (rr_gmut, 2 judges) | RR-G rebuilt | N | N |
| 7 | tests/smoke-rework-ruling.sh:205 | hooks/rework-pairs.sh | - | `:180` Verify-fix loop: --rework-consumed pairs each answer with the dispute its block recorded, and the prompt's loader agrees (verify-fix-loop FR-010 FR-012) | kind test + question match dropped (rr_pmut) | RR-M rebuilt by rr_mfix | N | N |
| 8 | tests/smoke-rework-ruling.sh:206 | hooks/rework-pairs.sh | - | `:180` | answers_before <= i + question match dropped | RR-M rebuilt | N | N |
| 9 | tests/smoke-rework-ruling.sh:207 | hooks/rework-pairs.sh | - | `:180` | dispute test dropped | RR-M rebuilt | N | N |
| 10 | tests/smoke-rework-ruling.sh:208 | hooks/ledger-rework.sh | - | `:180` | ruling stamp dropped | RR-M rebuilt | N | N |
| 11 | tests/smoke-rework-ruling.sh:209 | hooks/ledger-rework.sh | - | `:180` | answers left open by --rework-consumed | RR-M rebuilt (later :219 rr_mfix rebuilds again) | N | N |
| 12 | tests/smoke-rework-ruling.sh:215 | hooks/rework-pairs.sh | - | `:180` | question match dropped (swapped-in answer) | reads RR-S fixture :211; RR_LG/RR_SL rr_unmut :217 | N | N |
| 13 | tests/smoke-rework-ruling.sh:233 | hooks/session-launch-rework.sh | - | `:229` Verify-fix loop: the verify ruling block holds across later rounds, ends at a reopen, and dies on a changed file (verify-fix-loop FR-012) | rulings read from the last row only | rr_unmut | N | N |
| 14 | tests/smoke-rework-ruling.sh:237 | hooks/session-launch-rework.sh | - | `:229` | ruling block's reopen cutoff dropped | rr_unmut | N | N |
| 15 | tests/smoke-rework-ruling.sh:246#1 | hooks/session-launch-rework.sh | - | `:229` | hash check dropped (changed question file; rr_chg call :250 #1) | RR-M launch may write; restore :248 cp keep + m.json | N | N |
| 16 | tests/smoke-rework-ruling.sh:246#2 | hooks/session-launch-rework.sh | - | `:229` | hash check dropped (changed answer file; rr_chg call :250 #2) | restore :248 | N | N |
| 17 | tests/smoke-rework-ruling.sh:264 | hooks/session-launch-forward.sh | - | `:254` Verify-fix loop: an unwritable dispute question → the launcher dies naming it, nothing blocked, no asked[] (verify-fix-loop FR-010) | block-without-question fallback | rr_nw fixture (RR-U, .md.tmp dirs) rebuilt in-line; cleanup :266 rm | N | N |
| 18 | tests/smoke-rework-ruling.sh:301#headless | hooks/session-launch.sh | - | `:270` Verify-fix loop: a ruled verify's all PASS records verified head none and blocks human:merge under merge_by auto (verify-fix-loop FR-012 D10) | verified-head override dropped (headless) | RR-P rebuilt by rr_p12 | N | N |
| 19 | tests/smoke-rework-ruling.sh:301#lane | hooks/session-launch.sh | - | `:270` | verified-head override dropped (lane) | RR-L rebuilt by rr_p12 | N | N |
| 20 | tests/smoke-rework-ruling.sh:302#headless | hooks/session-launch.sh | - | `:270` | merge_by auto override dropped (headless) | RR-P rebuilt | N | N |
| 21 | tests/smoke-rework-ruling.sh:302#lane | hooks/session-launch.sh | - | `:270` | merge_by auto override dropped (lane) | RR-L rebuilt | N | N |

Counts: 21 mutants. Cross-check: 23 non-comment candidate lines = 11 attributed + 12 excluded.
Excluded: :90 :93 :94 :97 helper definition (rr_mut, rr_survived); :138 folded ok; :170 :171 helper definition (rr_gmut); :197 :198 helper definition (rr_pmut); :226 folded ok; :251 folded ok; :328 unset -f of helper names.

### tests/smoke-rework.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-rework.sh:124 | hooks/session-launch.sh | - | `:21` Verify-fix loop: a verify FAIL goes back to the build stage with its findings (verify-fix-loop FR-001..FR-008) | FAIL routed to the verdict block | RW-1 entry modified (rebuilt :126); RW_LG/RW_SL/RW_HK rw_unmut | N | N |
| 2 | tests/smoke-rework.sh:127 | hooks/session-launch-forward.sh | - | `:21` | --rework-consumed dropped on pr | reads RW-1 from :126 (rw_moved + rw_ires); RW-1 rebuilt :128 | N | N |
| 3 | tests/smoke-rework.sh:131 | hooks/session-launch-rework.sh | - | `:21` | pr_url check dropped | RW-1 rebuilt in-line; rw_ires left 'pull/8' from :128 | N | N |
| 4 | tests/smoke-rework.sh:133 | hooks/session-launch-rework.sh | - | `:21` | route keep dropped | RW-1 rebuilt in-line, rw_ires set in-line | N | N |
| 5 | tests/smoke-rework.sh:162 | hooks/ledger-rework.sh | - | `:138` Verify-fix loop: the move — round since the reopen, the current round's latest FAILs, earlier rows and answers consumed, the brief (verify-fix-loop FR-004 FR-013 FR-013a) | round from n (rw_bmut) | RW-B rebuilt by rw_bmove; rw_o | N | N |
| 6 | tests/smoke-rework.sh:163 | hooks/rework-pairs.sh | - | `:138` | reopen ignored | RW-B | N | N |
| 7 | tests/smoke-rework.sh:164 | hooks/ledger-rework.sh | - | `:138` | forward row's reopen cutoff dropped | RW-B | N | N |
| 8 | tests/smoke-rework.sh:165 | hooks/ledger-rework.sh | - | `:138` | attempts reset dropped | RW-B | N | N |
| 9 | tests/smoke-rework.sh:166 | hooks/ledger-rework.sh | - | `:138` | answers consumption dropped | RW-B | N | N |
| 10 | tests/smoke-rework.sh:167 | hooks/ledger-rework.sh | - | `:138` | earlier rows' consumption dropped | RW-B | N | N |
| 11 | tests/smoke-rework.sh:168 | hooks/ledger-rework.sh | - | `:138` | current-round filter dropped | RW-B, brief $rw_bb | N | N |
| 12 | tests/smoke-rework.sh:169 | hooks/ledger-rework.sh | - | `:138` | brief's <!-- rewrite dropped | RW-B, brief $rw_bb | N | N |
| 13 | tests/smoke-rework.sh:181#1 | hooks/ledger-rework.sh | - | `:173` Verify-fix loop: rework's refusals leave the entry byte-identical; each guard turned off is caught (verify-fix-loop FR-003 FR-007 FR-013a FR-016) | rw_case call :185 "only a verified entry goes back" off | RW-R rebuilt per call | N | N |
| 14 | tests/smoke-rework.sh:181#2 | hooks/ledger-rework.sh | - | `:173` | :186 "a closed item is never reworked" off | RW-R | N | N |
| 15 | tests/smoke-rework.sh:181#3 | hooks/ledger-rework.sh | - | `:173` | :187 "no PR URL is recorded" off | RW-R | N | N |
| 16 | tests/smoke-rework.sh:181#4 | hooks/ledger-rework.sh | - | `:173` | :188 "the recorded PR URL" off | RW-R | N | N |
| 17 | tests/smoke-rework.sh:181#5 | hooks/ledger-rework.sh | - | `:173` | :189 "is not a plain ref" off | RW-R | N | N |
| 18 | tests/smoke-rework.sh:181#6 | hooks/ledger-rework.sh | - | `:173` | :190 "the verify run releases it" off | RW-R | N | N |
| 19 | tests/smoke-rework.sh:181#7 | hooks/ledger-rework.sh | - | `:173` | :191 "the command that block names clears it first" off (ci) | RW-R | N | N |
| 20 | tests/smoke-rework.sh:181#8 | hooks/ledger-rework.sh | - | `:173` | :192 same guard off (verdict, no --past-cap) — same sed as #7 | RW-R | N | N |
| 21 | tests/smoke-rework.sh:181#9 | hooks/ledger-rework.sh | - | `:173` | :193 "takes an entry blocked on verdict" off | RW-R | N | N |
| 22 | tests/smoke-rework.sh:181#10 | hooks/ledger-rework.sh | - | `:173` | :194 "nothing to fix" off | RW-R | N | N |
| 23 | tests/smoke-rework.sh:181#11 | hooks/ledger-rework.sh | - | `:173` | :195 "a merge-forward row is open" off | RW-R | N | N |
| 24 | tests/smoke-rework.sh:181#12 | hooks/ledger-rework.sh | - | `:173` | :196 "never from inside a launched worker" off | RW-R | N | N |
| 25 | tests/smoke-rework.sh:181#13 | hooks/ledger-rework.sh | - | `:173` | :197 "is a link" off | RW-R | N | N |
| 26 | tests/smoke-rework.sh:181#14 | hooks/ledger-rework.sh | - | `:173` | :198 "does not exist" off | RW-R | N | N |
| 27 | tests/smoke-rework.sh:181#15 | hooks/ledger-rework.sh | - | `:173` | :199 "is over 32 KB" off | RW-R | N | N |
| 28 | tests/smoke-rework.sh:181#16 | hooks/ledger-rework.sh | - | `:173` | :200 "must be the full 40- or 64-hex" off | RW-R | N | N |
| 29 | tests/smoke-rework.sh:181#17 | hooks/ledger-rework.sh | - | `:173` | :201 "needs --by <your name>" off | RW-R | N | N |
| 30 | tests/smoke-rework.sh:181#18 | hooks/ledger-rework.sh | - | `:173` | :202 "goes with --past-cap only" off | RW-R | N | N |
| 31 | tests/smoke-rework.sh:210 | hooks/lane-lib.sh | - | `:173` | is_launcher_sub blind to rework — INVERSE judge: rework_cmd's own check must still refuse | RW-R (from :204); scratch copy kept for #32; rw_unmut :213 | N | N |
| 32 | tests/smoke-rework.sh:212 | hooks/ledger-rework.sh | hooks/lane-lib.sh (#31's edit kept) | `:173` | both launcher-marker checks dropped | RW-R; rw_unmut :213 | N | N |
| 33 | tests/smoke-rework.sh:218 | hooks/ledger-rework.sh | - | `:173` | first verdict per gate kept | reads RW-R from :216 | N | N |
| 34 | tests/smoke-rework.sh:259 | hooks/ledger-rework.sh | - | `:222` Verify-fix loop: at verify_rounds one verdict block with the findings question; --past-cap --by is a person's, orchestrator lane only (verify-fix-loop FR-005 FR-006 FR-007) | rework's verify_rounds check dropped | reads RW-V + cfg 11 from the loop above | N | N |
| 35 | tests/smoke-rework.sh:260 | hooks/session-launch-rework.sh | - | `:222` | verify launch's verify_rounds check dropped | RW-V rebuilt in-line | N | N |
| 36 | tests/smoke-rework.sh:263 | hooks/ledger-rework.sh | - | `:222` | cap compare dropped | RW-C modified | N | N |
| 37 | tests/smoke-rework.sh:266 | hooks/lane-lib.sh | - | `:222` | rework dropped from is_person_sub | RW-C | N | N |
| 38 | tests/smoke-rework.sh:268 | hooks/ledger-lanes.sh | - | `:222` | verdict admission dropped from questions_item | reads RW-C | N | N |
| 39 | tests/smoke-rework.sh:269 | hooks/ledger-rework.sh | - | `:222` | cap question's <!-- rewrite dropped | RW-C rebuilt in-line | N | N |
| 40 | tests/smoke-rework.sh:281 | hooks/session-launch-rework.sh | - | `:274` Verify-fix loop: rework refused → blocked verdict as before; rework_route non-zero only when the block fails too (verify-fix-loop FR-013b FR-001) | fallback block dropped | RW-F rebuilt in-line | N | N |
| 41 | tests/smoke-rework.sh:293 | hooks/session-launch-rework.sh | - | `:274` | rework_route rc=0 when both fail | RW_HK read by rw_rr; fl.log | N | N |
| 42 | tests/smoke-rework.sh:315 | hooks/session-launch.sh | - | `:297` Verify-fix loop: in a lane, verify --finish FAIL reworks, implement --prepare/--finish run the rework (verify-fix-loop FR-001 FR-008 FR-009 FR-010) | rework schema dropped | RW-2 prompt.md written; RW-2 claimed by --prepare | N | N |
| 43 | tests/smoke-rework.sh:336 | hooks/session-launch-rework.sh | - | `:321` Verify-fix loop: no worktree on the branch → a human:clarify question recorded as not a dispute; an edited brief or a stale row launches no rework (verify-fix-loop FR-008 FR-013) | after-block record dropped | RW-4 rebuilt in-line | N | N |
| 44 | tests/smoke-rework.sh:338 | hooks/session-launch-forward.sh | - | `:321` | dry-run guard dropped | RW-4 rebuilt + snapped in-line | N | N |
| 45 | tests/smoke-rework.sh:340 | hooks/session-launch-rework.sh | - | `:321` | worktree check dropped | RW-4; rw_ires failed; rw_c0 | N | N |
| 46 | tests/smoke-rework.sh:348 | hooks/session-launch-rework.sh | - | `:321` | launch's plain-ref check dropped | RW-7 rebuilt in-line (worktree from :344) | N | N |
| 47 | tests/smoke-rework.sh:355 | hooks/rework-pairs.sh | - | `:321` | open row's reopen cutoff dropped | reads RW-5 from :352-353 | N | N |
| 48 | tests/smoke-rework.sh:361 | hooks/session-launch-rework.sh | - | `:321` | brief's hash check dropped | reads edited RW-5 brief from :357 | N | N |
| 49 | tests/smoke-rework.sh:374 | hooks/lane-guard.sh | - | `:365` Verify-fix loop: lane-guard denies a plain rework in every lane and --past-cap outside the orchestrator; setup asks on rework --past-cap (verify-fix-loop FR-007 FR-016) | is_launcher_sub reverted to the subcommand alone | rw_unmut | N | N |
| 50 | tests/smoke-rework.sh:395 | hooks/ledger-rework.sh | hooks/session-launch-rework.sh (+ rework-pairs.sh removed by rw_rm :392) | `:388` Verify-fix loop: an incomplete install dies naming the missing file (verify-fix-loop FR-016) | both presence checks dropped (2 judges, one per file — splittable) | builds on :392's scratch copy (rw_rm); rw_unmut :397 | N | N |

Counts: 50 mutants. Cross-check: 38 non-comment candidate lines = 23 attributed + 15 excluded.
Excluded: :91 :92 :94 :97 helper definition (rw_mut_add, rw_mut, rw_survived); :135 folded ok; :158 :159 helper definition (rw_bmut); :170 folded ok ("8 mutations caught"); :271 :294 :318 :362 :385 :398 folded ok; :403 unset -f of helper names.

### tests/smoke-run-survival.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-run-survival.sh:64 | hooks/host-limits.sh | - | `:39` host-limits.sh: memory gate, bounded shellcheck, changed files, detacher, oomd note (run-survival FR-006 FR-007 FR-009 FR-001 FR-012) | (c) MemAvailable comparison inverted | RS_MD (rm inside) | N | N |
| 2 | tests/smoke-run-survival.sh:94 | hooks/host-limits.sh | - | `:39` | (g) ulimit -v line removed (only when rs_vm_ok) | RS_MD; RS_SC_LOG | N | N |
| 3 | tests/smoke-run-survival.sh:101 | hooks/host-limits.sh | - | `:39` | (d) 3000-line skip removed | RS_MD; RS_SC_LOG | N | N |
| 4 | tests/smoke-run-survival.sh:208 | hooks/host-limits.sh | - | `:39` | (e2) 2^32 conversion dropped | RS_MD | N | N |
| 5 | tests/smoke-run-survival.sh:214 | hooks/host-limits.sh | - | `:39` | (e) oomd limit test dropped | RS_MD | N | N |
| 6 | tests/smoke-run-survival.sh:250 | hooks/ledger.sh | - | `:221` ledger claim: at most max_concurrent_runs launched runs across the ledger (run-survival FR-004 FR-005) | (b) interactive claims counted | RS-1/RS-2/RS-8 owners (rs_free'd by later fixtures) | N | N |
| 7 | tests/smoke-run-survival.sh:255 | hooks/ledger.sh | - | `:221` | (b) cap check dropped | RS-1/RS-2/RS-9 owners | N | N |
| 8 | tests/smoke-run-survival.sh:335 | hooks/session-launch.sh | - | `:276` session-launch: the run tail detached, relayed, surviving its caller; busy is exit 75 (run-survival FR-001 FR-002 FR-003 FR-006 FR-007 FR-008) | (a) detach call dropped | RS-16 run; rs_dlog cleared inside | N | N |
| 9 | tests/smoke-run-survival.sh:381 | hooks/host-limits.sh | - | `:276` | (i) .started condition dropped from the retry | RS-21 run; rs_dlog cleared inside | N | N |
| 10 | tests/smoke-run-survival.sh:412 | hooks/launch-item.sh | - | `:276` | (B1) RFC pin recorded before the gate | RS-41 entry modified (before.json) | N | N |
| 11 | tests/smoke-run-survival.sh:434 | hooks/session-launch.sh | - (awk, not sed) | `:276` | (h) memory gate moved to the caller only | RS_XENV set :429 and RS_MD built :433 OUTSIDE the if; rm/reset :443 outside | N | N |
| 12 | tests/smoke-run-survival.sh:451 | hooks/session-launch.sh | - | `:276` | (f) busy → 75 mapping dropped | RS-27 (before.json), reads run-cap claims from :446 | N | N |
| 13 | tests/smoke-run-survival.sh:480 | hooks/session-launch.sh | - | `:276` | (j) LANE_MODE test on the /proc seam dropped | RS-31 worktree; rs_dlog cleared inside | N | N |
| 14 | tests/smoke-run-survival.sh:485 | hooks/host-limits.sh | - | `:276` | (l) HEFESTO_RUN_DETACH=0 honoured in lane mode | RS-32 worktree; rs_dlog cleared inside | N | N |
| 15 | tests/smoke-run-survival.sh:495 | hooks/session-launch.sh | - | `:276` | (k) .started path guard dropped | reads $rs_k from :490; writes $rs_k/x.launcher.started | N | N |
| 16 | tests/smoke-run-survival.sh:507 | hooks/host-limits.sh | - | `:276` | /../ runs-folder check dropped | reads RS_XENV (XDG /../) set :503 outside; reset :512 outside | N | N |

Counts: 16 mutants. Cross-check: 38 non-comment candidate lines = 32 attributed + 6 excluded.
Excluded: :25 :28 :29 helper definition (rs_mutant); :218 :273 :514 folded ok.

### tests/smoke-signatures.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-signatures.sh:133#1 | hooks/hefesto-setup.sh | - | `:22` Signature dialogs: ask only where a person signs, one spelling per root (HEF-27) | SC-001 clone back in its // spelling (loop :131) | writes $REPO/hooks/.smoke-mut-sig.sh, sg_su_restore same line; sg_fixture rebuilt | N | N |
| 2 | tests/smoke-signatures.sh:133#2 | hooks/hefesto-setup.sh | - | `:22` | SC-001 bash spelling back (loop :132) | as #1 | N | N |
| 3 | tests/smoke-signatures.sh:138 | hooks/hefesto-setup.sh | - | `:22` | rework added to LEDGER_ALLOW | .smoke-mut-sig.sh; restore :139 | N | N |
| 4 | tests/smoke-signatures.sh:183 | hooks/ledger.sh | - | `:22` | SC-004 new case arm 'zap' unclassified | $sg_lm (reused by #5) | N | N |
| 5 | tests/smoke-signatures.sh:185 | hooks/ledger.sh | - | `:22` | SC-004 new pre-case dispatch 'zop' | $sg_lm | N | N |
| 6 | tests/smoke-signatures.sh:188 | hooks/hefesto-setup.sh | - (in-memory: LEDGER_ALLOW array in a $( ) subshell, no file) | `:22` | SC-004 verdict removed from LEDGER_ALLOW | - | N | N |
| 7 | tests/smoke-signatures.sh:190 | hooks/hefesto-setup.sh | - (in-memory: LEDGER_SIGN_FLAG+= in a $( ) subshell) | `:22` | flagged signature 'zap --past-cap' in neither list | - | N | N |
| 8 | tests/smoke-signatures.sh:207 | hooks/lane-lib.sh | - | `:22` | SC-006 --body-from-board dropped from is_person_sub | $sg_base/lane-lib-mut.sh | N | N |
| 9 | tests/smoke-signatures.sh:292 | tests/smoke-signatures.sh (sg_table; fixture reduced.json) | - (jq edit of a generated settings fixture, not a repo file) | `:22` | SC-003 record * --body-file* ask dropped | $sg_base/grammar-mut.json | N | N |
| 10 | tests/smoke-signatures.sh:358#1 | hooks/hefesto-setup.sh | - | `:22` | FR-005 hooks_of always single-slash (loop :355) | $SG_F2 reset in-line; .smoke-mut-sig.sh restore :359 | N | N |
| 11 | tests/smoke-signatures.sh:358#2 | hooks/hefesto-setup.sh | - | `:22` | FR-005 clone added before the installed roots (loop :356) | as #10 | N | N |
| 12 | tests/smoke-signatures.sh:358#3 | hooks/hefesto-setup.sh | - | `:22` | FR-005 gauge_root = ${roots[0]} (loop :357) | as #10; $SG_F2 left from last run | N | N |
| 13 | tests/smoke-signatures.sh:406 | hooks/hefesto-setup.sh | - | `:22` | record --repo dropped from LEDGER_SIGN_FLAG | $sg_p5 settings reset in-line; restore :408 | N | N |
| 14 | tests/smoke-signatures.sh:409 | hooks/hefesto-setup.sh | - | `:22` | SC-002 defect pass removed | reads $SG_F2; restore :411 | N | N |
| 15 | tests/smoke-signatures.sh:455 | hooks/ledger.sh | - | `:22` | SC-007 launcher_gate call removed | mirror $sg_md built :453 OUTSIDE; SG_LG left on mutant until :459 | N | N |
| 16 | tests/smoke-signatures.sh:457 | hooks/ledger.sh | - | `:22` | FR-010 handoff lanes refusal removed | SG_LG; reset :459 | N | N |
| 17 | tests/smoke-signatures.sh:506 | hooks/lane-guard.sh | - | `:22` | FR-007 signature-spelling check removed (1 precondition + 2 judges) | $sg_md/lane-guard.sh link restored + LG_GD reset :512 | N | N |
| 18 | tests/smoke-signatures.sh:529 | SETUP.md | - (docs/*.md, README.md, hefesto-setup.sh copied unchanged into docmut) | `:22` | FR-009 single-slash installed rule back in SETUP.md (printf >>, not sed) | docmut copy in $sg_base | N | N |

Counts: 18 mutants. Cross-check: 33 non-comment candidate lines = 31 attributed + 2 excluded.
Excluded: :52 helper definition (sg_su_mut); :454 helper definition (sg_lg_mut).

### tests/smoke-spec-roots.sh
| # | file:line | target | other files edited | fixture title | label | state touched | judged-in-subshell | wholly-in-subshell |
|---|---|---|---|---|---|---|---|---|
| 1 | tests/smoke-spec-roots.sh:116 | hooks/spec-root-lib.sh | - | `:86` spec_root_find: the nearest .specify/, never above the top, never through a link out (FR-001, FR-017–FR-019) | FR-019 link-out check removed | - (temp copy rm inside helper) | N | N |
| 2 | tests/smoke-spec-roots.sh:154 | hooks/spec-root-lib.sh | - | `:118` spec_roots: validated, read from the code repository, with the owner of a recorded spec_dir (FR-006, FR-007, FR-010) | FR-006 '..' and '.claude' checks removed | - | N | N |
| 3 | tests/smoke-spec-roots.sh:155 | hooks/spec-root-lib.sh | - | `:118` | FR-010 owner takes the first folder | - | N | N |
| 4 | tests/smoke-spec-roots.sh:173 | hooks/spec-root-lib.sh | - | `:157` spec_dir relative to the worktree, absolute passed through; the app: line shape (FR-008, FR-010) | FR-010 no-worktree guard removed | - | N | N |
| 5 | tests/smoke-spec-roots.sh:174 | hooks/spec-root-lib.sh | - | `:157` | FR-008 name shape check removed | - | N | N |
| 6 | tests/smoke-spec-roots.sh:213 | hooks/speckit-helper.sh | - | `:176` speckit-helper.sh works from the spec root: artifacts, markers, the inherited constitution (FR-002, FR-003, FR-004) | FR-002 cd into the spec root removed | stray markers cleaned by sr_helper_tests :199 | N | N |
| 7 | tests/smoke-spec-roots.sh:214 | hooks/speckit-helper.sh | - | `:176` | FR-004 inherited constitution removed | as #6 | N | N |
| 8 | tests/smoke-spec-roots.sh:266 | hooks/spec-root-lib.sh | - | `:216` The guards follow the spec root: the marker of the cwd's root or the edited file's arms them (FR-005) | FR-005 file side of spec_armed removed | - (mirror rm inside helper) | N | N |
| 9 | tests/smoke-spec-roots.sh:267 | hooks/spec-root-lib.sh | - | `:216` | FR-005 cwd side of spec_armed removed | - | N | N |
| 10 | tests/smoke-spec-roots.sh:268 | hooks/spec-root-lib.sh | - | `:216` | FR-005 relative-path join removed | - | N | N |
| 11 | tests/smoke-spec-roots.sh:269 | hooks/spec-cite-probe.sh | - | `:216` | FR-005 spec-cite-probe scans only the cwd's root | - | N | N |
| 12 | tests/smoke-spec-roots.sh:312 | hooks/ledger-lanes.sh | - | `:271` The ledger: an item's owning app, a worktree-relative spec_dir, the form's inputs (FR-007, FR-008, FR-010) | FR-007 record --spec-root accepts an undeclared name | - | N | N |
| 13 | tests/smoke-spec-roots.sh:313 | hooks/ledger-lanes.sh | - | `:271` | FR-010 record --spec-dir accepts '..' | - | N | N |
| 14 | tests/smoke-spec-roots.sh:314 | hooks/ledger.sh | - | `:271` | FR-010 readers use the raw spec_dir | - | N | N |
| 15 | tests/smoke-spec-roots.sh:315 | hooks/ledger-lanes.sh | - | `:271` | FR-008 register records an undeclared name | - | N | N |
| 16 | tests/smoke-spec-roots.sh:344 | hooks/ledger-lanes.sh | - | `:318` An external board: the app is checked against the code repository's spec_roots, never the board's (FR-006, FR-008) | FR-006 board's spec_roots read on an external board | - | N | N |
| 17 | tests/smoke-spec-roots.sh:365 | hooks/ledger-lanes.sh | - | `:347` No spec_roots: an app: line is just text, as in 9.2.0; a worker cannot move an item's app (US5, FR-007) | US5 app: line read with no spec_roots | mirror sr_nr_md built :364 OUTSIDE; rm :368 outside (with the ledger dir) | N | N |
| 18 | tests/smoke-spec-roots.sh:443 | hooks/launch-item.sh | - | `:381` The launcher starts an app's item in the app folder, with the app's edit rule (FR-009, FR-014) | FR-008 app_dir lets an undecided item through | - | N | N |
| 19 | tests/smoke-spec-roots.sh:444 | hooks/launch-item.sh | - | `:381` | FR-009 app_dir accepts an undeclared name | - | N | N |
| 20 | tests/smoke-spec-roots.sh:445 | hooks/launch-item.sh | - | `:381` | FR-009 app folder with no .specify/ accepted | - | N | N |
| 21 | tests/smoke-spec-roots.sh:446 | hooks/launch-item.sh | - | `:381` | FR-009 app folder resolving outside the worktree | - | N | N |
| 22 | tests/smoke-spec-roots.sh:447 | hooks/launch-item.sh | - | `:381` | FR-009 worktree pointer check dropped | - | N | N |
| 23 | tests/smoke-spec-roots.sh:448 | hooks/launch-item.sh | - | `:381` | FR-009 cd skipped for any missing worktree | - | N | N |
| 24 | tests/smoke-spec-roots.sh:449 | hooks/launch-item.sh | - | `:381` | FR-019 .specify link-out check dropped in app_check | - | N | N |
| 25 | tests/smoke-spec-roots.sh:450 | hooks/launch-item.sh | - | `:381` | FR-007 migration refused | - | N | N |
| 26 | tests/smoke-spec-roots.sh:453 | hooks/session-launch.sh | - | `:381` | FR-011 no-app planner rule changed | mirror sr_fx_md built :452 OUTSIDE; rm :456 outside | N | N |

Note (all 26): the fixture function runs inside `$( x_fail=0; … )` under the mutant — its own `bad` calls are expected there (that is the kill); only the helper's survived `bad` is the verdict, in the parent shell.

Counts: 26 mutants. Cross-check: 48 non-comment candidate lines = 28 attributed + 20 excluded.
Excluded: :17 helper definition (sr_mirror); :20 :21 :22 helper definition (sr_mutant); :108 :109 :110 :112 helper definition (sr_lib_mut); :199 behaviour cleanup line ("a mutant's stray marker" in a trailing comment); :208 :209 :211 helper definition (sr_helper_mut); :262 :264 helper definition (sr_guard_mut); :308 :310 helper definition (sr_ledger_mut); :341 :343 helper definition (sr_ext_mut); :439 :441 helper definition (sr_launch_mut).

### tests/smoke-automerge.sh
Counts: 0 mutants. Cross-check: 0 candidate lines (its `sed -n` lines extract values; none mutates a file).

### tests/smoke-lane-grants.sh
Counts: 0 mutants. Cross-check: 0 candidate lines.

### tests/smoke-merge.sh
Counts: 0 mutants. Cross-check: 0 candidate lines (`sed -n` at :275 only reads a value).

### tests/smoke-recipes.sh
Counts: 0 mutants. Cross-check: 0 candidate lines.

### tests/smoke-train.sh
Counts: 0 mutants. Cross-check: 0 candidate lines (`sed` at :147, :150 and :152 only read and filter text).

## Pure-mutant ok lines

Every `ok` line in the pre-split suite that reports only mutants (excluded from SC-002's behaviour count). A helper's
internal `ok` is listed once at its own line with printed-per-run = its number of calls. `aggregate(N)` = a
self-counting line covering N mutants (D12: removed, each mutant its own block). **48 lines, 173 printed `ok` lines
per run on Linux** (platform notes in the rows: code-review-security :295/:318 and plan-review :39/:385 swap one line
for a skip notice on some hosts, totals unchanged; repo-refile :317 covers 16 mutants as root).

| file:line | ok text (short) | printed per run | kind |
|---|---|---|---|
| tests/smoke.sh:1042 | `#164 mutant caught: $4` (inside ipg_mut; 6 calls :1044–1049) | 6 | pure |
| tests/smoke.sh:2614 | "stage-roles mutations: plan filter, deploy ordering, … — all caught (SC-001)" | 1 | aggregate(15) — rows 2.10–2.24; note st_mfail is also set by 7 behaviour/fixture-drift bads (:2549 :2553 :2558 :2565 :2597 :2601 :2607), which print their own bad |
| tests/smoke.sh:3252 | "pr-watch mutations: strip, marker filter, gitleaks, static token, … — all caught" | 1 | aggregate(12) — rows 2.39–2.50 |
| tests/smoke.sh:3529 | "ledger-surfaces mutations: handoff ×5, publish hash/off/unchanged, mark, escalate ×5 — all caught" | 1 | aggregate(14) — rows 2.55–2.68; ls_mfail also set by the fixture-drift bad :3521 |
| tests/smoke.sh:3953 | arena helper mutations … all caught (SC-002) | 1 | pure (6 mutants) |
| tests/smoke.sh:4092 | provider-runners mutations … all caught (SC-002) | 1 | pure (7 mutants) |
| tests/smoke.sh:5307 | install-wizard mutations … all caught, each reaching its step | 1 | pure (35 mutants) |
| tests/smoke-automerge-repos.sh:369 | merge-auto-per-repo mutations: $amx_mc of 15 caught — … | 1 | aggregate(15) |
| tests/smoke-autonomy.sh:575 | Phase A: $au_mc mutations caught — … | 1 | aggregate(12) (au_mc prints 13: :552 judged ×4; :558/:562 not counted) |
| tests/smoke-autonomy-security.sh:421 | Phase B: $au_mc mutations caught — … | 1 | aggregate(26) |
| tests/smoke-autonomy-security.sh:461 | answer: $au_mc mutations caught — … | 1 | aggregate(10) |
| tests/smoke-code-review-security.sh:157 | rs_mut: "mutant killed: $1" | 14 | pure |
| tests/smoke-code-review-security.sh:175 | "review-repro.sh: 14 mutants killed" | 1 | aggregate(14) |
| tests/smoke-code-review-security.sh:295 | lg_mut: "mutant killed: $1" | 13 (12 on a host whose UTF-8 locale does not class U+2003 as blank, e.g. macOS) | pure |
| tests/smoke-code-review-security.sh:318 | "…dropping LC_ALL=C is an equivalent mutant — not run" | 0 (1 on macOS-like hosts, instead of one :295 line) | pure (skip notice) |
| tests/smoke-code-review-security.sh:322 | "lane-guard: every mutant of the heredoc exception killed" | 1 | aggregate(8) — x_fail also fed by the :309 partial-copy check |
| tests/smoke-code-review-security.sh:330 | "lane-guard: 5 mutants of the argument exception killed" | 1 | aggregate(5) |
| tests/smoke-code-review.sh:164 | cr_mut: "mutant killed: $1" | 24 | pure |
| tests/smoke-code-review.sh:196 | "code-review-check: one mutant per rule, each killed" | 1 | aggregate(24) |
| tests/smoke-code-review.sh:276 | cr_rmut (route): "mutant killed: $1" | 5 | pure |
| tests/smoke-code-review.sh:283 | "review-route: 5 mutants killed" | 1 | aggregate(5) |
| tests/smoke-code-review.sh:390 | cr_smut: "mutant killed: $1" | 21 | pure |
| tests/smoke-code-review.sh:413 | "structure: 21 mutants killed" | 1 | aggregate(21) |
| tests/smoke-code-review.sh:448 | cr_rmut (replay): "mutant killed: $1" | 6 | pure |
| tests/smoke-code-review.sh:458 | "replay case shape: 6 mutants killed" | 1 | aggregate(6) |
| tests/smoke-code-review.sh:492 | "mutant killed: FR-018 a control's results row dropped" | 1 | pure |
| tests/smoke-code-review.sh:495 | "mutant killed: FR-020 agents.md loses review-repro.sh's limits" | 1 | pure |
| tests/smoke-forward-fixes.sh:221 | "…catch their real mutants, and each reports its sham mutant as survived" | 1 | aggregate(4: 2 mutants + 2 shams) |
| tests/smoke-forward-routing.sh:39 | "routing mutations caught: …" | 1 | aggregate(4) |
| tests/smoke-forward.sh:288 | "mutations caught: the phase guard, …" | 1 | aggregate(15) — x_fail also fed by the control check :280 |
| tests/smoke-item-kind.sh:135 | "item-kind mutations: … each applied and caught" | 1 | aggregate(5) |
| tests/smoke-lane-driver-security.sh:291 | tier 1: 12 of 12 mutations caught | 1 | aggregate(12) |
| tests/smoke-lane-driver-security.sh:376 | SC-012 / SC-006: 7 of 7 static and setup mutations caught | 1 | aggregate(7) |
| tests/smoke-lane-driver.sh:480 | lane-driver.sh: 26 of 26 mutations caught | 1 | aggregate(26) |
| tests/smoke-plan-review.sh:39 | mutant killed: <label> (inside pr_mut) | 24 (23 where :384 is platform-skipped) | pure |
| tests/smoke-plan-review.sh:288 | mutant killed: <label> (inside pr_mdmut) | 5 | pure |
| tests/smoke-plan-review.sh:385 | the cut-under-pipefail mutant is equivalent or a race on this platform — not run | 0 (1 on macOS/where the pipe does not fail 10/10, replacing one :39 line) | pure |
| tests/smoke-plan-review.sh:440 | mutant killed: FR-011 the install.md key line deleted | 1 | pure |
| tests/smoke-publish-commit.sh:253 | publish-commit mutations M1–M14: … — all caught | 1 | aggregate(14) |
| tests/smoke-repo-refile.sh:317 | "sixteen mutants each flip their own outcome (seventeen where a folder can be made read-only) …" | 1 | aggregate(17) — M1–M17 (16 as root: M17 skipped) |
| tests/smoke-spec-roots.sh:112 | `ok "mutant killed: $1"` in sr_lib_mut (calls :116 :154 :155 :173 :174) | 5 | pure |
| tests/smoke-spec-roots.sh:211 | `ok "mutant killed: $1"` in sr_helper_mut (calls :213 :214) | 2 | pure |
| tests/smoke-spec-roots.sh:264 | `ok "mutant killed: $1"` in sr_guard_mut (calls :266–:269) | 4 | pure |
| tests/smoke-spec-roots.sh:310 | `ok "mutant killed: $1"` in sr_ledger_mut (calls :312–:315) | 4 | pure |
| tests/smoke-spec-roots.sh:343 | `ok "mutant killed: FR-006 …"` in sr_ext_mut (call :344) | 1 | pure |
| tests/smoke-spec-roots.sh:366 | "mutant killed: US5 the app: line read with no spec_roots" | 1 | pure |
| tests/smoke-spec-roots.sh:441 | `ok "mutant killed: $1"` in sr_launch_mut (calls :443–:450) | 8 | pure |
| tests/smoke-spec-roots.sh:454 | "mutant killed: FR-011 the no-app planner rule changed" | 1 | pure |

## Folded ok lines

Lines that report behaviour and mutants in one `ok` (e.g. `tests/smoke.sh:1388` "…; 3 mutations caught",
`tests/smoke-forward-fixes.sh:82`). They keep their `ok` (it becomes the behaviour line once the mutant part is split
out). **119 lines.**

| file:line | ok text (short) | printed per run | kind |
|---|---|---|---|
| tests/smoke.sh:1388 | secrets gate: …; 3 mutations caught (feeds from 4 mutants 1.9–1.12) | 1 | folded |
| tests/smoke.sh:1445 | shellcheck: …; 1 mutation caught | 1 | folded |
| tests/smoke.sh:1467 | file length gate: …; 1 mutation caught | 1 | folded |
| tests/smoke.sh:2652 | "deploy records a merge: …; 1 mutation caught" | 1 | folded (row 2.25) |
| tests/smoke.sh:2688 | "ledger claim keeps one worker per repository: …; 2 mutations caught" | 1 | folded (rows 2.26–2.27) |
| tests/smoke.sh:2729 | "session-launch run path (fake claude): …; 7 HEF-19 mutations caught" | 1 | folded (rows 2.28–2.32 = 5 on sr_fail; the text's 7 also counts 2.7/2.8, which feed sl_fail → :2314) |
| tests/smoke.sh:3359 | "ledger home: …; 3 mutations caught" | 1 | folded (rows 2.51–2.53) |
| tests/smoke.sh:3675 | dependency-audit mutations … all caught (dp_mfail also fed by behaviour checks :3649, :3660) | 1 | folded |
| tests/smoke.sh:3831 | item-kinds mutations … all caught (ik_mfail also fed by behaviour --mark check :3829) | 1 | folded |
| tests/smoke.sh:4324 | branch-model mutations … all caught (bm_mfail also fed by real-ledger fixture checks :4291, :4302, :4317) | 1 | folded |
| tests/smoke.sh:4611 | external-board mutations … all caught (eb_mfail also fed by fixture/behaviour checks :4587, :4597, :4600, :4603) | 1 | folded |
| tests/smoke.sh:5343 | install wizard on a real terminal … the plain-timeout mutation hangs (behaviour :5334 + mutant :5339) | 1 | folded |
| tests/smoke.sh:5560 | "lanes v2: register … giant numbers and no jq; 17 mutations caught" | 1 | folded (17 mutants, rows 4.1–4.17) |
| tests/smoke.sh:5905 | "lane guard: … ; 8 mutations caught" | 1 | folded (8, rows 4.31–4.38) |
| tests/smoke.sh:5941 | "in a single-lane project, a launched worker's … stand down …; 1 mutation caught (#169)" | 1 | folded (1, row 4.39) |
| tests/smoke.sh:6436 | "lane actions: scopes validated …; 6 mutations caught" | 1 | folded (text says 6; rows 4.68–4.74 are 7) |
| tests/smoke.sh:6537 | "interactive lane mode: …; 4 mutations caught" | 1 | folded (text says 4; rows 4.75–4.80 are 6) |
| tests/smoke.sh:6567 | "lanes v3: setup …; 30 mutations caught" | 1 | folded (text says 30; l3_fail mutants are 41) |
| tests/smoke.sh:6604 | "front door: README under 150 lines …; 8 mutations caught" | 1 | folded (8, rows 4.81–4.88) |
| tests/smoke.sh:6775 | "macOS portability: …; 4 mutations caught; run-bounded.sh …; 3 mutations caught (no KILL …)" | 1 | folded (7, rows 4.89–4.95) |
| tests/smoke.sh:6920 | "merge gate: …; 11 mutations caught (block guard …)" | 1 | folded (11, rows 4.96–4.106) |
| tests/smoke-autonomy.sh:520 | the orchestrator text: …, every form's kind label (8 table rows, a deleted label caught), … | 1 | folded (1 mutant: :518) |
| tests/smoke-autonomy-r3.sh:51 | ssh app1 git push … kind 3 …; $au_mc mutations caught — … | 1 | folded (5) |
| tests/smoke-autonomy-r3.sh:83 | an external board: … ; $au_mc mutations caught | 1 | folded (1) |
| tests/smoke-autonomy-r3.sh:113 | an approved git push … ; $au_mc mutations caught | 1 | folded (2) |
| tests/smoke-autonomy-r3.sh:165 | a delegated answer and revise keep attempts …; $au_mc mutations caught | 1 | folded (3) |
| tests/smoke-autonomy-r3.sh:178 | a launched worker's record --body-from-board …; $au_mc mutations caught | 1 | folded (1) |
| tests/smoke-autonomy-r3.sh:269 | the question file goes under a real .questions …; $au_mc mutations caught | 1 | folded (5 copies, 6 au_mc) |
| tests/smoke-autonomy-r3.sh:373 | the question file is linked only inside the checked .questions …; $au_mc mutations caught | 1 | folded (11) |
| tests/smoke-autonomy-r3.sh:413 | after revise --by orchestrator the plan prompt …; $au_mc mutations caught | 1 | folded (2) |
| tests/smoke-autonomy-r3.sh:426 | Request changes on the plan-approval form …; $au_mc mutations caught | 1 | folded (1) |
| tests/smoke-autonomy-r3.sh:451 | approve, answer, revise and unblock … --by given twice …; $au_mc mutations caught | 1 | folded (1 copy, 4 au_mc) |
| tests/smoke-autonomy-r3.sh:493 | both evals' bare-unblock guards …; $au_mc mutations caught | 1 | folded (3) |
| tests/smoke-autonomy-review.sh:68 | curl -I with two URLs and dig …; $au_mc mutations caught | 1 | folded (2) |
| tests/smoke-autonomy-review.sh:128 | release/1.2 … kind 3 …; $au_mc mutations caught | 1 | folded (11) |
| tests/smoke-autonomy-review.sh:147 | autonomy grant with no --sha … refused …; $au_mc mutations caught | 1 | folded (1 copy, 3 au_mc) |
| tests/smoke-autonomy-review.sh:213 | round 2 approve: …; $au_mc mutations caught | 1 | folded (6) |
| tests/smoke-autonomy-review.sh:296 | answer: a <!-- in prose hides no later {kind: 1} …; $au_mc mutations caught | 1 | folded (16) |
| tests/smoke-autonomy-review.sh:331 | record --rfc --by orchestrator …; $au_mc mutations caught | 1 | folded (4) |
| tests/smoke-autonomy-review.sh:365 | an external board pins its own exclusions …; $au_mc mutations caught | 1 | folded (2) |
| tests/smoke-autonomy-review.sh:397 | the plan prompt after an answer …; $au_mc mutations caught | 1 | folded (1) |
| tests/smoke-autonomy-security2.sh:94 | granted exactly, an ssh option …; $au_mc mutations caught — … | 1 | folded (10) |
| tests/smoke-autonomy-security2.sh:139 | a granted command matches word for word …; $au_mc mutations caught | 1 | folded (8) |
| tests/smoke-cnf.sh:81 | an undefined call is one FAIL …; the … mutants caught | 1 | folded (5; inside cnf_selftest) |
| tests/smoke-forge.sh:126 | "forge-lib.sh: …; 6 mutations caught" (7 calls) | 1 | folded |
| tests/smoke-forge.sh:291 | "setup: …; 4 mutations caught" (7 calls) | 1 | folded |
| tests/smoke-forge.sh:394 | "ledger block --cause: …; 4 mutations caught" | 1 | folded |
| tests/smoke-forge.sh:434 | "--finish: …; 3 mutations caught" | 1 | folded |
| tests/smoke-forge.sh:466 | "an infra stall's session-start line …; 3 mutations caught" | 1 | folded |
| tests/smoke-forge.sh:489 | "install.md: …; 2 mutations caught" | 1 | folded |
| tests/smoke-forward-fixes.sh:82 | "the cap holds …; the three key-arm mutants and the forge_url-source mutant caught" | 1 | folded |
| tests/smoke-forward-fixes.sh:127 | "a malformed URL, …; the pre-fix dies, both refs arms and the echo mutants caught" | 1 | folded |
| tests/smoke-forward-fixes.sh:163 | "a claim landing during the live read …; the compare, rmdir and claim_lock mutants caught" | 1 | folded |
| tests/smoke-forward-fixes.sh:197 | "feat+x, user@fix, …; the narrowed class, the narrowed launch and the changed copy are caught" | 1 | folded |
| tests/smoke-forward-routing.sh:83 | "a branch that is no plain ref …; both mutants caught" (4 in section) | 1 | folded |
| tests/smoke-forward.sh:330 | "deploy conflict/behind forwards …; the exit-on-refusal mutation is caught" | 1 | folded |
| tests/smoke-forward.sh:370 | "a lane's --prepare → …; mutations caught" | 1 | folded |
| tests/smoke-forward.sh:418 | "action stop --block conflict …; both subshell mutations caught" | 1 | folded |
| tests/smoke-forward.sh:463 | "a forwarded entry's implement launch …; the schema, hash and worktree mutations are caught" | 1 | folded |
| tests/smoke-forward.sh:498 | "a merge-forward run reporting pr …; route-keep, pr_url and consumption mutations caught" | 1 | folded |
| tests/smoke-forward.sh:529 | "a merge-forward human:clarify …; the rewrite, --question and cap mutations are caught" | 1 | folded |
| tests/smoke-github-board.sh:140 | "github board ids: …; 2 mutations caught" | 1 | folded |
| tests/smoke-github-board.sh:159 | "--list on a github board: …; 2 mutations caught" | 1 | folded |
| tests/smoke-github-board.sh:183 | "a github issue reads as …; 1 mutation caught" | 1 | folded |
| tests/smoke-github-board.sh:204 | "--item-trust: …; 2 mutations caught" | 1 | folded |
| tests/smoke-github-board.sh:256 | "--add: …; 1 mutation caught" | 1 | folded |
| tests/smoke-github-board.sh:288 | "after every read mode …; 1 mutation caught" | 1 | folded |
| tests/smoke-github-board.sh:314 | "register on a github board: …; 1 mutation caught" | 1 | folded |
| tests/smoke-github-board.sh:380 | "no allow rule in hefesto-setup.sh admits …; 1 mutation caught" | 1 | folded |
| tests/smoke-github-board.sh:425 | "a repo named in another case …; 2 mutations caught" | 1 | folded |
| tests/smoke-lane-cache.sh:64 | lane-build.sh: … ; 5 mutations caught | 1 | folded |
| tests/smoke-lane-cache.sh:123 | setup --lanes: … ; 2 mutations caught | 1 | folded |
| tests/smoke-lane-cache.sh:166 | lane-guard: … ; 4 mutations caught | 1 | folded |
| tests/smoke-lane-driver-ledger.sh:123 | ledger.sh reap …; $ld_caught mutations caught (5) | 1 | folded (self-counting ld_caught = 5) |
| tests/smoke-lane-driver-ledger.sh:169 | next --skip …; $ld_caught mutations caught (5) | 1 | folded (self-counting ld_caught = 5) |
| tests/smoke-lane-driver-ledger.sh:212 | claim counts plan and verify …; $ld_caught mutations caught (2) | 1 | folded (self-counting ld_caught = 2) |
| tests/smoke-lane-driver-ledger.sh:250 | the eight .attempts resets …; $ld_caught mutations caught (3) | 1 | folded (self-counting ld_caught = 3) |
| tests/smoke-lane-driver-ledger.sh:259 | verdict --gate tests …; $ld_caught mutation caught (1) | 1 | folded (self-counting ld_caught = 1) |
| tests/smoke-lane-driver-security.sh:136 | SC-008: a red suite and a timeout …; 4 mutations caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:157 | SC-008: orchestrate.tests multi-line …; the after-the-claim mutation caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:194 | SC-016: a green suite …; worker-env and lane-mode mutations caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:240 | review round 2 B1 + round 3 B2 …; dropped-comparison, removed-key and empty-hash mutations caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:274 | SC-016: TERM … SIGKILL …; the $$-only mutation caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:290 | TESTS_ONLY=1 inherited …; the uninitialised-TESTS_ONLY mutation caught | 1 | folded |
| tests/smoke-lane-driver-security.sh:394 | review round 2 B1: setup's tests pin …; the no-pin mutation caught (gated on sc_caught -eq 1) | 1 | folded (self-counting sc_caught = 1) |
| tests/smoke-lane-driver-security.sh:428 | code review B3: lane-guard and scope …; 2 of 2 mutations caught (gated on ts_caught -eq 2) | 1 | folded (self-counting ts_caught = 2) |
| tests/smoke-lane-driver.sh:177 | SC-002: …; no-reap and unchained-verify mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:234 | SC-009/SC-010/SC-014: …; mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:274 | SC-019: …; per-repo stage and run-cap mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:292 | B3: stage refusal exits 75 …; the reverted-mapping mutation caught | 1 | folded |
| tests/smoke-lane-driver.sh:361 | SC-020/SC-011: …; mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:391 | SC-003/SC-017: …; 75-as-failure, 75-early-pass and never-cleared mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:453 | SC-015/SC-011/SC-006: …; mutations caught | 1 | folded |
| tests/smoke-lane-driver.sh:477 | B3: trace not rewritten while a child lives …; the dropped-guard mutation caught | 1 | folded |
| tests/smoke-lane-questions.sh:88 | lane questions: …; 2 mutations caught | 1 | folded |
| tests/smoke-lifecycle-ops.sh:362 | session start's pane map and status-board …; 2 mutations caught | 1 | folded |
| tests/smoke-merge-gates.sh:323 | merge commit delta gates: … (gated on mg_caught -eq 18) | 1 | folded (self-counting mg_caught = 18) |
| tests/smoke-repo-refile.sh:241 | "the CHANGELOG's [Unreleased] names HEF-66 …; the dropped-line mutant is caught" | 1 | folded |
| tests/smoke-repo-refile.sh:368 | "approve re-reads the status under the claim lock … M18, M19 and M20 each pass" | 1 | folded |
| tests/smoke-rework-ruling.sh:138 | "SC-003 through the real launcher … rulings, waiver and ruling-block mutations caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:152 | "an implement launch whose only rework row is consumed … reading a consumed row as open is caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:177 | "record --rework-consumed and --rework-asked dispute are refused … both gate removals caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:226 | "--rework-consumed alone stamps exactly the two disputes' answers … mutations caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:251 | "the verify ruling block holds across a later round … hash mutations caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:267 | "a rework run's dispute whose question file cannot be written … fallback is caught" | 1 | folded |
| tests/smoke-rework-ruling.sh:305 | "under merge_by auto … both overrides' removal caught in each" | 1 | folded |
| tests/smoke-rework.sh:135 | "SC-001 through the real launcher … routing, consumption, pr_url and route mutations caught" | 1 | folded |
| tests/smoke-rework.sh:170 | "the move counts the round since the last reopen …; 8 mutations caught" | 1 | folded |
| tests/smoke-rework.sh:219 | "rework refuses, byte-identical … each guard turned off is caught" | 1 | folded |
| tests/smoke-rework.sh:271 | "at verify_rounds the FAIL is one verdict block … both validation mutations caught" | 1 | folded |
| tests/smoke-rework.sh:294 | "a verify whose rework is refused … fallback and rc mutations caught" | 1 | folded |
| tests/smoke-rework.sh:318 | "a lane's verify --prepare/--finish with a FAIL reworks … the schema mutation is caught" | 1 | folded |
| tests/smoke-rework.sh:362 | "a rework launch with its worktree missing … hash mutations caught" | 1 | folded |
| tests/smoke-rework.sh:385 | "lane-guard denies plain ledger.sh rework … (the :166 revert mutation caught)" | 1 | folded |
| tests/smoke-rework.sh:398 | "without session-launch-rework.sh or rework-pairs.sh … both presence-check mutations caught" | 1 | folded |
| tests/smoke-run-survival.sh:218 | "host-limits.sh: memory gate 75 … mutations c d e g caught" | 1 | folded |
| tests/smoke-run-survival.sh:273 | "ledger claim --pid: busy over max_concurrent_runs …; mutation b (both halves) caught" | 1 | folded |
| tests/smoke-run-survival.sh:514 | "session-launch: the run tail detached … mutations a f h i j k l caught" | 1 | folded |
| tests/smoke-signatures.sh:533 | "signature dialogs: every check of part 12 held (HEF-27)" | 1 | folded |

## Totals

| file | mutants | C = I + E |
|---|---|---|
| tests/smoke.sh | 283 (15 + 68 + 94 + 106 by range) | 555 = 492 + 63 |
| tests/smoke-automerge-repos.sh | 15 | 23 = 16 + 7 |
| tests/smoke-autonomy-r3.sh | 35 | 59 = 44 + 15 |
| tests/smoke-autonomy-review.sh | 43 | 32 = 19 + 13 |
| tests/smoke-autonomy-security2.sh | 18 | 9 = 5 + 4 |
| tests/smoke-autonomy-security.sh | 36 | 13 = 8 + 5 |
| tests/smoke-autonomy.sh | 13 | 22 = 16 + 6 |
| tests/smoke-cnf.sh | 5 | 12 = 8 + 4 |
| tests/smoke-code-review-security.sh | 27 | 37 = 31 + 6 |
| tests/smoke-code-review.sh | 58 | 42 = 30 + 12 |
| tests/smoke-forge.sh | 26 | 25 = 6 + 19 |
| tests/smoke-forward-fixes.sh | 19 (incl. 2 shams) | 25 = 17 + 8 |
| tests/smoke-forward-routing.sh | 8 | 8 = 7 + 1 |
| tests/smoke-forward.sh | 29 | 32 = 24 + 8 |
| tests/smoke-github-board.sh | 13 | 30 = 25 + 5 |
| tests/smoke-item-kind.sh | 5 | 16 = 8 + 8 |
| tests/smoke-lane-cache.sh | 11 | 19 = 5 + 14 |
| tests/smoke-lane-driver-ledger.sh | 16 | 24 = 12 + 12 |
| tests/smoke-lane-driver-security.sh | 22 | 44 = 20 + 24 |
| tests/smoke-lane-driver.sh | 26 | 43 = 25 + 18 |
| tests/smoke-lane-questions.sh | 2 | 5 = 0 + 5 |
| tests/smoke-lifecycle-ops.sh | 2 | 8 = 6 + 2 |
| tests/smoke-merge-gates.sh | 18 | 25 = 20 + 5 |
| tests/smoke-plan-review.sh | 30 | 33 = 25 + 8 |
| tests/smoke-publish-commit.sh | 14 | 19 = 14 + 5 |
| tests/smoke-repo-refile.sh | 21 | 42 = 33 + 9 |
| tests/smoke-rework-ruling.sh | 21 | 23 = 11 + 12 |
| tests/smoke-rework.sh | 50 | 38 = 23 + 15 |
| tests/smoke-run-survival.sh | 16 | 38 = 32 + 6 |
| tests/smoke-signatures.sh | 18 | 33 = 31 + 2 |
| tests/smoke-spec-roots.sh | 26 | 48 = 28 + 20 |
| changelog-check, checkwt-auto, checkwt-lane, checkwt-security, lifecycle | 0 each | 10, 1, 5, 11, 0 candidate lines, all excluded |
| automerge, lane-grants, merge, recipes, train | 0 each | 0 candidate lines |
| **Grand total** | **926** (smoke.sh 283 + parts 643) | **1,409 candidate lines** |

- Pure-mutant ok lines: **48 lines, 173 printed per run** (Linux). Folded ok lines: **119**.

## Counting conventions and open points (for the gating tasks)

- **One copy judged several times:** parts PA (autonomy-r3 :225 ×2, :444 ×4; autonomy-review :140 ×3; autonomy :552
  ×4) count it as one row; lane-driver-ledger :163 (×3) and :248 (×2) count one row per counter increment (D12, as the
  aggregate counts them). Counting per judgement throughout would add 9 rows to the parts; per copy throughout would
  remove 3. Decide one rule before the `--list` total is compared.
- **Folded counts that disagree with the blocks:** smoke.sh :1388 says 3 (4 feed `gl_fail`), :2729 says 7 (5 feed
  `sr_fail`, 2 `sl_fail`), :6436 says 6 (7 found), :6537 says 4 (6 found), :6567 says 30 (41 `l3_fail` mutants);
  forge :126 says 6 (7 calls), :291 says 4 (7 calls); forward-routing :83 says "both" (4 mutants).
- **Counted as mutants though borderline:** smoke.sh :2585 (visibility check), :3226 (static token, tests the suite's
  own grep); autonomy :558/:562 (inverted half-gate judges, not in `au_mc`); autonomy-r3 :479/:485/:491 (regex
  mutants of `evals/*/case.yaml` patterns, no file copy); rework :210 (inverse judge); rework :395 (two files, two
  judges — could split); signatures :188/:190 (in-memory array edits), :292 (jq on a fixture), :529 (printf append);
  run-survival :434 (awk, not sed).
- **Not counted (fixture seams / behaviour):** lane-driver-ledger :91, lane-driver :434 (fault injections),
  lane-driver-security :266 (heartbeat speed-up), repo-refile :338 (R0 seam), code-review-security :307-312 (partial
  copy expected green), forge :384 (mutated forge-lib copy in a behaviour case), forward-fixes :150 (`fw_mut` used as
  a behaviour check — the MUT_HELPERS check will flag it), smoke.sh :4985 (`iw_parity` sed).
- **No did-not-apply check:** smoke.sh :2675, :3226, :3809, :3817, :5554, :5709, :6593, :6600; autonomy :518; cnf
  :79/:80; code-review :457/:490/:493.
- **State (D11) to watch:** smoke.sh :1366 must stay outside any block (behaviour `gl_cdash` :1373 reads it); :1363,
  :1384, :1462 move into their blocks; :5523/:5527 mutate launch-item.sh but restore session-launch.sh (the mutant
  stays in `$lv_md` for :5529); :5892 leaves `LG_GD` set for :5894/:5896; :5339 can set `iw_mfail` after the :5307
  summary printed; merge-gates M2's `m2.sh` is read by the T12 behaviour check :275 (build outside a block);
  repo-refile M7 leaves state M11 reads.
- **Mutants writing into the real `hooks/`:** smoke.sh `l3_su_mut` (`hooks/.smoke-mut-setup.sh`), forge `fg_smut`,
  lane-cache `lc_smut`, signatures `sg_su_mut`.
- **D13 risk:** the spec-roots helpers run the fixture inside `$( … )` and rely on its own `bad` calls there; with a
  verdict file those would read as "survived".

## Baseline

- time tests/smoke.sh (pre-split, commit 00d20a9, every behaviour and mutation check in one pass): 1,114 s
  (18 min 34 s) — Linux 7.3.7 (Arch), 4 cores, run from a sandboxed Claude Code session, 2026-12-21.
- ok lines: 787 passed, 0 failed (the run's own totals line).

## Measurements after the split (T008, T017, T018 — same machine, one run at a time)

- `--all` (both tiers): 1,102 s; 926 caught, 0 survived, 0 not applied, all 968 listed call sites registered once
  (926 inventory rows + 34 tier-library mutants, D17 + 8 FR-016/FR-017 docs deletion mutants). The run's only red
  lines were two behaviour FAILs since fixed (a root `CLAUDE.md` sentence split over two lines; a self-test case
  asserting a line its own scenario deletes) and the 42 blocks they marked not run — the fixture gate working.
- behaviour tier (`tests/smoke.sh`): 607 s and 619 s (two runs; the second with per-section times printed), and a
  final green run: 652 passed, 0 failed, 607 s.
- final `--all` after every fix: 1,163 s — behaviour 652 ok / 0 fail, mutants 968 caught, 0 survived, 0 not applied,
  0 not run, 0 skipped, registered 968 of 968 listed; `1620 passed, 0 failed`, exit 0.
  **SC-001 is not met: 607 / 1,102 = 55 %, 607 / 1,163 = 52 %** (target < 50 %).
- Slowest behaviour sections (the second run): Session orchestration 48 s, Router and evals 27 s (the bounded
  shellcheck over every hook and test part — a behaviour check), the #169 worker-hooks section 26 s,
  session-launch run tail 19 s, publish_commit 16 s, ledger-repo-refile race 11 s, Item kinds 10 s; every other
  section under 10 s. The gating agents already moved every setup step that only a mutant reads inside its block, so
  the plan's `mut_fixture` fallback (skip a fixture whose setup only mutants use) has no candidate section large
  enough to recover the ~56 s missing; a candidate would need its behaviour assertions moved first (SC-002).
- Migration gate (T017): `--list` total 968 = inventory 926 + 34 (D17) + 8 (docs mutants this change adds).
- Behaviour-tier state leaks found by the behaviour-only run (D11) and fixed: `fw_take HEF-34/35`
  (`tests/smoke-forward.sh`) and `fw_take HEF-72/73` (`tests/smoke-forward-routing.sh`) were outside their blocks; a
  take a skipped block never closed refused every later merge action on the repository.

## Success criteria map (T018, on 0d356c7, Linux, 2026-12-21)

| SC | Evidence | Result |
|---|---|---|
| SC-001 (A1: ≤ 55%) | behaviour 607 s against `--all` 1,102 s and 1,163 s, back to back (above) | met under A1: 52–55% |
| SC-002 | baseline 787 ok − 173 pure-mutant ok printed per run + 38 new behaviour lines = 652; behaviour-tier run: `652 passed, 0 failed` | met |
| SC-003 | inventory 926 + 34 tier-library + 8 docs = 968 = `--list` lines (968) = the final `--all`'s 968 caught + 0 skipped (Linux); macOS: the `smoke-macos-mutants` job on the PR | Linux met; macOS on the PR |
| SC-004 | `--mutants --for hooks/pr-watch.sh`: 15 result lines, each `[hooks/pr-watch.sh]`, 15 caught, 0 survived, exit 0; `--list` lines with that target: 15 | met |
| SC-005 | tier self-test "a failed fixture's blocks are reported not run, never caught or survived" ok | met |
| SC-007 | the 34 tier-library mutants (`--list` target `tests/smoke-tiers.sh`), all caught in the final `--all` | met |
| SC-006 | the PR's checks: `smoke`, `smoke-mutants`, `smoke-macos`, `smoke-macos-mutants` | on the PR |
| SC-008 | final `--all`: 968 caught, 0 survived, 0 not applied, 0 not run, exit 0; self-test "--all … same mutant counters as --mutants" ok; macOS jobs on the PR | Linux met; macOS on the PR |

The 38 new behaviour `ok` lines (SC-002): 32 cite `suite-tiers/FR-*` — 22 tier self-test cases
(`tests/smoke-tiers-selftest.sh:215-236`), 8 FR-016/FR-017 docs checks, the wiring check (FR-018) and the CI-shape
check (FR-015); 6 are behaviour controls that replaced a removed mutant aggregate line (D12):
`tests/smoke-automerge-repos.sh:404`, `tests/smoke-autonomy-mutants.sh:90`, `tests/smoke-autonomy-security.sh:431`
and `:477`, `tests/smoke-code-review-security.sh:330`, `tests/smoke.sh:4604`. None of the six texts exists at 00d20a9.

**After the code review's five reproduced blockers (fixed on this branch):** one more behaviour line (the tier self-test
case `c_redsec`: a section with no assertion of its own is not run after an earlier red fixture of its file) and five
more mutants (four tier-library: the mutation-only gate, an empty `--for` path, a coloured diff, the judge's quote/colon
rule; one docs: the header's registration forms). `--all`: behaviour 653 ok (= 787 − 173 + 39), 0 fail; mutants 973
caught (= 926 + 38 tier-library + 9 docs), 0 survived, 0 not applied, 0 not run, 0 skipped, registered 973 of 973
listed; `1626 passed, 0 failed`, exit 0.

**After the second review round (2026-12-22):** on b8b4764, the two tiers run side by side: behaviour 658 ok, 0 fail;
`--mutants` 981 caught, 0 survived, 0 not applied, 0 not run, registered 981 of 981 listed (926 + 46 tier-library + 9
docs). The commit after it adds one behaviour line (the Lanes v3 section's own `ok`, `tests/smoke.sh`) and three
mutants (each git-failure guard of `--changed` on its own): 659 = 787 − 173 + 45 behaviour lines, 984 listed. The six
new behaviour lines are the self-test cases `c_splitfx`, `c_lateok`, `c_nofxfile`, `c_scope`, `c_gitfail` and that `ok`.

## Merge of `dev` (T021, HEF-40, HEF-75, HEF-82, HEF-84)

Every mutant `dev` gained after this branch's base is a registered block: 984 + 201 = 1185. The code review of the
merge added seven library mutants (the two blocking gaps it found in the guards, and the verdict rule), so `--list` is
**1192** = 926 inventory + 201 from `dev` + 56 tier-library + 9 docs.

| file | dev's mutants | counted in dev's source as |
|---|---|---|
| tests/smoke-destructive-security-mut.sh | 62 | its own total ("62 of 62") |
| tests/smoke-autonomy-plancap-security.sh | 47 | 1 grant preview + 5 record/stage + 34 admission rules + 7 texts |
| tests/smoke-next-priority.sh | 36 | its ok lines: 8 + 11 + 4 + 5 + 1 + 7 |
| tests/smoke-prwatch-security.sh | 17 | M1..M13, with M3 ×2, M6b, M7a/b, M10a/b |
| tests/smoke-next-priority-security.sh | 16 | its ok lines: 6 + 4 + 6 |
| tests/smoke-plan-review.sh | 10 | 7 `pr_mut` + 3 `pr_mdmut` calls |
| tests/smoke-autonomy-plancap-launch-security.sh | 8 | 8 `pcl_mut` calls |
| tests/smoke-github-board.sh | 5 | its ok line: 5 |

- Four mutants of this branch that `dev` retargeted keep `dev`'s program: the forgery check (×2), the plan-review arm
  (HEF-180) and the gate on `answer`; so does the HTML-comment strip of `pr-watch.sh`.
- One mutant moved within its section: "a failed trust read answered trusted" (`tests/smoke-github-board.sh`) now runs
  before `np_gb_reg`, which rewrites issue 50. After it, `np_gb_steer` is red on the real hook too, so the mutant was
  caught whatever it did.
- Result on the merged tree (Linux, the two tiers run side by side): behaviour 695 ok, 0 fail; `--mutants` 1191
  caught, 0 survived, 0 not applied, 0 not run, 1 skipped (the POSIX-mode `DG_PRE` reset, equivalent on this bash),
  registered 1192 of 1192 listed. `--all` as one pass was not repeated after the merge.
- Platform-dependent mutants that `dev` printed as "not run" or "skip" lines are now `mut_skip`: M6b, M12, M13 and the
  POSIX-mode `DG_PRE` reset.

## Verify rework round 2 (2026-12-23)

The later `dev` merges and rework 1 brought `--list` to 1204 on 4f6ffbb (the 1192 above is stale). The review's three
reproduced blockers add three tier-library mutants and three behaviour lines (self-test cases `c_opensub`, `c_latered`,
`c_dirtarget`; a second pass of the review adds `c_flushhead` and three more mutants: a path spelled another way than
git's, an open block found in a subshell, and the `head_` flush): a block's result is held until its section closes and reads "not run" when its fixture went red after
it ran (F2); a block opened in a subshell that never reaches `mut_end` is a FAIL (F3); a folder target is a FAIL, and
"FR-017 an item case missing" now targets `evals/review-replay-hef-31/case.yaml` (F1). `--changed origin/dev` (which
selects every block on this branch): behaviour 700 ok, 0 fail; mutants 1209 caught, 0 survived, 0 not applied, 0 not
run, 1 skipped, registered 1210 of 1210 listed; `1910 passed, 0 failed`, exit 0.

## Merge of `dev` (T022: HEF-86, the 11.1.0 release; 2026-12-23)

`dev` gained 47 mutants, each now a registered block with its own target, so `--list` is 1210 + 47 = **1257**: 43 in
`tests/smoke-lane-questions.sh`, 2 in `tests/smoke-autonomy-review.sh`, 1 in `tests/smoke-forward-fixes.sh`, 1 in
`tests/smoke-rework-ruling.sh`. Its behaviour checks add four `ok` lines (one per part): 704 = 700 + 4. `lq_hmut` reads
its label from the open block, so a registration states it once.

Result on the merged tree (Linux, the two tiers run side by side): behaviour 704 ok, 0 fail; `--mutants` 1256 caught, 0
survived, 0 not applied, 0 not run, 1 skipped (the POSIX-mode `DG_PRE` reset), registered 1257 of 1257 listed. The
mutation tier counted 703 behaviour `ok`: SC-018's driver timing printed its non-gating WARN (356 s, five reviewers
sharing the machine; 94 s in the behaviour run). `lizard` on the four merged parts reports only
`lq_board` (CCN 12), unchanged from `dev`; the commit hook's delta gate passed on the merge.
