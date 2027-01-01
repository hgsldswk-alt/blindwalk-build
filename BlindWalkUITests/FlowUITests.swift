import XCTest

final class FlowUITests: XCTestCase {
    @MainActor func testChineseScreens() { captureFlow(language: "zh-Hans", locale: "zh_CN") }
    @MainActor func testEnglishScreens() { captureFlow(language: "en", locale: "en_US") }
    @MainActor func testJapaneseScreens() { captureFlow(language: "ja", locale: "ja_JP") }

    @MainActor private func launch(_ language: String, _ locale: String, extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-BlindWalkScreenshots", "YES", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", locale] + extra
        app.launch()
        return app
    }

    @MainActor private func find(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let e = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 12), id)
        return e
    }

    @MainActor private func tap(_ e: XCUIElement) {
        let predicate = NSPredicate(format: "exists == true AND isEnabled == true AND isHittable == true")
        let ready = XCTNSPredicateExpectation(predicate: predicate, object: e)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, e.description)
        e.tap()
    }

    @MainActor private func captureFlow(language: String, locale: String) {
        let app = launch(language, locale)
        defer { app.terminate() }

        func item(_ id: String) -> XCUIElement { find(app, id) }
        func back() { tap(app.navigationBars.buttons.firstMatch) }
        func openRow(_ id: String) {
            let e = app.descendants(matching: .any).matching(identifier: id).firstMatch
            for _ in 0..<4 {
                if e.exists && e.isHittable { break }
                app.swipeUp()
            }
            tap(e)
        }
        func shot(_ page: String) {
            XCTAssertFalse(app.alerts.firstMatch.exists)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "store-\(language)-\(page)"
            image.lifetime = .keepAlways
            add(image)
        }

        let home = item("home.demo")
        XCTAssertTrue(item("home.start").isHittable)
        XCTAssertTrue(home.isHittable)
        shot("01-home")
        tap(home)
        tap(item("walk.mark"))
        XCTAssertTrue(item("walk.count").label.contains("1"))
        shot("02-record")
        tap(item("walk.arrive"))
        let pad = item("ink.pad")
        let a = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.76))
        let b = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.28))
        a.press(forDuration: 0.15, thenDragTo: b)
        XCTAssertTrue(item("ink.clear").isEnabled)
        shot("03-draw")
        tap(item("ink.reveal"))
        let samples = item("result.samples")
        XCTAssertEqual(samples.label, ["zh-Hans":"61 个轨迹点", "en":"61 route points", "ja":"軌跡 61 点"][language]!)
        shot("04-result")

        tap(item("result.replay"))
        tap(item("replay.play"))
        let clock = item("replay.time")
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != '00:00'"), object: clock)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 6), .completed)
        tap(item("replay.play"))
        shot("05-replay")
        back()

        tap(item("result.map"))
        _ = item("map.replay")
        shot("06-map")
        back()
        openRow("go.spots")
        let pin = item("spot.15")
        shot("07-spots")
        tap(pin)
        XCTAssertEqual(item("replay.time").label, "05:00")
        back()
        back()

        openRow("go.card")
        _ = item("card.image")
        XCTAssertTrue(item("card.share").isEnabled)
        shot("08-card")
        back()
        tap(item("result.home"))
        openRow("go.history")
        _ = item("history.row")
        shot("09-history")
        back()
        let chooser = item("go.missions")
        if !chooser.isHittable { app.swipeDown() }
        tap(chooser)
        _ = item("mission.0")
        shot("10-missions")
        tap(item("mission.1"))
        openRow("go.titles")
        XCTAssertTrue(item("titles.progress").label.contains("0"))
        shot("11-titles")
        back()
        openRow("go.storage")
        XCTAssertTrue(item("backup.export").isEnabled)
        XCTAssertTrue(item("backup.restore").isEnabled)
        shot("12-storage")
    }

    @MainActor func testRecoverOneMistakenPin() {
        let app = launch("zh-Hans", "zh_CN")
        defer { app.terminate() }
        tap(find(app, "home.demo"))
        let before = find(app, "walk.count").label
        tap(find(app, "walk.mark"))
        XCTAssertEqual(find(app, "walk.count").label, "已标记 1 处")
        tap(find(app, "walk.undo"))
        XCTAssertEqual(find(app, "walk.count").label, before)
        XCTAssertEqual(before, "已标记 0 处")
        tap(find(app, "walk.arrive"))
        tap(find(app, "ink.reveal"))
        XCTAssertEqual(find(app, "result.samples").label, "61 个轨迹点")
    }

    @MainActor func testLoadSavedRoute() {
        let app = launch("zh-Hans", "zh_CN", extra: ["-LongFixture"])
        defer { app.terminate() }
        let history = find(app, "go.history")
        if !history.isHittable { app.swipeUp() }
        tap(history)
        let row = find(app, "history.row")
        XCTAssertTrue(row.label.contains("12"))
        tap(row)
        XCTAssertEqual(find(app, "result.samples").label.replacingOccurrences(of: ",", with: ""), "3601 个轨迹点")
    }

    @MainActor func testDraftAndFinishedWalkSurviveRelaunch() {
        let app = launch("en", "en_US", extra: ["-TestJournal", UUID().uuidString])
        defer { app.terminate() }
        tap(find(app, "home.demo"))
        tap(find(app, "walk.mark"))
        XCTAssertEqual(find(app, "walk.count").label, "Pins · 1")
        app.terminate()
        app.launch()
        let resume = find(app, "home.start")
        XCTAssertTrue(resume.label.contains("Resume"))
        tap(resume)
        XCTAssertEqual(find(app, "walk.count").label, "Pins · 1")
        tap(find(app, "walk.arrive"))
        tap(find(app, "ink.reveal"))
        XCTAssertEqual(find(app, "result.samples").label, "61 route points")
        app.terminate()
        app.launch()
        let journal = find(app, "go.history")
        if !journal.isHittable { app.swipeUp() }
        tap(journal)
        tap(find(app, "history.row"))
        XCTAssertEqual(find(app, "result.samples").label, "61 route points")
    }
}
