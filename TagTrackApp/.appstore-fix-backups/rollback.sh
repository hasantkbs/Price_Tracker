#!/bin/bash
# Reverts the App Store review fix patch applied on 2026-12-14: restores every touched
# file from TagTrackApp/.appstore-fix-backups/ (which mirrors the project's own
# Sources/Resources layout) back to its exact pre-patch state — including the
# uncommitted user changes that already existed before the patch.
#
# Safe to run even if only some files were patched: each restore is skipped if its
# backup doesn't exist.

set -uo pipefail

DST="/Users/hasantekbas/Downloads/Algorix Project Doc/Price_Tracker/TagTrackApp"
BAK="$DST/.appstore-fix-backups"

FILES=(
  "Sources/TagTrack/Services/PremiumStoreService.swift"
  "Sources/TagTrack/Services/TrackingAuthorizationService.swift"
  "Sources/TagTrack/Services/AdService.swift"
  "Sources/TagTrack/Views/PremiumView.swift"
  "Sources/TagTrack/Views/SettingsView.swift"
  "Sources/TagTrack/Views/ProductsView.swift"
  "Resources/tr.lproj/Localizable.strings"
  "Resources/en.lproj/Localizable.strings"
)

for f in "${FILES[@]}"; do
  if [ -f "$BAK/$f" ]; then
    cp "$BAK/$f" "$DST/$f"
    echo "    restored $f"
  else
    echo "    no backup for $f, left as-is"
  fi
done

echo "==> Rollback complete. Backups left in place at $BAK (delete manually once confirmed)."
