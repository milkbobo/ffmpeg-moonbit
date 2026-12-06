#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:---split}" in
  --split)
    moon build --target wasm-gc --release demo/wasm/probe demo/wasm/video demo/wasm/audio demo/wasm/edit demo/wasm/transcode
    moon run --target wasm scripts/stage_demo_wasm.mbtx -- split
    ;;
  --single)
    moon build --target wasm-gc --release demo/api
    moon run --target wasm scripts/stage_demo_wasm.mbtx -- single
    ;;
  *)
    echo "Usage: bash scripts/build_demo.sh [--split|--single]" >&2
    exit 2
    ;;
esac

echo "Preview: python -m http.server 8000 --directory demo"
