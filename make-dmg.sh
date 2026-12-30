#!/bin/zsh
# Packs the built app into a drag-to-Applications disk image.
set -e
cd "${0:A:h}"
if [[ ! -x build/venv/bin/dmgbuild ]]; then
  python3 -m venv build/venv
  build/venv/bin/pip install --quiet dmgbuild
fi
swift dmg-background.swift build
rm -f site/public/LimbusLauncher.dmg
build/venv/bin/dmgbuild -s dmg-settings.py "Limbus Launcher" site/public/LimbusLauncher.dmg
