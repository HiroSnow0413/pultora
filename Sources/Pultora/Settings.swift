import SwiftUI

/// 設定の値（UserDefaults）。設定画面と、それを使う側の両方から読む
enum Prefs {
    static let zoomStepKey = "zoomStep", exitPushKey = "exitPush"
    static let defaultZoomStep = 160.0, defaultExitPush = 60.0

    /// 拡大・縮小ボタン1回で変わる横幅（pt）。400pt から、この刻みで大きくなる
    static var zoomStep: CGFloat { value(zoomStepKey, defaultZoomStep) }
    /// 外部画面の端にこれだけ押し当てたらメイン画面へ戻す（pt）。小さいとメニューバーへ素早く動かしただけで戻ってしまう
    static var exitPush: CGFloat { value(exitPushKey, defaultExitPush) }
    /// 応援の Stripe Payment Link（WONDER CREATE のアカウント）。設定画面の「言語」の節に出す
    static let supportURL = URL(string: "https://buy.stripe.com/3cI4gBcpugs8aoZeTd9IQ01")

    private static func value(_ key: String, _ fallback: Double) -> CGFloat {
        CGFloat(UserDefaults.standard.object(forKey: key) as? Double ?? fallback)
    }
}

/// アプリのメニューの「設定…」（⌘,）で開く画面
struct SettingsView: View {
    @AppStorage(Prefs.zoomStepKey) private var zoomStep = Prefs.defaultZoomStep
    @AppStorage(Prefs.exitPushKey) private var exitPush = Prefs.defaultExitPush

    var body: some View {
        Form {
            Section {
                Slider(value: $zoomStep, in: 40...400, step: 40) {
                    Text("拡大・縮小の1段階")
                } minimumValueLabel: { Text("細かく") } maximumValueLabel: { Text("大きく") }
                Text("1回で横幅が \(Int(zoomStep)) pt 変わります（400 pt から）")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Slider(value: $exitPush, in: 20...200, step: 10) {
                    Text("メイン画面に戻る引っかかり")
                } minimumValueLabel: { Text("弱い") } maximumValueLabel: { Text("強い") }
                Text("「直接操作」のとき、外部画面の端にカーソルを \(Int(exitPush)) pt 押し当てるとメイン画面へ戻ります。弱くすると、外部画面のメニューバーや Dock へ素早く動かしただけで戻ってしまいます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("言語") { Text(verbatim: "日本語 / English") }
                Text("Mac の言語設定に合わせて切り替わります。ほかの言語は、ご要望があれば追加します。")
                    .font(.caption).foregroundStyle(.secondary)
                if let url = Prefs.supportURL {
                    Link("Pultora を応援する…", destination: url)
                }
            }
            Section {
                Button("初期値に戻す") {
                    zoomStep = Prefs.defaultZoomStep
                    exitPush = Prefs.defaultExitPush
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize()
    }
}
