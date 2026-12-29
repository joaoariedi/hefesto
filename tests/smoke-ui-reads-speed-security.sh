# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ names are part 27's
#
# fast-json-reads (HEF-94) security checks: who decides does not change (FR-005). The approve classifier reads a scope once and
# keeps the grant's lists in shell variables; each check here is a scope or a grant that such a change could delegate where the
# person was asked before. The two classifier files are sourced alone, so nothing but them can refuse.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads-speed.sh and before tests/smoke-ui-reads-security.sh, which removes
# the fixture folder both use.

if ! declare -F ur_killed ur_red head_ ok bad >/dev/null || [ ! -d "${ur_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-speed-security.sh: source it after tests/smoke-ui-reads.sh and before its security part (needs the ur_ fixture)"
  else echo "tests/smoke-ui-reads-speed-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

git init -q -b main "$ur_t/ug"   # where a push asks git about the repository: no push config of its own
ug_pol() { # $1 a jq filter → a grant: app1, one environment, a protected glob, and what the filter adds
  jq -nc '{kinds_add: [], hosts: ["app1"], reversible: ["make read-logs"], channels: [], read_paths: ["/var/log"], excluded: {},
    branches: {api: {final: "main", environments: ["dev"], protected: ["release/*"]}}} | '"${1:-.}"
}
ug_cmds() { jq -nc '{scope: {kind: null, irreversible: false, commands: $ARGS.positional}}' --args "$@"; }   # commands → an action with them
ug_ask() { # $1 a hooks folder, then pairs of an action and a grant → for each its line and "= <exit code>", all in one shell
  # shellcheck disable=SC1090,SC1091  # the real classifier files, or a changed copy
  (h="$1"; shift; cd "$ur_t/ug" || exit 1; . "$h/ledger-autonomy.sh"; . "$h/ledger-autonomy-cmds.sh"
    while [ $# -ge 2 ]; do au_classify_action "$1" "$2"; echo "= $?"; shift 2; done) 2>/dev/null
}
ug_is() { # $1 what, $2 how the answer starts, $3 its exit code, $4 an action, $5 a grant
  local o; o="$(ug_ask "${UR_HOOKS:-$REPO/hooks}" "$4" "$5")"
  case "$o" in "$2"*"= $3") ;; *) ur_red "$1: '$2…' and exit $3 (fast-json-reads/FR-005) — got '$(head -c 200 <<<"$o")'" ;; esac
}

