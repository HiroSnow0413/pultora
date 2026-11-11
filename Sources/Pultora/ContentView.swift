import SwiftUI

struct ContentView: View {
    @State private var capture = CaptureManager()
    @State private var windowController = WindowController()
    @State private var isOperating = false
    @State private var needsAccessibility = false
    @State private var exitProgress: CGFloat = 0   // 外部画面の端に押し当てている量（1 でメイン画面へ戻る）

    var body: some View {
        VStack(spacing: 0) {
            header
            PreviewView(layer: capture.layer,
                        display: capture.isRunning ? capture.selectedID : nil,
                        isOperating: isOperating,
                        onExitProgress: { exitProgress = $0 }) {
                windowController.window = $0
            }
            .frame(minWidth: 240, minHeight: 135)
            .overlay { statusOverlay }
            .overlay { modeOverlay }
            controls
        }
        .task { await capture.start() }
    }

    /// 上の段：Pultora 自身のこと（表示先、ウィンドウの大きさ、最前面）
    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(capture.isRunning ? Color.green : Color.secondary)
                .frame(width: 8, height: 8)
                .help(capture.isRunning ? "キャプチャ中" : "停止中")
            Picker("表示先", selection: Binding(
                get: { capture.selectedID },
                set: { id in
                    capture.selectedID = id
                    Task { await capture.restartIfRunning() }
                }
            )) {
                ForEach(capture.displays) { display in
                    Text(display.isMain ? "\(display.name)（メイン）" : display.name)
                        .tag(Optional(display.id))
                }
            }
            .labelsHidden()

            group("大きさ") {
                Button { windowController.zoom(larger: false) } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                }
                .help("このウィンドウを一段階小さくする")
                .disabled(!windowController.canZoomOut)
                Button { windowController.zoom(larger: true) } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .help("このウィンドウを一段階大きくする")
                .disabled(!windowController.canZoomIn)
            }

            Toggle(isOn: $windowController.isFloating) {
                Label("最前面", systemImage: "pin")
            }
            .toggleStyle(.button)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    /// 下の段：外部画面への操作
    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button {
                    Task { capture.isRunning ? await capture.stop() : await capture.start() }
                } label: {
                    Label(capture.isRunning ? "停止" : "開始",
                          systemImage: capture.isRunning ? "stop.fill" : "play.fill")
                }
                .disabled(capture.state == .starting)

                Toggle(isOn: Binding(get: { isOperating }, set: setOperating)) {
                    Label("操作", systemImage: "cursorarrow.click")
                }
                .toggleStyle(.button)
                .tint(.orange)
                .help("ON のとき、プレビューにカーソルを入れると外部画面を直接操作できる。外部画面の端に押し当てるとメイン画面へ戻る")

                group("ウィンドウ") {
                    Button("送る", action: sendWindow)
                        .help("ウィンドウの一覧を出し、選んだウィンドウを外部画面へ移す")
                    Button("切り替え", action: cycleWindow)
                        .help("外部画面にあるウィンドウを順番に前に出してアクティブにする")
                }
                .disabled(capture.selectedID == nil)
            }

            HStack(spacing: 12) {
                // 読ませるだけのスクロールなら、操作モードに入らずに済むように
                group("スクロール") {
                    Button { scroll(down: false) } label: { Image(systemName: "chevron.up") }
                        .help("外部画面の中央にあるウィンドウを上へスクロール")
                    Button { scroll(down: true) } label: { Image(systemName: "chevron.down") }
                        .help("外部画面の中央にあるウィンドウを下へスクロール")
                }
                // 外部画面が別のデスクトップに切り替わったとき、トラックパッドのジェスチャーではメイン側が動いてしまうため
                group("デスクトップ") {
                    Button { switchSpace(toRight: false) } label: { Image(systemName: "chevron.left") }
                        .help("外部画面のデスクトップを左へ切り替える")
                    Button { switchSpace(toRight: true) } label: { Image(systemName: "chevron.right") }
                        .help("外部画面のデスクトップを右へ切り替える")
                }
            }
            .disabled(capture.selectedID == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    /// 見出し付きのボタンのまとまり。ControlGroup のボタンは、別のアプリがアクティブでも1回のクリックで効く
    /// （ふつうの Button は1回目のクリックが Pultora をアクティブにするだけで終わる）
    private func group(_ title: String, @ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary).fixedSize()
            ControlGroup { buttons() }.fixedSize()
        }
    }

    private func setOperating(_ on: Bool) {
        guard !on || ensureAccessibility() else { return }
        isOperating = on
        Task { await capture.setOperating(on) }
    }

    private func switchSpace(toRight: Bool) {
        guard let id = capture.selectedID, ensureAccessibility() else { return }
        Task { await InputPoster.switchSpace(on: id, toRight: toRight) }
    }

    private func sendWindow() {
        guard let id = capture.selectedID, ensureAccessibility(),
              let screen = windowController.window?.screen ?? NSScreen.main else { return }
        let name = capture.displays.first { $0.id == id }?.name ?? "外部画面"
        WindowPicker.show(on: screen, display: id, displayName: name)
    }

    private func cycleWindow() {
        guard let id = capture.selectedID, ensureAccessibility() else { return }
        if !WindowMover.cycleWindows(on: id) { NSSound.beep() }   // 外部画面のウィンドウが1つ以下
    }

    private func scroll(down: Bool) {
        guard let id = capture.selectedID, ensureAccessibility() else { return }
        Task { await InputPoster.scroll(on: id, down: down) }
    }

    /// マウスやキーの送信にはアクセシビリティ許可が要る。無ければシステムのダイアログを出す
    private func ensureAccessibility() -> Bool {
        needsAccessibility = !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        return !needsAccessibility
    }

    /// 操作中はオレンジの枠。外部画面の端に押し当てている間は青い枠と、メイン画面へ戻る案内を出す
    private var modeOverlay: some View {
        let leaving = exitProgress > 0.1
        return ZStack {
            Rectangle().strokeBorder(leaving ? Color.blue : Color.orange, lineWidth: 3)
                .opacity(isOperating || leaving ? 1 : 0)
            if leaving {
                VStack(spacing: 6) {
                    Text("このまま押すとメイン画面に戻ります")
                    ProgressView(value: exitProgress).frame(width: 160)
                }
                .padding(10)
                .background(.black.opacity(0.7), in: .rect(cornerRadius: 8))
                .foregroundStyle(.white)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch capture.state {
        case .running where needsAccessibility:
            VStack(spacing: 8) {
                Text("外部画面の操作にはアクセシビリティの許可が必要です").multilineTextAlignment(.center)
                Button("システム設定を開く") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
            .padding()
            .background(.black.opacity(0.7), in: .rect(cornerRadius: 8))
            .foregroundStyle(.white)
        case .running:
            EmptyView()
        case .starting:
            ProgressView().controlSize(.small)
        case .idle:
            Text("停止中").foregroundStyle(.secondary)
        case .error(let message):
            VStack(spacing: 8) {
                Text(message).multilineTextAlignment(.center)
                if capture.needsPermission {
                    Text("システム設定の「画面収録」で Pultora をオンにして、アプリを再起動してください。")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                    Button("システム設定を開く") {
                        NSWorkspace.shared.open(URL(string:
                            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding()
        }
    }
}
