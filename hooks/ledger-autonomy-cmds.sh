#!/bin/bash
# ledger-autonomy-cmds.sh — the approve classifier of who decides (HEF-61, spec autonomy-policy D4, D6). SOURCED by
# ledger.sh behind `[ -f ] || die`, right after ledger-autonomy.sh; never run on its own. Uses ledger-autonomy.sh's AU_READS, au_line and au_has,
# and ledger.sh's action_file and store_get. Entry point: au_classify_approve (au_classify's approve arm).
#
# --- approve: the action's scope against the GRANT (D4, D6, FR-005, FR-006, FR-015; plan Approach 2–3, Sketch 2) --------
# The fixed tables at the top of ledger-autonomy.sh are applied here as `case` rows (bash 3.2 has no associative
# arrays): au_read_row is AU_READS and au_test_ok is AU_TESTS, row for row — widening one means widening the other,
# which changes the grant's sha. The policy (hosts, patterns, read_paths, branch models, excluded) is read from the grant, never from config.
AU_WORD_RE='^[A-Za-z0-9_./:=@%+,-]+$'   # D6's positive charset: no quote, backslash, ?, *, ~, $, brace or metacharacter
AU_URL_RE='^https?://([A-Za-z0-9.-]+)(:[0-9]+)?(/[^ @]*)?$'   # curl -I's one URL: no userinfo (user@), so @ ends the host
# a kinds_add pattern → a regex anchored at both ends over the whole command (Amendment A5.4) — and over the remote
# command behind `ssh <host>` (au_kind_views: `ssh app1 cat …` escaped an added `cat …`, verify of rework 3 F3); its *
# is glob_re's class (hooks/lane-guard.sh:248). Broad on purpose: an added kind ASKS, so matching more only asks more.
# A granted reversible|channels command is EXACT (Amendment A5.1): no * at all, and a delegated command matches it only
# when the two are equal word for word. The one-word * of Amendment A4 still let `/usr/bin/sudo *` run `sudo reboot`
# and `nice *` carry `ssh evil.example …` (verify of rework 3 F1 F2): a * stood for a program. A pattern with a * grants
# nothing (au_validate refuses it at preview too).
# shellcheck disable=SC2016  # a jq program
AU_GLOB_JQ='def glob_rx: "^" + (split("*") | map(gsub("(?<c>[.^$+?(){}\\[\\]|\\\\])"; "\\\(.c)")) | join("[^;|&<>$`\n]*")) + "$";
  def exact_ok: (contains("*") | not) and (split(" ") | length) > 0;'
# Programs that run another program (Amendment A5.2): a delegated command never starts with one, nor does the remote
# command behind `ssh <host>` — kind 4, whatever the grant lists
AU_WRAPPERS=' sudo doas su runuser nice ionice chrt taskset env timeout xargs nohup stdbuf chroot setsid unshare nsenter
  flock time watch exec command builtin eval busybox systemd-run strace ltrace gdb script parallel firejail bwrap cgexec '
