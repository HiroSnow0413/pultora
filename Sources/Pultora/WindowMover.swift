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

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), let size = value(window, kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    /// メニューに出す名前。例：「Safari」の「Apple」
    static func label(of window: AXUIElement) -> String {
        let app = NSRunningApplication(processIdentifier: pid(of: window))?.localizedName ?? "アプリ"
        let title = (value(window, kAXTitleAttribute) as? String) ?? ""
        return title.isEmpty ? "「\(app)」のウィンドウ" : "「\(app)」の「\(title.prefix(30))」"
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
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid(of: window))?.activate()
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
