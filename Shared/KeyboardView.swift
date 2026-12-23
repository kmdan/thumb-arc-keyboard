import UIKit

/// Where typed text goes. The keyboard uses the host app's text field; tests use a string.
protocol TextSink: AnyObject {
    var before: String { get }
    var capitalizes: Bool { get }
    func insert(_ s: String)
    func deleteBackward()
    func moveCaret(_ n: Int)
}

struct Settings: Codable, Equatable {
    var sizeIndex = 1
    var bend: CGFloat = 0.3
    var layout = LayoutKind.iphone
    var portrait = Placement()
    var landscape = Placement()

    static func load() -> Settings {
        guard let d = UserDefaults.standard.data(forKey: "settings") else { return Settings() }
        return (try? JSONDecoder().decode(Settings.self, from: d)) ?? Settings()
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: "settings") } }
}

final class KeyboardView: UIView {
    weak var sink: TextSink?
    var onHeight: ((CGFloat) -> Void)?
    var persists = true

    var settings = Settings() { didSet { if persists && settings != oldValue { settings.save() }; relayout() } }
    /// The whole screen; the view itself covers the bottom of it.
    var screen = CGSize(width: 810, height: 1080) { didSet { if screen != oldValue { relayout() } } }
    static let barHeight: CGFloat = 40

    private(set) var geometry: Geometry!
    private(set) var symbols = false
    private(set) var shift = false
    private var pressed: Set<Int> = []

    // MARK: layout

    private var landscape: Bool { screen.width > screen.height }
    private var placement: Placement {
        get { landscape ? settings.landscape : settings.portrait }
        set { if landscape { settings.landscape = newValue } else { settings.portrait = newValue } }
    }
    private var maxHeight: CGFloat { screen.height * (landscape ? 0.85 : 0.72) }
    /// Height the keyboard needs right now: just enough to hold both halves and their dots.
    var wantedHeight: CGFloat {
        guard let g = geometry else { return 300 }
        return min(max(screen.height - g.highest, 200), maxHeight + 20).rounded()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        contentMode = .redraw
        relayout()
    }
    required init?(coder: NSCoder) { fatalError() }

    func relayout() {
        geometry = Geometry(canvas: screen, top: screen.height - maxHeight + Geometry.dotRoom,
                            bottom: screen.height - KeyboardView.barHeight - 4,
                            layout: Layouts.current(settings.layout, symbols: symbols),
                            size: KeySize.all[min(max(settings.sizeIndex, 0), KeySize.all.count - 1)],
                            bend: settings.bend, placement: placement)
        pressed = []
        // Not during a drag: while the keyboard resizes, iPadOS reports touches in the wrong place.
        if drags.isEmpty { onHeight?(wantedHeight) }
        setNeedsDisplay()
    }

