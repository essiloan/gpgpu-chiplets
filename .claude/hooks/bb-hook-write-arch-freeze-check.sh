#!/usr/bin/env bash
# bb-hook-write-arch-freeze-check.sh — PreToolUse on Write|Edit.
# Non-blocking warning if MAS/RTL is edited after the MAS has been frozen (ready-for-rtl exists).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/rtl/*|*designs/*/mas/*) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

HANDOFF="designs/$DESIGN/.handoff/ready-for-rtl.md"
if [ -f "$HANDOFF" ]; then
  cat >&2 <<EOF
⚠️ ARCH_FREEZE_WARNING: $target
    MAS frozen (handoff: $HANDOFF).
    Direct edits may invalidate downstream artifacts (RTL/verif/synth/pd).
    Recovery: bb-create-issue --label arch-needs-fix --artifact $target
EOF
fi
exit 0
