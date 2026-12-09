#!/usr/bin/env sh
set -eu
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ODIN_ROOT=$(odin root)
cp "$ODIN_ROOT/core/sys/wasm/js/odin.js" "$DIR/odin.js"
odin build "$DIR" -target:js_wasm32 -o:speed -out:"$DIR/glaze.wasm"
echo "Built $DIR/glaze.wasm"
