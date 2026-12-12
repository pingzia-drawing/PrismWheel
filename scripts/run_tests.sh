#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

EXTRA_ARGS=()
CLT_TESTING_PLUGINS="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
if [[ -d "$CLT_TESTING_PLUGINS" ]]; then
  EXTRA_ARGS+=(-Xswiftc -plugin-path -Xswiftc "$CLT_TESTING_PLUGINS")
fi

swift test --disable-sandbox "${EXTRA_ARGS[@]}" "$@"
