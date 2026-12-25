# shellcheck shell=bash
# shellcheck disable=SC2154  # COL_*, ID_PATTERN, CONFIG are status-board.sh's, set before any call
# board-mark.sh — the board's ONE write path (--mark) and its write-nothing twin (--locate). Sourced by
# status-board.sh, functions only; they read its globals (ID_PATTERN, CONFIG, COL_*, col, die, owned_heading,
# check_owned, resolve_link, PUBLISH_MARKERS_DEFAULT, KINDS_DEFAULT) at call time. Moved out of status-board.sh,
# which is at its size limit (publish-commit FR-004, HEF-16).
#
# Both resolve the heading through item_column (owned_heading: the one the id owns, HEF-90), so the path ledger.sh
# publish guards (from --locate) and the path --mark rewrites come from one resolution and cannot diverge.

item_column() { # $1 id → "<column file name>\t<abs resolved path>\t<line>", or "done\t-"; dies when absent or owned twice
  local at c f n
  at="$(owned_heading "$1" --mark)" || exit 1; IFS=$'\t' read -r c f n <<<"$at"
  # DONE is checked before the resolution, as the old mark_item did: its message stays byte-identical.
  [ "$c" = 'done' ] && { printf 'done\t-\n'; return 0; }
  # Write through a symlink to its target and keep the file's mode: a symlinked column (a specs-in-repo
  # layout) must not be replaced by a private regular file (quality gate 2026-10-02).
  f=$(readlink -f "$f" 2>/dev/null || resolve_link "$f") || die "status-board --mark: cannot resolve $f"
  printf '%s\t%s\t%s\n' "$(col "$c")" "$f" "$n"
}

# --locate: where --mark would write, writing nothing (ledger.sh publish guards this path before marking).
locate_item() { # $1 id
  local loc; loc=$(item_column "$1") || exit 1
  cut -f1,2 <<<"$loc"
}

# The leading tokens --mark replaces, space-separated: the default markers, the configured ones, and $1.
publish_marker_set() { # $1 the marker publish last wrote ("-" or empty: none)
  local set
  set=$(jq -r --argjson d "$PUBLISH_MARKERS_DEFAULT" '$d + ((.orchestrate.publish_markers // {}) | if type == "object" then . else {} end) | [.[]] + [$d[]] | map(select(type == "string" and test("^[^\\s\\\\]+$"))) | unique | join(" ")' "$CONFIG" 2>/dev/null) \
    || set=$(jq -r '[.[]] | join(" ")' <<<"$PUBLISH_MARKERS_DEFAULT")
  # --was strips the marker publish last wrote — never a kind glyph, whatever a misconfigured map says
  if [ -n "${1:-}" ] && [ "$1" != - ]; then
    jq -e --arg w "$1" --argjson d "$KINDS_DEFAULT" 'def novs: gsub("[\ufe0e\ufe0f]"; ""); ($d + ((.kinds // {}) | if type == "object" then . else {} end)) | with_entries(.key |= novs) | has($w | novs)' "$CONFIG" >/dev/null 2>&1 \
      || set="$set $1"
  fi
  printf '%s' "$set"
}

# A publish marker that matches id_pattern, put on a heading before --mark refused one, is the heading's first id and so
# owns it: the item behind it is "no such item" (HEF-90). These rows let the refusal say where to repair.
marker_owned_places() { # $1 id → "<column key>\t<file>\t<line>" per heading $1 would own without its leading markers
  local c f at rest text ids set; set=" $(publish_marker_set "${WAS:-}") "
  for c in todo doing backlog 'done'; do
    f="$TROOT/$(col "$c")"
    while IFS=$'\t' read -r at _ text; do
      rest="$text"
      while [[ "$rest" == *' '* && "$set" == *" ${rest%% *} "* ]]; do rest="${rest#* }"; rest="${rest#"${rest%%[! ]*}"}"; done
      [ "$rest" != "$text" ] || continue
      ids="$(grep -aoE -- "$ID_PATTERN" <<<"$rest")"
      [ "${ids%%$'\n'*}" != "$1" ] || printf '%s\t%s\t%s\n' "$c" "$f" "$at"
    done < <(column_headings "$f")
  done
}

# Put a publish state marker first on an item's heading (ledger-surfaces FR-002). Leading tokens that are
# publish markers are replaced, never stacked; every other token (a kind marker such as 🐞) is kept; an item
# already in DONE is left alone. On success a second line `path: <abs>` names the file rewritten (FR-004).
mark_item() { # $1 id, $2 marker or "-", $3 the marker publish last wrote (stripped too: a superseded map's glyph)
  local set loc name f at tmp
  set=$(publish_marker_set "${3:-}")
  loc=$(item_column "$1") || exit 1
  # A DONE heading is a dated section the quarter count parses (^## YYYY-MM-DD); a marker in front would
  # break it — and the column already says the item is done.
  if [ "${loc%%	*}" = 'done' ]; then echo "$1 is in $COL_done — the column says it; not marked"; return 0; fi
  IFS=$'\t' read -r name f at <<<"$loc"
  # The marker goes before the id, so one that matches id_pattern would become the heading's first id and own the item.
  [ "$2" = - ] || ! grep -qE -- "$ID_PATTERN" <<<"$2" || die "status-board --mark $1: marker '$2' matches id_pattern — choose another marker"
  tmp=$(mktemp "$(dirname "$f")/.mark.XXXXXX") || die "status-board --mark: cannot write next to $f"
  chmod "$(stat -c %a "$f" 2>/dev/null || stat -f %Lp "$f" 2>/dev/null || echo 644)" "$tmp"   # GNU, then BSD stat
  # The marker and the set reach awk through ENVIRON, not -v: -v processes backslash escapes.
  if ! HB_MARK="$2" HB_SET="$set" awk -v at="$at" '
      BEGIN { m = ENVIRON["HB_MARK"]; n = split(ENVIRON["HB_SET"], S, " "); for (i = 1; i <= n; i++) mine[S[i]] = 1 }
      NR == at {
        match($0, /^#+ */); pre = substr($0, 1, RLENGTH); rest = substr($0, RLENGTH + 1)
        while ((sp = index(rest, " ")) > 0 && (substr(rest, 1, sp - 1) in mine)) { rest = substr(rest, sp + 1); sub(/^ +/, "", rest) }
        if (m != "-") rest = m " " rest
        print pre rest; next }
      { print }' "$f" > "$tmp"; then rm -f "$tmp"; die "status-board --mark $1: rewriting $f failed"; fi
  # On the bytes the awk read and wrote, before they replace the column; in a subshell, so the die leaves no temp file.
  ( check_owned "$1" --mark "$name" "$at" "$(sed -n "${at}p" "$tmp")" ) || { rm -f "$tmp"; exit 1; }
  mv "$tmp" "$f" || { rm -f "$tmp"; die "status-board --mark $1: cannot replace $f"; }
  echo "marked $1 $2 in $name"; echo "path: $f"; return 0
}
