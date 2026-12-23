import CoreGraphics
import Foundation

/// One thumb's sweep: the circle it follows, where along it the thumb rests, and the middle of the stroke.
struct ThumbArc: Codable, Equatable {
    var edge: CGFloat      // pivot distance from its own screen edge
    var cy: CGFloat        // pivot height
    var radius: CGFloat
    var angle: CGFloat     // 0 points at the centre of the screen, negative is up
    var mid: CGPoint
}

/// What is remembered for one screen orientation.
struct Placement: Codable, Equatable {
    var left: ThumbArc?
    var right: ThumbArc?
    var leftOffset = CGPoint.zero
    var rightOffset = CGPoint.zero
    func offset(_ s: Side) -> CGPoint { s == .left ? leftOffset : rightOffset }
    mutating func setOffset(_ s: Side, _ p: CGPoint) { if s == .left { leftOffset = p } else { rightOffset = p } }
}

struct KeySize: Equatable {
    var name: String, pitch: CGFloat, depth: CGFloat
    /// An iPad shows 132 points per inch, so 44 x 52 points is about 8.5 x 10 mm.
    static let all = [KeySize(name: "iPhone size", pitch: 33, depth: 47),
                      KeySize(name: "Large", pitch: 44, depth: 52),
                      KeySize(name: "Extra large", pitch: 52, depth: 60)]
}

struct PlacedKey {
    var def: KeyDef
    var side: Side
    var shape: [CGPoint]
    var centre: CGPoint
    var size: CGFloat
}

/// Places every key. All coordinates are on a canvas the size of the whole screen, with y pointing down, so the
/// keyboard's own view is the bottom part of the canvas however tall it currently is.
struct Geometry {
    var canvas: CGSize
    /// Keys stay between these heights.
    var top: CGFloat
    var bottom: CGFloat
    var layout: Layout
    var size: KeySize
    var bend: CGFloat
    var placement: Placement

    private(set) var keys: [PlacedKey] = []
    private(set) var blend: CGFloat = 0
    private(set) var dots: [Side: CGPoint] = [:]
    /// How far each half was pushed to stay on screen and clear of the other one.
    private(set) var pushed: [Side: CGPoint] = [.left: .zero, .right: .zero]
    private(set) var scaled = false

    static let dotRoom: CGFloat = 34
    private static let far: CGFloat = 0.45, near: CGFloat = 0.15
    /// Narrower than this (a floating or split-screen keyboard) there is only room for a regular keyboard.
    static let compactWidth: CGFloat = 560

    init(canvas: CGSize, top: CGFloat, bottom: CGFloat, layout: Layout, size: KeySize, bend: CGFloat, placement: Placement) {
        self.canvas = canvas; self.top = top; self.bottom = bottom
        self.layout = layout; self.size = size; self.bend = bend; self.placement = placement
        build()
    }

    var compact: Bool { canvas.width < Geometry.compactWidth }

