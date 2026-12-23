import XCTest
@testable import ThumbArc

final class Text: TextSink {
    var text = "", caret = 0
    var capitalizes = false
    var before: String { String(text.prefix(caret)) }
    func insert(_ s: String) { let i = text.index(text.startIndex, offsetBy: caret); text.insert(contentsOf: s, at: i); caret += s.count }
    func deleteBackward() { if caret > 0 { text.remove(at: text.index(text.startIndex, offsetBy: caret - 1)); caret -= 1 } }
    func moveCaret(_ n: Int) { caret = min(max(caret + n, 0), text.count) }
}

final class KeyboardTests: XCTestCase {
    let text = Text()
    lazy var board: KeyboardView = {
        let b = KeyboardView(frame: CGRect(x: 0, y: 0, width: 810, height: 1080))
        b.persists = false; b.sink = text; b.screen = CGSize(width: 810, height: 1080)
        return b
    }()
    var clock: TimeInterval = 0

    func centre(_ id: String) -> CGPoint { board.geometry.keys.first { $0.def.id == id }!.centre }
    func tap(_ id: String, _ dx: CGFloat = 0, _ dy: CGFloat = 0) {
        clock += 1
        let c = centre(id)
        board.began(1, c, clock)
        if dx != 0 || dy != 0 { for i in 1...6 { let t = CGFloat(i) / 6; board.moved(1, [CGPoint(x: c.x + dx * t, y: c.y + dy * t)]) } }
        board.ended(1)
    }
    func sweep(_ inset: CGFloat, cy: CGFloat = 860, radius: CGFloat = 260) {
        clock += 1
        func p(_ s: CGFloat, _ t: CGFloat) -> CGPoint {
            let a = (-75 + 70 * t) * .pi / 180
            return CGPoint(x: (s > 0 ? inset : 810 - inset) + s * radius * cos(a), y: cy + radius * sin(a))
        }
        board.began(1, p(1, 0), clock); board.began(2, p(-1, 0), clock + 0.05)
        for i in 1...30 { let t = CGFloat(i) / 30; board.moved(1, [p(1, t)]); board.moved(2, [p(-1, t)]) }
        board.ended(1); board.ended(2)
    }
    func checkClean(_ note: String, file: StaticString = #filePath, line: UInt = #line) {
        let g = board.geometry!
        for (i, a) in g.keys.enumerated() {
            for p in a.shape {
                XCTAssert(p.x >= 0 && p.x <= 810 && p.y <= g.bottom + 0.5 && p.y >= g.top - 0.5, "\(note): \(a.def.id) off screen", file: file, line: line)
                for (j, b) in g.keys.enumerated() where i != j { XCTAssertFalse(Geometry.inside(b.shape, p), "\(note): \(a.def.id) overlaps \(b.def.id)", file: file, line: line) }
            }
        }
    }

    func testNoOverlapsAnywhere() {
        for kind in [LayoutKind.iphone, .physical] { for size in 0...2 { for bend in [0, 0.3, 1] as [CGFloat] {
            board.settings.layout = kind; board.settings.sizeIndex = size; board.settings.bend = bend
            board.settings.portrait = Placement()
            checkClean("default \(kind) \(size) \(bend)")
            for inset in [-60, 0, 40, 80, 120, 160] as [CGFloat] { sweep(inset); checkClean("sweep \(inset) \(kind) \(size) \(bend)") }
        } } }
    }
    func testTypingAndAccents() {
        for k in ["b", "t", "space", "z"] { tap(k) }
        XCTAssertEqual(text.text, "bt z")
        tap("a", 0, -35); tap("o", 0, -35); tap("o", 0, -90); tap("o", 0, 35); tap("u", 0, -90); tap("t", 60, 0)
        XCTAssertEqual(text.text, "bt záóőöűt")
        tap("bksp"); XCTAssertEqual(text.text, "bt záóőöű")
        board.began(1, centre("e"), 100); board.openPop(); board.ended(1)
        XCTAssertEqual(text.text, "bt záóőöűé")
        tap("num"); tap("?"); tap("7"); tap("space"); tap("k")
        XCTAssertEqual(text.text, "bt záóőöűé?7 k")
        tap("space"); tap("space"); XCTAssertEqual(text.text, "bt záóőöűé?7 k. ")
    }
    func testRollingKeepsAccent() {
        // The next letter goes in while the first thumb is still flicking.
        let a = centre("a"), l = centre("l")
        board.began(1, a, 1); board.began(2, l, 1.05); board.ended(2)
        board.moved(1, [CGPoint(x: a.x, y: a.y - 40)]); board.ended(1)
        XCTAssertEqual(text.text, "ál")
    }
    func testCapitals() {
        text.capitalizes = true
        tap("h"); tap("i"); tap("space"); tap("space"); tap("k"); tap("shift"); tap("l")
        XCTAssertEqual(text.text, "Hi. KL")
    }
    func testSpaceBarMovesCaret() {
        for k in ["a", "b", "c", "d"] { tap(k) }
        tap("space", -51, 0)
        XCTAssertEqual(text.text, "abcd"); XCTAssertEqual(text.caret, 2)
    }
    func testSweepTakesBackLetters() {
        for k in ["a", "b"] { tap(k) }
        sweep(0)
        XCTAssertEqual(text.text, "ab")
        XCTAssertNotNil(board.settings.portrait.left)
    }
    func testDragDot() {
        sweep(0)
        let d = board.geometry.dots[.left]!, r = board.geometry.dots[.right]!, h = board.wantedHeight
        board.began(1, d, 500)
        for i in 1...10 { board.moved(1, [CGPoint(x: d.x + 4 * CGFloat(i), y: d.y - 12 * CGFloat(i))]) }
        board.ended(1)
        let e = board.geometry.dots[.left]!
        XCTAssertEqual(e.x - d.x, 40, accuracy: 1); XCTAssertEqual(e.y - d.y, -120, accuracy: 1)
        XCTAssertEqual(board.geometry.dots[.right]!.y, r.y, accuracy: 0.5)
        XCTAssertEqual(board.wantedHeight - h, 120, accuracy: 40)
        checkClean("dragged"); XCTAssertEqual(text.text, "")
    }
    func testFloatingWidth() {
        board.screen = CGSize(width: 320, height: 1080)
        XCTAssertEqual(board.geometry.blend, 1)
        XCTAssertGreaterThan(board.geometry.keys.map(\.centre.x).max()!, 250)
    }
}
