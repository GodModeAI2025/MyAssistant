#!/bin/bash
# Encode the app's original layers and keyframes for the static website.
# Uses Swift and libwebp. The Xcode build does not depend on these derivatives.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v cwebp >/dev/null || { echo 'Install libwebp (brew install webp).' >&2; exit 1; }
mkdir -p docs/media
cp Watch/Assets.xcassets/AppIcon.appiconset/Lumi.png docs/media/lumi-icon.png
for animal in bird squirrel; do
  out="docs/media/$animal"
  mkdir -p "$out"
  frames=(body kind blink drowsy left right)
  if [[ $animal == squirrel ]]; then frames+=(tail); fi
  for action in joy think read count write build; do
    for frame in {0..11}; do frames+=("$action$frame"); done
  done
  for frame in "${frames[@]}"; do
    cwebp -quiet -q 88 -m 5 -alpha_q 100 -metadata none \
      "Resources/Characters/$animal/$frame.png" -o "$out/$frame.webp"
  done
  echo "$animal: ${#frames[@]} web images"
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library -O -swift-version 6 Core/*.swift Tools/ExportMotion.swift -o "$work/export"
"$work/export" "$work"
for animal in bird squirrel; do
  for pose in think read write build joy count; do
    cwebp -quiet -q 79 -m 5 -alpha_q 95 -metadata none \
      "$work/$animal-$pose.png" -o "docs/media/$animal/$pose-sheet.webp"
  done
done
