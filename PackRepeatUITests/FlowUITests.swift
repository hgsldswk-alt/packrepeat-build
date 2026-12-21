import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private func launch(_ language: String = "en", extra: [String] = []) {
        app = XCUIApplication()
        let locales = ["en": "en_US", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "ja": "ja_JP", "de": "de_DE", "nl": "nl_NL"]
        app.launchArguments = ["-seed", "-AppleLanguages", "(\(language))", "-AppleLocale", locales[language] ?? "en_US"] + extra
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, scroll: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        _ = target.waitForExistence(timeout: scroll ? 2 : 7)
        if scroll {
            for _ in 0..<5 {
                if target.exists && target.isHittable { break }
                app.swipeUp()
            }
        }
        XCTAssertTrue(target.exists && target.isHittable, id, file: file, line: line)
        target.tap()
    }

    private func expectText(_ id: String, contains text: String) {
        let match = app.descendants(matching: .any).matching(identifier: id)
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 6), "\(id) should show \(text)")
        XCTAssertTrue(match.isHittable, "\(id) should be visible")
    }

    private func shot(_ name: String, screen: XCUIScreenshot? = nil) throws {
        let screenshot = screen ?? app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let path = ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? ProcessInfo.processInfo.environment["TEST_RUNNER_SHOTS_DIR"] {
            do {
                let root = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                try screenshot.pngRepresentation.write(to: root.appendingPathComponent(name + ".png"))
            } catch {
                add(XCTAttachment(string: "Use xcresult attachment: \(error)"))
            }
        }
    }

    func testCoreFlow() {
        launch(extra: ["-code-fixture"])
        XCTAssertTrue(element("paywall.title").waitForExistence(timeout: 7))
        tap("paywall.close")
        XCTAssertTrue(element("home.title").waitForExistence(timeout: 7))

        tap("template.preset.weekend", scroll: true)
        tap("start.days.3")
        XCTAssertTrue(element("packing.title").waitForExistence(timeout: 7))
        tap("pack.item.shirts")
        expectText("status.text", contains: "Marked as packed")
        expectText("packing.progress", contains: "1 /")
        tap("packing.undo")
        expectText("status.text", contains: "Last change undone")
        expectText("packing.progress", contains: "0 /")
        tap("pack.item.shirts")
        tap("packing.review")
        tap("review.mode.forgot")
        tap("review.forgot.socks", scroll: true)
        expectText("status.text", contains: "Added for next time")
        tap("review.mode.optional", scroll: true)
        tap("review.optional.shirts", scroll: true)
        expectText("status.text", contains: "Optional")

        tap("review.back")
        tap("packing.back")
        tap("tab.templates")
        tap("templates.new")
        XCTAssertTrue(element("paywall.title").waitForExistence(timeout: 7))
        tap("paywall.continue")
        tap("templates.import")
        tap("code.preview")
        expectText("code.preview-name", contains: "Beach")
        XCTAssertTrue(element("code.apply").exists)
        tap("panel.close")
        tap("tab.today")
        tap("home.continue")
        tap("packing.share")
        XCTAssertTrue(element("share.preview").waitForExistence(timeout: 7))
        XCTAssertTrue(element("share.send").exists)
        tap("panel.close")
        tap("packing.review")
        tap("review.finish")
        expectText("status.text", contains: "Review saved")
    }

    func testReviewDemo() {
        launch(extra: ["-weather-fixture"])
        XCTAssertTrue(element("paywall.title").waitForExistence(timeout: 7))
        tap("paywall.close")
        XCTAssertTrue(element("home.title").waitForExistence(timeout: 7))
        sleep(2)

        tap("template.preset.weekend", scroll: true)
        tap("start.options")
        tap("start.members", scroll: true)
        element("start.members").typeText("Mia, Leo\n")
        tap("start.destination", scroll: true)
        element("start.destination").typeText("Tokyo")
        if app.keyboards.buttons["Done"].exists { app.keyboards.buttons["Done"].tap() }
        let quickStart = element("start.days.3")
        for _ in 0..<4 {
            if quickStart.isHittable { break }
            app.swipeDown()
        }
        tap("start.days.3")
        XCTAssertTrue(element("packing.title").waitForExistence(timeout: 7))
        sleep(2)

        let legal = element("weather.legal")
        XCTAssertTrue(legal.waitForExistence(timeout: 15))
        for _ in 0..<6 {
            if legal.isHittable { break }
            app.scrollViews["packing.scroll"].firstMatch.swipeUp()
        }
        XCTAssertTrue(element("weather.mark").exists)
        sleep(4)
        sleep(1)

        tap("packing.bags", scroll: true)
        tap("bags.add")
        tap("bags.name")
        element("bags.name").typeText("Daypack\n")
        tap("bags.kind.carryOn")
        tap("bags.save")
        let daypack = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Daypack")).firstMatch
        XCTAssertTrue(daypack.waitForExistence(timeout: 7))
        sleep(2)
        tap("panel.close")

        let mia = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mia ·")).firstMatch
        XCTAssertTrue(mia.waitForExistence(timeout: 7))
        mia.tap()
        tap("pack.quantity.shirts")
        tap("item.bag.1.plus")
        expectText("item.bag.1.count", contains: "1")
        tap("item.save")
        sleep(2)

        tap("packing.simulate")
        XCTAssertTrue(element("night.results").waitForExistence(timeout: 7))
        XCTAssertTrue(element("night.adopt").waitForExistence(timeout: 20))
        sleep(2)

        tap("night.adopt")
        expectText("night.comparison", contains: "→ 0")
        sleep(2)
        tap("night.close")

        tap("packing.review")
        XCTAssertTrue(element("review.title").waitForExistence(timeout: 7))
        sleep(2)
        tap("review.mode.forgot")
        tap("review.forgot.charger", scroll: true)
        expectText("status.text", contains: "Added for next time")
        sleep(2)
    }


    func testWeatherSuggestionsJoinTripWithOneTapEach() throws {
        launch(extra: ["-skip-first-paywall", "-weather-fixture"])
        tap("template.preset.business", scroll: true)
        tap("start.options")
        tap("start.destination", scroll: true)
        element("start.destination").typeText("Tokyo")
        app.keyboards.buttons["Done"].tap()
        let quickStart = element("start.days.3")
        if !quickStart.isHittable { app.swipeDown() }
        tap("start.days.3")
        XCTAssertTrue(element("packing.title").waitForExistence(timeout: 7))

        let fixtures = [
            ("rain", "Chance of rain 60%"), ("warmCoat", "Low −2°C"),
            ("gloves", "Low −2°C"), ("hat", "Low −2°C"), ("sunscreen", "UV index 7"),
            ("extraShirt", "High 29°C"), ("sunglasses", "UV index 7"), ("layers", "Day–night range 12°C")
        ]
        let scroll = app.scrollViews["packing.scroll"].firstMatch
        for (suggestion, reason) in fixtures {
            let id = "weather.suggestion." + suggestion
            expectText(id, contains: reason + " · ")
            XCTAssertTrue(scroll.frame.contains(element(id).frame), "\(id) should fit in the screenshot")
        }
        try shot("paid-02-weather")
        for suggestion in ["rain", "warmCoat", "layers"] {
            let id = "weather.suggestion." + suggestion
            XCTAssertTrue(element(id).isEnabled)
            tap(id, scroll: true)
            XCTAssertFalse(element(id).isEnabled)
            tap("status.dismiss")
        }
        for item in ["jacket", "warmCoat", "umbrella"] {
            let row = element("pack.item." + item)
            XCTAssertTrue(row.waitForExistence(timeout: 7), item)
            for _ in 0..<12 {
                if row.isHittable { break }
                let rowY = row.frame.midY, top = scroll.frame.minY, bottom = scroll.frame.maxY
                let from = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let step: CGFloat = rowY > bottom ? -150 : (rowY < top ? 150 : 0)
                if step == 0 { break }
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: step)))
            }
            if !row.isHittable { print(app.debugDescription) }
            XCTAssertTrue(row.isHittable, item)
        }
    }

    func testStoreScreenshots() throws {
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "de", "nl"] {
            launch(language, extra: ["-skip-first-paywall", "-store-shots"])
            XCTAssertTrue(element("home.continue").waitForExistence(timeout: 7))
            tap("home.continue")
            XCTAssertTrue(element("packing.title").waitForExistence(timeout: 7))
            tap("packing.simulate")
            XCTAssertTrue(element("night.adopt").waitForExistence(timeout: 20))
            XCTAssertTrue(element("night.worst").isHittable)
            try shot("store-\(language)-" + "01-late-bag")

            tap("night.adopt")
            expectText("night.comparison", contains: "1 → 0")
            try shot("store-\(language)-" + "02-cross-packing")
            tap("night.close")

            tap("packing.review")
            XCTAssertTrue(element("review.title").waitForExistence(timeout: 7))
            try shot("store-\(language)-" + "03-review")

            tap("review.back")
            tap("packing.back")
            tap("tab.templates")
            XCTAssertTrue(element("templates.title").waitForExistence(timeout: 7))
            try shot("store-\(language)-" + "04-templates")

            tap("tab.today")
            tap("home.continue")
            tap("packing.share")
            XCTAssertTrue(element("share.preview").waitForExistence(timeout: 7))
            try shot("store-\(language)-" + "05-share")
            tap("panel.close")
            tap("packing.back")
            tap("tab.history")
            tap("history.stats")
            XCTAssertTrue(element("stats.title").waitForExistence(timeout: 7))
            try shot("store-\(language)-" + "06-top-forgotten")
            app.terminate()
        }
    }

    func testPaidScreenshot() throws {
        launch(extra: ["-store-shots", "-paywall"])
        XCTAssertTrue(element("paywall.price").waitForExistence(timeout: 7))
        try shot("paid-01-paywall")
    }
}
