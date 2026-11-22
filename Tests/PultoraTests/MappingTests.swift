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

@Test func previewPointIsInverseOfDisplayPoint() {
    let content = InputPoster.contentRect(in: bounds, display: display.size)
    let original = CGPoint(x: 120, y: 200)
    let there = InputPoster.displayPoint(for: original, in: content, display: display)
    #expect(InputPoster.previewPoint(for: there, in: content, display: display) == original)
}

@Test func edgePushAccumulatesOnlyWhilePressingOutward() {
    var push: CGFloat = 0
    push = InputPoster.edgePush(push, position: 3431, min: 1512, max: 3431, delta: 30)   // 右端で右へ
    push = InputPoster.edgePush(push, position: 3431, min: 1512, max: 3431, delta: 40)
    #expect(push == 70)
    #expect(InputPoster.edgePush(push, position: 3431, min: 1512, max: 3431, delta: -5) == 0)   // 戻したら解除
    #expect(InputPoster.edgePush(0, position: 2000, min: 1512, max: 3431, delta: 50) == 0)      // 端でなければ溜めない
    #expect(InputPoster.edgePush(-10, position: 1512, min: 1512, max: 3431, delta: -20) == -30) // 左端で左へ
}

@Test func zoomKeepsTopLeftAndAspect() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
    let small = CGRect(x: 100, y: 500, width: 400, height: 290)
    let big = WindowController.scaled(small, toWidth: 900, in: visible)
    #expect(big.width == 900)
    #expect(abs(big.height - 652.5) < 0.01)
    #expect(big.minX == 100 && big.maxY == small.maxY)   // 左上は動かない
    // 手で広げた大きな窓を標準の大きさへ縮める
    let back = WindowController.scaled(CGRect(x: 50, y: 0, width: 1200, height: 870), toWidth: 400, in: visible)
    #expect(back.width == 400 && abs(back.height - 290) < 0.01 && back.maxY == 870)
    // 画面からはみ出す分は縮めて収める
    let clamped = WindowController.scaled(CGRect(x: 1300, y: 600, width: 400, height: 290), toWidth: 900, in: visible)
    #expect(visible.contains(clamped))
}

@Test func zoomStepsThroughWidths() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
    let zoomed = { (w: CGFloat, h: CGFloat, larger: Bool) in
        WindowController.zoomed(CGRect(x: 0, y: 0, width: w, height: h), larger: larger, in: visible, step: 160)?.width
    }
    #expect(zoomed(400, 330, true) == 560)
    #expect(zoomed(400, 330, false) == nil)          // いちばん小さい段階
    #expect(zoomed(650, 536, true) == 720)           // 手で中途半端にした → 次の段階へ合わせる
    #expect(zoomed(650, 536, false) == 560)
    // 最後の段階の次は画面いっぱい（ここでは高さで頭打ち）、その先は無い
    let full = zoomed(1200, 870, true)
    #expect(full != nil && abs(full! - 1302) < 1)
    #expect(zoomed(1302, 944, true) == nil)
    // 縦長で高さいっぱいまで広げた → これ以上は大きくできないが、縮めることはできる
    #expect(zoomed(534, 944, true) == nil)
    #expect(zoomed(534, 944, false) == 400)
    // 設定で刻みを 80pt にしたとき
    #expect(WindowController.zoomed(CGRect(x: 0, y: 0, width: 400, height: 330), larger: true, in: visible, step: 80)?.width == 480)
}

@Test func smoothScrollSendsExactTotalAndSlowsDown() {
    var remaining: CGFloat = -360, steps: [CGFloat] = []
    while remaining != 0 {
        let step = InputPoster.scrollStep(remaining: remaining)
        steps.append(step)
        remaining -= step
    }
    #expect(steps.reduce(0, +) == -360)                         // 送った合計がぴったり
    #expect(steps.count < 25)                                    // 0.4 秒以内（16ms × 25）に終わる
    #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($0) >= abs($1) })   // だんだん遅くなる
}

@Test func spacesAreNumberedAcrossDisplays() {
    let desktop = { (id: Int) in ["ManagedSpaceID": id, "type": 0] as [String: Any] }
    let monitors: [[String: Any]] = [
        ["Display Identifier": "MAIN", "Current Space": desktop(1), "Spaces": [desktop(1), desktop(2)]],
        ["Display Identifier": "EXT", "Current Space": desktop(7),
         "Spaces": [desktop(5), ["ManagedSpaceID": 6, "type": 4], desktop(7)]],
    ]
    let result = Spaces.parse(monitors, display: "EXT") { ["App\($0)"] }
    #expect(result?.current == 7)
    #expect(result?.spaces.map(\.id) == [5, 6, 7])
    #expect(result?.spaces.map(\.number) == [3, nil, 4])   // ⌃3・フルスクリーン・⌃4
    #expect(result?.spaces.first?.apps == ["App5"])
    #expect(Spaces.parse(monitors, display: "NONE") { _ in [] } == nil)
}
