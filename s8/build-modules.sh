#!/bin/bash
# Supply the extracted Semco E32 AQDG HCD file as the only argument.
set -eu
test "$#" = 1 || { echo 'Usage: bash s8/build-modules.sh /path/to/patch.hcd' >&2; exit 2; }
test "$(shasum -a 256 "$1" | cut -c1-64)" = e7994a462bdf8c1a9a8453e537cc216aafdd519d6a93711db812ba22cf76957c || { echo 'Unexpected firmware' >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$1" "$tmp/patch.hcd"
cd "$(dirname "$0")"
mkdir -p ../outputs
out=$(cd ../outputs && pwd)
cp aqdg-persistent/{skip_mount,customize.sh,service.sh,module.prop,apply.sh} "$tmp/"
(cd "$tmp" && zip -q aqdg.zip skip_mount customize.sh service.sh module.prop apply.sh patch.hcd)
cp receiver-trial/{skip_mount,customize.sh,service.sh,module.prop} "$tmp/"
GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o "$tmp/receiver" receiver-trial/main.go
(cd "$tmp" && zip -q audio.zip skip_mount customize.sh service.sh module.prop receiver)
mv "$tmp/aqdg.zip" "$out/Phone-S8-AQDG-rebuilt.zip"
mv "$tmp/audio.zip" "$out/Phone-S8-Receiver-rebuilt.zip"
