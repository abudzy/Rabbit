#!/bin/bash
# Regenerates every icon from Support/Art/rabbit-source.png (see Support/scripts/make-icons.swift).
# Run this after changing the source art; the outputs are committed, so a normal build
# doesn't need it.
set -euo pipefail
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"   # system tools only

cd "$(dirname "$0")/../.."
mkdir -p build
swiftc -O Support/scripts/make-icons.swift -o build/make-icons
rm -rf build/AppIcon.iconset
./build/make-icons "$PWD"
iconutil -c icns build/AppIcon.iconset -o Support/Resources/AppIcon.icns
echo "wrote Support/Resources/AppIcon.icns"
