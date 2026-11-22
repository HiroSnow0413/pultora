import AppKit
import ScreenCaptureKit

/// 「画面一覧」：外部画面のデスクトップだけを「送る…」と同じ一覧にし、選んだものへ切り替える。
/// 映っていないデスクトップは外部画面に出さずに撮れないので、そこにあるウィンドウを1枚ずつ撮って並べ直した絵にする。
enum SpacePicker {
    @MainActor static func show(on screen: NSScreen, display: CGDirectDisplayID, displayName: String) {
        guard let (spaces, current) = Spaces.list(on: display), !spaces.isEmpty else { NSSound.beep(); return }
        OverlayPicker.show(on: screen, title: String(localized: "「\(displayName)」に映す画面を選んでください"),
                           emptyText: String(localized: "画面がありません")) { picker in
            var number = 0
            picker.items = spaces.map { space in
                if space.isDesktop { number += 1 }
                let isCurrent = space.id == current
                let app = space.apps.first ?? String(localized: "アプリ")
                let name = space.isDesktop ? String(localized: "画面 \(number)") : String(localized: "フルスクリーン：\(app)")
                return OverlayPicker.Item(id: space.id, label: isCurrent ? String(localized: "\(name)（いま映っている）") : name,
                                          detail: space.apps.isEmpty ? String(localized: "ウィンドウなし")
                                                                     : space.apps.formatted(.list(type: .and, width: .narrow)),
                                          isCurrent: isCurrent) {
                    if !isCurrent { Task { await Spaces.show(space, on: display) } }
                }
            }
            picker.isLoading = false

            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return }
            let bounds = CGDisplayBounds(display)
            guard bounds.width > 0, bounds.height > 0 else { return }   // 読み込み中にケーブルが抜けた
            for space in spaces {
                if space.id == current, let scDisplay = content.displays.first(where: { $0.displayID == display }) {
                    let filter = SCContentFilter(display: scDisplay, excludingWindows: [])
                    picker.setThumbnail(await OverlayPicker.capture(filter, size: bounds.size), for: space.id)
                } else {
                    picker.setThumbnail(await composite(space.id, in: bounds, windows: content.windows), for: space.id)
                }
            }
        }
    }

    /// デスクトップのウィンドウを奥から順に、画面上の位置どおりに灰色の地へ描く。
    @MainActor private static func composite(_ space: Int, in bounds: CGRect, windows: [SCWindow]) async -> CGImage? {
        let scale = 480 / max(bounds.width, bounds.height)
        guard let context = CGContext(data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(gray: 0.22, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        for window in Spaces.windows(in: space).reversed() {
            guard let scWindow = windows.first(where: { $0.windowID == window.id }),
                  let image = await OverlayPicker.capture(SCContentFilter(desktopIndependentWindow: scWindow),
                                                          size: window.frame.size, maxSide: 480) else { continue }
            // CG 座標（左上原点）→ 描画先（左下原点）
            context.draw(image, in: CGRect(x: (window.frame.minX - bounds.minX) * scale,
                                           y: (bounds.maxY - window.frame.maxY) * scale,
                                           width: window.frame.width * scale, height: window.frame.height * scale))
        }
        return context.makeImage()
    }
}
