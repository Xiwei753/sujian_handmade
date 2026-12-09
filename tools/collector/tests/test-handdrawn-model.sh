#!/usr/bin/env bash
# Run the ArkTS model logic under Node, without ArkUI or a device.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
src="$root/tools/collector/entry/src/main/ets/model"
for name in GlyphModel HanddrawnPack ArtRecognition; do
  cp "$src/$name.ets" "$dir/$name.ts"
done
"${TSC:-tsc}" --strict --target ES2020 --module commonjs --outDir "$dir/js" "$dir/"*.ts
node "$root/tools/collector/tests/test-handdrawn-model.cjs" "$dir/js" "$root/examples/handdrawn-v1"
