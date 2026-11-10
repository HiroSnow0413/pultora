import AppKit

/// プレビュー上の操作を、外部ディスプレイへの CGEvent に変換して送る。
/// 送信後はカーソルを元の位置（プレビュー上）に戻す。
enum InputPoster {
    private static let queue = DispatchQueue(label: "jp.wondercreate.pultora.input")
    /// 自分が送ったイベントの目印。プレビューに戻ってきても再送しない（無限ループ防止）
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

    // MARK: 送信

    static func click(at point: CGPoint, count: Int) {
        let back = cursorLocation()
        queue.async {
            post(.leftMouseDown, at: point, clickState: count)
            post(.leftMouseUp, at: point, clickState: count)
            post(.mouseMoved, at: back)
        }
    }

    /// ボタンを離した後にまとめて送る（押している最中に送ると実マウスと衝突するため）。
    static func drag(from start: CGPoint, to end: CGPoint) {
        let back = cursorLocation()
        queue.async {
            post(.leftMouseDown, at: start)
            usleep(50_000)
            let steps = 12
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                post(.leftMouseDragged, at: CGPoint(x: start.x + (end.x - start.x) * t,
                                                    y: start.y + (end.y - start.y) * t))
                usleep(15_000)
            }
            post(.leftMouseUp, at: end)
            post(.mouseMoved, at: back)
        }
    }

    static func scroll(at point: CGPoint, dx: CGFloat, dy: CGFloat, precise: Bool) {
        let back = cursorLocation()
        queue.async {
            // スクロールはカーソル下のウィンドウに届くので、一瞬カーソルを移す
            post(.mouseMoved, at: point)
            // ponytail: 0.5px 未満の微小スクロールは丸めで消える。気になったら端数を持ち越す
            if let event = CGEvent(scrollWheelEvent2Source: nil, units: precise ? .pixel : .line,
                                   wheelCount: 2, wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0) {
                event.location = point
                event.setIntegerValueField(.eventSourceUserData, value: marker)
                event.post(tap: .cghidEventTap)
            }
            post(.mouseMoved, at: back)
        }
    }

    private static func cursorLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private static func post(_ type: CGEventType, at point: CGPoint, clickState: Int = 1) {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                  mouseCursorPosition: point, mouseButton: .left) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cghidEventTap)
    }
}
