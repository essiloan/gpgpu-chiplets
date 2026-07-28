#!/usr/bin/env bash
set -euo pipefail

root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
dot_bin="${DOT_BIN:-$(command -v dot)}"
test -n "$dot_bin"
mkdir -p "$root/svg"

for source in "$root"/src/*.dot; do
  name="$(basename "$source" .dot)"
  "$dot_bin" -Tsvg "$source" -o "$root/svg/$name.svg"
done

printf 'rendered=%s dot=%s
' "$(find "$root/svg" -maxdepth 1 -type f -name '*.svg' | wc -l)" "$dot_bin"
