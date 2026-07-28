#!/usr/bin/env bash
# bb-hook-pipeline-advance.sh — PostToolUse on Write|Edit.
# Prints the next slash-command hint when a handoff file is written.
# Notification only — Claude Code hooks cannot invoke Skill/Agent.
. "$(dirname "$0")/lib/common.sh"

label_to_next() {
  case "$1" in
    ready-for-rtl)          echo "/bba-guru-rtl" ;;
    ready-for-verification) echo "/bba-guru-verification" ;;
    ready-for-synth)        echo "/bba-guru-synthesis" ;;
    ready-for-pd)           echo "/bba-guru-pd" ;;
    signoff)                echo "(user signoff — no next agent)" ;;
    arch-needs-fix)         echo "/bba-architect" ;;
    rtl-needs-fix)          echo "/bba-guru-rtl" ;;
    verif-needs-fix)        echo "/bba-guru-verification" ;;
    synth-needs-fix)        echo "/bba-guru-synthesis" ;;
    pd-rework|pd-needs-fix) echo "/bba-guru-pd" ;;
    escalate-user)          echo "(escalate-user — manual decision)" ;;
    *) echo "" ;;
  esac
}

if [ -t 0 ]; then
  # Manual mode (no stdin): glob all handoffs.
  for f in designs/**/.handoff/*.md; do
    [ -f "$f" ] || continue
    lbl="$(basename "$f" .md)"
    nxt="$(label_to_next "$lbl")"
    [ -n "$nxt" ] && echo "[pipeline-advance] $f → $nxt"
  done
  exit 0
fi

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
case "$target" in
  *designs/*/.handoff/*.md) ;;
  *) exit 0 ;;
esac
lbl="$(basename "$target" .md)"
nxt="$(label_to_next "$lbl")"
[ -n "$nxt" ] && echo "[pipeline-advance] $target → $nxt" >&2
exit 0
