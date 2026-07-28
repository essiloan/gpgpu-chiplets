#!/usr/bin/env bash
# bb-hook-rtl-write-scope.sh — PreToolUse on Write|Edit.
# Guards RTL source writes in two layers (bba-guru-rtl refactor plan §5.7/§13.1):
#   1. HARD DENY writes under a frozen read-only tree (*/rtl/gpgpu/*). These are immutable
#      black boxes; Write/Edit must never touch them. (Bash can still bypass — that is what
#      bb-hook-rtl-bash-runner-policy.sh + the frozen-digest check cover.)
#   2. If an ownership manifest exists for the design, delegate to rtl_ownership.py check-write:
#      a non-writable verdict (exit != 0) blocks. If NO manifest exists yet (early/pre-contract
#      design), allow — there is nothing to enforce against (fail-open ONLY when no manifest;
#      fail-closed when the manifest exists and forbids).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Only act on RTL design paths.
case "$target" in
  *designs/*/rtl/*) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Layer 1 — hard deny frozen read-only trees.
case "$target" in
  */rtl/gpgpu/*)
    cat >&2 <<EOF
❌ WRITE BLOCKED — frozen read-only RTL tree
    $target

    designs/*/rtl/gpgpu/** is a frozen black box: it is consumed as-is and MUST NOT be
    edited by any RTL worker. Wrap it via an adapter module instead of modifying it in
    place (refactor plan §5.7/§13.1).
EOF
    exit 2
    ;;
esac

# Layer 2 — ownership manifest authority. Only enforce when the manifest exists.
# Resolve the harness root independently of the caller CWD (HV-ARCH-HOOK-01 sibling fix, O1):
# the prior relative `designs/$DESIGN/...` manifest + relative `rtl_ownership.py` + `--base
# designs/$DESIGN` resolved against CWD; from CWD=designs/<d>/ they pointed at non-existent paths
# and hard-blocked every RTL write. project_root prefers $CLAUDE_PROJECT_DIR else git toplevel;
# fall back to this hook's own location (…/.claude/hooks → repo root) so it works outside a git
# tree and with no env. NEVER substitute a project-local designs/<d>/.claude tree.
ROOT="$(project_root 2>/dev/null || true)"
if [ -z "$ROOT" ] || [ ! -f "$ROOT/.claude/scripts/rtl_ownership.py" ]; then
  hook_dir="$(cd "$(dirname "$0")" && pwd)"
  ROOT="$(cd "$hook_dir/../.." && pwd)"
fi
# The contract worker (bba-rtl-contract §9.1) writes the manifest with the rtl_ prefix; keep the
# unprefixed name as a legacy fallback so an older tree still enforces.
MANIFEST="$ROOT/designs/$DESIGN/rtl/rtl_ownership_manifest.json"
[ -f "$MANIFEST" ] || MANIFEST="$ROOT/designs/$DESIGN/rtl/ownership_manifest.json"
[ -f "$MANIFEST" ] || exit 0   # early/pre-contract design → nothing to enforce → allow
OWN="$ROOT/.claude/scripts/rtl_ownership.py"
if [ ! -f "$OWN" ]; then
  echo "❌ WRITE BLOCKED — RTL ownership authority script not found: $OWN" >&2
  exit 2
fi

# Predictable /tmp name replaced with mktemp + trap cleanup (HV-ARCH-HOOK-01; no PID-race / symlink clobber).
scope_out="$(mktemp "${TMPDIR:-/tmp}/rtl_write.XXXXXX")" || exit 2
trap 'rm -f "$scope_out"' EXIT

if ! "$(cad_python)" "$OWN" check-write "$target" \
      --manifest "$MANIFEST" --base "$ROOT/designs/$DESIGN" >"$scope_out" 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — RTL ownership manifest forbids this write
    $target

$(sed -n '1,40p' "$scope_out")

    The ownership manifest ($MANIFEST) does not grant write authority for this path.
    A worker may only write within its owned path_globs (refactor plan §5.7/§13.1).
EOF
  exit 2
fi
exit 0