    private func units(_ row: [KeyDef]) -> CGFloat { row.reduce(0) { $0 + CGFloat($1.span) } }
    private func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    private mutating func build() {
        let W = canvas.width
        var arcs: (ThumbArc, ThumbArc)?
        if !compact, let l = placement.left, let r = placement.right { arcs = (l, r) }

        // The closer together the two sweeps were, the more this is a regular keyboard: 0 = split, 1 = joined.
        if compact { blend = 1 } else if let (l, r) = arcs {
            let d = abs(r.mid.x - l.mid.x) / W
            let t = min(max((Geometry.far - d) / (Geometry.far - Geometry.near), 0), 1)
            blend = t * t * (3 - 2 * t)
        } else { blend = 0 }

        // The regular keyboard, centred between the thumbs.
        let rowCount = CGFloat(layout.left.count)
        let fit = min(1, (W - 8) / (layout.units * size.pitch))
        let fp = size.pitch * fit, fh = size.depth * (compact ? max(fit, 0.8) : fit)
        let fw = layout.units * fp, fullH = rowCount * fh
        var c = CGPoint(x: W / 2, y: bottom - fullH / 2 - 4)
        if let (l, r) = arcs { c = CGPoint(x: (l.mid.x + r.mid.x) / 2, y: (l.mid.y + r.mid.y) / 2) }
        let fx = min(max(c.x - fw / 2, 4), W - 4 - fw)
        let fy = min(max(c.y - fullH / 2, top), bottom - fullH)

        let curve = max(bend * (1 - blend), 1e-5)
        let h = mix(size.depth, fh, blend)
        let up = -CGFloat.pi / 2
        var out: [PlacedKey] = []

        for side in Side.allCases {
            let rows = layout.rows(side), sgn = side.sign
            var edge: CGFloat = 2, cy = bottom - 56, R = 4 * size.depth, angle = -40 * CGFloat.pi / 180
            if let (l, r) = arcs {
                let a = side == .left ? l : r
                edge = a.edge; cy = a.cy; R = a.radius; angle = a.angle
                // The real pivot is usually off screen; move it to the edge, keeping the thumb's reach.
                if edge < 2 { R -= (2 - edge) * cos(angle); edge = 2 }
            }
            let above = units(rows[rows.count - 2])
            R = max(R, (rowCount / 2 + 1.2) * size.depth, above * size.pitch / (150 * .pi / 180) + size.depth)
            let px = side == .left ? edge : W - edge

            // Bend straightens and turns the half as a whole, so its rows stay concentric and never overlap.
            let rho = R / curve, th = mix(up, angle, curve)
            let ax = px + sgn * R * cos(angle), ay = cy + R * sin(angle)
            let mx = fx + fw * (side == .left ? 0.25 : 0.75), my = fy + fullH / 2
            let off = compact ? CGPoint.zero : placement.offset(side)
            let ox = mix(ax, mx, blend) - sgn * rho * cos(th) + off.x
            let oy = mix(ay, my, blend) - rho * sin(th) + off.y
            func at(_ r: CGFloat, _ a: CGFloat) -> CGPoint { CGPoint(x: ox + sgn * r * cos(a), y: oy + r * sin(a)) }

            for (i, row) in rows.enumerated() {
                let n = units(row), r = rho + (rowCount / 2 - 0.5 - CGFloat(i)) * h
                let r1 = r - h / 2 + 1.5, r2 = r + h / 2 - 1.5
                // The space row is as long as the row above it.
                let p = size.pitch * (i == rows.count - 1 ? above / n : 1)
                let nLeft = units(layout.left[i]), nFlat = units(row.filter { !$0.duplicate })
                var start: CGFloat = 0
                for def in row {
                    let s0 = start, span = CGFloat(def.span)
                    start += span
                    if def.duplicate && blend > 0.5 { continue }
                    let u = layout.offset[i] + (side == .left ? s0 : nLeft + (nFlat - s0 - span))
                    let xa = fx + u * fp - mx, xb = xa + span * fp
                    let sA = mix((s0 - n / 2) * p, side == .left ? xa : -xb, blend)
                    let sB = mix((s0 + span - n / 2) * p, side == .left ? xb : -xa, blend)
                    let aA = th + sA / r, aB = th + sB / r
                    var shape: [CGPoint] = []
                    let steps = 8
                    for j in 0...steps {
                        let t = CGFloat(j) / CGFloat(steps)
                        shape.append(at(r1, aA + 1.5 / r1 + t * (aB - aA - 3 / r1)))
                    }
                    for j in stride(from: steps, through: 0, by: -1) {
                        let t = CGFloat(j) / CGFloat(steps)
                        shape.append(at(r2, aA + 1.5 / r2 + t * (aB - aA - 3 / r2)))
                    }
                    out.append(PlacedKey(def: def, side: side, shape: shape, centre: at(r, (aA + aB) / 2), size: min(h, (sB - sA) * 1.1)))
                }
            }
        }
        keys = out
        settle()
        for side in Side.allCases {
            guard let k = keys.first(where: { $0.side == side }), let corner = k.shape.last else { continue }
            dots[side] = CGPoint(x: min(max(corner.x - side.sign * 4, 14), W - 14), y: corner.y - 20)
        }
    }

    private mutating func shift(_ side: Side, _ dx: CGFloat, _ dy: CGFloat) {
        if dx == 0 && dy == 0 { return }
        for i in keys.indices where keys[i].side == side {
            keys[i].shape = keys[i].shape.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
            keys[i].centre.x += dx; keys[i].centre.y += dy
        }
        pushed[side]!.x += dx; pushed[side]!.y += dy
    }

    private func bounds(_ side: Side?) -> CGRect {
        var r = CGRect.null
        for k in keys where side == nil || k.side == side {
            for p in k.shape { r = r.union(CGRect(origin: p, size: .zero)) }
        }
        return r
    }

    private func pushIn(_ r: CGRect) -> CGPoint {
        CGPoint(x: max(2 - r.minX, 0) + min(canvas.width - 2 - r.maxX, 0),
                y: max(top - r.minY, 0) + min(bottom - r.maxY, 0))
    }

