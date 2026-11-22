import AppKit

/// 他のアプリのウィンドウを Accessibility API で探して動かす。座標はすべて CG（メイン画面左上原点、pt）。
enum WindowMover {
    /// その位置にある、他のアプリのウィンドウ。
    static func window(at point: CGPoint) -> AXUIElement? {
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &element) == .success,
              let element, pid(of: element) != getpid()
        else { return nil }
        if value(element, kAXRoleAttribute) as? String == kAXWindowRole { return element }
        guard let window = value(element, kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return (window as! AXUIElement)
    }

    /// 一覧で選んだウィンドウ（アプリと位置・大きさ）に当たるウィンドウ。見つからなければタイトルで探す。
    static func window(pid: pid_t, frame: CGRect, title: String) -> AXUIElement? {
        guard let windows = value(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        let close = { (a: CGFloat, b: CGFloat) in abs(a - b) < 2 }
        return windows.first { w in
            self.frame(of: w).map { close($0.minX, frame.minX) && close($0.minY, frame.minY)
                && close($0.width, frame.width) && close($0.height, frame.height) } ?? false
        } ?? windows.first { !title.isEmpty && value($0, kAXTitleAttribute) as? String == title }
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), let size = value(window, kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    /// メニューに出す名前。例：「Safari」の「Apple」
    static func label(of window: AXUIElement) -> String {
        let app = NSRunningApplication(processIdentifier: pid(of: window))?.localizedName ?? String(localized: "アプリ")
        let title = (value(window, kAXTitleAttribute) as? String) ?? ""
        let short = String(title.prefix(30))
        return title.isEmpty ? String(localized: "「\(app)」のウィンドウ") : String(localized: "「\(app)」の「\(short)」")
    }

    static func setOrigin(_ window: AXUIElement, _ origin: CGPoint) {
        var origin = origin
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
    }

    /// 画面の表示可能領域の中央に置き、はみ出すなら縮める。最前面にしてアプリもアクティブにする。
    static func place(_ window: AXUIElement, in visible: CGRect) {
        guard var frame = frame(of: window) else { return }
        if frame.width > visible.width || frame.height > visible.height {
            var size = CGSize(width: min(frame.width, visible.width), height: min(frame.height, visible.height))
            if let value = AXValueCreate(.cgSize, &size) {
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
            }
            frame.size = size
        }
        setOrigin(window, CGPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2))
        raise(window)
    }

    /// 最前面にしてアプリもアクティブにする。
    static func raise(_ window: AXUIElement) {
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid(of: window))?.activate()
    }

    /// ディスプレイにあるウィンドウのうち、いちばん奥のものを前に出す。押すたびに全部を順に回る。
    /// 切り替える相手がいなければ false。
    static func cycleWindows(on display: CGDirectDisplayID) -> Bool {
        let bounds = CGDisplayBounds(display)
        let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let windows = infos.compactMap { info -> (pid: pid_t, frame: CGRect, title: String)? in   // 手前から順
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dict),
                  frame.width >= 120, frame.height >= 80,
                  bounds.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
            return (pid, frame, info[kCGWindowName as String] as? String ?? "")
        }
        guard windows.count > 1, let back = windows.last,
              let window = window(pid: back.pid, frame: back.frame, title: back.title) else { return false }
        raise(window)
        return true
    }

    /// ディスプレイの、メニューバーと Dock を除いた領域（CG 座標）。
    @MainActor static func visibleFrame(of display: CGDirectDisplayID) -> CGRect? {
        NSScreen.screens.first { $0.displayID == display }.map { cgRect($0.visibleFrame) }
    }

    // AppKit のスクリーン座標（左下原点）→ CG（メイン画面左上原点）
    @MainActor private static var mainHeight: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    @MainActor static func cgPoint(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: mainHeight - p.y) }
    @MainActor static func cgRect(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height)
    }

    private static func pid(of element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}
