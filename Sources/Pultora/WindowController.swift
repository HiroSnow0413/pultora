import AppKit
import Observation

/// プレビューウィンドウの最前面表示と、段階的な拡大・縮小。
@MainActor @Observable
final class WindowController {
    @ObservationIgnored weak var window: NSWindow? {
        didSet {
            applyLevel()
            if window !== oldValue {
                observeFrame()
                // 前回の位置が復元された後に動かす
                if oldValue == nil, let window { DispatchQueue.main.async { [weak window] in window.map(Self.moveToMainScreen) } }
            }
        }
    }

    var isFloating = false {
        didSet { applyLevel() }
    }

    /// ボタンを押せるか。起動時の復元や手でのリサイズの後も、実際の大きさから決める
    private(set) var canZoomIn = false
    private(set) var canZoomOut = false

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    func zoom(larger: Bool) {
        guard let window, let screen = window.screen else { return }
        if window.styleMask.contains(.fullScreen) {   // 緑のボタンでフルスクリーンにしていたら、縮小で解く
            if !larger { window.toggleFullScreen(nil) }
            return
        }
        guard let frame = Self.zoomed(window.frame, larger: larger, in: screen.visibleFrame, step: Prefs.zoomStep) else { return }
        window.setFrame(frame, display: true, animate: true)
    }

    /// 一段階大きく（小さく）した枠。段階は 400pt から step 刻みの横幅で、いちばん上の次は画面いっぱい。
    /// 手で中途半端な大きさにしていたら、次の段階へ合わせる。もう変えられなければ nil
    nonisolated static func zoomed(_ frame: NSRect, larger: Bool, in visible: NSRect, step: CGFloat) -> NSRect? {
        let widths = Array(stride(from: 400, through: max(400, visible.width), by: max(step, 10)))
        let width = larger ? widths.first { $0 > frame.width + 1 } ?? visible.width
                           : widths.last { $0 < frame.width - 1 }
        guard let width else { return nil }
        let next = scaled(frame, toWidth: width, in: visible)
        return (larger ? next.width > frame.width + 1 : next.width < frame.width - 1) ? next : nil
    }

    /// 縦横比と左上の位置を保ったまま横幅を変える。画面の表示可能領域からはみ出さない。
    nonisolated static func scaled(_ current: NSRect, toWidth width: CGFloat, in visible: NSRect) -> NSRect {
        let scale = min(width / current.width, visible.width / current.width, visible.height / current.height)
        var frame = current
        frame.size = NSSize(width: current.width * scale, height: current.height * scale)
        frame.origin.y = current.maxY - frame.height
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        return frame
    }

    /// 大きさや画面が変わるたび（手でのリサイズ、ボタン、別の画面への移動のどれでも）ボタンの状態を合わせる
    private func observeFrame() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        updateState()
        // 設定で刻みを変えたときも
        observers = [NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification, UserDefaults.didChangeNotification].map {
            NotificationCenter.default.addObserver(forName: $0, object: $0 == UserDefaults.didChangeNotification ? nil : window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateState() }
            }
        }
    }

    private func updateState() {
        guard let window, let visible = window.screen?.visibleFrame else { return }
        let full = window.styleMask.contains(.fullScreen)
        canZoomIn = !full && Self.zoomed(window.frame, larger: true, in: visible, step: Prefs.zoomStep) != nil
        canZoomOut = full || Self.zoomed(window.frame, larger: false, in: visible, step: Prefs.zoomStep) != nil
    }

    /// ウィンドウが外部画面にあれば、メイン画面（メニューバーのある画面）の中央へ移す。起動時と、Dock から開き直したときに呼ぶ。
    /// 外部画面にあると、生徒には見えて先生には見えず、起動しなかったように見える
    static func moveToMainScreen(_ window: NSWindow) {
        guard let main = NSScreen.screens.first, window.screen != main else { return }
        let visible = main.visibleFrame
        let size = scaled(window.frame, toWidth: window.frame.width, in: visible).size
        window.setFrame(NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                               width: size.width, height: size.height), display: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func applyLevel() {
        window?.level = isFloating ? .floating : .normal
    }
}
