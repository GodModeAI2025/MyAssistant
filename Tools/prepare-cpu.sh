#!/bin/bash
# Called by prepare.sh after it has verified a complete release archive slice.
# Compile upstream's CPU registration unit with the standard GGML_CPU_REPACK=OFF
# configuration. The other objects (including the Rust engine) remain unchanged.
set -euo pipefail

slice=$1
destination=$2
work=$3
case "$slice" in
    watchos-arm64) sdk=watchos; triple=arm64-apple-watchos11.5 ;;
    watchos-arm64-simulator) sdk=watchsimulator; triple=arm64-apple-watchos11.5-simulator ;;
    macos-arm64) sdk=macosx; triple=arm64-apple-macos15.5 ;;
    *) echo "Unsupported CPU target: $slice" >&2; exit 2 ;;
esac
# NobodyWho v7 Cargo.lock -> utilityai/llama-cpp-rs 9c3b094 -> llama.cpp gitlink.
revision=1579b02545274244eb159d204218d8dfab37baf0
sha=4dbb399c78926173db017bf6305c2293193d6701def327ecb886790ec8016862
archive=.build/llama.cpp-$revision.tar.gz
if [[ ! -s "$archive" ]]; then
    curl -fsSL --retry 3 --connect-timeout 25 --proto '=https' --proto-redir '=https' \
        "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/$revision" -o "$work/llama.tar.gz"
    echo "$sha  $work/llama.tar.gz" | shasum -a 256 -c - >/dev/null
    mv "$work/llama.tar.gz" "$archive"
fi
echo "$sha  $archive" | shasum -a 256 -c - >/dev/null
ggml="$work/llama.cpp-$revision/ggml"
if [[ ! -d "$ggml" ]]; then
    tar -xzf "$archive" -C "$work" "llama.cpp-$revision/ggml"
fi
object=ggml-cpu.cpp.o
xcrun --sdk "$sdk" clang++ -target "$triple" -std=c++17 -DNDEBUG -O3 -D_DARWIN_C_SOURCE \
    -DGGML_USE_ACCELERATE -DGGML_USE_LLAMAFILE -DACCELERATE_NEW_LAPACK -DACCELERATE_LAPACK_ILP64 \
    -I"$ggml/include" -I"$ggml/src" -I"$ggml/src/ggml-cpu" \
    -c "$ggml/src/ggml-cpu/ggml-cpu.cpp" -o "$work/$object"

input="$destination/libnobodywho_uniffi.a"
xcrun ar -p "$input" "$object" > "$work/upstream.o"
# Check the public CPU API and its ggml references independently of the SDK's
# inline libc++ symbols. Only the optional CPU repack registration may go away.
for entry in upstream.o "$object"; do
    xcrun nm -gjU "$work/$entry" | grep -E '^(_ggml_|__Z[0-9]+ggml_)' | LC_ALL=C sort > "$work/$entry.exports"
    xcrun nm -ju "$work/$entry" | grep ggml | LC_ALL=C sort > "$work/$entry.imports"
done
diff -u "$work/upstream.o.exports" "$work/$object.exports"
grep -q ggml_backend_cpu_repack_buffer_type "$work/upstream.o.imports"
grep -v ggml_backend_cpu_repack_buffer_type "$work/upstream.o.imports" > "$work/expected"
diff -u "$work/expected" "$work/$object.imports"

export ZERO_AR_DATE=1
mapped=libnobodywho_mapped.a
cp "$input" "$work/$mapped"
xcrun ar -r "$work/$mapped" "$work/$object"
xcrun ranlib "$work/$mapped"
xcrun ar -p "$work/$mapped" "$object" | cmp - "$work/$object"
mv "$work/$mapped" "$destination/$mapped"

# Debug retains extra references. Release can also omit ONNX Runtime.
if [[ "$slice" == watchos-* ]]; then
    slim=libnobodywho_text.a
    cp "$destination/$mapped" "$work/$slim"
    xcrun ar -d "$work/$slim" prelinked_objects.o
    xcrun ranlib "$work/$slim"
    xcrun ar -t "$work/$slim" > "$work/objects"
    if grep -Fqx prelinked_objects.o "$work/objects"; then
        echo "Unexpected native archive layout for $slice" >&2
        exit 1
    fi
    mv "$work/$slim" "$destination/$slim"
fi
