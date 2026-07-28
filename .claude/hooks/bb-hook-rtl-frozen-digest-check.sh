#!/usr/bin/env bash
# bb-hook-rtl-frozen-digest-check.sh — PreToolUse on Write|Edit.
# Fires on the integration→release boundary writes (candidate files, integration report,
# assembled rtl_artifact.json, ready-for-verification handoff). Before that write lands, it
# re-hashes the on-disk RTL tree against the recorded source_manifest.json and BLOCKS if any
# frozen file's digest drifted (rtl_source_manifest.py verify → non-zero on drift). This catches
# a Bash-side edit of a frozen black box that slipped past the Write/Edit scope hook.
# No manifest yet (early design) → no-op (bba-guru-rtl refactor plan §13.1).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Only act on RTL design paths at the integration/candidate/release boundary.
case "$target" in
  *designs/*/rtl/*) ;;
  *) exit 0 ;;
esac
case "$target" in
  *designs/*/rtl/candidates/*) ;;
  *rtl_integration_report*.json) ;;
  *designs/*/rtl_artifact.json) ;;
  *designs/*/.handoff/ready-for-verification.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only enforce when a source manifest exists. No manifest → no-op.
MANIFEST="designs/$DESIGN/rtl/source_manifest.json"
[ -f "$MANIFEST" ] || exit 0

# verify re-hashes the tree vs the prior manifest; --base is the design dir, prior defaults to
# <base>/rtl/source_manifest.json. Non-zero exit == frozen-digest drift (or tool_error).
if ! "$(cad_python)" .claude/scripts/rtl_source_manifest.py verify \
      --base "designs/$DESIGN" >/tmp/rtl_digest_$$.json 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — frozen RTL digest drift detected
    design: $DESIGN
    write:  $target

$(sed -n '1,40p' /tmp/rtl_digest_$$.json)

    The on-disk RTL tree no longer matches source_manifest.json — a frozen/tracked source
    changed underneath the integration→release boundary. Restore the drifted files (or rebuild
    the manifest deliberately) before promoting (bba-guru-rtl refactor plan §13.1).
EOF
  rm -f /tmp/rtl_digest_$$.json
  exit 2
fi
rm -f /tmp/rtl_digest_$$.json
exit 0
