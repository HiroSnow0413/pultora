import AppKit
import SwiftUI

/// キャプチャ映像のレイヤーを表示する。所属ウィンドウを `onWindow` で知らせる。
///
/// プレビューをサブモニターへの「入口」として扱う：
/// - 操作モード ON でプレビューにカーソルを入れると、本物のカーソルがサブモニターの同じ位置へ移る。
///   そこから先のクリック・ドラッグ・スクロールは普通のマウス操作として届く。
/// - サブモニターの端にカーソルを押し当てると、プレビューのすぐ外（メイン画面）へ戻る。
///   ウィンドウをつかんだままなら、ウィンドウも一緒にメイン画面へ移す。
/// - 操作中のカーソルはプレビューに直接描く。映像に映るカーソルを待つと遅れて見えるため。
/// - 操作モード OFF のときは、プレビュー上のウィンドウを右クリックでメイン画面へ移せる。
struct PreviewView: NSViewRepresentable {
    let layer: CALayer
    let display: CGDirectDisplayID?   // キャプチャ中のディスプレイ。停止中は nil
    let isOperating: Bool
    let onExitProgress: (CGFloat) -> Void   // 端に押し当てている量（0〜1）
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> HostView {
        let view = HostView()
        view.layer = layer        // layer-hosting：view のサイズにレイヤーが追従する
        view.wantsLayer = true
        layer.masksToBounds = true
        layer.addSublayer(view.cursorLayer)
        view.onWindow = onWindow
        view.onExitProgress = onExitProgress
        return view
    }

    func updateNSView(_ view: HostView, context: Context) {
        view.display = display
        view.isOperating = isOperating
        if !isOperating || display == nil { view.cursorLayer.isHidden = true }
    }

    final class HostView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        var onExitProgress: ((CGFloat) -> Void)?
        var display: CGDirectDisplayID?
        var isOperating = false

        private var exitPush: CGFloat { Prefs.exitPush }   // 設定の「メイン画面に戻る引っかかり」

        private var monitors: [Any] = []
        private var onSub = false              // カーソルがサブモニター上にいる
        private var lastSub = CGPoint.zero     // サブモニター上での最後の位置
        private var push = CGVector.zero
        private var exitProgress: CGFloat = 0
        private var suppressEntry = false      // 戻した位置がプレビュー内だったとき、すぐ入り直さないため
        private var grab: (window: AXUIElement, offset: CGVector, origin: CGPoint)?   // サブモニター上で押したウィンドウ

