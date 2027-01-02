#!/bin/sh
# CONNECT Batch 8 visual upgrades (Pack B).
# Makes three tiny anchored edits to existing Batch 8 files. Safe to run twice. It never overwrites a file.
# Run from anywhere:  sh ~/Connect-/docs/polish/apply_pack_b.sh

ROOT="$(cd "$(dirname "$0")/../.." && pwd)" || exit 1
CORE="$ROOT/lib/features/businesses/businesses_core.dart"
DIR="$ROOT/lib/features/businesses/businesses_directory.dart"
POLISH="$ROOT/lib/features/businesses/businesses_polish.dart"

[ -f "$POLISH" ] || { echo "MISSING: businesses_polish.dart (unzip the pack first)"; exit 1; }
[ -f "$CORE" ] || { echo "MISSING: $CORE"; exit 1; }
[ -f "$DIR" ] || { echo "MISSING: $DIR"; exit 1; }

add_import() {
  f="$1"
  if grep -q "businesses_polish.dart" "$f"; then
    echo "import already present in $(basename "$f")"
  else
    sed -i "0,/^import 'package:flutter\/material.dart';/s//&\nimport 'businesses_polish.dart';/" "$f"
    grep -q "businesses_polish.dart" "$f" && echo "import added to $(basename "$f")" || echo "COULD NOT add import to $(basename "$f")"
  fi
}

# 1) soft page transition for every business page that opens through bizPush
add_import "$CORE"
if grep -q "MaterialPageRoute<T>(builder: (_) => page)" "$CORE"; then
  sed -i "s|MaterialPageRoute<T>(builder: (_) => page)|bizFadeRoute<T>(page)|" "$CORE"
  echo "1) page transition: applied"
elif grep -q "bizFadeRoute<T>(page)" "$CORE"; then
  echo "1) page transition: already applied"
else
  echo "1) page transition: SKIPPED (bizPush looks different; send me those lines)"
fi

# 2) tap a profile photo to open the zoomable viewer, 3) verified badge pop
add_import "$DIR"
if grep -q "itemBuilder: (_, i) => BizImage(path: p\[i\], cacheWidth: 1100)," "$DIR"; then
  sed -i "s|itemBuilder: (_, i) => BizImage(path: p\[i\], cacheWidth: 1100),|itemBuilder: (_, i) => GestureDetector(onTap: () => bizPush<void>(context, BizPhotoViewer(photos: p, initialIndex: i)), child: BizImage(path: p[i], cacheWidth: 1100)),|" "$DIR"
  echo "2) tap-to-zoom photos: applied"
elif grep -q "BizPhotoViewer" "$DIR"; then
  echo "2) tap-to-zoom photos: already applied"
else
  echo "2) tap-to-zoom photos: SKIPPED (gallery code looks different; send me the gallery lines)"
fi

if grep -q "VerifiedMark(size: 26)" "$DIR"; then
  sed -i "s|VerifiedMark(size: 26)|VerifiedPop(size: 26)|" "$DIR"
  echo "3) verified badge pop: applied"
elif grep -q "VerifiedPop(size: 26)" "$DIR"; then
  echo "3) verified badge pop: already applied"
else
  echo "3) verified badge pop: SKIPPED (title row looks different; send me those lines)"
fi

echo "Done. Review with: git diff --stat"
