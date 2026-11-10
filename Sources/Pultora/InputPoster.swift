import AppKit

/// プレビューと外部ディスプレイの座標変換と、カーソル移動イベントの送信。
enum InputPoster {
    /// 自分が送ったイベントの目印。監視側で拾っても無視する
    static let marker: Int64 = 0x50554C54   // "PULT"

    static func isOwn(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == marker
    }

    // MARK: 座標変換

    /// アスペクト比維持で表示されたときの、映像部分の矩形（余白を除く）。
    static func contentRect(in bounds: CGRect, display: CGSize) -> CGRect {
        let scale = min(bounds.width / display.width, bounds.height / display.height)
        let size = CGSize(width: display.width * scale, height: display.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    /// プレビュー座標（AppKit：左下原点）→ グローバル座標（CG：メイン画面左上原点、pt）。範囲外は端に寄せる。
    static func displayPoint(for point: CGPoint, in content: CGRect, display: CGRect) -> CGPoint {
        let nx = min(max((point.x - content.minX) / content.width, 0), 1)
        let ny = min(max((content.maxY - point.y) / content.height, 0), 1)
        return CGPoint(x: min(display.minX + nx * display.width, display.maxX - 1),
                       y: min(display.minY + ny * display.height, display.maxY - 1))
    }

    /// displayPoint の逆。外部ディスプレイ上の点 → プレビュー座標。
    static func previewPoint(for point: CGPoint, in content: CGRect, display: CGRect) -> CGPoint {
        CGPoint(x: content.minX + (point.x - display.minX) / display.width * content.width,
                y: content.maxY - (point.y - display.minY) / display.height * content.height)
    }

    /// 画面の端に押し当てている量を1軸ぶん累積する。端から離れたら 0 に戻す。
    static func edgePush(_ accumulated: CGFloat, position: CGFloat, min: CGFloat, max: CGFloat, delta: CGFloat) -> CGFloat {
        if position <= min, delta < 0 { return accumulated + delta }
        if position >= max, delta > 0 { return accumulated + delta }
        return 0
    }

    // MARK: 送信

    /// カーソルを移す。ボタンを押したままならドラッグとして送り、つかんでいるウィンドウが付いてくるようにする。
    static func moveCursor(to point: CGPoint) {
        let buttons = NSEvent.pressedMouseButtons
        let (type, button): (CGEventType, CGMouseButton) =
            buttons & 1 != 0 ? (.leftMouseDragged, .left)
            : buttons & 2 != 0 ? (.rightMouseDragged, .right)
            : (.mouseMoved, .left)
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                  mouseCursorPosition: point, mouseButton: button) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cghidEventTap)
    }
}
