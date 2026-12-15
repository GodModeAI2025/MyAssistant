#!/bin/bash
# Run the shipping actor against the same GGUF on Apple Silicon. No app UI or audio.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--measure" ) ]]; then
    echo "Usage: $0 [--measure]" >&2
    exit 2
fi
if [[ "$(uname -sm)" != 'Darwin arm64' ]]; then
    echo "This check needs an Apple Silicon Mac." >&2; exit 1
fi
bash Tools/prepare.sh --with-mac
out=.build/lumi-native-mac
headers=Vendor/NobodyWho/NobodyWhoNative.xcframework/watchos-arm64/Headers
ln -sfn "$PWD/Resources/WatchModel" "$out/WatchModel"
swiftc -swift-version 5 -parse-as-library -module-name NobodyWho -emit-module \
    -emit-module-path "$out/NobodyWho.swiftmodule" -emit-object -I "$headers" \
    Vendor/NobodyWho/generated/nobodywho.swift -o "$out/NobodyWho.o"
swiftc -O -swift-version 6 -parse-as-library -I "$headers" -I "$out" -L "$out" \
    -lnobodywho_mapped -lc++ -framework Accelerate -framework Foundation \
    -framework Metal -framework MetalKit -framework Security -framework CoreML \
    "$out/NobodyWho.o" Core/ReplyText.swift Watch/WatchModel.swift Shared/BilingualTranscript.swift Shared/Relay.swift Shared/ModelPackage.swift \
    Tools/CheckModel.swift -o "$out/LumiModelCheck"
"$out/LumiModelCheck" "$@"
