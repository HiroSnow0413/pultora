import SwiftUI

struct ContentView: View {
    @State private var capture = CaptureManager()
    @State private var windowController = WindowController()
    @State private var isOperating = false
    @State private var needsAccessibility = false

    var body: some View {
        VStack(spacing: 0) {
            header
            PreviewView(layer: capture.layer,
                        display: capture.isRunning ? capture.selectedID : nil,
                        isOperating: isOperating) {
                windowController.window = $0
            }
            .frame(minWidth: 240, minHeight: 135)
            .overlay { statusOverlay }
            .overlay {
                // 操作モード中はオレンジの枠で常に分かるようにする
                Rectangle().strokeBorder(Color.orange, lineWidth: 3)
                    .opacity(isOperating ? 1 : 0)
                    .allowsHitTesting(false)
            }
            controls
        }
        .task { await capture.start() }
    }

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
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var controls: some View {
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

            Spacer()

            Button {
                windowController.toggleZoom()
            } label: {
                Label(windowController.isZoomed ? "縮小" : "拡大",
                      systemImage: windowController.isZoomed
                        ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }

            Toggle(isOn: $windowController.isFloating) {
                Label("最前面", systemImage: "pin")
            }
            .toggleStyle(.button)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func setOperating(_ on: Bool) {
        // 入力の送信にはアクセシビリティ許可が要る。無ければシステムのダイアログを出して OFF のまま
        let trusted = !on || AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        needsAccessibility = !trusted
        isOperating = on && trusted
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch capture.state {
        case .running where needsAccessibility:
            VStack(spacing: 8) {
                Text("操作モードにはアクセシビリティの許可が必要です").multilineTextAlignment(.center)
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