        let cursorLayer: CALayer = {
            let layer = CALayer()
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "anchorPoint": NSNull(),
                             "contents": NSNull(), "hidden": NSNull()]
            layer.isHidden = true
            return layer
        }()

        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                           owner: self))
        }

        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
            if window == nil {
                monitors.forEach(NSEvent.removeMonitor)
                monitors = []
            } else if monitors.isEmpty {
                installMonitors()
            }
        }

        /// 外部画面が無くて、このウィンドウのある画面そのものを映している。出入りの仕掛けは働かせない
        private var previewsOwnScreen: Bool { display != nil && display == window?.screen?.displayID }

        private func mapping() -> (content: CGRect, display: CGRect)? {
            guard let id = display else { return nil }
            let display = CGDisplayBounds(id)
            return (InputPoster.contentRect(in: bounds, display: display.size), display)
        }

        // MARK: プレビュー → サブモニター

        override func mouseMoved(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard !InputPoster.isOwn(event), !previewsOwnScreen, let map = mapping() else { return }
            // 縁の数 pt はウィンドウのリサイズ用に残す
            guard map.content.insetBy(dx: 4, dy: 4).contains(point) else {
                suppressEntry = false
                return
            }
            guard isOperating, !suppressEntry, NSEvent.pressedMouseButtons == 0 else { return }
            lastSub = InputPoster.displayPoint(for: point, in: map.content, display: map.display)
            onSub = true
            push = .zero
            InputPoster.moveCursor(to: lastSub)
        }

        override func mouseExited(with event: NSEvent) {
            suppressEntry = false
        }

        // MARK: サブモニター → メイン画面

        private func installMonitors() {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .leftMouseDown]
            if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
                MainActor.assumeIsolated { self?.track(event) }
            }) { monitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
                MainActor.assumeIsolated { self?.track(event) }
                return event
            }) { monitors.append(local) }
        }

        private func track(_ event: NSEvent) {
            guard let id = display, !previewsOwnScreen, let cgEvent = event.cgEvent else { return }
            let location = cgEvent.location
            let sub = CGDisplayBounds(id)
            showCursor(at: sub.contains(location) ? location : nil)
            if InputPoster.isOwn(event) {
                if !sub.contains(location) { onSub = false }   // 自分で戻した（デスクトップ切替のあとなど）
                return
            }

            if event.type == .leftMouseDown {
                grab = nil
                if sub.contains(location), let window = WindowMover.window(at: location),
                   let frame = WindowMover.frame(of: window) {
                    grab = (window, CGVector(dx: location.x - frame.minX, dy: location.y - frame.minY), frame.origin)
                }
                return
            }

            if sub.contains(location) {
                if !onSub { onSub = true; push = .zero }
                lastSub = location
                if isOperating, Prefs.cursorSpeed > 1 { speedUp(from: location, by: cgEvent, in: sub) }
                push.dx = InputPoster.edgePush(push.dx, position: location.x, min: sub.minX + 0.5, max: sub.maxX - 1.5,
                                               delta: CGFloat(cgEvent.getIntegerValueField(.mouseEventDeltaX)))
                push.dy = InputPoster.edgePush(push.dy, position: location.y, min: sub.minY + 0.5, max: sub.maxY - 1.5,
                                               delta: CGFloat(cgEvent.getIntegerValueField(.mouseEventDeltaY)))
                report(max(abs(push.dx), abs(push.dy)) / exitPush)
                if abs(push.dx) >= exitPush || abs(push.dy) >= exitPush {
                    leaveSub(toward: CGVector(dx: abs(push.dx) >= exitPush ? (push.dx > 0 ? 1 : -1) : 0,
                                              dy: abs(push.dy) >= exitPush ? (push.dy > 0 ? 1 : -1) : 0))
                }
            } else if onSub {
                // 隣り合う辺を越えて、サブモニターから物理的に出た
                leaveSub(toward: Self.nearestEdge(of: lastSub, in: sub))
            }
        }

        /// 外部画面での動きを設定の倍率まで足す（足した分だけ先へ送る）。端からははみ出さない
        private func speedUp(from location: CGPoint, by event: CGEvent, in sub: CGRect) {
            let extra = Prefs.cursorSpeed - 1
            let target = CGPoint(
                x: min(max(location.x + CGFloat(event.getIntegerValueField(.mouseEventDeltaX)) * extra, sub.minX), sub.maxX - 1),
                y: min(max(location.y + CGFloat(event.getIntegerValueField(.mouseEventDeltaY)) * extra, sub.minY), sub.maxY - 1))
            guard target != location else { return }
            InputPoster.moveCursor(to: target)
            lastSub = target
        }

        /// サブモニター上のカーソルを、プレビューの対応する位置に今の形のまま描く。
        private func showCursor(at location: CGPoint?) {
            guard isOperating, let location, let map = mapping() else {
                cursorLayer.isHidden = true
                return
            }
            let cursor = NSCursor.currentSystem ?? .arrow
            let image = cursor.image
            cursorLayer.contentsScale = image.recommendedLayerContentsScale(window?.backingScaleFactor ?? 2)
            cursorLayer.contents = image.layerContents(forContentsScale: cursorLayer.contentsScale)
            cursorLayer.bounds = CGRect(origin: .zero, size: image.size)
            // hotSpot は画像の左上原点。レイヤーは左下原点
            cursorLayer.anchorPoint = CGPoint(x: cursor.hotSpot.x / image.size.width,
                                              y: 1 - cursor.hotSpot.y / image.size.height)
            cursorLayer.position = InputPoster.previewPoint(for: location, in: map.content, display: map.display)
            cursorLayer.isHidden = false
        }

        /// サブモニター上の最後の位置に対応する、プレビューのすぐ外側へカーソルを戻す。
        private func leaveSub(toward direction: CGVector) {
            onSub = false
            push = .zero
            report(0)
            guard let map = mapping(), let window, let screen = window.screen else { return }
            var point = InputPoster.previewPoint(for: lastSub, in: map.content, display: map.display)
            point.x += direction.dx * 16
            point.y -= direction.dy * 16                  // view は上が +y、CG は下が +y
            suppressEntry = map.content.contains(point)   // 画面端で押し戻されてプレビュー内に落ちた場合
            let visible = WindowMover.cgRect(screen.frame)
            let screenPoint = WindowMover.cgPoint(window.convertPoint(toScreen: convert(point, to: nil)))
            let target = CGPoint(x: min(max(screenPoint.x, visible.minX), visible.maxX - 1),
                                 y: min(max(screenPoint.y, visible.minY), visible.maxY - 1))
            InputPoster.moveCursor(to: target)

            // ウィンドウをつかんだまま出たとき：カーソルに付いてこなかったら Accessibility API で連れてくる。
            // ウィンドウが動いていなければ、文字の範囲選択などのドラッグなので連れてこない
            guard NSEvent.pressedMouseButtons & 1 != 0, let grab, let id = display else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                guard let frame = WindowMover.frame(of: grab.window), frame.origin != grab.origin,
                      CGDisplayBounds(id).contains(CGPoint(x: frame.midX, y: frame.midY)) else { return }
                let cursor = CGEvent(source: nil)?.location ?? target
                WindowMover.setOrigin(grab.window, CGPoint(x: cursor.x - grab.offset.dx, y: cursor.y - grab.offset.dy))
            }
        }

        private func report(_ progress: CGFloat) {
            let progress = min(progress, 1)
            guard progress != exitProgress else { return }
            exitProgress = progress
            onExitProgress?(progress)
        }

        private static func nearestEdge(of point: CGPoint, in rect: CGRect) -> CGVector {
            let edges: [(CGFloat, CGVector)] = [
                (point.x - rect.minX, CGVector(dx: -1, dy: 0)), (rect.maxX - point.x, CGVector(dx: 1, dy: 0)),
                (point.y - rect.minY, CGVector(dx: 0, dy: -1)), (rect.maxY - point.y, CGVector(dx: 0, dy: 1)),
            ]
            return edges.min { $0.0 < $1.0 }!.1
        }

        // MARK: 右クリックでメイン画面へ移す（操作モード OFF のとき）

        override func menu(for event: NSEvent) -> NSMenu? {
            let point = convert(event.locationInWindow, from: nil)
            guard !isOperating, let map = mapping(), map.content.contains(point) else { return nil }
            let menu = NSMenu()
            guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
                menu.addItem(withTitle: String(localized: "ウィンドウを動かすにはアクセシビリティの許可が必要です"), action: nil, keyEquivalent: "")
                return menu
            }
            guard let target = WindowMover.window(at: InputPoster.displayPoint(for: point, in: map.content, display: map.display))
            else { return nil }
            let item = NSMenuItem(title: String(localized: "\(WindowMover.label(of: target))をメイン画面に移動"),
                                  action: #selector(moveToMain(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = target
            menu.addItem(item)
            return menu
        }

        @objc private func moveToMain(_ item: NSMenuItem) {
            guard let object = item.representedObject, CFGetTypeID(object as CFTypeRef) == AXUIElementGetTypeID(),
                  let screen = window?.screen else { return }
            WindowMover.place(object as! AXUIElement, in: WindowMover.cgRect(screen.visibleFrame))
        }
    }
}
