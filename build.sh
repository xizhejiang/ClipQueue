#!/bin/bash
# Build ClipQueue.app — requires only Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

APP=ClipQueue.app
mkdir -p "$APP/Contents/MacOS"

swiftc -O main.swift -o "$APP/Contents/MacOS/ClipQueue"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>ClipQueue</string>
    <key>CFBundleExecutable</key>      <string>ClipQueue</string>
    <key>CFBundleIdentifier</key>      <string>dev.local.ClipQueue</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>1.1</string>
    <key>LSUIElement</key>             <true/>
    <key>LSMinimumSystemVersion</key>  <string>12.0</string>
</dict>
</plist>
EOF

# Ad-hoc signature gives the app a stable identity, so the Accessibility
# permission survives rebuilds.
codesign --force --sign - "$APP"

echo "Built: $(pwd)/$APP"