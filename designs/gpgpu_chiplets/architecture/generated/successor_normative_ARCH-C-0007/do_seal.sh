#!/usr/bin/env bash
# Seal ARCH-C-0007 over the revised contract set (staged). Run from repo root.
set -euo pipefail
ROOT="/home/s8/Babel"
PY="${BB_CAD_PYTHON:-$ROOT/.venv/bin/python}"
STAGE="$ROOT/designs/gpgpu_chiplets/architecture/generated/successor_normative_ARCH-C-0007"
CSET="$STAGE/contract"
SCRIPT="$ROOT/.claude/scripts/architecture_candidate.py"

# collect all contract files as --contract args, relative paths computed against $STAGE
mapfile -t FILES < <(cd "$STAGE" && find contract -type f -name '*.json' | sort)
echo "contract files: ${#FILES[@]}"

ARGS=()
for f in "${FILES[@]}"; do ARGS+=(--contract "$STAGE/$f"); done

# src-root = the contract/ dir so relpaths are <...> and the manifest path matches the ARCH-C-0002
# convention (contract/<...>), NOT contract/contract/<...>. The seal is content-addressed over
# (relpath, sha) so the path shape must match the baseline for the promote projection to work.
"$PY" "$SCRIPT" --root "$ROOT" --design gpgpu_chiplets seal \
  --src-root "$CSET" \
  --design-iteration 4 \
  --work-package-id wp-normative-successor \
  --candidate-id ARCH-C-0007 \
  "${ARGS[@]}"
