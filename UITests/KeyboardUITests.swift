import XCTest

/// Opens the real keyboard in the app, types on it and moves it, taking pictures along the way.
final class KeyboardUITests: XCTestCase {
    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    func testRealKeyboard() {
        let app = XCUIApplication()
        app.launch()
        let editor = app.textViews["editor"]
        XCTAssert(editor.waitForExistence(timeout: 20))
        editor.tap()
        sleep(4)
        shot("1-first-keyboard")
        // If another keyboard came up, move on with the globe key.
        for _ in 0..<3 where !app.buttons["Keyboard settings"].exists {
            let globe = app.buttons["Next keyboard"]
            if globe.exists { globe.tap() }
            sleep(3)
        }
        print("KEYBOARD-FOUND \(app.buttons["Keyboard settings"].exists)")
        print("TREE \(app.debugDescription)")
        shot("2-thumb-arc")
        let W = app.frame.width, H = app.frame.height
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
        for (x, y) in [(0.16, 0.80), (0.25, 0.82), (0.80, 0.82), (0.87, 0.80)] as [(CGFloat, CGFloat)] { at(W * x, H * y).tap() }
        sleep(1)
        shot("3-typed")
        print("TYPED [\(editor.value as? String ?? "")]")
        if app.buttons["Keyboard settings"].exists { app.buttons["Keyboard settings"].tap(); sleep(1); shot("4-settings") }
        if app.buttons["Keyboard settings"].exists { app.buttons["Keyboard settings"].tap() }
        // Drag both dots up toward the middle of the screen, where the thumbs are.
        for (x, y) in [(73, 706), (758, 703)] as [(CGFloat, CGFloat)] {
            at(x, y).press(forDuration: 0.1, thenDragTo: at(x, y - 230), withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(1)
            for e in app.descendants(matching: .any).matching(identifier: "board").allElementsBoundByIndex.prefix(1) { print("TRACE \(e.label)") }
        }
        shot("5-raised")
        at(95, 756 - 230).tap(); at(692, 757 - 230).tap()   // q and p in their new place
        sleep(1); shot("6-raised-typed")
        print("TYPED2 [\(editor.value as? String ?? "")]")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3); shot("7-landscape")
        XCUIDevice.shared.orientation = .portrait
    }
}