    /// Keep each half on screen, slide the halves apart until no horizontal line crosses both, and shrink as a last resort.
    private mutating func settle() {
        for side in Side.allCases { let d = pushIn(bounds(side)); shift(side, d.x, d.y) }

        var L: [Int: CGFloat] = [:], R: [Int: CGFloat] = [:]
        for k in keys {
            for i in k.shape.indices {
                let a = k.shape[i], b = k.shape[(i + 1) % k.shape.count]
                // Corners can poke out between two scan lines, so they count on both neighbours.
                for g in [Int(floor(a.y)), Int(ceil(a.y))] {
                    if k.side == .left { L[g] = max(L[g] ?? -.infinity, a.x) } else { R[g] = min(R[g] ?? .infinity, a.x) }
                }
                if abs(a.y - b.y) < 1e-6 { continue }
                var g = Int(ceil(min(a.y, b.y)))
                while CGFloat(g) <= max(a.y, b.y) {
                    let x = a.x + (CGFloat(g) - a.y) / (b.y - a.y) * (b.x - a.x)
                    if k.side == .left { L[g] = max(L[g] ?? -.infinity, x) } else { R[g] = min(R[g] ?? .infinity, x) }
                    g += 1
                }
            }
        }
        var push: CGFloat = 0
        for (g, x) in L { if let r = R[g] { push = max(push, 3 - (r - x)) } }
        if push > 0.05 { shift(.left, -push / 2, 0); shift(.right, push / 2, 0) }

        var box = bounds(nil)
        let f = min(1, (canvas.width - 4) / box.width, (bottom - top) / box.height)
        if f < 1 {
            scaled = true
            let c = CGPoint(x: box.midX, y: box.midY)
            func s(_ p: CGPoint) -> CGPoint { CGPoint(x: c.x + (p.x - c.x) * f, y: c.y + (p.y - c.y) * f) }
            for i in keys.indices { keys[i].shape = keys[i].shape.map(s); keys[i].centre = s(keys[i].centre); keys[i].size *= f }
            box = bounds(nil)
        }
        let d = pushIn(box)
        shift(.left, d.x, d.y); shift(.right, d.x, d.y)
    }

    var highest: CGFloat { min(bounds(nil).minY, dots.values.map { $0.y - 14 }.min() ?? .infinity) }

    // MARK: touches

    static func inside(_ shape: [CGPoint], _ p: CGPoint) -> Bool {
        var inn = false
        var j = shape.count - 1
        for i in shape.indices {
            let a = shape[i], b = shape[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inn.toggle() }
            j = i
        }
        return inn
    }

    func key(containing p: CGPoint) -> Int? { keys.firstIndex { Geometry.inside($0.shape, p) } }

    /// The key under a touch. Gaps, and a 16 point halo around the keyboard, belong to the nearest key.
    func key(near p: CGPoint) -> Int? {
        if let i = key(containing: p) { return i }
        var best: Int?, distance: CGFloat = 16
        for (n, k) in keys.enumerated() {
            for i in k.shape.indices {
                let a = k.shape[i], b = k.shape[(i + 1) % k.shape.count]
                let ux = b.x - a.x, uy = b.y - a.y, len = max(ux * ux + uy * uy, 1e-9)
                let t = min(max(((p.x - a.x) * ux + (p.y - a.y) * uy) / len, 0), 1)
                let d = hypot(p.x - a.x - t * ux, p.y - a.y - t * uy)
                if d < distance { distance = d; best = n }
            }
        }
        return best
    }

    // MARK: sweeps

    /// Turns one thumb's stroke into the circle it follows (a least-squares fit), or nil if it isn't an arc.
    static func fit(_ side: Side, _ pts: [CGPoint], width W: CGFloat, screen: CGFloat) -> ThumbArc? {
        guard pts.count >= 8 else { return nil }
        let n = CGFloat(pts.count)
        let mx = pts.reduce(0) { $0 + $1.x } / n, my = pts.reduce(0) { $0 + $1.y } / n
        var uu: CGFloat = 0, vv: CGFloat = 0, uv: CGFloat = 0, a1: CGFloat = 0, a2: CGFloat = 0
        for p in pts {
            let u = p.x - mx, v = p.y - my, q = u * u + v * v
            uu += u * u; vv += v * v; uv += u * v
            a1 += u * q; a2 += v * q
        }
        let det = uu * vv - uv * uv
        guard abs(det) > 1e-9 else { return nil }
        let uc = (a1 / 2 * vv - a2 / 2 * uv) / det, vc = (uu * a2 / 2 - uv * a1 / 2) / det
        let c = CGPoint(x: uc + mx, y: vc + my), R = sqrt(uc * uc + vc * vc + (uu + vv) / n)
        guard R.isFinite, R >= 60, R <= 2.2 * screen else { return nil }
        guard side == .left ? c.x <= mx : c.x >= mx else { return nil }
        let angles = pts.map { atan2($0.y - c.y, side.sign * ($0.x - c.x)) }
        let mean = atan2(angles.reduce(0) { $0 + sin($1) }, angles.reduce(0) { $0 + cos($1) })
        let turns = angles.map { a -> CGFloat in let d = a - mean; return atan2(sin(d), cos(d)) }
        let lo = turns.min()!, hi = turns.max()!
        guard hi - lo >= 20 * CGFloat.pi / 180 else { return nil }
        return ThumbArc(edge: side == .left ? c.x : W - c.x, cy: c.y, radius: R, angle: mean + (lo + hi) / 2, mid: pts[pts.count / 2])
    }
}