au_format_literal() { # $1 a word → 0 when it is one of AU_READS' docker inspect --format values, as a whole word
  jq -e --arg w "$1" 'any(.[] | select(.cmd == "docker inspect") | .format[]; . == $w)' <<<"$AU_READS" >/dev/null 2>&1
}
au_words_plain() { # $1 a command → 0 when it is words joined by single spaces, each in AU_WORD_RE (D6, checked first) —
  # the one exception: a fixed --format literal, as the word right after --format in a docker inspect command
  local w prev=""; local -a ws
  case "$1" in ""|" "*|*" "|*"  "*) return 1 ;; esac
  # a tab, a newline, any byte outside printable ASCII. A command of the characters written out here has none: no process
  case "$1" in *[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789\ ._/:=@%+,-]*)
    [ -z "$(printf '%s' "$1" | LC_ALL=C tr -d ' -~')" ] || return 1 ;; esac
  IFS=' ' read -r -a ws <<<"$1"
  for w in "${ws[@]}"; do
    if [[ "$w" =~ $AU_WORD_RE ]]; then :
    elif [ "$prev" = --format ] && [[ " $1 " == *" docker inspect "* ]] && au_format_literal "$w"; then :
    else return 1; fi
    prev="$w"
  done
}
# --- the grant's lists, read once (HEF-94) -----------------------------------------------------------------------------------
# A command used to start a jq for each question about the grant and a tr for each letter case: over twenty programs. The lists
# are now read by one jq per grant into AU_L… variables, one value per line, and compared by the shell. Two rules keep the
# answers: the lists are used only while the policy is the very text they came from (AU_LK, AU_GK), and all of them are set
# here, so none is ever the environment's.
AU_LK=""; AU_LHOSTS=""; AU_LDIG=""; AU_LEXCL=""; AU_LPATHS=""; AU_LREV=""; AU_LCHAN=""; AU_LNAMES=""; AU_LPROT=""; AU_LKA=""; AU_GK=""; AU_GPOL=""; AU_LOW=""
au_low() { # $1 a text → AU_LOW, in lower case. The characters are written out: a range would follow the locale. No process for these
  case "$1" in *[!abcdefghijklmnopqrstuvwxyz0123456789\ ._/:=@%+,-]*) AU_LOW=$(au_lower "$1") ;; *) AU_LOW="$1" ;; esac
}
# whole: values compared whole, so one that holds a line end or a NUL equals no command and is left out; each ends in a line
# end, so an empty value differs from no value (au_listed). each_line: values that were read line by line, so each line of one
# counts. exact: a jq `any` ended at the first value that is no text. The hosts are read both ways: dig always read their lines
# shellcheck disable=SC2016  # a jq program
AU_LISTS_JQ="$AU_GLOB_JQ"'
  def whole: (map(strings | select(explode | all(. != 0 and . != 10)) | . + "\n") | add // "") + "\u0000";
  def each_line: map(strings | explode | map(select(. != 0)) | implode) | join("\n") + "\u0000";
  def exact: .[0:(map(type == "string") | index(false))] | map(select(exact_ok)) | whole;
  (.hosts | whole), (.hosts | each_line), (.excluded | whole), (.read_paths | each_line), (.reversible | exact), (.channels | exact),
  (.names | each_line), (.protected | each_line), (.kinds_add | tojson + "\u0000"), "end\u0000"'
au_lists() { # $1 the scope policy → its AU_L… lists; 1 when they cannot be read, and then nothing is delegated
  local end=""; [ -n "$1" ] || return 1; [ "$AU_LK" != "$1" ] || return 0
  AU_LK=""
  { IFS= read -r -d '' AU_LHOSTS && IFS= read -r -d '' AU_LDIG && IFS= read -r -d '' AU_LEXCL && IFS= read -r -d '' AU_LPATHS && IFS= read -r -d '' AU_LREV \
    && IFS= read -r -d '' AU_LCHAN && IFS= read -r -d '' AU_LNAMES && IFS= read -r -d '' AU_LPROT && IFS= read -r -d '' AU_LKA \
    && IFS= read -r -d '' end; } < <(jq -j "$AU_LISTS_JQ" <<<"$1" 2>/dev/null)
  [ "$end" = end ] || return 1   # the last mark: a jq that failed on the way printed only some of the lists
  au_low "$AU_LNAMES"; AU_LNAMES="$AU_LOW"; au_low "$AU_LPROT"; AU_LPROT="$AU_LOW"; AU_LK="$1"
}
au_grant_policy() { # $1 the grant → AU_GPOL, its au_scope_policy, kept while the grant is the same text; 1 when it cannot be read
  [ -n "$1" ] || return 1; [ "$AU_GK" != "$1" ] || return 0
  AU_GK=""; AU_GPOL=$(au_scope_policy "$1") && [ -n "$AU_GPOL" ] || return 1
  AU_GK="$1"
}
au_listed() { # $1 a value of one line, $2 a list of `whole` → 0 when it is one of its values. No line end is added after the list:
  # `/usr/bin/` has an empty last part, which an empty list does not hold and a list with an empty value does
  case $'\n'"$2" in *$'\n'"$1"$'\n'*) true ;; *) false ;; esac
}
au_in() { # $1 value, $2 hosts|excluded, $3 the scope policy → 0 when the grant lists it
  au_lists "$3" || return 1
  case "$2" in hosts) au_listed "$1" "$AU_LHOSTS" ;; excluded) au_listed "$1" "$AU_LEXCL" ;; *) return 1 ;; esac
}
au_glob_any() { # $1 a command, $2 reversible|channels, $3 the scope policy → 0 when a granted command equals it word for word (A5.1)
  local g l; au_lists "$3" || return 1
  case "$2" in reversible) l="$AU_LREV" ;; channels) l="$AU_LCHAN" ;; *) return 1 ;; esac
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    [ "$g" = "$1" ] && return 0
  done <<<"$l"
  return 1
}
# Option specs, one word per option: NAME (a flag), NAME:T (its value is the next word), NAME=:T (joined, NAME=value).
# T is v (a value not starting - @ +), p (a local path), N (digits), F (a --format literal) or a|b|c (exactly one of those).
au_spec_type() { local t="${1#* "$2":}"; [ "$t" != "$1" ] || return 1; AU_VT="${t%% *}"; }   # $1 " spec ", $2 option → AU_VT
au_local_path() { # $1 a path value → 0 when it is a local path: a test-list file option reached hosts the grant never
  # pinned (code review F5: kubectl -f https://…, ansible -i host,). No option, URL (://), user@host, host:path or inline
  # host list, and no host-like first component (github.com/o/r: a kustomize remote needs no scheme) — ./ and ../ pass
  local first="${1%%/*}"
  [ -n "$1" ] || return 1
  case "$1" in -*|*@*|*,*|*:*) return 1 ;; esac
  [ "$first" = "$1" ] || case "$first" in .|..) ;; *.*) return 1 ;; esac
}
au_value_ok() { # $1 a value type, $2 the value
  case "$1" in
    v) [ -n "$2" ] && case "$2" in -*|@*|+*) false ;; *) true ;; esac ;;
    p) au_local_path "$2" ;;
    N) [[ "$2" =~ ^[0-9]+$ ]] ;;
    F) au_format_literal "$2" ;;
    *) [ -n "$2" ] && case "|$1|" in *"|$2|"*) true ;; *) false ;; esac ;;
  esac
}
au_walk() { # $1 an option spec, then words → AU_POS: the arguments (words not starting - @ +); 1 on any option outside the spec
  local spec=" $1 " w; shift; AU_POS=()
  while [ $# -gt 0 ]; do
    w="$1"; shift
    case "$w" in -*|@*|+*) ;; *) AU_POS+=("$w"); continue ;; esac
    case "$w" in *:*) return 1 ;; esac   # a raw spec entry (-u:v, -count=:N) is never a flag (code review)
    case "$spec" in *" $w "*) continue ;; esac   # a listed flag
    if [ "${w#-*=}" != "$w" ]; then au_spec_type "$spec" "${w%%=*}=" && au_value_ok "$AU_VT" "${w#*=}" || return 1; continue; fi
    au_spec_type "$spec" "$w" && [ $# -gt 0 ] && au_value_ok "$AU_VT" "$1" || return 1
    shift
  done
}
au_read_row() { # $1 a program [and verb] → AU_SPEC (its options) and AU_ARGM (what its arguments may be) — AU_READS as rows
  case "$1" in
    journalctl) AU_SPEC='-u:v -n:N --since:v --until:v -p:v -o:short|short-iso|json --no-pager'; AU_ARGM=none ;;
    "systemctl status") AU_SPEC='--no-pager -n:N -l'; AU_ARGM=names ;;
    "docker ps"|"docker logs") AU_SPEC='-a --tail:N --since:v'; AU_ARGM=names ;;
    "docker inspect") AU_SPEC='--format:F'; AU_ARGM=format ;;
    # Amendment A4: kubectl reads are get or describe with resource names and these options only
    "kubectl get"|"kubectl describe") AU_SPEC='-n:v --namespace:v --namespace=:v -o:wide|json|yaml|name --output:wide|json|yaml|name --output=:wide|json|yaml|name -l:v --selector:v --selector=:v'; AU_ARGM=nosecret ;;
    curl) AU_SPEC='-I -s -S --max-time:N'; AU_ARGM=url ;;
    dig) AU_SPEC='+short'; AU_ARGM=dig ;;
    cat) AU_SPEC=''; AU_ARGM='cat' ;;
    ps) AU_SPEC='-ef'; AU_ARGM=aux ;;
    df|free) AU_SPEC='-h -m'; AU_ARGM=none ;;
    "git status"|"git log") AU_SPEC='--short -n:N --oneline'; AU_ARGM=none ;;
    *) return 1 ;;
  esac
}
au_secret_resource() { # $1 a kubectl get argument → 0 when it names a secret resource, in any letter case, alone or in a comma list
  local r; local -a rs
  au_low "$1"; IFS=, read -r -a rs <<<"$AU_LOW"
  for r in ${rs[@]+"${rs[@]}"}; do
    case "$r" in secret|secrets|secret/*|secrets/*|secret.*|secrets.*) return 0 ;; esac
  done
  return 1
}
au_url_ok() { # $1 curl's URL, $2 the scope policy → 0 for http(s)://<granted host>[:<port>][/<path>]
  # granted hosts only (Amendment A5.3): localhost and 127.0.0.1 passed ungranted before, and a loopback, link-local or
  # metadata address (169.254.169.254) is reached only when the grant names it
  [[ "$1" =~ $AU_URL_RE ]] || return 1
  au_in "${BASH_REMATCH[1]}" hosts "$2"
}
au_dig_ok() { # $1 the scope policy, then dig's arguments → 0 for record types and one name: a granted host or a subdomain of one
  local p="$1" a n="" h; shift
  for a in "$@"; do case "$a" in A|AAAA|CNAME|MX|TXT|NS|SRV) ;; *) [ -z "$n" ] || return 1; n="$a" ;; esac; done
  [ -n "$n" ] && au_lists "$p" || return 1
  while IFS= read -r h; do [ -n "$h" ] || continue; [ "$n" = "$h" ] && return 0; case "$n" in *".$h") return 0 ;; esac; done <<<"$AU_LDIG"
  return 1
}
au_cat_path_ok() { # $1 a path, $2 the scope policy → 0 when absolute and plain, under a granted read_paths prefix, not a secret file
  local p="$1" pre f
  case "$p" in /*) ;; *) return 1 ;; esac
  case "$p/" in *//*|*/./*|*/../*) return 1 ;; esac   # an empty, . or .. component (check_path_plain's rule)
  au_low "${p##*/}"; f="$AU_LOW"
  case "$f" in .env*|*.key|*.pem|id_*|credentials*|secrets*) return 1 ;; esac
  au_lists "$2" || return 1
  while IFS= read -r pre; do
    [ -n "$pre" ] || continue
    { [ "$p" = "$pre" ] || [ "${p#"$pre"/}" != "$p" ]; } && return 0   # a whole-component prefix: /var/log/app, never /var/log/appx
  done <<<"$AU_LPATHS"
  return 1
}
au_read_args() { # $1 the scope policy, then the words after the verb (AU_ARGM, AU_POS set) → 0 when the arguments fit the row
  # (split in two so each stays under CCN 10 — the quality gate of rework 2: lizard counted 11 here)
  local a; shift
  case "$AU_ARGM" in
    none) [ "${#AU_POS[@]}" -eq 0 ] ;;
    names) return 0 ;;
    aux) for a in ${AU_POS[@]+"${AU_POS[@]}"}; do [ "$a" = aux ] || return 1; done ;;
    format) au_has --format "$@" ;;   # required: an unrestricted docker inspect prints the environment (secrets)
    nosecret) for a in ${AU_POS[@]+"${AU_POS[@]}"}; do au_secret_resource "$a" && return 1; done; return 0 ;;
    *) return 1 ;;
  esac
}
au_read_args_scoped() { # $1 the scope policy, then the words after the verb → 0 when a url|dig|cat row's arguments fit the grant
  local p="$1" a; shift
  case "$AU_ARGM" in
    url) au_has -I "$@" && [ "${#AU_POS[@]}" -eq 1 ] && au_url_ok "${AU_POS[0]}" "$p" ;;
    dig) au_dig_ok "$p" ${AU_POS[@]+"${AU_POS[@]}"} ;;
    cat) [ "${#AU_POS[@]}" -ge 1 ] || return 1; for a in "${AU_POS[@]}"; do au_cat_path_ok "$a" "$p" || return 1; done ;;
    *) return 1 ;;
  esac
}
au_read_ok() { # $1 the scope policy, then a command's words → 0 when they are a row of the fixed reads table (D6)
  local p="$1"; shift; [ $# -gt 0 ] || return 1
  if [ $# -ge 2 ] && au_read_row "$1 $2"; then shift 2; elif au_read_row "$1"; then shift; else return 1; fi
  au_walk "$AU_SPEC" "$@" || return 1
  case "$AU_ARGM" in url|dig|cat) au_read_args_scoped "$p" "$@" ;; *) au_read_args "$p" "$@" ;; esac
}
au_test_ok() { # a command's words → 0 when they are an entry of the fixed tests list under that entry's grammar (D4)
  local k2="${1:-} ${2:-}" k3="${1:-} ${2:-} ${3:-}"
  case "$k2" in "make test"|"make check"|"make e2e"|"make lint"|"npm test"|"pnpm test"|"yarn test") [ $# -eq 2 ]; return ;; esac
  case "$k3" in
    "npm run test"|"npm run e2e") [ $# -eq 3 ]; return ;;
    "kubectl apply --dry-run=client"|"kubectl apply --dry-run=server") shift 3; au_walk '-f:p -k:p -n:v' "$@" && [ "${#AU_POS[@]}" -eq 0 ]; return ;;
  esac
  case "$k2" in
    "kubectl diff") shift 2; au_walk '-f:p -k:p -n:v' "$@" && [ "${#AU_POS[@]}" -eq 0 ]; return ;;
    "go test") shift 2; au_walk '-v -race -short -count=:N -run:v' "$@"; return ;;
    "cargo test") shift 2; au_walk '--workspace --all-features --lib --bins -p:v' "$@"; return ;;
    "terraform plan") shift 2; au_walk '-input=false -no-color -var-file=:p -target=:v' "$@" && [ "${#AU_POS[@]}" -eq 0 ]; return ;;
    "ansible-playbook --check") shift 2; au_walk '--check --diff -i:p -l:v' "$@" && [ "${#AU_POS[@]}" -eq 1 ] && au_value_ok p "${AU_POS[0]}"; return ;;
  esac
  [ "${1:-}" = pytest ] || return 1; shift; au_walk '-q -v -x -k:v' "$@"
}
au_ssh_host_ok() { # $1 the word after ssh, $2 the scope policy → 0 for <host> or <user>@<host>, the host granted (ssh takes no option; the word after the host is au_cmd_class's check)
  local h="$1"
  case "$h" in ""|-*|@*|*@|*@*@*) return 1 ;; esac
  au_in "${h##*@}" hosts "$2"
}
au_prog_optlist() { # $1 a program's basename → AU_OPTS: its option allowlist (Amendment A4); 1 for a program with none
  # An allowlist, never a list of refused options: the deny-list before it (--server, --context, -H, -M …) missed
  # kubectl's --as and --token in the verify of rework 2. Nothing on these lists selects another endpoint or identity
  case "$1" in
    kubectl) AU_OPTS='-n --namespace -o --output -l --selector' ;;
    docker) AU_OPTS='-a --tail --since -t --time -d --detach' ;;
    systemctl) AU_OPTS='--no-pager --no-block --now -n -l' ;;
    journalctl) AU_OPTS='-u -n --since --until -p -o --no-pager' ;;
    curl) AU_OPTS='-I -s -S -f --fail --max-time -X -H -d --data' ;;
    dig) AU_OPTS='+short' ;;
    git) AU_OPTS='--no-edit' ;;
    *) return 1 ;;
  esac
}
au_prog_opts_ok() { # a command's words → 0 when every option after docker, kubectl, systemctl, journalctl, curl, dig or
  # git (by basename, anywhere, behind ssh too) is on that program's list; a joined value (--namespace=x) is read by its
  # name, a joined or clustered short one (-nx, -qH) is no listed option. Applied to a granted reversible or channel
  # command: the fixed reads and tests tables carry their own option grammar (au_walk)
  local w list="" prog=""
  for w in "$@"; do
    if au_prog_optlist "${w##*/}"; then list=" $AU_OPTS "; prog="${w##*/}"; continue; fi
    [ -n "$list" ] || continue
    # after dig, a word starting with @ is an option too: @<server> picks the resolver it asks (verify of rework 3 F8);
    # after git it is HEAD, which the push grammar guards
    case "$prog:$w" in dig:@*) return 1 ;; esac
    case "$w" in -*|+*) case "$list" in *" ${w%%=*} "*) ;; *) return 1 ;; esac ;; esac
  done
}
au_wrapped() { # a command's words → 0 when it, or the remote command behind an ssh host, starts with a program that
  # runs another program (AU_WRAPPERS, by basename: /usr/bin/sudo is sudo) — Amendment A5.2, verify of rework 3 F1 F2
  local -a w=("$@"); local i
  for ((i = 0; i < ${#w[@]}; i++)); do
    { [ "$i" -eq 0 ] || { [ "$i" -ge 2 ] && [ "${w[i-2]##*/}" = ssh ]; }; } || continue
    case "$AU_WRAPPERS" in *[[:space:]]"${w[i]##*/}"[[:space:]]*) return 0 ;; esac
  done
  return 1
}
au_curl_urls_ok() { # $1 the scope policy, then the words after curl → 0 when every argument is a granted host's URL
  local p="$1" a; shift
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$a" in
      -X|-H|-d|--data|--max-time) [ $# -eq 0 ] || shift ;;   # the value of a valued option on curl's list
      -*) ;;
      *) au_url_ok "$a" "$p" || return 1 ;;
    esac
  done
}
au_granted_hosts_ok() { # $1 the scope policy, then a granted command's words → 0 when every ssh, wherever it stands,
  # reaches a granted host with no option after it, and every curl only http(s) URLs of granted hosts (Amendment A5.3):
  # the host guard ran on the first word only, so `nice ssh evil.example …` and a granted curl to 169.254.169.254
  # reached ungranted hosts (verify of rework 3 F2 F4)
  local p="$1" i; shift; local -a w=("$@")
  for ((i = 0; i < ${#w[@]}; i++)); do
    case "${w[i]##*/}" in
      ssh) [ $((i + 2)) -lt ${#w[@]} ] && [ "${w[i+2]:0:1}" != - ] && au_ssh_host_ok "${w[i+1]}" "$p" || return 1 ;;
      curl) au_curl_urls_ok "$p" "${w[@]:i+1}" || return 1 ;;
    esac
  done
}
au_granted_class() { # $1 a command, $2 the scope policy → prints reversible|channel when an exact granted pattern
  # matches the whole command as written, never after stripping ssh; 1 when none does
  if au_glob_any "$1" reversible "$2"; then echo reversible; elif au_glob_any "$1" channels "$2"; then echo channel; else return 1; fi
}
au_cmd_class() { # $1 a command, $2 the scope policy → prints read|test|reversible|channel; 1 (nothing) when not delegable
  local cls; local -a w
  au_words_plain "$1" || return 1   # before any table and before a reversible/channels match (D6)
  read -r -a w <<<"$1"
  ! au_wrapped "${w[@]}" || return 1   # Amendment A5.2: never through sudo, nice, env, timeout … whatever is granted
  # ssh's host is checked before any pattern: a granted `ssh * systemctl restart *` let ssh reach any host (round 2 F4)
  # by its basename (round 4 F4, as git got in round 3 F15): a granted `/usr/bin/ssh * …` reached any host.
  # ssh takes no option (D6), after the host either: OpenSSH parses options again there, so a granted
  # `ssh * systemctl restart *` ran `ssh app1 -oProxyCommand=/tmp/x …` — a local program (verify review F1)
  if [ "${w[0]##*/}" = ssh ]; then [ "${#w[@]}" -ge 3 ] && [ "${w[2]:0:1}" != - ] && au_ssh_host_ok "${w[1]}" "$2" || return 1; fi
  if cls=$(au_granted_class "$1" "$2"); then   # Amendment A4: each option on its program's list; A5.3: granted hosts only
    au_prog_opts_ok "${w[@]}" && au_granted_hosts_ok "$2" "${w[@]}" || return 1
  elif [ "${w[0]}" = ssh ]; then   # ssh <granted host> <read>: only the reads table applies behind ssh
    [ "${#w[@]}" -ge 3 ] && au_ssh_host_ok "${w[1]}" "$2" && au_read_ok "$2" "${w[@]:2}" || return 1
    au_in "${w[2]}" excluded "$2" && return 1   # ssh itself is the one excluded program a delegated read may start
    echo read; return 0
  elif au_read_ok "$2" "${w[@]}"; then cls='read'
  elif au_test_ok "${w[@]}"; then cls='test'
  else return 1; fi
  # in sandbox.excludedCommands: it would run outside the lane's sandbox (D4) — named, or by a path to it
  { au_in "${w[0]}" excluded "$2" || au_in "${w[0]##*/}" excluded "$2"; } && return 1
  echo "$cls"
}
au_class_rank() { case "$1" in read) echo 1 ;; test) echo 2 ;; channel) echo 3 ;; reversible) echo 4 ;; *) echo 9 ;; esac; }
au_max_class() { # $1 the class so far (or empty), $2 the next command's → the more consequential: read < test < channel < reversible
  if [ -n "$1" ] && [ "$(au_class_rank "$1")" -ge "$(au_class_rank "$2")" ]; then echo "$1"; else echo "$2"; fi
}
au_shown() { printf '%s' "${1:0:120}" | LC_ALL=C tr -d '\000-\037\177'; }   # a command in a message: no ESC or BEL reaches the terminal (round 2 F14)
au_cmd_classes() { # $1 how many lines the commands have, $2 those lines, $3 the scope policy → one line; every command must classify (Sketch 2)
  local cmd c cls="" i
  [ "$1" -gt 0 ] || { au_line "kind 4: unclassified — the scope lists no command (prose steps alone are asked)"; return; }
  # one command per line: a newline inside a command fails cmd_ok at request, so one line is one command — never
  # NUL-joined in a bash variable, where bash drops the NULs and two commands become one (Sketch 2)
  for ((i = 0; i < $1; i++)); do
    IFS= read -r cmd || return 1
    c=$(au_cmd_class "$cmd" "$3") && [ -n "$c" ] \
      || { au_line "kind 4: dangerous — '$(au_shown "$cmd")' is not an exact, plain, delegable command (a read from the fixed table with its options, the fixed tests list under its grammar, or a granted reversible or channel command, word for word; no wrapper program such as sudo or nice; granted hosts only; nothing excluded from the sandbox)"; return; }
    [ "$c" = "$cls" ] || cls=$(au_max_class "$cls" "$c")
  done <<<"$2"
  au_line "delegable:$cls"
}
au_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
au_token_guarded() { # $1 a token, $2 the branch names (one per line), $3 the protected globs, all three in lower case → 0 when it names one (D4)
  local n g part i; local -a parts
  # HEAD names no branch: `git push origin HEAD`, `+HEAD` or `HEAD:<x>` (split on :) pushes the CURRENT branch, which
  # may be guarded — so HEAD counts as guarded, in any letter case: a delegated push of HEAD is asked (conservative).
  # git's @ is HEAD by another name (quality gate, HEF-61): `git push origin @` passed as delegable:reversible
  case "${1#+}" in head|@) return 0 ;; esac
  # a leading + is a force refspec (+main is main), and names compare in any letter case (Main, PROD): the caller lowers
  # all three — code review F2, F8
  IFS=/ read -r -a parts <<<"${1#+}"
  local IFS=/   # for "${parts[*]:i}" below; every read here sets its own
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    for part in ${parts[@]+"${parts[@]}"}; do [ "$part" = "$n" ] && return 0; done   # whole /-parts: origin/dev, refs/heads/dev
  done <<<"$2"
  # a protected glob against the token and each /-tail of it, built from the same parts: refs/heads/release/1.0 →
  # heads/release/1.0 → release/1.0 → 1.0 — the glob release/* matched the whole ref alone before (code review F2)
  for ((i = 0; i < ${#parts[@]}; i++)); do
    part="${parts[*]:i}"
    # shellcheck disable=SC2053  # a protected glob, matched as a glob on purpose
    while IFS= read -r g; do [ -n "$g" ] && [[ $part == $g ]] && return 0; done <<<"$3"
  done
  return 1
}
# A git push is an allow-grammar, never a deny-list (code review round 2, Amendment A1 group A). The deny-list before
# this (no refspec, --all/--mirror — the quality gate's `git push origin --force`) missed one spelling per round: an
# option whose value read as the refspec (--recurse-submodules <v>, an abbreviation like --exe <v>), the matching
# refspec `:` (every matching branch), a push option that merges on the forge (GitLab's
# -o merge_request.merge_when_pipeline_succeeds) — round 2 F1 F2 F10. The only delegable push is `git push origin
# <branch>`: exactly four words, <branch> a plain ref (the shared class below) naming no guarded branch
# (au_names_guarded_branch, HEAD and @ included). Every other push — an option, a : refspec, no refspec, two — is kind 3.
AU_PLAIN_REF_RE='^[A-Za-z0-9._/,@%][A-Za-z0-9._/+,=@%-]*$'   # a pinned copy of HEF_PLAIN_REF_RE (ledger-lifecycle.sh, HEF-60 D4)
au_push_repo_paths() { # → each board repo's path where the ledger is loaded (au_repos); else the current repository
  if declare -F is_external >/dev/null && [ -n "${BCTX:-}" ]; then au_repos | cut -f2; else git rev-parse --show-toplevel 2>/dev/null || pwd; fi
}
au_push_remapped() { # → 0 when a board repo's git config sends `git push origin <b>` somewhere other than <b> (round 2 F3):
  # push.default upstream (or its old name, tracking) maps the branch to its upstream and remote.origin.push maps it by
  # a refspec — `git push origin feature` moved dev. Four words cannot say "no remap", so where either is set the push
  # is asked: the grammar never depends on push.default; it refuses wherever push.default would change the target
  local p v
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    v=$(git -C "$p" config --get push.default 2>/dev/null) || v=""
    case "$(au_lower "$v")" in upstream|tracking) return 0 ;; esac
    [ -z "$(git -C "$p" config --get-all remote.origin.push 2>/dev/null)" ] || return 0
  done < <(au_push_repo_paths)
  return 1
}
au_push_symref() { # $1 the pushed branch → 0 when a board repo holds refs/heads/<b> as a symbolic ref (round 4 pre-review):
  # `git symbolic-ref refs/heads/feature refs/heads/main` gives a guarded branch a harmless name, so the push is asked
  local p
  while IFS= read -r p; do
    [ -n "$p" ] && git -C "$p" symbolic-ref -q "refs/heads/$1" >/dev/null 2>&1 && return 0
  done < <(au_push_repo_paths)
  return 1
}
au_push_outside_grammar() { # $1 a command → 0 when it is a git push (a push word anywhere after git) other than the one
  # delegable form, or that form where a repo's config remaps it; 1 for no push, and for `git push origin <plain ref>`
  local -a ws; local i; read -r -a ws <<<"$1"
  # round 3 F15 (Amendment A2): git by its program basename anywhere in the command — /usr/bin/git, or behind
  # `ssh <host>` — so `ssh app1 git push origin --all` and `/usr/bin/git push origin --mirror` are pushes too; only a
  # bare `git` first word can be the delegable form below
  for ((i = 0; i < ${#ws[@]}; i++)); do [ "${ws[i]##*/}" = git ] && au_has push "${ws[@]:i+1}" && break; done
  [ "$i" -lt "${#ws[@]}" ] || return 1
  [ "${#ws[@]}" -eq 4 ] && [ "${ws[0]}" = git ] && [ "${ws[1]}" = push ] && [ "${ws[2]}" = origin ] && [[ "${ws[3]}" =~ $AU_PLAIN_REF_RE ]] || return 0
  ! au_push_symref "${ws[3]}" || return 0
  au_push_remapped
}
au_names_guarded_branch() { # $1 a command, $2 the scope policy → 0 when a token names final, an environment, main/master or a protected glob
  local t; local -a ts
  au_lists "$2" || return 0   # unreadable: treated as guarded
  # tokens split on space, : and = — so deploy-dev is not dev, while HEAD:dev and --branch=dev are
  au_low "$1"; IFS=$' :=\t' read -r -a ts <<<"$AU_LOW"
  for t in ${ts[@]+"${ts[@]}"}; do
    [ -n "$t" ] && au_token_guarded "$t" "$AU_LNAMES" "$AU_LPROT" && return 0
  done
  return 1
}
au_scope_policy() { # $1 the grant → its policy for any scope: every board repo's branch names, protected globs and
  # excluded programs together, the strictest. Never the scope's own .repo: the orchestrator writes it, so naming the
  # weakest repo made another repo's environment push or excluded program delegable (code review F1, D4, NR-001)
  # shellcheck disable=SC2016  # a jq program
  jq -nc --argjson g "$1" '($g.branches // {}) as $B | ($g.excluded // {}) as $X | [$B[]] as $bm
    | {kinds_add: ($g.kinds_add // []), hosts: ($g.hosts // []), reversible: ($g.reversible // []), channels: ($g.channels // []),
       read_paths: ($g.read_paths // []),
       names: ([$bm[] | .final, (.environments // [])[]] + ["main", "master"] | map(strings | select(length > 0)) | unique),
       protected: ([$bm[] | (.protected // [])[]] | map(strings | select(length > 0)) | unique),
       excluded: ([$X[][]] | map(strings) | unique)}'
}
au_kind_views() { # $1 JSON array of commands → the same commands, then each remote command behind `ssh <host>`, as a
  # JSON array: an added kind is matched against every view, each anchored at both ends (A5.4, verify of rework 3 F3)
  local c i; local -a w
  while IFS= read -r c; do
    read -r -a w <<<"$c"
    for ((i = 0; i + 2 < ${#w[@]}; i++)); do [ "${w[i]##*/}" != ssh ] || (IFS=' '; printf '%s\n' "${w[*]:i+2}"); done
  done < <(jq -r '.[]' <<<"$1") | jq -Rsc --slurpfile c <(printf '%s' "$1") '[$c[0][], .] | map(split("\n")[] | select(length > 0))'
}
au_added_kind() { # $1 action JSON, after au_lists → its line and 3 when a command matches an added kind, 2 when none does or none
  # is added, 1 when it cannot tell: the caller then asks
  local cs ka="$AU_LKA" k vs
  [ "$ka" != '[]' ] || return 2
  cs=$(jq -c '[.scope.commands[]? | if type == "string" then . else .cmd end | strings]' <<<"$1") && [ -n "$cs" ] || return 1
  vs=$(au_kind_views "$cs") && [ -n "$vs" ] || return 1
  # shellcheck disable=SC2016  # a jq program
  k=$(jq -r --argjson ka "$ka" "$AU_GLOB_JQ"'first(.[] as $c | $ka[] | select(any(.match[]; . as $m | $c | test($m | glob_rx))) | .name) // empty' <<<"$vs") || return 1
  [ -n "$k" ] || return 2
  au_line "kind $k — a command matches the added kind '$k' (orchestrate.autonomy.kinds_add)"
}
au_promotion() { # $1 how many lines the commands have, $2 those lines, $3 the scope policy → a line and 3 when one is a push outside
  # the grammar or names a guarded branch by whole token, 2 when none does, 1 when the lines end early
  local c i
  for ((i = 0; i < $1; i++)); do
    IFS= read -r c || return 1
    au_push_outside_grammar "$c" && { au_line "kind 3: promotion — '$(au_shown "$c")' is a git push outside the one delegable form (git push origin <branch>: a plain ref, no option, no : refspec; where push.default upstream or remote.origin.push remaps it, asked too)"; return; }
    au_names_guarded_branch "$c" "$3" && { au_line "kind 3: promotion — '$(au_shown "$c")' names the final, an environment, main/master or a protected branch"; return; }
  done <<<"$2"
  return 2
}
# The scope in one read (HEF-94): its kind and its irreversible flag as JSON texts, how many lines its commands have, those
# lines, and a last mark. The count and the mark keep an empty command at the end, which `$(…)` alone would drop: the rest of
# the scope would then be delegated without it. A command that is a number fails the read (`.cmd`, never `.cmd?`), so it is asked
# shellcheck disable=SC2016  # a jq program
AU_SCOPE_JQ='def cut: explode | map(select(. != 0)) | implode | sub("\n+\\z"; "");
  [.scope.commands[]? | if type == "string" then . else .cmd end | strings] as $c
  | (.scope.kind // "" | tostring | cut | tojson), (.scope.irreversible // false | tostring | cut | tojson),
    ([$c[] | split("\n") | if . == [] then 1 else length end] | add // 0), $c[], "end"'
au_classify_action() { # $1 action JSON, $2 the grant → one line; rc 0 delegable, 3 a kind, 1 an internal error (Sketch 2)
  local f kind irr n cmds r
  # one object, whole: of two the first alone would be judged, and the other approved with it (verify round 3)
  f=$(jq -rs 'if length == 1 then .[0] else error("not one action") end | '"$AU_SCOPE_JQ" <<<"$1") || return 1
  { IFS= read -r kind; IFS= read -r irr; IFS= read -r n; } <<<"$f"; cmds="${f#*$'\n'*$'\n'*$'\n'}"
  au_grant_policy "$2" && au_lists "$AU_GPOL" || return 1
  # 1. added kinds first (FR-015): the person asked for these to be asked, whatever class they would otherwise have
  au_added_kind "$1"; r=$?; [ "$r" = 2 ] || return "$r"
  # 2. kind 3: a train or merge scope, or a command naming a guarded branch by whole token
  case "$kind" in
    '"train"'|'"merge"') kind="${kind//\"/}"; au_line "kind 3: promotion — a $kind scope (integration-branch merges go through merge_by: auto)"; return ;;
  esac
  au_promotion "$n" "$cmds" "$AU_GPOL"; r=$?; [ "$r" = 2 ] || return "$r"
  # 3. kind 4: irreversible; then 4. each command against the delegable classes, the charset first (au_cmd_class)
  [ "$irr" != '"true"' ] || { au_line "kind 4: dangerous — the scope is irreversible"; return; }
  au_cmd_classes "$n" "$cmds" "$AU_GPOL"
}
au_classify_approve() { # <action JSON> (approve_action, through decider_gate) | <aid> [approve's flags] (autonomy classify approve)
  local a="${1:-}" g
  if [ "${a:0:1}" != "{" ]; then   # the CLI: the action is loaded from the ledger, as approve loads it
    [[ "$a" =~ ^[A-Za-z][A-Za-z0-9_-]*-A[0-9]+$ ]] && [ -f "$(action_file "$a")" ] || { au_line "kind 4: unclassified — no action '${a:0:80}'"; return; }
    a=$(cat "$(action_file "$a")") || return 1
  fi
  g=$(store_get autonomy); [ -n "$g" ] || { au_line "kind 4: unclassified — no autonomy grant to classify against"; return; }
  au_classify_action "$a" "$g"
}
