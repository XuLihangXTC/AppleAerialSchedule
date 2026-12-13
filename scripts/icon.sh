#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Resources dist
"${SWIFTC:-swiftc}" -target arm64-apple-macos14.0 Sources/Landscape.swift scripts/render-icon.swift -o dist/icon
dist/icon Resources/AppIcon.icns
