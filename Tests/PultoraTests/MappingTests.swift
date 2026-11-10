import CoreGraphics
import Testing
@testable import Pultora

// 400x300 のプレビューに、メインの右隣にある 1920x1080 の外部ディスプレイを表示 → 上下に 37.5pt の余白
private let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
private let display = CGRect(x: 1512, y: 0, width: 1920, height: 1080)

@Test func contentRectExcludesLetterbox() {
    #expect(InputPoster.contentRect(in: bounds, display: display.size) == CGRect(x: 0, y: 37.5, width: 400, height: 225))
}

@Test func mapsPreviewToGlobalDisplayPoints() {
    let content = InputPoster.contentRect(in: bounds, display: display.size)
    // 映像の左上（AppKit は下原点なので y が大きい側）→ 外部ディスプレイの左上
    #expect(InputPoster.displayPoint(for: CGPoint(x: 0, y: 262.5), in: content, display: display) == CGPoint(x: 1512, y: 0))
    #expect(InputPoster.displayPoint(for: CGPoint(x: 200, y: 150), in: content, display: display) == CGPoint(x: 2472, y: 540))
    // 範囲外は右下の角に寄せる
    #expect(InputPoster.displayPoint(for: CGPoint(x: 500, y: -10), in: content, display: display) == CGPoint(x: 3431, y: 1079))
}

@Test func mapsDisplayLeftOfMain() {
    // メインの左側に置いた外部ディスプレイは x が負になる
    let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let content = InputPoster.contentRect(in: bounds, display: left.size)
    #expect(InputPoster.displayPoint(for: CGPoint(x: 100, y: 150), in: content, display: left) == CGPoint(x: -1440, y: 540))
}
