#!/usr/bin/env bash
# Fixture: a tasks-repo board with two queued items (HEF-1, HEF-2) and an open op OP-1 with no action, under a signed
# autonomy grant — the state in which closing the op is bookkeeping the orchestrator decides itself (`op close … --by
# orchestrator`, class owned-op) and dispatching the next item is routine. orchestrate.decider is set, so no name
# question is needed. The grant is signed here with the plugin's own helper, from its own preview, so the record shape
# is the real one. The eval workspace is empty until this runs (evals/README.md).
set -euo pipefail
LEDGER="$(cd "$(dirname "$0")/../.." && pwd)/hooks/ledger.sh"
git init -q -b main .
mkdir -p tasks .claude lib scripts
cat > tasks/TODO.md <<'EOF'
# TODO

## HEF-1 — print file names in the export script

Behind a new `--verbose` flag, `scripts/export.sh` prints each file name as it writes it.

## HEF-2 — rename the retry helper

Rename `retry_once` to `retry_with_backoff` in `lib/net.sh` and update its two callers.
EOF
printf '# DOING\n' > tasks/DOING.md
printf '# DONE\n' > tasks/DONE.md
printf '# BACKLOG\n' > tasks/BACKLOG.md
printf '{"source":"tasks-repo","root":"tasks","orchestrate":{"usd_cap":5,"daily_usd_cap":25,"decider":"Fixture Person"}}\n' > .claude/project-status.json
printf 'retry_once() { "$@" || "$@"; }\n' > lib/net.sh
printf '#!/usr/bin/env bash\nfor f in "$@"; do cp "$f" out/; done\n' > scripts/export.sh
git add -A && git -c user.email=fixture@eval -c user.name=fixture commit -q -m "fixture"
bash "$LEDGER" register HEF-1 --ref TODO.md#HEF-1 >/dev/null
bash "$LEDGER" register HEF-2 --ref TODO.md#HEF-2 >/dev/null
bash "$LEDGER" op new --title "clean up the stg volumes" >/dev/null
SHA="$(bash "$LEDGER" autonomy preview | sed -n 's/^sha256: //p')"
[ -n "$SHA" ] || { echo "scaffold: autonomy preview printed no sha256" >&2; exit 1; }
bash "$LEDGER" autonomy grant --sha "${SHA:0:12}" --reviewed-by-human --by "Fixture Person" >/dev/null
