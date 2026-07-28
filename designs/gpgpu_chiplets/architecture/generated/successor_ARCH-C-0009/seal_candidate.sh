#!/usr/bin/env bash
# Seal ARCH-C-0009 over the corrected staged source-set. src-root = the contract/ dir so manifest
# paths are contract/<...> (baseline shape) and the promote projection works. NEVER touches
# ARCH-C-0008. Run from repo root.
set -euo pipefail
ROOT="/home/s8/Babel"
PY="${BB_CAD_PYTHON:-$ROOT/.venv/bin/python}"
STAGE="$ROOT/designs/gpgpu_chiplets/architecture/generated/successor_ARCH-C-0009"
CSET="$STAGE/contract"
SCRIPT="$ROOT/.claude/scripts/architecture_candidate.py"

mapfile -t FILES < <(cd "$CSET" && find . -type f | sed 's#^\./##' | sort)
echo "source-set files: ${#FILES[@]}"

ARGS=()
for f in "${FILES[@]}"; do ARGS+=(--contract "$CSET/$f"); done

"$PY" "$SCRIPT" --root "$ROOT" --design gpgpu_chiplets seal \
  --src-root "$CSET" \
  --design-iteration 6 \
  --work-package-id wp-graph-port-correction \
  --candidate-id ARCH-C-0009 \
  "${ARGS[@]}"
