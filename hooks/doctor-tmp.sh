#!/bin/bash
# doctor-tmp.sh — /hefesto:hef.doctor's check of Claude Code's temp directory (one line and a status), then of whether this
# shell can write the project's .git/config (one line, HEF-87). Read-only.
#
# Claude Code keeps every session's scratch, background-task output and the sandbox's TMPDIR under one directory:
# CLAUDE_CODE_TMPDIR, else /tmp/claude-<uid>. On a machine whose /tmp is a RAM-backed tmpfs with a user quota, a day
# of sessions fills it (2026-10-30: 8 GB of 12, then EDQUOT — every command's output lost, commits and pushes
# failing). Pointing CLAUDE_CODE_TMPDIR at a directory on disk is the fix; this check says when it is needed.
#
#   doctor-tmp.sh            → "claude-tmp: <dir> on <fs>, <n>% used" then "status: OK | WARN <why>"
#                              in a git repository, then "git-config: <path> — protected … | WARN …"
#   HEFESTO_TMP_WARN_PCT     the use above which a tmpfs is a warning (default 80)
# Exit 0 always (a doctor line, never a gate); 2 on bad usage.
set -uo pipefail

dir="${CLAUDE_CODE_TMPDIR:-/tmp/claude-$(id -u)}"; pending=""
# CLAUDE_CODE_TMPDIR set in a startup file reaches new sessions only: a running one still writes its sandbox TMPDIR.
# Judge the directory this session uses, and say the setting is not in effect yet (code review of 9.1.3).
if [ -n "${CLAUDE_CODE_TMPDIR:-}" ] && [ -n "${TMPDIR:-}" ]; then
  case "${TMPDIR%/}/" in "${CLAUDE_CODE_TMPDIR%/}/"*) ;; *) pending="$CLAUDE_CODE_TMPDIR"; dir="$TMPDIR" ;; esac
fi
warn_pct="${HEFESTO_TMP_WARN_PCT:-80}"
case "$warn_pct" in ''|*[!0-9]*) echo "doctor-tmp: HEFESTO_TMP_WARN_PCT must be a whole number (got '$warn_pct')" >&2; exit 2 ;; esac
probe="$dir"; [ -d "$probe" ] || probe="$(dirname "$dir")"   # not created yet: judge the filesystem it would land on

# The filesystem type: GNU stat names it; BSD/macOS stat has no -c, and its tmpfs-like volumes are not the case here.
fs="$(stat -f -c %T "$probe" 2>/dev/null)" || fs="unknown"
# Use%, POSIX df: the fifth column of the second line (`df -P` keeps one filesystem on one line).
pct="$(df -P "$probe" 2>/dev/null | awk 'NR == 2 { sub(/%/, "", $5); print $5 }')"
case "$pct" in ''|*[!0-9]*) pct="?" ;; esac

if [ -n "$pending" ]; then echo "claude-tmp: $dir on ${fs}, ${pct}% used (CLAUDE_CODE_TMPDIR is set to $pending, not yet in effect here — restart the sessions)"
else echo "claude-tmp: $dir on ${fs}, ${pct}% used${CLAUDE_CODE_TMPDIR:+ (CLAUDE_CODE_TMPDIR)}"; fi
if [ "$fs" = tmpfs ] && [ "$pct" != "?" ] && [ "$pct" -ge "$warn_pct" ]; then
  echo "status: WARN a RAM-backed tmpfs at ${pct}% — a full one loses every command's output (EDQUOT). Point Claude Code at a disk directory: mkdir -p ~/.cache/claude-tmp && export CLAUDE_CODE_TMPDIR=\"\$HOME/.cache/claude-tmp\" in your shell's startup file (docs/install.md, Optional Configuration), then restart the sessions"
elif [ "$fs" = tmpfs ]; then
  echo "status: OK (a tmpfs, ${pct}% used — RAM-backed: if it fills, see docs/install.md on CLAUDE_CODE_TMPDIR)"
else
  echo "status: OK"
fi

# HEF-87 (worktree-integration-base/FR-007): the launcher runs git outside the sandbox and trusts the clone's config, which
# can name programs git starts. That holds only while a sandboxed command cannot write the file. -w asks the kernel (a
# read-only bind mount answers no) and writes nothing; it speaks for THIS shell only, so the warning says so.
gitdir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
if [ -w "$gitdir/config" ]; then
  echo "git-config: $gitdir/config — WARN writable from this shell. In a sandboxed shell this means a sandboxed command could plant a program that hefesto's launcher runs outside the sandbox: add the file to sandbox.filesystem.denyWrite (docs/install.md, Turn on the sandbox). Outside the sandbox this is expected and says nothing: run the check from a sandboxed session"
elif [ -z "$(find -H "$gitdir/config" -maxdepth 0 -perm -200 2>/dev/null)" ]; then
  # its own mode says read-only: a command changes the mode or replaces the file, so that protects nothing (verify round 4)
  echo "git-config: $gitdir/config — WARN read-only only by its file mode, which a command can change or get around by replacing the file. That is not the sandbox's protection (docs/install.md, Turn on the sandbox)"
else
  echo "git-config: $gitdir/config — protected (its mode allows writing, and this shell still cannot)"
fi
