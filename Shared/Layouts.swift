import CoreGraphics

enum Side: String, CaseIterable, Codable {
    case left, right
    /// The right half is the left half mirrored.
    var sign: CGFloat { self == .left ? 1 : -1 }
}

struct KeyDef {
    var id: String
    var span = 1
    /// A second copy of a key that disappears when the halves join into a regular keyboard.
    var duplicate = false
}

/// Rows run top to bottom. Within a row, keys run from the screen edge toward the centre.
struct Layout {
    var units: CGFloat
    var offset: [CGFloat]
    var left: [[KeyDef]]
    var right: [[KeyDef]]
    func rows(_ side: Side) -> [[KeyDef]] { side == .left ? left : right }
}

enum LayoutKind: String, Codable { case iphone, physical }

private func row(_ text: String) -> [KeyDef] {
    text.split(separator: " ").map { part in
        let s = String(part)
        if s == "b2" { return KeyDef(id: "b", duplicate: true) }
        let bits = s.split(separator: ":")
        if bits.count == 2, let n = Int(bits[1]) { return KeyDef(id: String(bits[0]), span: n) }
        return KeyDef(id: s)
    }
}

enum Layouts {
    /// The iPhone's Hungarian keyboard. B is on both halves, as on Alice-style split keyboards.
    static let iphone = Layout(
        units: 11, offset: [0, 0.5, 0, 0.5],
        left: [row("q w e r t"), row("a s d f g"), row("shift y x c v b"), row("num space:4")],
        right: [row("bksp p o i u z"), row("enter l k j h"), row("shift . , m n b2"), row("num space:4")])

    /// Behind the 123 key.
    static let symbols = Layout(
        units: 11, offset: [0, 0.5, 0, 0.5],
        left: [row("1 2 3 4 5"), row("- / € ; ("), row("+ % . , ? !"), row("num space:4")],
        right: [row("bksp 0 9 8 7 6"), row("enter \" @ & )"), row("= * # _ '"), row("num space:4")])

    /// A physical Hungarian keyboard, split between 6|7, T|Z, G|H and B|N.
    static let physical = Layout(
        units: 14, offset: [0, 0.5, 0.75, 0.25, 0],
        left: [row("0 1 2 3 4 5 6"), row("q w e r t"), row("a s d f g"), row("í y x c v b"), row("shift:2 space:5")],
        right: [row("bksp ó ü ö 9 8 7"), row("ú ő p o i u z"), row("ű á é l k j h"), row("enter - . , m n b2"), row("shift:2 space:5")])

    static func current(_ kind: LayoutKind, symbols on: Bool) -> Layout {
        kind == .physical ? physical : (on ? symbols : iphone)
    }

    /// Shifted signs on a physical Hungarian keyboard.
    static let shifted: [String: String] = [
        "0": "§", "1": "'", "2": "\"", "3": "+", "4": "!", "5": "%", "6": "/", "7": "=", "8": "(", "9": ")",
        ",": "?", ".": ":", "-": "_"
    ]

    /// Accents of a vowel, in the order flick up, flick down, long flick up.
    static let accents: [String: [String]] = [
        "a": ["á"], "e": ["é"], "i": ["í"], "o": ["ó", "ö", "ő"], "u": ["ú", "ü", "ű"]
    ]
}
