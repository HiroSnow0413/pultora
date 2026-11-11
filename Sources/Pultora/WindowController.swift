import AppKit
import Observation

/// プレビューウィンドウの最前面表示と、ワンタッチ拡大・縮小。
@MainActor @Observable
final class WindowController {
    @ObservationIgnored weak var window: NSWindow? {
        didSet {
            applyLevel()
            if window !== oldValue { observeResize() }
        }
    }

    var isFloating = false {
        didSet { applyLevel() }
    }

    /// 大きく表示しているか。手でサイズを変えたときも、その大きさに合わせて切り替わる
    private(set) var isZoomed = false

    @ObservationIgnored private var savedFrame: NSRect?   // 拡大ボタンで広げる前の位置・サイズ
    @ObservationIgnored private var resizeObserver: NSObjectProtocol?

    // ponytail: 大小の横幅は固定値。設定画面が要るようになったら UserDefaults に出す
    private let normalWidth: CGFloat = 400
    private let zoomedWidth: CGFloat = 900

    func toggleZoom() {
        guard let window, let screen = window.screen else { return }
        let frame: NSRect
        if isZoomed {
            // 拡大ボタンで広げたなら元に戻す。手で広げたなら標準の大きさへ
            frame = savedFrame ?? Self.scaled(window.frame, toWidth: normalWidth, in: screen.visibleFrame)
            savedFrame = nil
        } else {
            savedFrame = window.frame
            frame = Self.scaled(window.frame, toWidth: zoomedWidth, in: screen.visibleFrame)
        }
        isZoomed.toggle()
        window.setFrame(frame, display: true, animate: true)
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

    /// 手でサイズを変え終えたら、大小どちらに近いかでボタンの状態を合わせる
    private func observeResize() {
        resizeObserver.map(NotificationCenter.default.removeObserver)
        resizeObserver = nil
        guard let window else { return }
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didEndLiveResizeNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                self.isZoomed = window.frame.width >= (self.normalWidth + self.zoomedWidth) / 2
            }
        }
    }

    private func applyLevel() {
        window?.level = isFloating ? .floating : .normal
    }
}
