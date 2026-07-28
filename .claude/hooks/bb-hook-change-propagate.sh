#!/usr/bin/env bash
# bb-hook-change-propagate.sh — PostToolUse on Write|Edit.
# Marks downstream artifacts stale when an upstream artifact is rewritten.
# Fail-soft (always exit 0); emits a stderr notice.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

DESIGN="$(design_from_path "$target")"
# Path-traversal guard (D8-10): design slug must be a safe identifier.
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

stage_and_downstreams() {
  case "$1" in
    *designs/*/mas/mas.json)        DOWNSTREAMS="rtl verif synth pd" ;;
    *designs/*/rtl_artifact.json)   DOWNSTREAMS="verif synth pd" ;;
    *designs/*/test_report.json)    DOWNSTREAMS="synth pd" ;;
    *designs/*/synth_report.json)   DOWNSTREAMS="pd" ;;
    *) return 1 ;;
  esac
}

DOWNSTREAMS=""
stage_and_downstreams "$target" || exit 0

sha="$(sha256sum "$target" 2>/dev/null | awk '{print $1}')" || sha=""
mkdir -p "designs/$DESIGN/.stale"
for ds in $DOWNSTREAMS; do
  {
    echo "upstream_artifact: $target"
    echo "upstream_sha256: $sha"
    echo "marked_stale_at: $(iso_now)"
    echo "toolchain: cadence"
  } > "designs/$DESIGN/.stale/${ds}.stale"
done
echo "⚠️ CHANGE_PROPAGATE: $target changed → marked downstream [$DOWNSTREAMS] stale for designs/$DESIGN (cadence flow)" >&2
exit 0
