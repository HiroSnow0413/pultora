import AppKit
import SwiftUI

/// キャプチャ映像のレイヤーを表示する。所属ウィンドウを `onWindow` で知らせる。
/// `targetDisplay` が入っているとき（操作モード ON）は、クリック・ドラッグ・スクロールをそのディスプレイへ送る。
struct PreviewView: NSViewRepresentable {
    let layer: CALayer
    let targetDisplay: CGDirectDisplayID?
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> HostView {
        let view = HostView()
        view.layer = layer        // layer-hosting：view のサイズにレイヤーが追従する
        view.wantsLayer = true
        layer.addSublayer(view.dragLine)
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: HostView, context: Context) {
        view.targetDisplay = targetDisplay
    }

    final class HostView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        var targetDisplay: CGDirectDisplayID?
        let dragLine = CAShapeLayer()
        private var dragStart: CGPoint?
        // ダブルクリック判定は自前で行う（送ったクリックが間に入ると macOS の判定が 1 に戻るため）
        private var lastClick: (time: TimeInterval, point: CGPoint, count: Int)?

        override init(frame: NSRect) {
            super.init(frame: frame)
            dragLine.strokeColor = NSColor.systemOrange.cgColor
            dragLine.lineWidth = 2
            dragLine.lineDashPattern = [6, 4]
            dragLine.actions = ["path": NSNull(), "bounds": NSNull(), "position": NSNull()]
        }

        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }

        // 操作モード中は、非アクティブでも1回目のクリックから送る
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { targetDisplay != nil }
        override var mouseDownCanMoveWindow: Bool { targetDisplay == nil }

        private func mapping() -> (content: CGRect, display: CGRect)? {
            guard let id = targetDisplay else { return nil }
            let display = CGDisplayBounds(id)
            return (InputPoster.contentRect(in: bounds, display: display.size), display)
        }

        override func mouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard !InputPoster.isOwn(event), let map = mapping(), map.content.contains(point)
            else { return super.mouseDown(with: event) }
            dragStart = point
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = dragStart else { return super.mouseDragged(with: event) }
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: convert(event.locationInWindow, from: nil))
            dragLine.frame = bounds
            dragLine.path = path
        }

        override func mouseUp(with event: NSEvent) {
            guard let start = dragStart else { return super.mouseUp(with: event) }
            dragStart = nil
            dragLine.path = nil
            guard let map = mapping() else { return }
            let end = convert(event.locationInWindow, from: nil)
            let from = InputPoster.displayPoint(for: start, in: map.content, display: map.display)
            if hypot(end.x - start.x, end.y - start.y) < 4 {
                var count = 1
                if let last = lastClick, event.timestamp - last.time < NSEvent.doubleClickInterval,
                   hypot(start.x - last.point.x, start.y - last.point.y) < 4 {
                    count = last.count + 1
                }
                lastClick = (event.timestamp, start, count)
                InputPoster.click(at: from, count: count)
            } else {
                InputPoster.drag(from: from, to: InputPoster.displayPoint(for: end, in: map.content, display: map.display))
            }
        }

        override func scrollWheel(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard !InputPoster.isOwn(event), let map = mapping(), map.content.contains(point)
            else { return super.scrollWheel(with: event) }
            InputPoster.scroll(at: InputPoster.displayPoint(for: point, in: map.content, display: map.display),
                               dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
                               precise: event.hasPreciseScrollingDeltas)
        }
    }
}
