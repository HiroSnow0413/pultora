<p align="center"><img src="images/banner.png" alt="Pultora：振り返らずに、生徒の画面を。"></p>

# <img src="images/icon.png" width="40" align="top" alt=""> Pultora

教壇から振り返らずに、生徒側の HDMI モニター（拡張ディスプレイ）を Mac のメイン画面で確認・操作するための macOS アプリ。

<p align="center"><img src="images/scene.png" width="720" alt="講師は手元の Mac の小さなプレビューで、背後の生徒用モニターを確認する"></p>

- 外部ディスプレイをリアルタイムで小さくプレビュー
- 拡大・縮小ボタンで、ウィンドウの大きさを段階的に変える（初期値は 400 → 560 → 720 → … → 画面いっぱい）
- 最前面表示の ON/OFF
- 「直接操作」：プレビューにカーソルを入れると外部画面をそのまま操作できる
- 「送る…」：ウィンドウの一覧から選んで外部画面へ移す
- 「切り替え」：外部画面にあるウィンドウを順番に前に出してアクティブにする
- 外部画面の中央のウィンドウをスクロールするボタン（直接操作にしなくてよい）
- 「画面一覧」：外部画面のデスクトップだけを「送る…」と同じ一覧にし（縮小画像とアプリ名つき）、選んだものへ直接切り替える。途中のデスクトップは映さない
- HDMI を抜くとプレビューを止め、挿し直すと自動で外部画面を映し直す（外部画面なしで起動して後から挿したときも切り替わる）
- 設定（⌘,）：拡大・縮小の1段階の幅、外部画面からメイン画面に戻るときの引っかかりの強さ（初期値 40pt）、直接操作のときのカーソルの速さ（初期値 1.5 倍。プレビューは縮小して映すので、実寸だと遅く見える）
- 日本語・英語（設定で選べる。初期値は Mac の言語設定に合わせる。訳は `Resources/en.lproj/Localizable.strings`）。ほかの言語は、応援のときにもらった要望の多いものから足す

Pultora は無料です。役に立ったら [Pultora を応援する](https://buy.stripe.com/3cI4gBcpugs8aoZeTd9IQ01)（株式会社 WONDER CREATE が Stripe で受け付けます。[特定商取引法に基づく表記](https://wonder-create.jp/legal/transactions/)）。

## ダウンロード

1. [最新版のページ](https://github.com/HiroSnow0413/pultora/releases/latest) から `Pultora-（バージョン）.dmg` をダウンロードして開く。
2. Pultora を「Applications」（アプリケーション）フォルダにドラッグする。
3. アプリケーションフォルダの Pultora を開き、下の「初回起動」に進む。

## 動作環境

> [!NOTE]
> 「画面一覧」は、macOS の公開されていない仕組みを使っています。macOS のアップデートで動かなくなることがあります。そのときも Pultora は起動し、「画面一覧」以外の機能は使えます。

- macOS 15 以降
- Apple シリコンまたは Intel の Mac（Intel の実機ではまだ試していない）

## 初回起動

1. Pultora を開くと「画面収録」の許可を求められるので許可する。
2. システム設定 > プライバシーとセキュリティ > 画面収録とシステムオーディオ録音 で Pultora をオンにする。
3. Pultora を再起動する。
4. 「直接操作」や「送る…」などを初めて使うと「アクセシビリティ」の許可を求められるので、システム設定 > プライバシーとセキュリティ > アクセシビリティ で Pultora をオンにする。プレビューを見るだけなら要らない。

## ビルド

自分でビルドするときだけ必要な手順。Xcode（Swift 6）を使う。

```sh
./scripts/build.sh
```

`~/Applications/Pultora.app` ができる（Apple シリコンと Intel の両方向け。Intel の実機では未確認）。署名には「Developer ID Application」証明書を使う。別の証明書を使うときは、名前を `PULTORA_SIGN_IDENTITY` で指定する（例：`PULTORA_SIGN_IDENTITY="Apple Development" ./scripts/build.sh`）。

配布用の DMG は `./scripts/release.sh` で作る（署名、Apple の公証、公証結果の添付まで）。先に必要なものは、スクリプトの先頭に書いてある。

設計と開発計画は [docs/Pultora_設計書_開発計画書.md](docs/Pultora_設計書_開発計画書.md) を参照。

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

ソースコードは [MIT ライセンス](LICENSE) です。

ただし「Pultora」の名前とアイコン・画像（`images/`、`Resources/AppIcon.icns`）は MIT の対象外です。改造版を配るときは、別の名前とアイコンにしてください。

The source code is licensed under the [MIT License](LICENSE). The name "Pultora" and its icon and images (`images/`, `Resources/AppIcon.icns`) are not covered by the license; please use a different name and icon for modified versions.
