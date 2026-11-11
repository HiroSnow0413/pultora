<p align="center"><img src="images/banner.png" alt="Pultora：振り返らずに、生徒の画面を。"></p>

# <img src="images/icon.png" width="40" align="top" alt=""> Pultora（仮称）

教壇から振り返らずに、生徒側の HDMI モニター（拡張ディスプレイ）を Mac のメイン画面で確認・操作するための macOS アプリ。

<p align="center"><img src="images/scene.png" width="720" alt="講師は手元の Mac の小さなプレビューで、背後の生徒用モニターを確認する"></p>

- 外部ディスプレイをリアルタイムで小さくプレビュー
- 拡大・縮小ボタンで、ウィンドウの大きさを段階的に変える（400 → 560 → 720 → 900 → 1200 → 画面いっぱい）
- 最前面表示の ON/OFF
- 操作モード：プレビューにカーソルを入れると外部画面をそのまま操作できる
- 「ウィンドウ：送る」：ウィンドウの一覧から選んで外部画面へ移す
- 「ウィンドウ：切り替え」：外部画面にあるウィンドウを順番に前に出してアクティブにする
- 外部画面の中央のウィンドウをスクロールするボタン（操作モードにしなくてよい）
- 外部画面のデスクトップを左右に切り替えるボタン（Mission Control の「左/右の操作スペースに移動」⌃←/⌃→ を使うので、キーボード設定でオフにしていると効かない）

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

## 外部モニターなしで試す（開発用）

仮想ディスプレイを作るツールを用意している。中身は Pultora を通してしか見えないので、教室で背後のモニターが見えない状況を再現できる。

```sh
clang -fobjc-arc -framework Foundation -framework CoreGraphics scripts/virtual-display.m -o ~/Library/Caches/pultora-build/virtual-display
~/Library/Caches/pultora-build/virtual-display        # 1920x1080。Ctrl+C で消える
```

Pultora の表示先メニューで「Pultora Test Display」を選ぶ。ウィンドウをメイン画面の端から外へドラッグすると、仮想ディスプレイに移せる。macOS の非公開 API（CGVirtualDisplay）を使うので、アプリ本体には組み込まない。

## アイコン・画像素材

- `python3 scripts/gen-image.py icon banner scene` で Gemini API（nano-banana）から作り直せる。API キーは `~/.gemini_tmp_key` に置く。
- `images/icon_source.png` を差し替えたら `python3 scripts/make-icon.py` で `Resources/AppIcon.icns` と `images/icon.png` を作り直す。

## ライセンス

MIT
