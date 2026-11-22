import AppKit
import ScreenCaptureKit
import SwiftUI

/// 画面全体を半透明の黒で覆って候補をカードで並べ、選ばせる。「送る…」と「画面一覧」で使う。
@MainActor @Observable
final class OverlayPicker {
    struct Item: Identifiable {
        let id: Int
        let label: String
        var detail = ""
        var icon: NSImage?
        var isCurrent = false
        var thumbnail: CGImage?
        let choose: () -> Void
    }

    var items: [Item] = []
    var isLoading = true
    let title: String
    let emptyText: String
    @ObservationIgnored private var panel: OverlayPanel?

    private static var current: OverlayPicker?   // 表示中のあいだ保持する

    /// load で items を埋め、isLoading を false にする。サムネイルは後から setThumbnail で足す
    static func show(on screen: NSScreen, title: String, emptyText: String, load: @escaping @MainActor (OverlayPicker) async -> Void) {
        current?.close()
        let picker = OverlayPicker(title: title, emptyText: emptyText)
        current = picker
        picker.present(on: screen)
        Task {
            await load(picker)
            picker.isLoading = false
        }
    }

    private init(title: String, emptyText: String) {
        self.title = title
        self.emptyText = emptyText
    }

    func choose(_ item: Item) {
        close()
        item.choose()
    }

    func setThumbnail(_ image: CGImage?, for id: Int) {
        guard let image, let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].thumbnail = image
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
        if Self.current === self { Self.current = nil }
    }

    /// 長い辺が maxSide px 以下になるように撮る
    static func capture(_ filter: SCContentFilter, size: CGSize, maxSide: CGFloat = 480) async -> CGImage? {
        let config = SCStreamConfiguration()
        let scale = min(1, maxSide / max(size.width, size.height)) * CGFloat(filter.pointPixelScale)
        config.width = max(1, Int(size.width * scale))
        config.height = max(1, Int(size.height * scale))
        config.showsCursor = false
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    private func present(on screen: NSScreen) {
        let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .modalPanel   // 「最前面」にした Pultora より上
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: OverlayPickerView(picker: self))
        panel.onCancel = { [weak self] in self?.close() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.panel = panel
    }
}

/// 「送る…」：外部画面以外にあるウィンドウを一覧にし、選んだものを外部画面へ移す。
enum WindowPicker {
    @MainActor static func show(on screen: NSScreen, display: CGDirectDisplayID, displayName: String) {
        OverlayPicker.show(on: screen, title: String(localized: "「\(displayName)」に送るウィンドウを選んでください"),
                           emptyText: String(localized: "送れるウィンドウがありません")) { picker in
            await load(into: picker, display: display)
        }
    }

    /// 外部画面以外にある普通のウィンドウを、手前にあるものから順に並べる。サムネイルは後から埋める。
    @MainActor private static func load(into picker: OverlayPicker, display: CGDirectDisplayID) async {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else { return }
        let sub = CGDisplayBounds(display)
        let order = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? [])
            .compactMap { $0[kCGWindowNumber as String] as? CGWindowID }
        let windows = content.windows.filter { w in
            guard let app = w.owningApplication, app.processID != getpid() else { return false }
            return w.windowLayer == 0 && w.frame.width >= 120 && w.frame.height >= 80
                && !sub.contains(CGPoint(x: w.frame.midX, y: w.frame.midY))
        }.sorted { (order.firstIndex(of: $0.windowID) ?? .max) < (order.firstIndex(of: $1.windowID) ?? .max) }

        picker.items = windows.map { w in
            let pid = w.owningApplication!.processID, app = w.owningApplication!.applicationName
            let title = w.title ?? "", frame = w.frame
            return OverlayPicker.Item(id: Int(w.windowID), label: title.isEmpty ? app : "\(app) — \(title)",
                                      icon: NSRunningApplication(processIdentifier: pid)?.icon) {
                guard let window = WindowMover.window(pid: pid, frame: frame, title: title),
                      let visible = WindowMover.visibleFrame(of: display) else { return }
                WindowMover.place(window, in: visible)
            }
        }
        picker.isLoading = false

        for w in windows {
            picker.setThumbnail(await OverlayPicker.capture(SCContentFilter(desktopIndependentWindow: w), size: w.frame.size),
                                for: Int(w.windowID))
        }
    }
}

/// 枠なしでもキー入力（Esc）を受けられるパネル。
private final class OverlayPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private struct OverlayPickerView: View {
    let picker: OverlayPicker

    var body: some View {
        VStack(spacing: 8) {
            Text(picker.title).font(.title2.bold())
            Text("Esc キーか、すき間をクリックで閉じる").font(.callout).opacity(0.7)
            if picker.isLoading {
                ProgressView().controlSize(.large).padding(.top, 40)
            } else if picker.items.isEmpty {
                Text(picker.emptyText).padding(.top, 40)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 340), spacing: 28)], spacing: 28) {
                        ForEach(picker.items) { item in
                            PickerCard(item: item) { picker.choose(item) }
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

private struct PickerCard: View {
    let item: OverlayPicker.Item
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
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
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isHovered ? Color.orange : Color.green, lineWidth: 3)
                        .opacity(isHovered || item.isCurrent ? 1 : 0)
                }
                .padding(.bottom, 4)
                HStack(spacing: 6) {
                    if let icon = item.icon { Image(nsImage: icon).resizable().frame(width: 18, height: 18) }
                    Text(item.label).lineLimit(1)
                }
                .font(.callout)
                if !item.detail.isEmpty {
                    Text(item.detail).font(.caption).lineLimit(1).opacity(0.7)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .scaleEffect(isHovered ? 1.03 : 1)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
