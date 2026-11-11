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

    /// 大きい方の表示か（ボタンの表示用）。起動時の復元や手でのリサイズの後も、実際の大きさから決める
    private(set) var isZoomed = false

    @ObservationIgnored private var restore: (frame: NSRect, zoomedWidth: CGFloat)?   // 拡大ボタンで広げる前の位置・サイズ
    @ObservationIgnored private var resizeObserver: NSObjectProtocol?

    // ponytail: 大小の横幅は固定値。設定画面が要るようになったら UserDefaults に出す
    nonisolated static let normalWidth: CGFloat = 400
    nonisolated static let zoomedWidth: CGFloat = 900

    func toggleZoom() {
        guard let window, let screen = window.screen else { return }
        if window.styleMask.contains(.fullScreen) {   // 緑のボタンでフルスクリーンにしていたら、まずそれを解く
            window.toggleFullScreen(nil)
            return
        }
        let sizes = Self.sizes(of: window.frame, in: screen.visibleFrame)
        if sizes.isZoomed {
            // 拡大ボタンで広げたままなら元の位置・サイズへ。手で大きさを変えていたら小さい方へ
            let target = restore.flatMap { abs(window.frame.width - $0.zoomedWidth) < 2 ? $0.frame : nil } ?? sizes.small
            restore = nil
            window.setFrame(target, display: true, animate: true)
        } else {
            let before = window.frame
            window.setFrame(sizes.large, display: true, animate: true)
            restore = (before, window.frame.width)
        }
    }

    /// 今の枠から、小さい方・大きい方の枠と、いまどちらに近いかを求める。
    nonisolated static func sizes(of frame: NSRect, in visible: NSRect) -> (small: NSRect, large: NSRect, isZoomed: Bool) {
        let small = scaled(frame, toWidth: normalWidth, in: visible)
        let large = scaled(frame, toWidth: zoomedWidth, in: visible)
        return (small, large, abs(frame.width - large.width) < abs(frame.width - small.width))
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

    /// サイズが変わるたび（手でのリサイズ、ボタン、システムによる変更のどれでも）ボタンの表示を合わせる
    private func observeResize() {
        resizeObserver.map(NotificationCenter.default.removeObserver)
        resizeObserver = nil
        guard let window else { return }
        updateState()
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateState() }
        }
    }

    private func updateState() {
        guard let window, let screen = window.screen else { return }
        isZoomed = Self.sizes(of: window.frame, in: screen.visibleFrame).isZoomed
    }

    private func applyLevel() {
        window?.level = isFloating ? .floating : .normal
    }
}
