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
            .frame(minWidth: 360, minHeight: 135)   // 下のバーが収まる幅
            .overlay { statusOverlay }
            .overlay { modeOverlay }
            controls
        }
        .task { await capture.start() }
    }

    /// 上の段：何を映しているか（表示先と、その開始・停止）と、このウィンドウを手前に出すか
    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(capture.isRunning ? Color.green : Color.secondary)
                .frame(width: 8, height: 8)
                .help(capture.isRunning ? "プレビュー中" : "停止中")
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
            .help("プレビューする画面")

            Button {
                Task { capture.isRunning ? await capture.stop() : await capture.start() }
            } label: {
                Label(capture.isRunning ? "停止" : "開始",
                      systemImage: capture.isRunning ? "stop.fill" : "play.fill")
            }
            .help(capture.isRunning ? "プレビューを止める" : "プレビューを始める")
            .disabled(capture.state == .starting)

            Toggle(isOn: $windowController.isFloating) {
                Label("最前面", systemImage: "pin")
            }
            .toggleStyle(.button)
            .help("このウィンドウを、ほかのウィンドウより常に手前に出す")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    /// 下のバー：Zoom の会議画面のように、アイコンの下に名前を出して1列に並べる。
    /// 左から 直接操作 → ウィンドウ → スクロール → デスクトップ、右端にこのウィンドウの大きさ
    private var controls: some View {
        let noDisplay = capture.selectedID == nil
        return ClickThrough {
            HStack(alignment: .top, spacing: 2) {   // まとまりの間は Spacer で空け、広いときは均等に散らす
                BarItem("直接操作") {
                    BarButton(name: "直接操作", symbol: "cursorarrow.click", isOn: isOperating,
                              help: "ON のとき、プレビューにカーソルを入れると外部画面をそのままクリック・ドラッグできる。外部画面の端に押し当てるとメイン画面へ戻る") {
                        setOperating(!isOperating)
                    }
                }
                Spacer(minLength: 6)
                BarItem("送る…") {
                    BarButton(name: "ウィンドウを送る", symbol: "macwindow.on.rectangle",
                              help: "ウィンドウの一覧を出し、選んだウィンドウを外部画面へ移す", action: sendWindow)
                }
                .disabled(noDisplay)
                BarItem("切り替え") {
                    BarButton(name: "ウィンドウを切り替え", symbol: "rectangle.2.swap",
                              help: "外部画面にあるウィンドウを順番に前に出してアクティブにする", action: cycleWindow)
                }
                .disabled(noDisplay)
                Spacer(minLength: 6)
                // 読ませるだけのスクロールなら、直接操作に入らずに済むように
                BarItem("スクロール") {
                    BarButton(name: "上へスクロール", symbol: "chevron.up",
                              help: "外部画面の中央にあるウィンドウを上へスクロール") { scroll(down: false) }
                    BarButton(name: "下へスクロール", symbol: "chevron.down",
                              help: "外部画面の中央にあるウィンドウを下へスクロール") { scroll(down: true) }
                }
                .disabled(noDisplay)
                Spacer(minLength: 6)
                // 抜き挿しで外部画面が別のデスクトップになったとき用。左右に順に送ると途中のデスクトップが映るので、一覧から選ぶ
                BarItem("デスクトップ…") {
                    BarButton(name: "デスクトップを選ぶ", symbol: "squares.below.rectangle",
                              help: "外部画面のデスクトップを一覧にし、選んだものに切り替える", action: showSpaces)
                }
                .disabled(noDisplay)
                Spacer(minLength: 6)
                BarItem("大きさ") {
                    BarButton(name: "縮小", symbol: "minus", help: "このウィンドウを一段階小さくする") {
                        windowController.zoom(larger: false)
                    }
                    .disabled(!windowController.canZoomOut)
                    BarButton(name: "拡大", symbol: "plus", help: "このウィンドウを一段階大きくする") {
                        windowController.zoom(larger: true)
                    }
                    .disabled(!windowController.canZoomIn)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setOperating(_ on: Bool) {
        guard !on || ensureAccessibility() else { return }
        isOperating = on
        Task { await capture.setOperating(on) }
    }

    /// 外部画面のデスクトップだけをメニューにする（メイン画面のものは出さない）
    private func showSpaces() {
        guard let id = capture.selectedID, ensureAccessibility() else { return }
        guard let (spaces, current) = Spaces.list(on: id), !spaces.isEmpty else { NSSound.beep(); return }
        let name = capture.displays.first { $0.id == id }?.name ?? "外部画面"
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "「\(name)」のデスクトップ"))
        var number = 0
        for space in spaces {
            if space.isDesktop { number += 1 }
            let title = space.isDesktop ? "デスクトップ \(number)" : "フルスクリーン：\(space.apps.first ?? "アプリ")"
            let item = ActionItem(title) { Task { await Spaces.show(space, on: id) } }
            item.subtitle = space.apps.isEmpty ? "ウィンドウなし" : space.apps.joined(separator: "、")
            item.state = space.id == current ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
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

/// バーの1項目：ボタン（1つか2つ）の下に名前
private struct BarItem<Buttons: View>: View {
    let title: String
    let buttons: Buttons
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, @ViewBuilder buttons: () -> Buttons) {
        self.title = title
        self.buttons = buttons()
    }

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 0) { buttons }
            Text(title).font(.system(size: 11)).foregroundStyle(isEnabled ? .secondary : .tertiary).fixedSize()
        }
        .frame(minWidth: 48)
    }
}

/// アイコンだけのボタン。名前は読み上げとツールチップに使う
private struct BarButton: View {
    let name: String
    let symbol: String
    var isOn = false
    let help: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 24)
                .foregroundStyle(isOn ? Color.white : isEnabled ? Color.primary : Color.secondary.opacity(0.5))
                .background(isOn ? Color.orange : isHovered && isEnabled ? Color.primary.opacity(0.1) : .clear,
                            in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(name)
        .help(help)
    }
}

/// 選ばれたら handler を呼ぶメニュー項目
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}

/// 中のボタンが、別のアプリがアクティブなときでも1回のクリックで効くようにする。
/// （SwiftUI のふつうのボタンは、1回目のクリックが Pultora をアクティブにするだけで終わる）
private struct ClickThrough<Content: View>: NSViewRepresentable {
    @ViewBuilder let content: Content

    final class Host: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func makeNSView(context: Context) -> Host { Host(rootView: content) }
    func updateNSView(_ view: Host, context: Context) { view.rootView = content }
}
