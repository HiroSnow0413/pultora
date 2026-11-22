#!/bin/zsh
# Pultora.app をビルドして ~/Applications に置く。
# 署名 ID を固定しているので、作り直しても画面収録・アクセシビリティの許可は外れない。
set -euo pipefail
cd "$(dirname "$0")/.."

SCRATCH="$HOME/Library/Caches/pultora-build"   # 中間ファイルを Dropbox に同期させない
APP="$HOME/Applications/Pultora.app"
IDENTITY="${PULTORA_SIGN_IDENTITY:-Apple Development}"

swift build -c release --scratch-path "$SCRATCH"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SCRATCH/release/Pultora" "$APP/Contents/MacOS/Pultora"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/*.lproj "$APP/Contents/Resources/"   # 日本語・英語・韓国語
codesign --force --sign "$IDENTITY" "$APP"

echo "built: $APP"
