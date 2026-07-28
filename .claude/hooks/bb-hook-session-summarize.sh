#!/usr/bin/env bash
# bb-hook-session-summarize.sh — SessionEnd.
# Writes a session summary (designs touched, open handoffs, escalations, stale markers, next steps).
. "$(dirname "$0")/lib/common.sh"

SUMDIR="${BB_SESSION_SUMMARY_DIR:-.claude/run_artifacts/session_summaries}"
ARCHIVE_DIR="${BB_SESSION_ARCHIVE_DIR:-.claude/run_artifacts/session_summaries/archived}"
mkdir -p "$SUMDIR" "$ARCHIVE_DIR"
OUT="$SUMDIR/session_$(stamp_now).md"

{
  echo "# cadence_harness session $(iso_now)"
  echo
  echo "## Designs touched"
  for d in designs/*/; do
    [ -d "$d" ] || continue
    name="$(basename "$d")"
    last="$SUMDIR/.last_run"
    if [ -f "$last" ]; then
      newer="$(find "$d" -type f -newer "$last" 2>/dev/null | head -1)"
      [ -n "$newer" ] && echo "- $name (changed since last run)"
    else
      echo "- $name"
    fi
  done
  touch "$SUMDIR/.last_run"

  echo
  echo "## Handoffs (open)"
  find designs -type f -path '*/.handoff/*.md' 2>/dev/null \
    | grep -E 'ready-for-(rtl|verification|synth|pd)|signoff' || echo "(none)"

  echo
  echo "## Fix issues (escalations)"
  find designs -type f -path '*/.handoff/*-needs-fix.md' -o -path '*/.handoff/escalate-user.md' 2>/dev/null || echo "(none)"

  echo
  echo "## Stale downstream markers"
  find designs -type f -name '*.stale' 2>/dev/null || echo "(none)"

  echo
  echo "## Next steps"
  find designs -type f -path '*/.handoff/*.md' 2>/dev/null | while read -r f; do
    echo "- [pipeline-advance] $f -> (see bb-hook-pipeline-advance output)"
  done
} > "$OUT"

# Retention: keep last 30 active summaries; archive older summaries under run_artifacts.
# SC2012: need mtime-ordered listing (ls -t) for newest-first retention; filenames are
# harness-controlled session_*.md (no spaces/newlines), so ls is safe and find can't
# sort by mtime portably.
# shellcheck disable=SC2012
ls -1t "$SUMDIR"/session_*.md 2>/dev/null | tail -n +31 | while read -r old; do
  mv "$old" "$ARCHIVE_DIR"/
done

echo "session summary written: $OUT"
exit 0
