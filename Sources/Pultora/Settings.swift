import SwiftUI

/// 設定の値（UserDefaults）。設定画面と、それを使う側の両方から読む
enum Prefs {
    static let zoomStepKey = "zoomStep", exitPushKey = "exitPush", cursorSpeedKey = "cursorSpeed"
    static let defaultZoomStep = 160.0, defaultExitPush = 40.0, defaultCursorSpeed = 1.5

    /// 拡大・縮小ボタン1回で変わる横幅（pt）。400pt から、この刻みで大きくなる
    static var zoomStep: CGFloat { value(zoomStepKey, defaultZoomStep) }
    /// 外部画面の端にこれだけ押し当てたらメイン画面へ戻す（pt）。小さいとメニューバーへ素早く動かしただけで戻ってしまう
    static var exitPush: CGFloat { min(value(exitPushKey, defaultExitPush), 100) }   // 以前の上限 200 で保存した値も 100 まで
    /// 直接操作のとき、外部画面でのカーソルの動きを何倍にするか。実寸だとプレビュー上では縮んで遅く見えるため
    static var cursorSpeed: CGFloat { value(cursorSpeedKey, defaultCursorSpeed) }
    /// 応援の Stripe Payment Link（WONDER CREATE のアカウント）。設定画面の「言語」の節に出す
    static let supportURL = URL(string: "https://buy.stripe.com/3cI4gBcpugs8aoZeTd9IQ01")

    /// アプリだけの表示言語（"ja" / "en"）。"" は Mac の設定に合わせる。
    /// システム設定の「アプリごとの言語」と同じく、このアプリの AppleLanguages に書く。効くのは次の起動から
    static var language: String {
        get {
            let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
            return (domain["AppleLanguages"] as? [String])?.first ?? ""
        }
        set {
            if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
            else { UserDefaults.standard.set([newValue], forKey: "AppleLanguages") }
        }
    }

    /// 言語を変えたあと、新しいプロセスを起こしてから自分を終える
    @MainActor static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
            guard error == nil else { return }   // 新しいほうが起動できなければ、こちらを残す
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    private static func value(_ key: String, _ fallback: Double) -> CGFloat {
        CGFloat(UserDefaults.standard.object(forKey: key) as? Double ?? fallback)
    }
}

/// アプリのメニューの「設定…」（⌘,）で開く画面
struct SettingsView: View {
    @AppStorage(Prefs.zoomStepKey) private var zoomStep = Prefs.defaultZoomStep
    @AppStorage(Prefs.exitPushKey) private var exitPush = Prefs.defaultExitPush
    @AppStorage(Prefs.cursorSpeedKey) private var cursorSpeed = Prefs.defaultCursorSpeed
    @State private var language = Prefs.language
    @State private var launchedLanguage = Prefs.language
    @State private var relaunching = false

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
                Slider(value: $exitPush, in: 20...100, step: 10) {
                    Text("メイン画面に戻る引っかかり")
                } minimumValueLabel: { Text("弱い") } maximumValueLabel: { Text("強い") }
                Text("「直接操作」のとき、外部画面の端にカーソルを \(Int(exitPush)) pt 押し当てるとメイン画面へ戻ります。弱くすると、外部画面のメニューバーや Dock へ素早く動かしただけで戻ってしまいます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Slider(value: $cursorSpeed, in: 1...3, step: 0.25) {
                    Text("外部画面でのカーソルの速さ")
                } minimumValueLabel: { Text("実寸") } maximumValueLabel: { Text("速い") }
                Text("「直接操作」のとき、外部画面のカーソルを Mac の設定の \(cursorSpeed.formatted(.number.precision(.fractionLength(0...2)))) 倍の速さで動かします。プレビューは縮小して映すので、実寸のままだと遅く見えます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Picker("言語", selection: $language) {
                    Text("Mac の設定に合わせる").tag("")
                    Text(verbatim: "日本語").tag("ja")
                    Text(verbatim: "English").tag("en")
                }
                .onChange(of: language) { Prefs.language = language }
                if language != launchedLanguage {
                    Button("Pultora を再起動して切り替える") {
                        relaunching = true   // 連打で2つ起動しないように
                        Prefs.relaunch()
                    }
                    .disabled(relaunching)
                }
                Text("ほかの言語は、応援のときに希望の言語を書いてください。要望の多い言語から追加を考えます。")
                    .font(.caption).foregroundStyle(.secondary)
                if let url = Prefs.supportURL {
                    Link("Pultora を応援する…", destination: url)
                }
            }
            Section {
                Button("初期値に戻す") {
                    zoomStep = Prefs.defaultZoomStep
                    exitPush = Prefs.defaultExitPush
                    cursorSpeed = Prefs.defaultCursorSpeed
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize()
    }
}
