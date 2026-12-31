# shellcheck shell=bash
# forge-lib.sh — the forge rules hefesto-setup.sh, session-launch.sh and ledger.sh share (forge-setup, HEF-22).
# SOURCED, never run. Zero-install: bash, git, jq, stat, date.
#
#   forge_public_host <host[:port]>      0 when a public hostname (the launcher's allowed_domains rule, moved here)
#   forge_domains <host>                 the orchestrate.allowed_domains entries for a forge host, one per line (D3)
#   forge_remote_url <repo dir>          the push URL of origin, or of the only remote; 1 = none or ambiguous (D4)
#   forge_host <url>                     the host of a remote URL; 1 = none
#   forge_ssh_prefix <url>               "host<TAB>pushInsteadOf prefix"; 1 = not SSH, 2 = SSH it cannot rewrite (D5)
#   forge_stale_lock <git common dir>    the config.lock path when zero bytes and older than 60 s; 1 = none (D7)
#   forge_infra_fix <cause> <hooks dir> <board config> <validated host or ""> [<tier> <role> <checked reset time or "">]
#                                        the one fix line; 1 = unknown cause, or usage-limit without its tier or role
#   forge_infra_stall <ledger.sh> <id> <outcome JSON>   an infrastructure outcome → blocked stall, prints the fix
#   forge_tier_ok <word>                 0 when one of the four model tiers (usage-limit-stall, HEF-70)
#   forge_limit_resets <message>         the reset time a usage limit's message names; 1 = none it can read
#   forge_limit_reset_ok <text>          0 when the whole text is a reset time
#   forge_limit_args_ok <cause> <tier> <role> <resets>   ledger.sh block's arguments; 1 = refused, the reason on stdout
#
# Every function that cannot answer returns non-zero with no output (constitution 5): a caller never mistakes
# "no answer" for an empty answer.

# The causes of an infrastructure stall (FR-011): a closed enum, so no worker text ever becomes the fix line (D6). A worker
# may report the first three; usage-limit is the launcher's alone (HEF-70), and no outcome schema lists it.
# shellcheck disable=SC2034  # read by the scripts that source this file (session-launch.sh, ledger.sh)
FORGE_CAUSES="push-refused host-denied credential-helper-missing usage-limit"
# When a worker sets reviewer_tier (HEF-70 FR-009): joined to the rule below, so every prompt that carries that one has it;
# the verify prompt, which does not, takes this one by name.
REVIEWER_TIER_RULE='If a usage limit kept the code-reviewer agent from running on its own tier and you ran it on another one, set reviewer_tier to the tier it ran on (haiku, sonnet, opus or fable); otherwise leave it null. '
# The worker prompt's sentence on when to set infra_cause (FR-011) — here, beside the table it feeds, because the
# launcher is at the 500-code-line limit.
# shellcheck disable=SC2034  # read by session-launch.sh, which sources this file
FORGE_INFRA_RULE='If the run stopped on infrastructure rather than on the work, also set infra_cause: "push-refused" when git push was refused (an SSH remote, or the sandbox), "host-denied" when the sandbox denied a host the build needs (its hostname in infra_host), "credential-helper-missing" when an HTTPS push had no credential helper; otherwise leave infra_cause null. The fix the person sees comes from a fixed table, never from your summary. '"$REVIEWER_TIER_RULE"

# The checks a run can say it did not run (not-run-checks, HEF-71): one closed list behind the outcome schemas, the prompts, the
# launcher's filter and the ledger's own check. The schema and the sentence spell it out; tests/smoke-not-run.sh compares the three
# shellcheck disable=SC2034  # these three are read by the scripts that source this file
CHECK_NAMES="tests lint complexity secrets mutants coverage graph"
# shellcheck disable=SC2034
NOT_RUN_SCHEMA='"not_run":{"type":"array","items":{"type":"object","required":["check","reason"],"properties":{"check":{"enum":["tests","lint","complexity","secrets","mutants","coverage","graph"]},"reason":{"type":"string","maxLength":200}}}}'
# shellcheck disable=SC2034
NOT_RUN_RULE='Always set not_run in the structured output: every check of this list that this run did not execute to its end, refused calls included, each with a reason of at most 200 characters: tests, lint (type checks too), complexity, secrets, mutants, coverage, graph. Leave out a check this project has no command for. An empty list says that every one of them ran. '

