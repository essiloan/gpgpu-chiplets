#!/usr/bin/env bash
# bb-hook-architect-write-scope.sh — PreToolUse on Write|Edit.
# Enforces the architecture write-scope contract (plan §5.1/§7.4/§11.1 architect-write-scope) by
# delegating to architecture_workgraph.py check-write, which is the single authority:
#   * canonical compat paths (designs/<d>/PRD.md, arch_spec/, mas/) → release-promotion-only;
#   * script-owned spine artifacts under architecture/ (flow state, journal, work_packages/,
#     candidates/, releases/, authority_registry, retrieval_manifest) → produced by scripts only;
#   * worker-authorable areas (contracts/ generated/ reports/ evidence/) + declared package
#     allowed_write_paths → writable;
#   * anything else under architecture/ → ungranted (refuse).
# SHADOW-MODE: check-write fails OPEN when the design has no architecture_flow_state.json yet, so
# the legacy bb-prd/bb-arch/bb-mas skills keep writing PRD.md/arch_spec/mas/ until cutover. Only
# a design whose new coordinator has run `architecture_state.py init` is enforced. This mirrors
# bb-hook-rtl-write-scope.sh (delegate to the ownership authority; fail-open when dormant).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Only act on design-plane paths (PRD.md / arch_spec / mas / architecture) under designs/<d>/.
case "$target" in
  *designs/*/PRD.md|*designs/*/arch_spec/*|*designs/*/mas/*|*designs/*/architecture/*) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[ -n "$DESIGN" ] || DESIGN="$(printf '%s' "$target" | sed -nE 's|.*designs/([^/]+)/PRD\.md$|\1|p')"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Resolve the harness root independently of the caller CWD (the Phase-1 false-block bug: a
# relative script path + `--root .` resolved against CWD=designs/<d>/ looked for a non-existent
# designs/<d>/.claude/scripts/architecture_workgraph.py and hard-blocked every architecture
# write). project_root prefers $CLAUDE_PROJECT_DIR, else git toplevel; fall back to the hook's
# own absolute location (…/.claude/hooks → repo root) so it works even outside a git tree and
# with no env. NEVER fall back to a project-local designs/<d>/.claude tree.
ROOT="$(project_root 2>/dev/null || true)"
if [ -z "$ROOT" ] || [ ! -f "$ROOT/.claude/scripts/architecture_workgraph.py" ]; then
  # Derive from this script's real path: <root>/.claude/hooks/<this> → <root>.
  hook_dir="$(cd "$(dirname "$0")" && pwd)"
  ROOT="$(cd "$hook_dir/../.." && pwd)"
fi
WG="$ROOT/.claude/scripts/architecture_workgraph.py"
if [ ! -f "$WG" ]; then
  # Absent harness script: fail closed (this is an active-enforcement path), but never silently
  # substitute a project-local .claude — that was the exact defect being fixed.
  echo "❌ WRITE BLOCKED — architecture write-scope authority script not found: $WG" >&2
  exit 2
fi

# Predictable /tmp name replaced with mktemp + trap cleanup (no PID-race / symlink clobber).
scope_out="$(mktemp "${TMPDIR:-/tmp}/arch_write.XXXXXX")" || exit 2
trap 'rm -f "$scope_out"' EXIT

if ! "$(cad_python)" "$WG" --root "$ROOT" --design "$DESIGN" \
      check-write "$target" >"$scope_out" 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — architecture write-scope contract forbids this write
    $target

$(sed -n '1,40p' "$scope_out")

    A worker may write only inside a worker-authorable area (contracts/ generated/ reports/
    evidence/) or its declared package allowed_write_paths. Canonical compat paths (PRD.md /
    arch_spec/ / mas/) are release-promotion-only, and spine artifacts are produced by the
    approved architecture scripts — never a hand write (bba-architect refactor plan §7.4/§11.1).
EOF
  exit 2
fi
exit 0
