# Pultora（仮称）

教壇から振り返らずに、生徒側の HDMI モニター（拡張ディスプレイ）を Mac のメイン画面で確認・操作するための macOS アプリ。

- 外部ディスプレイをリアルタイムで小さくプレビュー
- ボタン1つで拡大・縮小（元の位置とサイズに戻る）
- 最前面表示の ON/OFF

設計と開発計画は [docs/Pultora_設計書_開発計画書.md](docs/Pultora_設計書_開発計画書.md) を参照。

## 動作環境

- macOS 15 以降
- Xcode（Swift 6）

## ビルド

```sh
./scripts/build.sh
```

`~/Applications/Pultora.app` ができる。署名には「Apple Development」証明書を使う。別の証明書を使うときは `PULTORA_SIGN_IDENTITY` で指定する。

## 初回起動

1. Pultora を開くと「画面収録」の許可を求められるので許可する。
2. システム設定 > プライバシーとセキュリティ > 画面収録とシステムオーディオ録音 で Pultora をオンにする。
3. Pultora を再起動する。

## ライセンス

MIT