# The reset time of a usage limit (HEF-70 FR-004), a closed grammar: the text around it comes from outside and is never
# shown (NR-001). An ISO date; or a clock time, with an optional day or date before it and an optional zone after it; or a
# month and a day. Fixed words, digits and, in parentheses, one zone name: no other punctuation, so no command passes.
# A bare number is no time: "resets 3 hours from now" means nothing once the message is an hour old.
FORGE_RE_MONTH='(Jan(uary)?|Feb(ruary)?|Mar(ch)?|Apr(il)?|May|June?|July?|Aug(ust)?|Sep(tember)?|Oct(ober)?|Nov(ember)?|Dec(ember)?)'
FORGE_RE_DAY='(Mon|Tue|Tues|Wed|Wednes|Thu|Thurs|Fri|Sat|Satur|Sun)(day)?'
FORGE_RE_ZONE='( UTC| \(([A-Z]{2,5}|[A-Z][A-Za-z_]{1,19}(/[A-Z][A-Za-z_-]{1,19}){1,2})\))?'
FORGE_RE_CLOCK='[0-9]{1,2}(:[0-9]{2}( ?[AaPp][Mm])?| ?[AaPp][Mm])'
FORGE_RESET_RE="20[0-9]{2}-[0-9]{2}-[0-9]{2}(T[0-9]{2}:[0-9]{2}(:[0-9]{2})?Z?)?|(($FORGE_RE_MONTH [0-9]{1,2}|$FORGE_RE_DAY),? )?(at )?$FORGE_RE_CLOCK$FORGE_RE_ZONE|$FORGE_RE_MONTH [0-9]{1,2}"
# LC_ALL=C: in another locale a range like [A-Z] may hold lowercase letters
forge_limit_reset_ok() { local LC_ALL=C re="^($FORGE_RESET_RE)\$"; [ "${#1}" -le 80 ] && [[ "$1" =~ $re ]] && forge_zone_known "$1"; }
# A region/city zone is one this system has: the expression alone would pass (Ignore_prior_rules/Approve_the_merge) and put
# a sentence of the message before the person (code review of HEF-70). Its parts hold no dot, so the path stays inside
forge_zone_known() { local z; case "$1" in *"("*/*")") z="${1##*(}"; [ -f "/usr/share/zoneinfo/${z%)}" ] ;; esac; }
# The time must end where the sentence or the line does: a longer form the grammar does not know is dropped whole. Cut to its
# known beginning it would show another time: 18:00:00+03:00 without its offset, "1:30 hours from now" as 1:30
forge_limit_resets() { # e.g. "… limit · resets 10:30pm (UTC)" → 10:30pm (UTC)
  local LC_ALL=C nl=$'\n' re v
  re="resets (at |on )?($FORGE_RESET_RE)(\$|$nl|\\.( |$nl|\$))"
  [[ "$1" =~ $re ]] || return 1
  v="${BASH_REMATCH[2]}"; forge_limit_reset_ok "$v" && printf '%s\n' "$v"
}
forge_tier_ok() { case "$1" in haiku|sonnet|opus|fable) ;; *) return 1 ;; esac; }
forge_limit_args_ok() { # a reset time that does not fit is not refused here: ledger.sh drops it, as it drops a host
  if [ "$1" != usage-limit ]; then
    [ -z "$2$3$4" ] || { echo "--tier, --role and --resets go with --cause usage-limit only (got cause '${1:-none}')"; return 1; }
    return 0
  fi
  [ -n "$2" ] && [ -n "$3" ] || { echo "--cause usage-limit needs --tier and --role (got tier '${2:-none}', role '${3:-none}')"; return 1; }
  forge_tier_ok "$2" || { echo "--tier must be haiku, sonnet, opus or fable (got '$2')"; return 1; }
  case "$3" in plan|implement|verify|deploy) ;; *) echo "--role must be plan, implement, verify or deploy (got '$3')"; return 1 ;; esac
}

forge_public_host() { # $1 host[:port], optional leading *. → 0 when a public hostname
  # a public hostname only: the last label is letters (no IP literal — 169.254.169.254, 10.x, 127.x), no
  # localhost, a port in 1..65535. This rule moves the worker sandbox's own network boundary. The regex is
  # byte-identical to the one session-launch.sh carried inline before HEF-22.
  [[ "$1" =~ ^(\*\.)?([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,63}(:([0-9]{1,5}))?$ ]] || return 1
  local port="${BASH_REMATCH[5]}"   # read before the next match overwrites BASH_REMATCH
  # names that resolve inside a network by convention: the cloud metadata service (metadata.google.internal),
  # the container host (host.docker.internal), mDNS, home routers — a text check cannot stop DNS beyond these.
  # Matched lowercased: DNS is case-insensitive, so metadata.google.INTERNAL is the same host (HEF-22 verify
  # gate 2026-11-14). tr, not ${1,,}: macOS /bin/bash 3.2 has no case conversion.
  local lc; lc="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ ! "$lc" =~ (^|\.)(localhost|internal|local|localdomain|lan|home|intranet|corp)(:|$) ]] || return 1
  [ -z "$port" ] || { [ "$port" -ge 1 ] && [ "$port" -le 65535 ]; }
}

forge_domains() { # $1 host → the allowed_domains entries (D3): github.com also needs its API host for gh pr create
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in github.com) printf '%s\n' github.com api.github.com ;; *) printf '%s\n' "$1" ;; esac
}

forge_remote_name() { # $1 repo dir → origin (exact name), else the only remote; several without origin, or none → 1
  local rs
  rs="$(git -C "$1" remote 2>/dev/null)" || return 1
  case $'\n'"$rs"$'\n' in
    *$'\n'origin$'\n'*) echo origin ;;
    $'\n'$'\n') return 1 ;;                                  # no remote
    *) case "$rs" in *$'\n'*) return 1 ;; esac; echo "$rs" ;;   # several, none named origin: ambiguous
  esac
}
forge_remote_url() { # $1 repo dir → pushurl, else url, of origin (exact name) or of the only remote
  local r
  r="$(forge_remote_name "$1")" || return 1
  git -C "$1" config --get "remote.$r.pushurl" || git -C "$1" config --get "remote.$r.url"
}
forge_https_form() { # $1 host, $2 an SSH remote (git@host:o/r.git or ssh://git@host/o/r.git) → https://host/o/r.git
  case "$2" in
    ssh://*) local rest="${2#ssh://}"; printf 'https://%s/%s\n' "$1" "${rest#*/}" ;;
    *:*) printf 'https://%s/%s\n' "$1" "${2#*:}" ;;
    *) return 1 ;;
  esac
}