    /// Canvas points measure from the top of the screen; the view only covers its bottom part.
    private var lift: CGFloat { screen.height - bounds.height }
    private func canvas(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y + lift) }

    // MARK: drawing

    private func colour(_ light: UInt32, _ dark: UInt32) -> UIColor {
        let v = traitCollection.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
    private var accent: UIColor { colour(0x3656F0, 0x8399FF) }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let g = geometry else { return }
        ctx.translateBy(x: 0, y: -lift)
        let up = upper
        for (i, k) in g.keys.enumerated() {
            let id = k.def.id, special = ["shift", "space", "bksp", "enter", "num"].contains(id)
            let on = pressed.contains(i), locked = id == "shift" && up
            let path = UIBezierPath()
            path.move(to: k.shape[0]); k.shape.dropFirst().forEach { path.addLine(to: $0) }; path.close()
            path.lineJoinStyle = .round
            (on ? accent : locked ? colour(0x18202C, 0xEDF0F4) : special ? colour(0xB4BCC8, 0x20262E) : colour(0xFFFFFF, 0x3A424E)).setFill()
            path.fill()
            let ink = on ? colour(0xFFFFFF, 0x0C1022) : locked ? colour(0xE3E7ED, 0x101317) : colour(0x18202C, 0xEDF0F4)
            let small = id == "space" || id == "num"
            let size = (small ? 0.32 : special ? 0.42 : 0.46) * k.size
            if let name = symbolName(id) {
                let cfg = UIImage.SymbolConfiguration(pointSize: size, weight: .medium)
                if let img = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(ink, renderingMode: .alwaysOriginal) {
                    img.draw(at: CGPoint(x: k.centre.x - img.size.width / 2, y: k.centre.y - img.size.height / 2))
                }
            } else {
                let s = label(id, up) as NSString
                let at: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: small ? .regular : .semibold), .foregroundColor: ink]
                let z = s.size(withAttributes: at)
                s.draw(at: CGPoint(x: k.centre.x - z.width / 2, y: k.centre.y - z.height / 2), withAttributes: at)
            }
        }
        if !g.compact {
            for side in Side.allCases {
                guard let d = g.dots[side] else { continue }
                let held = drags[side] != nil, r: CGFloat = held ? 12 : 8
                accent.withAlphaComponent(held ? 1 : 0.6).setFill()
                UIBezierPath(ovalIn: CGRect(x: d.x - r, y: d.y - r, width: 2 * r, height: 2 * r)).fill()
            }
        }
        for t in touches.values where t.sweeping {
            let p = UIBezierPath()
            p.move(to: t.points[0]); t.points.dropFirst().forEach { p.addLine(to: $0) }
            p.lineWidth = 7; p.lineCapStyle = .round; p.lineJoinStyle = .round
            accent.withAlphaComponent(0.6).setStroke(); p.stroke()
        }
        drawPop()
        if !drags.isEmpty, g.highest < lift - 6 {
            let s = "Let go to raise the keyboard" as NSString
            let at: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: accent]
            let z = s.size(withAttributes: at)
            s.draw(at: CGPoint(x: (bounds.width - z.width) / 2, y: lift + 14), withAttributes: at)
        }
    }

    private func symbolName(_ id: String) -> String? {
        switch id {
        case "shift": return "shift"
        case "bksp": return "delete.left"
        case "enter": return "return"
        default: return nil
        }
    }
    func label(_ id: String, _ up: Bool) -> String {
        if id == "num" { return symbols ? "ABC" : "123" }
        if id == "space" { return "space" }
        return character(id, up)
    }

    // MARK: typing

    /// Text typed since the caret last moved, so an accent can replace a letter even after another key went in.
    private var recent: [String] = []

    var autoCap: Bool {
        guard let s = sink, s.capitalizes else { return false }
        let t = s.before
        if t.allSatisfy({ $0.isWhitespace }) { return true }
        if t.hasSuffix("\n") { return true }
        guard t.last?.isWhitespace == true, let c = t.last(where: { !$0.isWhitespace }) else { return false }
        return ".!?".contains(c)
    }
    private var upper: Bool { shift != autoCap }

    func character(_ id: String, _ up: Bool) -> String {
        if shift, settings.layout == .physical, let s = Layouts.shifted[id] { return s }
        return up ? id.uppercased() : id
    }
    private func put(_ s: String) { sink?.insert(s); recent.append(s); if recent.count > 40 { recent.removeFirst(20); pop = nil } }
    private func erase() { sink?.deleteBackward(); if !recent.isEmpty { recent.removeLast() } }
    private func setSymbols(_ on: Bool) { if symbols != on { symbols = on; relayout() } }
    /// The host app moved the caret or changed the text on its own.
    func textChangedOutside() { recent = []; setNeedsDisplay() }

    private func act(_ id: String) {
        switch id {
        case "shift": shift.toggle()
        case "num": setSymbols(!symbols)
        case "bksp": erase()
        case "enter": put("\n"); shift = false; setSymbols(false)
        case "space":
            // Two spaces after a word make a full stop.
            let b = sink?.before ?? ""
            if b.hasSuffix(" "), let c = b.dropLast().last, c.isLetter || c.isNumber { erase(); put(". ") } else { put(" ") }
            setSymbols(false)
        default:
            put(character(id, upper)); shift = false
        }
        setNeedsDisplay()
    }

    // MARK: touches

    private struct Touch {
        var points: [CGPoint]
        var start: TimeInterval
        var key: String?
        var recentCount: Int
        var shift: Bool
        var erased: String?
        var far = false, sweeping = false, done = false
        var slideX: CGFloat?, slid = 0
    }
    private var touches: [Int: Touch] = [:]
    private var sweep: [Int] = []
    private struct Drag { var id: Int; var from: CGPoint; var offset: CGPoint }
    private var drags: [Side: Drag] = [:]
    private var repeating: (id: Int, timer: Timer)?

    override func touchesBegan(_ ts: Set<UITouch>, with e: UIEvent?) { for t in ts { began(t.hash, canvas(t.location(in: self)), t.timestamp) } }
    override func touchesMoved(_ ts: Set<UITouch>, with e: UIEvent?) {
        for t in ts { moved(t.hash, (e?.coalescedTouches(for: t) ?? [t]).map { canvas($0.location(in: self)) }) }
    }
    override func touchesEnded(_ ts: Set<UITouch>, with e: UIEvent?) { for t in ts { ended(t.hash) } }
    override func touchesCancelled(_ ts: Set<UITouch>, with e: UIEvent?) { for t in ts { ended(t.hash) } }

    func began(_ id: Int, _ p: CGPoint, _ time: TimeInterval) {
        let g = geometry!
        if !g.compact, g.key(containing: p) == nil,
           let side = Side.allCases.first(where: { s in g.dots[s].map { hypot(p.x - $0.x, p.y - $0.y) < 28 } ?? false }), drags[side] == nil {
            drags[side] = Drag(id: id, from: p, offset: placement.offset(side))
            setNeedsDisplay()
            return
        }
        var t = Touch(points: [p], start: time, key: nil, recentCount: recent.count, shift: shift)
        if let i = g.key(near: p) {
            let key = g.keys[i].def.id
            t.key = key
            if key == "bksp" { t.erased = sink?.before.last.map(String.init) }
            act(key)
            pressed.insert(i)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in self?.pressed.remove(i); self?.setNeedsDisplay() }
            if key == "bksp" { startRepeat(id) }
            if Layouts.accents[key] != nil { armPop(id, key, p) }
        }
        touches[id] = t
        setNeedsDisplay()
    }

    func moved(_ id: Int, _ ps: [CGPoint]) {
        guard let p = ps.last else { return }
        if let (side, d) = drags.first(where: { $0.value.id == id }) {
            placement.setOffset(side, CGPoint(x: d.offset.x + p.x - d.from.x, y: d.offset.y + p.y - d.from.y))
            return
        }
        guard var t = touches[id] else { return }
        t.points += ps
        let s = t.points[0]
        let choosing = pop?.id == id && pop?.open == true
        // Only two thumbs that land together and both travel far count as a sweep.
        if !t.far, !choosing, hypot(p.x - s.x, p.y - s.y) > 90 { t.far = true }
        touches[id] = t
        if t.far, !t.sweeping, sweep.isEmpty, !geometry.compact,
           let other = touches.first(where: { $0.key != id && $0.value.far && abs($0.value.start - t.start) < 0.35 })?.key {
            beginSweep([other, id])
        }
        if touches[id]!.sweeping { setNeedsDisplay(); return }
        if t.key == "space" { slide(id, p) }
        movePop(id, p)
    }

    func ended(_ id: Int) {
        if let (side, _) = drags.first(where: { $0.value.id == id }) {
            drags[side] = nil
            // Keep where both halves really are, after the screen edges or the other half pushed them.
            if !geometry.scaled {
                var pl = placement
                for s in Side.allCases { let o = pl.offset(s), d = geometry.pushed[s]!; pl.setOffset(s, CGPoint(x: o.x + d.x, y: o.y + d.y)) }
                placement = pl
            }
            if drags.isEmpty { onHeight?(wantedHeight) }
            setNeedsDisplay()
            return
        }
        if repeating?.id == id { repeating?.timer.invalidate(); repeating = nil }
        if pop?.id == id { closePop() }
        guard touches[id] != nil else { return }
        if touches[id]!.sweeping {
            touches[id]!.done = true
            if sweep.allSatisfy({ touches[$0]?.done == true }) { finishSweep() }
        } else { touches[id] = nil }
        setNeedsDisplay()
    }

    private func startRepeat(_ id: Int) {
        repeating?.timer.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 0.38, repeats: false) { [weak self] _ in
            let r = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in self?.erase(); self?.setNeedsDisplay() }
            self?.repeating = (id, r)
        }
        repeating = (id, t)
    }

    /// Slide along the space bar to move the caret; the space it typed is taken back.
    private func slide(_ id: Int, _ p: CGPoint) {
        guard var t = touches[id] else { return }
        if t.slideX == nil, abs(p.x - t.points[0].x) > 18 {
            if recent.count > t.recentCount, recent.last == " " { erase() }
            t.slideX = p.x
        }
        if let x = t.slideX {
            let n = Int(((p.x - x) / 11).rounded())
            if n != t.slid { sink?.moveCaret(n - t.slid); t.slid = n; recent = [] }
        }
        touches[id] = t
    }

    private func beginSweep(_ ids: [Int]) {
        sweep = ids
        closePop()
        repeating?.timer.invalidate(); repeating = nil
        for i in ids { touches[i]!.sweeping = true }
        // Take back whatever the two thumbs typed when they landed.
        let first = ids.compactMap { touches[$0] }.min { $0.start < $1.start }!
        while recent.count > first.recentCount { erase() }
        for i in ids { if let e = touches[i]!.erased { put(e) } }
        shift = first.shift
    }

    private func finishSweep() {
        let strokes = sweep.compactMap { touches[$0]?.points }
        for i in sweep { touches[i] = nil }
        sweep = []
        func meanX(_ p: [CGPoint]) -> CGFloat { p.reduce(0) { $0 + $1.x } / CGFloat(p.count) }
        let sorted = strokes.sorted { meanX($0) < meanX($1) }
        guard sorted.count == 2, let l = Geometry.fit(.left, sorted[0], width: screen.width, screen: max(screen.width, screen.height)),
              let r = Geometry.fit(.right, sorted[1], width: screen.width, screen: max(screen.width, screen.height)) else { return }
        placement = Placement(left: l, right: r)
    }

    // MARK: accents: flick up for á é í ó ú, further up for ő ű, down for ö ü, or hold and slide

    private struct Pop {
        var id: Int, base: String, index: Int, capital: Bool
        var start: CGPoint, now: CGPoint
        var open = false, choice = 1, direction: CGFloat = 1, flicked = false
        var timer: Timer?
        var options: [String] { [base] + (Layouts.accents[base] ?? []) }
    }
    private var pop: Pop?
    private let optionWidth: CGFloat = 56

    private func armPop(_ id: Int, _ base: String, _ p: CGPoint) {
        closePop()
        guard let typed = recent.last else { return }
        pop = Pop(id: id, base: base, index: recent.count - 1, capital: typed != typed.lowercased(), start: p, now: p)
        pop?.timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in self?.openPop() }
    }

    private func setAccent(_ s: String) {
        guard let p = pop, p.index < recent.count else { return }
        let c = p.capital ? s.uppercased() : s
        if recent[p.index] == c { return }
        let after = Array(recent[(p.index + 1)...])
        for _ in 0...after.count { erase() }
        put(c); after.forEach(put)
    }

    func openPop() {
        guard var p = pop, !p.open, !p.flicked else { return }
        p.open = true; p.start = p.now
        // The first accent sits under the thumb; the rest run toward the side that has room.
        let n = CGFloat(p.options.count)
        func fits(_ d: CGFloat) -> Bool {
            let a = p.now.x - d * optionWidth, b = p.now.x + d * (n - 2) * optionWidth
            return min(a, b) > optionWidth / 2 + 8 && max(a, b) < screen.width - optionWidth / 2 - 8
        }
        p.direction = fits(1) || !fits(-1) ? 1 : -1
        pop = p
        setAccent(p.options[1])
        setNeedsDisplay()
    }

    private func movePop(_ id: Int, _ at: CGPoint) {
        guard var p = pop, p.id == id, let v = Layouts.accents[p.base] else { return }
        p.now = at
        if p.open {
            let x = 1 + p.direction * (at.x - p.start.x) / optionWidth
            // The choice changes only once the thumb is clearly past halfway.
            if abs(x - CGFloat(p.choice)) > 0.75 {
                p.choice = min(max(Int(x.rounded()), 0), p.options.count - 1)
                pop = p
                setAccent(p.options[p.choice]); setNeedsDisplay()
            }
            pop = p
            return
        }
        let dx = at.x - p.start.x, dy = at.y - p.start.y
        var s = p.base
        if abs(dy) > 24, abs(dy) > 1.3 * abs(dx) {
            s = dy > 0 ? (v.count > 1 ? v[1] : p.base) : (-dy > 70 && v.count > 2 ? v[2] : v[0])
            p.flicked = true
        }
        let acts = p.flicked || hypot(dx, dy) > 24
        if acts { p.timer?.invalidate() }
        pop = p
        if acts { setAccent(s); setNeedsDisplay() }
    }
    private func closePop() { pop?.timer?.invalidate(); pop = nil }

    private func drawPop() {
        guard let p = pop, p.open else { return }
        let n = p.options.count, w = CGFloat(n) * optionWidth
        let firstLeft = p.direction > 0 ? p.start.x - 1.5 * optionWidth : p.start.x - (CGFloat(n) - 1.5) * optionWidth
        let x = min(max(firstLeft, 8), screen.width - w - 8), y = max(p.start.y - 112, lift + 4)
        let box = UIBezierPath(roundedRect: CGRect(x: x - 5, y: y - 5, width: w + 10, height: 64), cornerRadius: 14)
        colour(0xF5F7FA, 0x191D23).setFill(); box.fill(); colour(0xCCD3DD, 0x4A5360).setStroke(); box.stroke()
        for (i, o) in p.options.enumerated() {
            let slot = CGFloat(p.direction > 0 ? i : n - 1 - i)
            let r = CGRect(x: x + slot * optionWidth + 2, y: y, width: optionWidth - 4, height: 54)
            let on = i == p.choice
            if on { accent.setFill(); UIBezierPath(roundedRect: r, cornerRadius: 10).fill() }
            let s = (p.capital ? o.uppercased() : o) as NSString
            let at: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 25, weight: .semibold), .foregroundColor: on ? colour(0xFFFFFF, 0x0C1022) : colour(0x18202C, 0xEDF0F4)]
            let z = s.size(withAttributes: at)
            s.draw(at: CGPoint(x: r.midX - z.width / 2, y: r.midY - z.height / 2), withAttributes: at)
        }
    }
}
