import AppKit
import SwiftUI

/// キャプチャ映像のレイヤーを表示する。所属ウィンドウを `onWindow` で知らせる。
struct PreviewView: NSViewRepresentable {
    let layer: CALayer
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> HostView {
        let view = HostView()
        view.layer = layer        // layer-hosting：view のサイズにレイヤーが追従する
        view.wantsLayer = true
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: HostView, context: Context) {}

    final class HostView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}