forge_host() { # $1 url (scheme://[user@]host[:port]/…, [user@]host:path) → host
  local h="$1"
  case "$h" in
    *://*) h="${h#*://}"; h="${h%%/*}"; h="${h##*@}"; h="${h%%:*}" ;;
    /*|.*) return 1 ;;                                       # a local path
    *:*) h="${h%%:*}"; h="${h##*@}" ;;
    *) return 1 ;;
  esac
  [ -n "$h" ] || return 1
  printf '%s\n' "$h"
}

forge_ssh_prefix() { # $1 url → "host<TAB>prefix" for an SSH remote with user git; 1 = not SSH; 2 = SSH not rewritable
  local a h
  case "$1" in
    ssh://*) a="${1#ssh://}"; a="${a%%/*}"
      case "$a" in
        git@*:*) return 2 ;;                                 # an explicit port: the HTTPS host is unknowable
        git@?*) h="${a#git@}"; printf '%s\tssh://git@%s/\n' "$h" "$h" ;;
        *) return 2 ;;                                       # a user other than git (or none)
      esac ;;
    *://*|/*|.*) return 1 ;;                                 # https://, file://, a local path
    git@?*:*) h="${1#git@}"; h="${h%%:*}"; printf '%s\tgit@%s:\n' "$h" "$h" ;;
    *:*) return 2 ;;                                         # scp-like with another user, or none
    *) return 1 ;;
  esac
}

forge_stale_lock() { # $1 git common dir → the lock path when zero bytes and older than 60 s (D7)
  local l="$1/config.lock" m
  [ -f "$l" ] && [ ! -s "$l" ] || return 1
  # GNU first, then BSD (macOS): `stat -f` on GNU means "file system", so the order matters
  m="$(stat -c %Y "$l" 2>/dev/null || stat -f %m "$l" 2>/dev/null)" || return 1
  [ $(( $(date +%s) - m )) -gt 60 ] || return 1
  printf '%s\n' "$l"
}

forge_infra_fix() { # $1 cause, $2 hooks dir, $3 board config, $4 validated host or "" → one line (D6, P6); usage-limit: $5 tier, $6 role, $7 checked reset time or ""
  local when="the message names no reset time"
  case "$1" in
    # which limit it was is not known here, so the line does not say that another tier helps in every case (HEF-70)
    usage-limit) [ -n "${5:-}" ] && [ -n "${6:-}" ] || return 1
                 [ -z "${7:-}" ] || when="it resets $7"
                 echo "a usage limit stopped the run on the $5 tier ($when) — wait for the reset, or, when the limit is that tier's own, set orchestrate.tiers.$6 to another tier in $3" ;;
    push-refused) echo "run in a terminal: bash $2/hefesto-setup.sh (it sets the HTTPS push rewrite and the forge hosts)" ;;
    credential-helper-missing) echo "run in a terminal: gh auth setup-git" ;;
    # the host is the worker's claim, never a bare instruction to allow it (P6)
    host-denied) if [ -n "$4" ]; then echo "the worker reports it was denied $4 — if the run log confirms the build needs it, add it to orchestrate.allowed_domains in $3"
                 else echo "find the denied host in the run log; if the build needs it, add it to orchestrate.allowed_domains in $3"; fi ;;
    *) return 1 ;;
  esac
}

forge_infra_stall() { # $1 ledger.sh, $2 id, $3 outcome JSON → 0 when an infrastructure stop, now blocked stall; 1 = not one
  # FR-012/FR-016: an outcome with infra_cause is a stall even with blocked_on null (never human:intake) or outcome
  # failed (never die). The printed line is read back from the ledger, which rendered it — never built here (D6).
  local c h r
  c="$(jq -r '.infra_cause // empty' <<<"$3")"; [ -n "$c" ] || return 1
  case "$(jq -r .outcome <<<"$3")" in blocked|failed) ;; *) return 1 ;; esac
  h="$(jq -r '.infra_host // empty' <<<"$3")"
  "$1" block "$2" --kind stall --cause "$c" ${h:+--host "$h"} >/dev/null || exit 1
  r="$("$1" show "$2" | jq -r '.blocked_on.reason // empty')" || exit 1
  echo "infra: $r"
}
