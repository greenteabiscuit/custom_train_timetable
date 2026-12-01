import XCTest

final class custom_train_timetableUITests: XCTestCase {
    func testNewStationsWidgetPreviewAndWeekdayTimetables() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let stations = app.buttons["station-picker"]
        XCTAssertTrue(stations.waitForExistence(timeout: 10))
        stations.tap()
        app.buttons["馬喰横山"].tap()
        XCTAssertTrue(app.otherElements.containing(.staticText, identifier: "都営新宿線").firstMatch.exists
                      || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "都営新宿線")).firstMatch.exists)
        reveal(app.segmentedControls.buttons["平日"], in: app)
        app.segmentedControls.buttons["平日"].tap()
        XCTAssertTrue(app.staticTexts["全時刻表 · 平日 · 8本"].exists)
        let widgetScreenshot = XCTAttachment(screenshot: app.screenshot())
        widgetScreenshot.name = "馬喰横山-左右2列ウィジェット"
        widgetScreenshot.lifetime = .keepAlways
        add(widgetScreenshot)
        reveal(app.staticTexts["急行 笹塚行き"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["急行 笹塚行き"].firstMatch.exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "馬喰横山-新宿止まりと急行"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        reveal(stations, in: app, towardTop: true)
        stations.tap()
        app.buttons["馬喰町"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "総武快速線")).firstMatch.exists)
        reveal(app.segmentedControls.buttons["平日"], in: app)
        app.segmentedControls.buttons["平日"].tap()
        XCTAssertTrue(app.staticTexts["全時刻表 · 平日 · 38本"].exists)
        app.segmentedControls.buttons["土休日"].tap()
        XCTAssertTrue(app.staticTexts["全時刻表 · 土休日 · 31本"].exists)
        let jrScreenshot = XCTAttachment(screenshot: app.screenshot())
        jrScreenshot.name = "馬喰町-ウィジェットと東京止まり"
        jrScreenshot.lifetime = .keepAlways
        add(jrScreenshot)
    }
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            if towardTop { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    func testJapaneseJRLiveStatusAndRefresh() {
        let app = XCUIApplication()
        app.launchArguments += ["-bakuroRoute", "馬喰町"]
        app.launch()
        XCTAssertTrue(app.buttons["station-picker"].waitForExistence(timeout: 10))
        let status = app.staticTexts.matching(NSPredicate(format:
            "label BEGINSWITH %@ OR label IN %@", "路線：", ["平常運転", "運行情報あり", "運転見合わせ", "列車情報取得済み", "更新待ち", "取得できません", "認証エラー", "未設定"]))
        XCTAssertTrue(status.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["遅延未確認"].firstMatch.exists || app.staticTexts["定刻"].firstMatch.exists ||
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "分遅れ")).firstMatch.exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "馬喰町-日本語リアルタイム表示"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let refresh = app.buttons["refresh-delay"]
        if !refresh.exists { app.swipeUp() }
        XCTAssertTrue(refresh.exists)
        refresh.tap()
    }

}
