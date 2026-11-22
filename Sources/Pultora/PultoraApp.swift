import SwiftUI

@main
struct PultoraApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Pultora", id: "main") {
            ContentView()
        }
        .defaultSize(width: 400, height: 330)
        .windowResizability(.contentMinSize)

        Settings { SettingsView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// 応答しないアプリへの Accessibility の問い合わせで、Pultora まで固まらないように（既定は約 6 秒待つ）
    func applicationDidFinishLaunching(_ notification: Notification) {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    }

    /// 起動中に Dock や Finder から開き直したとき、ウィンドウが外部画面にあればメイン画面へ戻す
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        sender.windows.filter { $0.isVisible && !($0 is NSPanel) }.forEach(WindowController.moveToMainScreen)
        return true
    }
}
