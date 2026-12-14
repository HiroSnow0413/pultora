#!/bin/zsh
# 配布用の DMG を作る：Developer ID で署名 → DMG → Apple の公証 → 公証の結果を DMG に添付。
# 先に1回だけ必要：Developer ID Application の証明書と、
#   xcrun notarytool store-credentials "pultora-notary" --key <AuthKey_….p8> --key-id <キー ID> --issuer <Issuer ID>
# キーは App Store Connect > ユーザとアクセス > 統合 > App Store Connect API の「チームキー」（権限は Developer）。
# 公証は初めてのチームだと10分以上かかることがある。
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="Developer ID Application"
PROFILE="pultora-notary"
VERSION="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
DMG="$HOME/Library/Caches/pultora-build/Pultora-$VERSION.dmg"

# ビルドの後で止まらないように、証明書と公証の認証情報を先に確かめる
security find-identity -v -p codesigning | grep -q "$IDENTITY" || { echo "証明書がありません: $IDENTITY" >&2; exit 1; }
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null || { echo "公証の認証情報が使えません: $PROFILE" >&2; exit 1; }

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/pultora-release.XXXXXX")"
PULTORA_APP="$STAGE/Pultora.app" PULTORA_SIGN_IDENTITY="$IDENTITY" ./scripts/build.sh
codesign --verify --strict --deep "$STAGE/Pultora.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname Pultora -srcfolder "$STAGE" -format UDZO -ov "$DMG"
codesign --sign "$IDENTITY" --timestamp "$DMG"
# 公証が通らなかったときは、次の stapler が失敗して止まる（理由は notarytool log <id> で見る）
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"

echo "release: $DMG"
