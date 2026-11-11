import AppKit
import ScreenCaptureKit
import SwiftUI

/// 「ウィンドウを送る」：画面全体を半透明の黒で覆ってウィンドウを一覧にし、選んだものを外部画面へ移す。
@MainActor @Observable
final class WindowPicker {
    struct Item: Identifiable {
        let id: CGWindowID
        let pid: pid_t
        let frame: CGRect   // CG 座標
        let app: String
        let title: String
        let icon: NSImage?
        var thumbnail: CGImage?
    }

    private(set) var items: [Item] = []
    private(set) var isLoading = true
    let displayName: String
    @ObservationIgnored private let display: CGDirectDisplayID
    @ObservationIgnored private var panel: OverlayPanel?

    private static var current: WindowPicker?   // 表示中のあいだ保持する

    static func show(on screen: NSScreen, display: CGDirectDisplayID, displayName: String) {
        current?.close()
        let picker = WindowPicker(display: display, displayName: displayName)
        current = picker
        picker.present(on: screen)
        Task { await picker.load() }
    }

    private init(display: CGDirectDisplayID, displayName: String) {
        self.display = display
        self.displayName = displayName
    }

    func choose(_ item: Item) {
        close()
        guard let window = WindowMover.window(pid: item.pid, frame: item.frame, title: item.title),
              let visible = WindowMover.visibleFrame(of: display) else { return }
        WindowMover.place(window, in: visible)
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
        if Self.current === self { Self.current = nil }
    }

    private func present(on screen: NSScreen) {
        let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .modalPanel   // 「最前面」にした Pultora より上
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: WindowPickerView(picker: self))
        panel.onCancel = { [weak self] in self?.close() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.panel = panel
    }

    /// 外部画面以外にある普通のウィンドウを、手前にあるものから順に並べる。サムネイルは後から埋める。
    private func load() async {
        defer { isLoading = false }
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else { return }
        let sub = CGDisplayBounds(display)
        let order = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? [])
            .compactMap { $0[kCGWindowNumber as String] as? CGWindowID }
        let windows = content.windows.filter { w in
            guard let app = w.owningApplication, app.processID != getpid() else { return false }
            return w.windowLayer == 0 && w.frame.width >= 120 && w.frame.height >= 80
                && !sub.contains(CGPoint(x: w.frame.midX, y: w.frame.midY))
        }.sorted { (order.firstIndex(of: $0.windowID) ?? .max) < (order.firstIndex(of: $1.windowID) ?? .max) }

        items = windows.map { w in
            let pid = w.owningApplication!.processID
            return Item(id: w.windowID, pid: pid, frame: w.frame, app: w.owningApplication!.applicationName,
                        title: w.title ?? "", icon: NSRunningApplication(processIdentifier: pid)?.icon)
        }
        isLoading = false

        for w in windows {
            let filter = SCContentFilter(desktopIndependentWindow: w)
            let config = SCStreamConfiguration()
            let scale = min(1, 480 / max(w.frame.width, w.frame.height)) * CGFloat(filter.pointPixelScale)
            config.width = Int(w.frame.width * scale)
            config.height = Int(w.frame.height * scale)
            config.showsCursor = false
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
                  let index = items.firstIndex(where: { $0.id == w.windowID }) else { continue }
            items[index].thumbnail = image
        }
    }
}

/// 枠なしでもキー入力（Esc）を受けられるパネル。
private final class OverlayPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private struct WindowPickerView: View {
    let picker: WindowPicker

    var body: some View {
        VStack(spacing: 8) {
            Text("「\(picker.displayName)」に送るウィンドウを選んでください").font(.title2.bold())
            Text("Esc キーか、すき間をクリックで閉じる").font(.callout).opacity(0.7)
            if picker.isLoading {
                ProgressView().controlSize(.large).padding(.top, 40)
            } else if picker.items.isEmpty {
                Text("送れるウィンドウがありません").padding(.top, 40)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 340), spacing: 28)], spacing: 28) {
                        ForEach(picker.items) { item in
                            WindowCard(item: item) { picker.choose(item) }
                        }
                    }
                    .padding(40)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 60)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.6))
        .contentShape(Rectangle())
        .onTapGesture { picker.close() }
    }
}

private struct WindowCard: View {
    let item: WindowPicker.Item
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Group {
                    if let thumbnail = item.thumbnail {
                        Image(decorative: thumbnail, scale: 1).resizable().aspectRatio(contentMode: .fit)
                            .shadow(radius: 6)
                    } else if let icon = item.icon {
                        Image(nsImage: icon).resizable().frame(width: 64, height: 64)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 170, maxHeight: 170)
                .padding(10)
                .background(.white.opacity(isHovered ? 0.2 : 0.08), in: .rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange, lineWidth: 3).opacity(isHovered ? 1 : 0)
                }
                HStack(spacing: 6) {
                    if let icon = item.icon { Image(nsImage: icon).resizable().frame(width: 18, height: 18) }
                    Text(item.title.isEmpty ? item.app : "\(item.app) — \(item.title)").lineLimit(1)
                }
                .font(.callout)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .scaleEffect(isHovered ? 1.03 : 1)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
