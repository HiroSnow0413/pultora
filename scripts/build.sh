#!/bin/zsh
# Pultora.app をビルドして ~/Applications に置く（Apple シリコンと Intel の両方で動く）。
# 署名 ID を固定しているので、作り直しても画面収録・アクセシビリティの許可は外れない。
set -euo pipefail
cd "$(dirname "$0")/.."

SCRATCH="$HOME/Library/Caches/pultora-build"   # 中間ファイルを Dropbox に同期させない
APP="${PULTORA_APP:-$HOME/Applications/Pultora.app}"
# 配布版と同じ証明書を既定にする（手元の許可が、配布版に入れ替えても外れない）
IDENTITY="${PULTORA_SIGN_IDENTITY:-Developer ID Application}"
# 公証にはタイムスタンプが要る。開発用の証明書のときは、オフラインでも作れるように付けない
[[ "$IDENTITY" == "Developer ID Application"* ]] && TIMESTAMP=--timestamp || TIMESTAMP=--timestamp=none

BUILD=(swift build -c release --arch arm64 --arch x86_64 --scratch-path "$SCRATCH")
"${BUILD[@]}"
BIN="$("${BUILD[@]}" --show-bin-path)"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Pultora" "$APP/Contents/MacOS/Pultora"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# やめた言語が前のビルドから残らないように、入れ直す
find "$APP/Contents/Resources" -maxdepth 1 -name '*.lproj' -exec rm -rf {} +
cp -R Resources/*.lproj "$APP/Contents/Resources/"   # 日本語・英語
codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$APP"

echo "built: $APP"
