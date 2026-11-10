import AppKit
import Observation

/// プレビューウィンドウの最前面表示と、ワンタッチ拡大・縮小。
@MainActor @Observable
final class WindowController {
    @ObservationIgnored weak var window: NSWindow? {
        didSet { applyLevel() }
    }

    var isFloating = false {
        didSet { applyLevel() }
    }

    /// 拡大前の位置・サイズ。nil なら縮小状態。
    private(set) var savedFrame: NSRect?
    var isZoomed: Bool { savedFrame != nil }

    // ponytail: 拡大後の横幅は固定値。設定画面が要るようになったら UserDefaults に出す
    private let zoomedWidth: CGFloat = 900

    func toggleZoom() {
        guard let window, let screen = window.screen else { return }
        if let saved = savedFrame {
            savedFrame = nil
            window.setFrame(saved, display: true, animate: true)
            return
        }
        let current = window.frame
        let visible = screen.visibleFrame
        // 縦横比を保ったまま横幅 900pt へ。画面の表示可能領域からはみ出さない
        let scale = min(zoomedWidth / current.width, visible.width / current.width, visible.height / current.height)
        guard scale > 1 else { return }   // すでに十分大きい

        savedFrame = current
        var frame = current
        frame.size = NSSize(width: current.width * scale, height: current.height * scale)
        frame.origin.y = current.maxY - frame.height   // 左上を固定して広げる
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        window.setFrame(frame, display: true, animate: true)
    }

    private func applyLevel() {
        window?.level = isFloating ? .floating : .normal
    }
}
