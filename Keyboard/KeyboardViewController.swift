import UIKit

final class KeyboardViewController: UIInputViewController, TextSink {
    private let board = KeyboardView()
    private var height: NSLayoutConstraint!
    private let bar = UIStackView()
    private var globe: UIButton!
    private var extras: [UIButton] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        board.sink = self
        board.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(board)
        height = view.heightAnchor.constraint(equalToConstant: 320)
        height.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            height,
            board.leadingAnchor.constraint(equalTo: view.leadingAnchor), board.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            board.topAnchor.constraint(equalTo: view.topAnchor), board.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        board.onHeight = { [weak self] h in
            guard let self, self.height.constant != h else { return }
            self.height.constant = h
        }
        buildBar()
        board.settings = Settings.load()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iPadOS holds back touches that start near the screen edge, which is where the thumbs are.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        globe.isHidden = !needsInputModeSwitchKey
        let s = view.window?.windowScene?.screen.bounds.size ?? UIScreen.main.bounds.size
        // The keyboard can be narrower than the screen when it floats.
        let w = view.bounds.width
        if w > 0 { board.screen = CGSize(width: w, height: s.height) }
    }

    // MARK: bottom bar

    private func button(_ title: String?, _ image: String?, _ action: Selector) -> UIButton {
        var c = UIButton.Configuration.gray()
        c.title = title
        c.image = image.flatMap { UIImage(systemName: $0) }
        c.cornerStyle = .capsule
        c.buttonSize = .small
        let b = UIButton(configuration: c)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    private func buildBar() {
        globe = button(nil, "globe", #selector(noop))
        globe.removeTarget(nil, action: nil, for: .allEvents)
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        globe.accessibilityLabel = "Next keyboard"
        let gear = button(nil, "slider.horizontal.3", #selector(toggleExtras))
        gear.accessibilityLabel = "Keyboard settings"
        extras = [button("", nil, #selector(nextSize)), button("", nil, #selector(nextBend)), button("", nil, #selector(nextLayout)), button("Reset place", nil, #selector(resetPlace))]
        let hide = button(nil, "keyboard.chevron.compact.down", #selector(hideKeyboard))
        hide.accessibilityLabel = "Hide keyboard"
        ([globe, gear] + extras + [hide]).forEach(bar.addArrangedSubview)
        extras.forEach { $0.isHidden = true }
        bar.spacing = 8
        bar.alignment = .center
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -2),
            bar.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func names() {
        extras[0].configuration?.title = KeySize.all[board.settings.sizeIndex].name
        extras[1].configuration?.title = "Bend \(Int((board.settings.bend * 100).rounded()))%"
        extras[2].configuration?.title = board.settings.layout == .iphone ? "iPhone layout" : "Physical layout"
    }
    @objc private func noop() {}
    @objc private func toggleExtras() { names(); extras.forEach { $0.isHidden.toggle() } }
    @objc private func nextSize() { board.settings.sizeIndex = (board.settings.sizeIndex + 1) % KeySize.all.count; names() }
    @objc private func nextBend() {
        let steps: [CGFloat] = [0, 0.15, 0.3, 0.5, 0.75, 1]
        board.settings.bend = steps.first { $0 > board.settings.bend + 0.01 } ?? 0
        names()
    }
    @objc private func nextLayout() { board.settings.layout = board.settings.layout == .iphone ? .physical : .iphone; names() }
    @objc private func resetPlace() { board.settings.portrait = Placement(); board.settings.landscape = Placement() }
    @objc private func hideKeyboard() { dismissKeyboard() }

    // MARK: text

    private var typing = false
    var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var capitalizes: Bool { textDocumentProxy.autocapitalizationType != UITextAutocapitalizationType.none }
    func insert(_ s: String) { typing = true; textDocumentProxy.insertText(s) }
    func deleteBackward() { typing = true; textDocumentProxy.deleteBackward() }
    func moveCaret(_ n: Int) { typing = true; textDocumentProxy.adjustTextPosition(byCharacterOffset: n) }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        overrideUserInterfaceStyle = textDocumentProxy.keyboardAppearance == .dark ? .dark : .unspecified
        // Our own edits also arrive here; only an empty field or a change we didn't make starts a fresh record.
        if !typing || before.isEmpty { board.textChangedOutside() } else { board.setNeedsDisplay() }
        DispatchQueue.main.async { [weak self] in self?.typing = false }
    }
}