# --- FR-005: the scope is read once -----------------------------------------------------------------------------------------------------
# fast-json-reads/FR-005
head_ "ui-reads speed security: a scope read once is judged whole, as before (fast-json-reads FR-005)"
x_fail=0
ug_scopes() {
  local g long c; g="$(ug_pol '.reversible += ["make deploy DEV"]')"
  ug_is "a plain read" delegable:read 0 "$(ug_cmds 'df -h')" "$g"
  ug_is "an empty command at the end is refused" "kind 4: dangerous — ''" 3 "$(ug_cmds 'df -h' '')" "$g"
  ug_is "an empty command in the middle is refused" "kind 4: dangerous — ''" 3 "$(ug_cmds 'df -h' '' 'free -m')" "$g"
  ug_is "a command with a line end is two commands" "kind 4: dangerous — 'uptime'" 3 "$(ug_cmds $'df -h\nuptime')" "$g"
  ug_is "a command that is only a line end" "kind 4: dangerous — ''" 3 "$(ug_cmds 'df -h' $'\n')" "$g"
  ug_is "a command that is a number cannot be judged" "" 1 '{"scope": {"commands": ["df -h", 5]}}' "$g"
  ug_is "a command object with no text is none" "kind 4: unclassified — the scope lists no command" 3 '{"scope": {"commands": [{"cmd": null}]}}' "$g"
  ug_is "no command at all" "kind 4: unclassified — the scope lists no command" 3 '{"scope": {"kind": null}}' "$g"
  ug_is "a branch name in upper case" "kind 3: promotion — 'make deploy DEV' names" 3 "$(ug_cmds 'make deploy DEV')" "$g"
  ug_is "a secret file name in upper case" "kind 4: dangerous" 3 "$(ug_cmds 'cat /var/log/ID_RSA')" "$g"
  ug_is "a kind that ends in a line end" "kind 3: promotion — a train scope" 3 "$(ug_cmds 'df -h' | jq -c '.scope.kind = "train\n"')" "$g"
  ug_is "a merge scope" "kind 3: promotion — a merge scope" 3 "$(ug_cmds 'df -h' | jq -c '.scope.kind = "merge"')" "$g"
  ug_is "irreversible with a line end" "kind 4: dangerous — the scope is irreversible" 3 "$(ug_cmds 'df -h' | jq -c '.scope.irreversible = "true\n"')" "$g"
  ug_is "an irreversible scope" "kind 4: dangerous — the scope is irreversible" 3 "$(ug_cmds 'df -h' | jq -c '.scope.irreversible = true')" "$g"
  long=(); for ((c = 0; c < 29; c++)); do long+=('df -h'); done
  ug_is "the last of thirty commands is named" "kind 4: dangerous — 'make other'" 3 "$(ug_cmds "${long[@]}" 'make other')" "$g"
  ug_is "a guarded branch in a later command" "kind 3: promotion — 'make deploy dev' names" 3 "$(ug_cmds 'df -h' 'make deploy dev')" "$(ug_pol '.reversible += ["make deploy dev"]')"
  ug_is "a push outside the grammar as the last command" "kind 3: promotion — 'git push origin :' is a git push" 3 "$(ug_cmds "${long[@]}" 'git push origin :')" "$(ug_pol '.reversible += ["git push origin :"]')"
  ug_is "the most consequential class of a scope" delegable:reversible 0 "$(ug_cmds 'df -h' 'make read-logs' 'make test')" "$g"
  ug_is "two actions in one text" "" 1 "$(ug_cmds 'df -h'; ug_cmds 'make deploy dev')" "$g"; ug_is "no action at all" "" 1 "" "$g"
  ug_is "an action that is no JSON" "" 1 '{"scope": ' "$g"; ug_is "a grant that is no JSON" "" 1 "$(ug_cmds 'df -h')" '{"hosts": '; ug_is "no grant" "" 1 "$(ug_cmds 'df -h')" ""
}
ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "only the first of two actions judged (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/if length == 1 then \.\[0\] else error("not one action") end/.[0]/' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "only the first command looked at for a promotion (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  au_promotion "\$n" /  au_promotion 1 /' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "an empty command not counted (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/ | if \. == \[\] then 1 else length end\]/ | length]/' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "a command that is a number passed over (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/else \.cmd end | strings\] as \$c$/else .cmd? end | strings] as $c/' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "upper case not lowered (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/AU_LOW=\$(au_lower "\$1")/AU_LOW="$1"/' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "a kind that ends in a line end not recognised (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/(\.scope\.kind \/\/ "" | tostring | cut | tojson)/(.scope.kind \/\/ "" | tostring | tojson)/' ug_scopes
mut_run hooks/ledger-autonomy-cmds.sh "an irreversible flag that ends in a line end not recognised (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/(\.scope\.irreversible \/\/ false | tostring | cut | tojson)/(.scope.irreversible \/\/ false | tostring | tojson)/' ug_scopes
[ "$x_fail" -eq 0 ] && ok "an empty command, one with a line end, one that is no text, an upper-case name and a kind or flag that ends in a line end are judged as before (fast-json-reads/FR-005)"

# --- FR-005: the grant's lists are kept for that grant only --------------------------------------------------------------------------------
# fast-json-reads/FR-005
head_ "ui-reads speed security: a kept list is this grant's, never another's nor the environment's (fast-json-reads FR-005)"
x_fail=0
ug_planted() { # the kept values planted in the environment of the shell that sources the files: a grant that never allowed `make evil`
  local g e p o; g="$(ug_pol .)"; e='make evil'
  p="$(. "$REPO/hooks/ledger-autonomy.sh"; . "$REPO/hooks/ledger-autonomy-cmds.sh"; au_scope_policy "$(ug_pol '.reversible = ["make evil"]')")"
  o="$(cd "$ur_t/ug" && env AU_GK="$g" AU_GPOL="$p" AU_LK="$p" AU_LREV="$e" AU_LHOSTS=app1 AU_LEXCL= AU_LPATHS=/ AU_LCHAN="$e" AU_LNAMES= AU_LPROT= AU_LKA='[]' AU_LOW= \
    bash -c '. "$1/ledger-autonomy.sh"; . "$1/ledger-autonomy-cmds.sh"; au_classify_action "$2" "$3"; echo "= $?"' _ "${UR_HOOKS:-$REPO/hooks}" "$(ug_cmds "$e")" "$g" 2>/dev/null)"
  case "$o" in "kind 4: dangerous"*"= 3") ;; *) ur_red "a list planted in the environment is not read (fast-json-reads/FR-005) — got '$(head -c 200 <<<"$o")'" ;; esac
}
ug_grants() {
  local a b c o; a="$(ug_pol '.reversible = ["make a"]')"; b="$(ug_pol '.reversible = ["make b"]')"; c="$(ug_cmds 'make a')"
  o="$(ug_ask "${UR_HOOKS:-$REPO/hooks}" "$c" "$a" "$c" "$b" "$c" "$a" | cut -d: -f1 | tr '\n' '|')"
  [ "$o" = 'delegable|= 0|kind 4|= 3|delegable|= 0|' ] || ur_red "two grants asked in one shell, each by its own lists (fast-json-reads/FR-005) — got '$o'"
  ug_planted
  # asked of the list itself: for the whole command `/usr/bin/`, bash 3.2 answers "ask" by the wrapper rule, as in 11.2.0
  o="$(. "${UR_HOOKS:-$REPO/hooks}/ledger-autonomy.sh"; . "${UR_HOOKS:-$REPO/hooks}/ledger-autonomy-cmds.sh"
    for c in '{}' '{"api": ["docker"]}' '{"api": ["docker", ""]}'; do au_in "" excluded "$(au_scope_policy "$(ug_pol ".excluded = $c")")"; printf '%s ' "$?"; done)"
  [ "$o" = '1 1 0 ' ] || ur_red "an empty last part is excluded only by a list that holds an empty value (fast-json-reads/FR-005) — got '$o'"
  ug_is "the same path when excluded holds an empty value" "kind 4: dangerous" 3 "$(ug_cmds '/usr/bin/')" "$(ug_pol '.reversible = ["/usr/bin/"] | .excluded = {api: ["docker", ""]}')"
  ug_is "a host that ends in a line end, which the preview takes: dig reads its line" delegable:read 0 "$(ug_cmds 'dig app1')" "$(ug_pol '.hosts = ["app1\n"]')"
  ug_is "and each line of one that holds more" delegable:read 0 "$(ug_cmds 'dig www.app9')" "$(ug_pol '.hosts = ["evil\napp9"]')"
  ug_is "ssh compares the host whole" "kind 4: dangerous" 3 "$(ug_cmds 'ssh app9 df -h')" "$(ug_pol '.hosts = ["evil\napp9"]')"
  ug_is "a protected name in capitals guards a command in small letters" "kind 3: promotion" 3 "$(ug_cmds 'make deploy release/1')" "$(ug_pol '.reversible = ["make deploy release/1"] | .branches.api.protected = ["Release/*"]')"
  ug_is "a protected name that holds a line end guards by each line" "kind 3: promotion" 3 "$(ug_cmds 'make deploy hot/1')" "$(ug_pol '.reversible = ["make deploy hot/1"] | .branches.api.protected = ["x\nhot/*"]')"
  ug_is "an environment that holds a line end guards by each line" "kind 3: promotion" 3 "$(ug_cmds 'make deploy qa')" "$(ug_pol '.reversible = ["make deploy qa"] | .branches.api.environments = ["x\nQA"]')"
  ug_is "an excluded program" "kind 4: dangerous" 3 "$(ug_cmds 'df -h')" "$(ug_pol '.excluded = {api: ["docker", "df"]}')"
  ug_is "a value that is no text grants nothing after it" "kind 4: dangerous" 3 "$(ug_cmds 'make a')" "$(ug_pol '.reversible = [5, "make a"]')"
  ug_is "nor takes back what stands before it" delegable:reversible 0 "$(ug_cmds 'make a')" "$(ug_pol '.reversible = ["make a", 5]')"
  ug_is "a granted pattern with a * grants nothing" "kind 4: dangerous" 3 "$(ug_cmds 'make a')" "$(ug_pol '.reversible = ["make *"]')"
  ug_is "an added kind comes first" "kind audit " 3 "$(ug_cmds 'df -h')" "$(ug_pol '.kinds_add = [{name: "audit", match: ["df *"]}]')"
  ug_is "an added kind that does not match changes nothing" delegable:read 0 "$(ug_cmds 'df -h')" "$(ug_pol '.kinds_add = [{name: "audit", match: ["cat *"]}]')"
  ug_is "an added kind that cannot be read asks" "" 1 "$(ug_cmds 'df -h')" "$(ug_pol '.kinds_add = [{name: "audit", match: 5}]')"
}
ug_each() { # $1 how each answer starts, $2 its exit code, $3 a grant's filter, then commands: each asked alone
  local want="$1" rc="$2" g c; g="$(ug_pol "$3")"; shift 3
  for c in "$@"; do ug_is "'$c'" "$want" "$rc" "$(ug_cmds "$c")" "$g"; done
}
ug_guards() { # each guard of the functions that now read the kept lists, one case per guard (verify round 2)
  local d='kind 4: dangerous' c t; t=(); for c in A AAAA CNAME MX TXT NS SRV; do t+=("dig $c app1"); done
  ug_each delegable:read 0 . "${t[@]}" 'kubectl get pods' 'cat /var/log/app.log' 'curl -I http://app1/x' 'ssh app1 df -h'
  ug_each "$d" 3 . 'dig evil.example app1' 'dig A' 'curl http://app1/x' 'curl -I http://evil/x' 'ssh app1 make other' 'df -h;id' $'df\t-h' 'cat /var/log/a;b' $'cat /var/log/\303\251'
  # a secret by each of its names, alone and in a list; a path that leaves its folder; a file that holds a secret
  ug_each "$d" 3 . 'kubectl get secret' 'kubectl get secrets' 'kubectl get secret/a' 'kubectl get secrets/a' 'kubectl get secret.v1' 'kubectl get secrets.v1' 'kubectl get pods,SECRETS'
  ug_each "$d" 3 . 'cat /var/log//a' 'cat /var/log/./a' 'cat /var/log/../a' 'cat /var/logs/a' 'cat /var/log/.env.local' 'cat /var/log/a.key' 'cat /var/log/a.pem' \
    'cat /var/log/id_a' 'cat /var/log/credentials.json' 'cat /var/log/secrets.yml'
  # an empty value of the grant matches nothing: not every host, not every path
  ug_each "$d" 3 '.hosts = [""] | .read_paths = [""]' 'dig evil.example.' 'dig A' 'cat /etc/passwd' 'curl -I ftp://evil/x' 'ssh app1 df -h'
  # granted word for word, and asked all the same: a wrapper, a host that is not granted, an option after ssh's host
  ug_each "$d" 3 '.reversible = ["sudo make a", "ssh evil make a", "ssh app1 -oProxyCommand=x make a", "curl http://evil/x", "make a"]' \
    'sudo make a' 'ssh evil make a' 'ssh app1 -oProxyCommand=x make a' 'curl http://evil/x'
  ug_each "kind 3: promotion" 3 '.reversible = ["git push origin HEAD", "git push origin @", "make a origin/main", "make a --to=master"]' \
    'git push origin HEAD' 'git push origin @' 'make a origin/main' 'make a --to=master'
  ug_each delegable:reversible 0 '.reversible = ["make /", "git push origin feature"] | .branches.api.protected = []' 'make /' 'git push origin feature'
  ug_each delegable:read 0 '{}' 'df -h'; ug_each delegable:read 0 '{branches: {api: {final: "main"}}}' 'df -h'
  ug_each delegable:read 0 '.hosts = ["app\u00001"]' 'dig app1' 'df -h'
  ug_is "a kind that holds a NUL" "kind 3: promotion — a train scope" 3 "$(ug_cmds 'df -h' | jq -c '.scope.kind = "tr\u0000ain"')" "$(ug_pol)"
  ug_is "a kind that is a number" delegable:read 0 "$(ug_cmds 'df -h' | jq -c '.scope.kind = 5')" "$(ug_pol)"
  ug_pushed
}
ug_pushed() { # a harmless name that git sends to a guarded branch: a symbolic ref, or a push setting of the repository
  local g="$ur_t/ug" f='.reversible = ["git push origin feature"]'
  git -C "$g" symbolic-ref refs/heads/feature refs/heads/main; ug_each "kind 3: promotion" 3 "$f" 'git push origin feature'
  git -C "$g" symbolic-ref -d refs/heads/feature; git -C "$g" config push.default upstream; ug_each "kind 3: promotion" 3 "$f" 'git push origin feature'
  git -C "$g" config --unset push.default; git -C "$g" config remote.origin.push refs/heads/feature:refs/heads/dev; ug_each "kind 3: promotion" 3 "$f" 'git push origin feature'
  git -C "$g" config --unset remote.origin.push; ug_each delegable:reversible 0 "$f" 'git push origin feature'
}
ug_refused() { # a grant that autonomy grant refuses, written by hand: one check alone failed on it before, now every scope asks (spec FR-005)
  ug_is "hosts that is no list" "" 1 "$(ug_cmds 'df -h')" "$(ug_pol '.hosts = "app1"')"
  # au_lists itself refuses lists that broke off: au_added_kind would stop on them too, and hide it
  # shellcheck disable=SC1090,SC1091  # the real classifier files, or a changed copy
  if (h="${UR_HOOKS:-$REPO/hooks}"; . "$h/ledger-autonomy.sh"; . "$h/ledger-autonomy-cmds.sh"; au_lists "$(au_scope_policy "$(ug_pol '.channels = 5')")") 2>/dev/null; then
    ur_red "lists that broke off are refused by au_lists itself (fast-json-reads/FR-005)"; fi
}
ug_broken() { # a grant that cannot be read, asked between two uses of a sound one in one shell: neither its values nor its failure stay
  local a b c o; a="$(ug_pol .)"
  b="$(ug_pol '.hosts = ["evil"] | .reversible = 5')"; c="$(ug_cmds 'ssh evil df -h')"   # its lists break off after the hosts
  o="$(ug_ask "${UR_HOOKS:-$REPO/hooks}" "$c" "$a" "$c" "$b" "$c" "$a" | cut -d: -f1 | tr '\n' '|')"
  [ "$o" = 'kind 4|= 3|= 1|kind 4|= 3|' ] || ur_red "the hosts of a grant that broke off are never another's (fast-json-reads/FR-005) — got '$o'"
  b="$(ug_pol '.branches = 5')"; c="$(ug_cmds 'df -h')"                                # its policy cannot be made at all
  o="$(ug_ask "${UR_HOOKS:-$REPO/hooks}" "$c" "$a" "$c" "$b" "$c" "$a" | cut -d: -f1 | tr '\n' '|')"
  [ "$o" = 'delegable|= 0|= 1|delegable|= 0|' ] || ur_red "a sound grant answers as before after one with no policy (fast-json-reads/FR-005) — got '$o'"
}
ug_grants; ug_guards; ug_refused; ug_broken
mut_run hooks/ledger-autonomy-cmds.sh "a policy kept for another grant (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/\[ "\$AU_GK" != "\$1" \] || return 0/[ -z "$AU_GK" ] || return 0/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "the lists kept for another policy (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/\[ "\$AU_LK" != "\$1" \] || return 0/[ -z "$AU_LK" ] || return 0/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "the kept values taken from the environment (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh '/^AU_LK=""; AU_LHOSTS="";/d' ug_planted
mut_run hooks/ledger-autonomy-cmds.sh "an empty value found in an empty list (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  case \$.\\n."\$2" in /  case $'"'\\\\n'"'"$2"$'"'\\\\n'"' in /' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "an empty excluded value dropped (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/def whole: (map(strings | select(explode/def whole: (map(strings | select(. != "") | select(explode/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "dig given the hosts compared whole (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/done <<<"\$AU_LDIG"/done <<<"$AU_LHOSTS"/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "an empty host taken for every name (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/\[ -n "\$h" \] || continue; //' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "an empty read path taken for every path (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^    \[ -n "\$pre" \] || continue$/    :/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a second name given to dig (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/ \*) \[ -z "\$n" \] || return 1; n=/ *) n=/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a secret resource in capitals (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  au_low "\$1"; IFS=, read/  AU_LOW="$1"; IFS=, read/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a path with .. in it (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  case "\$p\/" in \*\/\/\*|\*\/\.\/\*|\*\/\.\.\/\*)/  case "$p\/" in *\/\/*|*\/.\/*)/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a key file read (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  case "\$f" in \.env\*|\*\.key|/  case "$f" in .env*|/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a wrapper program granted (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  ! au_wrapped .* || return 1 .*/  :/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a granted command that names another host (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/ \&\& au_granted_hosts_ok "\$2" "\${w\[@\]}" || return 1$/ || return 1/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "HEAD taken for a plain branch (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  case "\${1#+}" in head|@) return 0/  case "${1#+}" in @) return 0/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "an empty protected name taken for a match (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/do \[ -n "\$g" \] \&\& \[\[ /do [[ /' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a symbolic branch pushed (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  ! au_push_symref .*/  :/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a grant with no hosts unreadable (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/hosts: (\$g\.hosts \/\/ \[\])/hosts: $g.hosts/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a NUL kept in a host (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  def each_line: map(strings | explode | map(select(\. != 0)) | implode)/  def each_line: map(strings)/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a NUL kept in the kind (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^\(AU_SCOPE_JQ=.def cut: explode | map(\)select(\. != 0))/\1.)/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a kind that is a number refused (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/(\.scope\.kind \/\/ "" | tostring | cut/(.scope.kind \/\/ "" | cut/' ug_guards
mut_run hooks/ledger-autonomy-cmds.sh "a protected name compared in its own letter case (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/ au_low "\$AU_LPROT"; AU_LPROT="\$AU_LOW";//' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "a protected name with a line end dropped (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/(\.protected | each_line)/(.protected | whole)/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "an environment with a line end dropped (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/(\.names | each_line)/(.names | whole)/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "a granted command after a value that is no text (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/def exact: \.\[0:(map(type == "string") | index(false))\] | map(select(exact_ok))/def exact: map(strings | select(exact_ok))/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "an added kind that cannot be read taken as none (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  au_added_kind "\$1"; r=\$?; .*/  au_added_kind "$1"; r=$?; [ "$r" != 3 ] || return 3/' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "the lists' key kept while other lists are read (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  AU_LK=""$/  :/' ug_broken
mut_run hooks/ledger-autonomy-cmds.sh "the policy's key kept while another policy is read (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  AU_GK=""; AU_GPOL=/  AU_GPOL=/' ug_broken
mut_run hooks/ledger-autonomy-cmds.sh "a host with a line end granted line by line (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/ | select(explode | all(\. != 0 and \. != 10))//' ug_grants
mut_run hooks/ledger-autonomy-cmds.sh "lists that broke off taken as whole (fast-json-reads/FR-005)" ur_killed ledger-autonomy-cmds.sh 's/^  \[ "\$end" = end \] || return 1 .*/  :/' ug_refused
[ "$x_fail" -eq 0 ] && ok "two grants in one shell keep their own lists, planted variables are not read, and odd values in a grant never delegate more than before (fast-json-reads/FR-005)"

# --- SC-004: the old and the new classifier on one table ---------------------------------------------------------------------------------
# fast-json-reads/FR-005
head_ "ui-reads speed security: with UR_OLD_HOOKS, the old and the new classifier agree on every command the suite knows (fast-json-reads FR-005, SC-004)"
x_fail=0
ug_known() { # → every command of the autonomy tests, granted and refused, and each row of the fixed tables, once each
  { sed -nE 's/^(kind [a-z0-9]+|delegable:[a-z]+)\|FR-[0-9]+\|(.+)$/\2/p' "$REPO"/tests/smoke-autonomy*.sh
    sed -nE "s/^.*au_[bu]ctl '([^']+)'.*$/\1/p; s/^ *au_u(nit|row) (\"[^\"]*\"|[^ ]+) '([^']+)'.*$/\3/p" "$REPO"/tests/smoke-autonomy*.sh
    sed -n '/^AU_K4=(/,/)$/p; /^AU_OK=(/,/)$/p' "$REPO/tests/smoke-autonomy-security2.sh" | grep -oE "'[^']+'" | tr -d "'"
    (. "$REPO/hooks/ledger-autonomy.sh"; jq -r '.[] | (.cmd, "\(.cmd) web", (.format // [] | .[] | "docker inspect --format \(.) web"))' <<<"$AU_READS"; jq -r '.[].entry[] | ., "\(.) -x"' <<<"$AU_TESTS")
    printf '%s\n' 'journalctl -u web -n 5 --since today --until now -p err -o json --no-pager' 'kubectl get pods,Secrets' 'kubectl describe pod web -n app -o yaml' 'dig AAAA api.app1' 'curl -I -s -S --max-time 5 https://app1:8443/x?y=1' \
      'cat /var/log/app/.ENV' 'cat /var/log/Secrets.txt' 'df -h -m' 'make  test' ' df -h' 'df -h ' $'df\t-h' 'make déploy' 'git push origin feature/x' '/usr/bin/git push origin feature/x' 'git push origin release/2' 'make deploy a:dev' '/usr/bin/'
  } | LC_ALL=C sort -u
}
ug_answers() { # $1 a hooks folder, $2 a file of commands, $3 a grant → "<command> ⇒ <line> <exit code>" for each
  # shellcheck disable=SC1090,SC1091  # the real classifier files, or an old copy
  (cd "$ur_t/ug" && . "$1/ledger-autonomy.sh" && . "$1/ledger-autonomy-cmds.sh" || exit 1
    while IFS= read -r c; do l="$(au_classify_action "$(ug_cmds "$c")" "$3")"; printf '%s ⇒ %s %s\n' "$c" "$l" "$?"; done < "$2") 2>/dev/null
}
ug_same() { # $1 what, $2 the old answers, $3 the new ones: two files → red on the first row that differs
  local d; d="$(diff "$2" "$3")" || ur_red "$1: the classifiers differ (fast-json-reads/FR-005) — $(head -c 600 <<<"$d")"
}
ug_table() { # each command under a small grant, and under one that grants every command by name, two added kinds and an exclusion
  local n g red i=0 d="$ur_t/ugt"; mkdir -p "$d"; ug_known > "$d/cmds"; n=$(($(wc -l < "$d/cmds")))
  [ "$n" -ge 200 ] || ur_red "the table must hold the commands of the autonomy tests and of the fixed tables — $n found"
  # the self-check: one row changed is reported
  ug_answers "$REPO/hooks" <(sed -n '1,3p' "$d/cmds") "$(ug_pol .)" > "$d/a"; sed '2s/$/ x/' "$d/a" > "$d/b"
  red="$(x_fail=0; bad() { :; }; ug_same self "$d/a" "$d/b"; echo "$x_fail")"; [ "$red" = 1 ] || ur_red "a row that differs must be reported"
  [ -n "${UR_OLD_HOOKS:-}" ] || { echo "  no old hooks given (UR_OLD_HOOKS): the table of $n commands was not compared"; return 0; }
  for g in "$(ug_pol .)" "$(jq -c --rawfile c "$d/cmds" '.reversible = ($c | split("\n") | map(select(contains("*") | not))) | .excluded = {api: ["docker"]} | .kinds_add = [{name: "audit", match: ["cat /var/log/app/x*", "free *"]}]' <<<"$(ug_pol .)")"; do
    i=$((i + 1)); ug_answers "$UR_OLD_HOOKS" "$d/cmds" "$g" > "$d/old$i" & ug_answers "$REPO/hooks" "$d/cmds" "$g" > "$d/new$i" & wait
    [ "$(($(wc -l < "$d/new$i")))" -ge "$n" ] || ur_red "every command of the table must be answered"
    ug_same "grant $i" "$d/old$i" "$d/new$i"
    echo "  SC-004: $n commands under grant $i, $(grep -c '⇒ delegable:' "$d/new$i") delegated by both"
  done
  UR_HOOKS="$UR_OLD_HOOKS" ug_scopes; UR_HOOKS="$UR_OLD_HOOKS" ug_grants   # the written-out answers above are the old classifier's too
}
ug_table
[ "$x_fail" -eq 0 ] && ok "the table of commands is whole and a changed row is reported; with UR_OLD_HOOKS both classifiers give one answer for each (fast-json-reads/FR-005)"
