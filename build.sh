#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p bin
maza build --release --fast-math -o bin/wanix src/main.mz
echo "built $(pwd)/bin/wanix ($(du -h bin/wanix | cut -f1))"
