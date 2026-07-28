#!/usr/bin/env bash
# bb-hook-verif-write-scope.sh — PreToolUse on Write|Edit.
# Guards verification writes in two layers (verification refactor plan §18.2):
#   1. HARD DENY hand-writes to the CANONICAL release artifacts. verification_release_report.json
#      and test_report.json are produced ONLY by assemble_release.py / promote_release.py (exact
#      byte, deterministic). A worker or coordinator that tries to Write/Edit them directly is
#      fabricating a signoff → blocked. (The scripts themselves write via the Python runtime, not
#      the Write tool, so they are unaffected.)
#   2. HARD DENY writes under a frozen read-only RTL tree (*/rtl/gpgpu/* or */rtl/dram/*). A
#      test-author may write TB/formal source into its package dir but must NEVER edit the frozen
#      core. (DRAM RTL edits, when authorized, go through the RTL stage — not a verif worker.)
# Everything else (run-scope evidence under designs/<d>/verification/runs/**, TB under the package
# dir, the handoff .md) passes; the promotion + stage-artifact hooks gate those.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Layer 1 — canonical release artifacts are script-only.
case "$target" in
  *designs/*/verification_release_report.json|*designs/*/test_report.json)
    cat >&2 <<EOF
❌ WRITE BLOCKED — canonical verification report is script-only
    $target

    verification_release_report.json and test_report.json are produced ONLY by the
    deterministic release scripts:
      \$(cad_python) .claude/scripts/verification/assemble_release.py --flow-json <flow> --out ...
      \$(cad_python) .claude/scripts/verification/promote_release.py --design <d> --release-report ...
    Hand-writing a signoff is forbidden (verification refactor plan §9.4/§18.2). Route the
    evidence through the scripts; do not edit the canonical report by hand.
EOF
    exit 2
    ;;
esac

# Layer 2 — frozen read-only RTL trees are never a verif-worker write target.
# Exception: rtl/dram/** is MUTABLE when the RTL ownership manifest grants authorized-write for
# that path (the DRAM controller is project-owned RTL authored in the RTL stage). Hard-block only
# when the manifest is absent or classifies the path as read-only / read-only-exact-digest.
# rtl/gpgpu/** is ALWAYS hard-blocked — it is an upstream frozen black box with no authorized-write entry.
case "$target" in
  *designs/*/rtl/gpgpu/*)
    cat >&2 <<EOF
❌ WRITE BLOCKED — frozen read-only RTL tree
    $target

    designs/*/rtl/gpgpu/** is an upstream frozen black box: it MUST NOT be edited by any
    worker (verification refactor plan §10.3/§18.2).
EOF
    exit 2
    ;;
  *designs/*/rtl/dram/*)
    # Consult the RTL ownership manifest; allow only if authorized-write.
    # CWD-safe resolution (HV-ARCH-HOOK-01 sibling fix, O1): resolve the harness root independent
    # of caller CWD so relative manifest/script/`--base` paths don't false-block from a design-CWD.
    DESIGN="$(design_from_path "$target")"
    ROOT="$(project_root 2>/dev/null || true)"
    if [ -z "$ROOT" ] || [ ! -f "$ROOT/.claude/scripts/rtl_ownership.py" ]; then
      hook_dir="$(cd "$(dirname "$0")" && pwd)"
      ROOT="$(cd "$hook_dir/../.." && pwd)"
    fi
    MANIFEST="$ROOT/designs/$DESIGN/rtl/rtl_ownership_manifest.json"
    [ -f "$MANIFEST" ] || MANIFEST="$ROOT/designs/$DESIGN/rtl/ownership_manifest.json"
    if [ -f "$MANIFEST" ]; then
      if "$(cad_python)" "$ROOT/.claude/scripts/rtl_ownership.py" check-write "$target" \
            --manifest "$MANIFEST" --base "$ROOT/designs/$DESIGN" >/dev/null 2>&1; then
        # Manifest grants authorized-write — allow (RTL stage write through verif hook).
        exit 0
      fi
    fi
    cat >&2 <<EOF
❌ WRITE BLOCKED — frozen read-only RTL tree
    $target

    designs/*/rtl/dram/** is not authorized-write per the RTL ownership manifest (or no
    manifest exists). A verification worker must not edit DRAM RTL; authorized changes go
    through the RTL stage with an ownership manifest entry (verification refactor plan §10.3/§18.2).
EOF
    exit 2
    ;;
esac

exit 0
