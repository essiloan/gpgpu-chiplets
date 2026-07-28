# Harness change HV-ARCH-HOOK-01 — architecture write-scope hook CWD-dependence fix

Date: 2026-07-23. Scope: `.claude/**` only. Narrowly authorized harness round to unblock the
gpgpu_chiplets architecture-successor round (Phase-1 of the RTL-C-0027 closure program).

## Problem

`.claude/hooks/bb-hook-architect-write-scope.sh` delegated to the write-scope authority with:

```sh
if ! "$(cad_python)" .claude/scripts/architecture_workgraph.py --root . --design "$DESIGN" \
      check-write "$target" >/tmp/arch_write_$$.json 2>&1; then
```

Both the script path (`.claude/scripts/...`) and `--root .` are relative to the **process CWD**.
The hook is registered as `bash "${CLAUDE_PROJECT_DIR}/.claude/hooks/..."`, but nothing forced the
CWD to the repo root. Run with CWD = `designs/gpgpu_chiplets`, the relative path resolved to
`designs/gpgpu_chiplets/.claude/scripts/architecture_workgraph.py` (absent) → Python `can't open
file` → the `if !` branch fired → **exit 2 false-block on every architecture write**. This was the
exact Phase-1 diagnostic that forced adjudication evidence to be co-located under the RTL audit dir.
The `/tmp/arch_write_$$.json` name is also predictable (PID-race / symlink-clobber surface).

### Reproduction (pre-fix)
- CWD = `/home/s8/Babel` (repo root) → exit 0 (correct).
- CWD = `/home/s8/Babel/designs/gpgpu_chiplets` → exit 2, stderr: `can't open file
  '.../designs/gpgpu_chiplets/.claude/scripts/architecture_workgraph.py'`.

## Fix (one hook, `.claude/**` only)

1. Resolve the harness root independent of CWD: `ROOT="$(project_root)"` (prefers
   `$CLAUDE_PROJECT_DIR`, else git toplevel), with a fallback to the hook's own absolute location
   (`<root>/.claude/hooks/<this>` → `<root>`) so it works with no env and outside a git tree.
2. Invoke `$WG="$ROOT/.claude/scripts/architecture_workgraph.py"` by **absolute** path.
3. Pass `--root "$ROOT"` explicitly (never `--root .`) — this also fixes `_norm_rel`'s target
   normalization, which is `--root`-relative.
4. **Never** fall back to `designs/<d>/.claude/**`.
5. Absent `$WG` → explicit fail-closed (exit 2) with a distinct `authority script not found`
   diagnostic (never a silent substitution).
6. Predictable `/tmp/arch_write_$$.json` replaced with `mktemp "${TMPDIR:-/tmp}/arch_write.XXXXXX"`
   + `trap 'rm -f "$scope_out"' EXIT`.

Fail-closed for active flows and shadow-mode (dormant: no `architecture_flow_state.json` →
`check_write` returns writable) are both preserved unchanged.

## Tests

- `.claude/tests/test_arch_write_scope_hook.py` — 16/16, hermetic temp-repo fixture (own `.claude`
  with copied `architecture_workgraph.py` + `lib/common.sh`, initialized flow-state so enforcement
  is live). Covers: invocation from repo-root AND design-dir CWDs; worker report + evidence
  writable; PRD / arch_spec / mas + script-owned spine candidate blocked; ungranted architecture
  path blocked; path traversal into `mas/` blocked + escape-to-root no-op; invalid design slug
  no-op; absent-harness-script fail-closed (asserts the specific diagnostic); no project-local
  `.claude` fallback (a poisoned `designs/<d>/.claude/scripts/architecture_workgraph.py` that would
  `exit 2` never executes); failed workgraph authority blocks; resolves with no `CLAUDE_PROJECT_DIR`
  (git toplevel). All 3 fix components mutation-verified.
- `.claude/tests/hook_smoke_arch_write_scope.sh` — real gpgpu_chiplets smoke: repo-CWD writable,
  design-CWD writable (was the false block), compat path still blocked, shellcheck clean.

## Known sibling bug (NOT fixed — out of this round's scope)

`bb-hook-rtl-write-scope.sh:48` and `bb-hook-verif-write-scope.sh` share the identical pattern
(relative `.claude/scripts/*.py` + predictable `/tmp/*_$$.json`). They only misfire from a non-repo
CWD. Recommend a follow-up harness round applying the same recipe.

## Freeze

Surface: 1 modified hook + 2 new test files, all under `.claude/**`. No product RTL, architecture
artifacts, PRD, MAS, CBB, or sealed releases touched. Hook sha256:
`f83b35acf325eded2b0e91cf200b15e74b689ef185f0d68fb2de8f9c4a1595cd`.
