#!/bin/bash
# Fetch only version-pinned data. No user credentials or external build plug-ins.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-watch}"
case "$mode" in
  watch|--with-mac) ;;
  *) echo "Usage: $0 [--with-mac]" >&2; exit 2 ;;
esac
mkdir -p .build
work=$(mktemp -d .build/lumi-setup.XXXXXX)
trap 'rm -rf "$work"' EXIT
hash() { shasum -a 256 "$1" | awk '{print $1}'; }
check() {
    if [[ ! -s "$1" || "$(hash "$1")" != "$2" ]]; then
        echo "SHA-256 mismatch or missing file: $1" >&2
        exit 1
    fi
}
fetch() {
    curl -fLSs --retry 3 --connect-timeout 25 --proto '=https' --proto-redir '=https' -o "$2" "$1"
}
archive="${LUMI_NATIVE_ZIP:-$work/NobodyWho.zip}"
archiveSHA=83de5b23839f13a9f2b24213fd1fd3ad8ff3e4a58879c92d108e3d1314be031a
nativeURL=https://github.com/nobodywho-ooo/nobodywho/releases/download/nobodywho-swift-v7.0.0/NobodyWhoNative.xcframework.zip
lib=libnobodywho_uniffi.a
framework=Vendor/NobodyWho/NobodyWhoNative.xcframework
verified=no
ensureArchive() {
    if [[ "$verified" == yes ]]; then return; fi
    if [[ ! -f "$archive" && -z "${LUMI_NATIVE_ZIP:-}" ]]; then
        echo "Fetching NobodyWho 7.0.0"
        fetch "$nativeURL" "$archive"
    fi
    check "$archive" "$archiveSHA"
    verified=yes
}
installSlice() {
    local slice="$1" destination="$2" sha="$3"
    local target="$destination/$lib"
    if [[ ! -e "$target" ]]; then
        ensureArchive
        mkdir -p "$destination"
        unzip -p "$archive" "NobodyWhoNative.xcframework/$slice/$lib" > "$work/$lib"
        check "$work/$lib" "$sha"
        mv "$work/$lib" "$target"
    else
        check "$target" "$sha"
    fi
    # Only the constrained Watch needs the mapped CPU patch. The Mac check
    # uses that same build. iOS links the original signed-app input unchanged.
    if [[ "$slice" != ios-* ]]; then
        bash Tools/prepare-cpu.sh "$slice" "$destination" "$work"
    fi
    echo "$slice OK"
}
check Vendor/NobodyWho/generated/nobodywho.swift c39f371c876d2657926dc7133e92d449a76cf76e4d3bc0a3dbd60130406d3d88
installSlice watchos-arm64 "$framework/watchos-arm64" c53881f1a4e254d5b70e30a9987097de4fb7bd34a5cc598e08d53ec2269fce39
installSlice watchos-arm64-simulator "$framework/watchos-arm64-simulator" dfd9b1cc1bfbe7762add988c89d67044f91b76dab6c7daf26c7f1d7f038f07eb
installSlice ios-arm64 Vendor/NobodyWho/iOS/ios-arm64 a96dede7285da54e29e268baa17ff5a6d5f3d44789761cfcb2088b3f23e189ac
installSlice ios-arm64-simulator Vendor/NobodyWho/iOS/ios-arm64-simulator 503eaa5d57dd6ed6e5cea6ff6ad6c837296f3c63065618956c08c68a68cb35e3
if [[ "$mode" == --with-mac ]]; then
    installSlice macos-arm64 .build/lumi-native-mac 540bc46035b62c6d9804461b849bdf78dea2c541ab13a89730c60674fc38d849
fi
model=LFM2.5-350M-QAD-Q4_0.gguf
target=Resources/WatchModel/$model
sha=3d10b6ab8fc91a919534b9558e266255aca0bbc7f6d015963599aa9e74e05b1d
if [[ ! -e "$target" ]]; then
    echo "Fetching LiquidAI LFM2.5-350M. License: Resources/WatchModel/LFM-1.0.txt"
    fetch "https://huggingface.co/LiquidAI/LFM2.5-350M-GGUF/resolve/657e078c94084481950a2d555a941481f715536b/$model" "$work/$model"
    check "$work/$model" "$sha"
    mv "$work/$model" "$target"
else
    check "$target" "$sha"
fi
echo "$model OK"
python3 Tools/prepare-voice.py
