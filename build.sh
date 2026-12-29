#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p bin
maza build --release --fast-math -o bin/ingot src/main.mz
echo "built $(pwd)/bin/ingot ($(du -h bin/ingot | cut -f1))"
