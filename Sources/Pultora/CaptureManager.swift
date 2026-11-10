import AppKit
import Observation
import ScreenCaptureKit

/// ディスプレイ一覧とキャプチャの開始・停止を管理する。映像は `layer` に直接流す。
@MainActor @Observable
final class CaptureManager {
    struct Display: Identifiable, Hashable {
        let id: CGDirectDisplayID
        let name: String
        let isMain: Bool
    }

    enum State: Equatable {
        case idle, starting, running
        case error(String)
    }

    var displays: [Display] = []
    var selectedID: CGDirectDisplayID?
    var state: State = .idle
    var needsPermission = false

    /// プレビュー表示用レイヤー。フレームの IOSurface をそのまま contents に入れる（コピー無し）。
    let layer = CALayer()

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private let sink: FrameSink
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    // ponytail: 15fps 固定。30fps 切替は必要になったら SCStream.updateConfiguration で足す
    private let fps: Int32 = 15

    init() {
        layer.contentsGravity = .resizeAspect   // アスペクト比維持（余白は黒）
        layer.backgroundColor = NSColor.black.cgColor
        layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        sink = FrameSink(layer: layer)
        sink.onStop = { [weak self] message in
            Task { @MainActor in self?.streamDidStop(message) }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDisplays() }
        }
        refreshDisplays()
    }

    var isRunning: Bool { state == .running }

    func refreshDisplays() {
        displays = NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            else { return nil }
            return Display(id: id, name: screen.localizedName, isMain: CGDisplayIsMain(id) != 0)
        }
        if let id = selectedID, displays.contains(where: { $0.id == id }) { return }

        // 選択中のディスプレイが消えた（または未選択）。外部ディスプレイを優先して選び直す。
        let wasCapturing = stream != nil
        selectedID = (displays.first { !$0.isMain } ?? displays.first)?.id
        if wasCapturing {
            Task {
                await stop()
                state = .error("ディスプレイが切断されました")
            }
        }
    }

    func start() async {
        guard stream == nil, state != .starting, let id = selectedID else { return }
        state = .starting
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == id }) else {
                state = .error("ディスプレイが見つかりません")
                return
            }
            // 自分のウィンドウは映さない（同じ画面を映したときの合わせ鏡を防ぐ）
            let me = content.applications.filter { $0.processID == getpid() }
            let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])

            let config = SCStreamConfiguration()
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Int(filter.contentRect.width * scale)
            config.height = Int(filter.contentRect.height * scale)
            config.minimumFrameInterval = CMTime(value: 1, timescale: fps)
            config.showsCursor = true

            let stream = SCStream(filter: filter, configuration: config, delegate: sink)
            try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: sink.queue)
            try await stream.startCapture()
            self.stream = stream
            needsPermission = false
            state = .running
        } catch {
            needsPermission = !CGPreflightScreenCaptureAccess()
            state = .error(needsPermission ? "画面収録の許可が必要です" : error.localizedDescription)
        }
    }

    func stop() async {
        guard let stream else { return }
        self.stream = nil
        try? await stream.stopCapture()
        layer.contents = nil
        state = .idle
    }

    func restartIfRunning() async {
        guard stream != nil else { return }
        await stop()
        await start()
    }

    private func streamDidStop(_ message: String) {
        stream = nil
        layer.contents = nil
        state = .error("キャプチャが停止しました：\(message)")
    }
}

/// SCStream のコールバックを受ける。キャプチャ用キューから呼ばれる。
private final class FrameSink: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "jp.wondercreate.pultora.frames")
    var onStop: (@Sendable (String) -> Void)?   // 開始前に一度だけ設定する
    private let layer: CALayer

    init(layer: CALayer) { self.layer = layer }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                          as? [[SCStreamFrameInfo: Any]])?.first,
              let raw = info[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer,
              let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue()
        else { return }   // 変化なしのフレーム（idle）は捨てる
        let surface = unsafeBitCast(surfaceRef, to: IOSurface.self)
        DispatchQueue.main.async { self.layer.contents = surface }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        onStop?(error.localizedDescription)
    }
}
