import CoreGraphics
import SQLite3
import XCTest

final class SolveFlowTests: XCTestCase {
    @MainActor
    private func openMultiBlindStatistics() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333mbf"]
        app.launch()
        let results = app.buttons["成绩"].firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        app.buttons["results.view"].tap()
        app.buttons["统计"].tap()
        let best = app.buttons["multi.rank.1"]
        XCTAssertTrue(best.waitForExistence(timeout: 8))
        return app
    }

    @MainActor
    func testMultiBlindStatisticsShare() {
        let app = openMultiBlindStatistics()
        app.buttons["statistics.share"].tap()
        let preview = app.images["solve-share.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        let description = preview.value as? String ?? ""
        XCTAssertTrue(description.contains("14 / 16"), description)
        XCTAssertTrue(description.contains("1. 9/10 53:32"), description)
        XCTAssertFalse(app.buttons["statistics-share.trend"].exists)
        XCTAssertFalse(app.buttons["statistics-share.distribution"].exists)
        XCTAssertTrue(app.buttons["solve-share.export"].isEnabled && app.buttons["solve-share.save"].isEnabled)
        captureScreen("MB statsShare")
    }

    @MainActor
    private func scrollChoices(in app: XCUIApplication, from selected: String, to target: String, down: Bool) {
        let choices = app.collectionViews.containing(.button, identifier: "event.choice." + selected).firstMatch
        let frame = choices.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let top = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + 32))
        let bottom = origin.withOffset(CGVector(dx: frame.midX, dy: frame.maxY - 32))
        for _ in 0..<3 where !app.buttons["event.choice." + target].isHittable {
            (down ? top : bottom).press(forDuration: 0.05, thenDragTo: down ? bottom : top, withVelocity: .fast, thenHoldForDuration: 0)
        }
    }

    @MainActor
    func testMultiBlindLeaderboard() {
        let app = openMultiBlindStatistics()
        let best = app.buttons["multi.rank.1"]
        captureScreen("MB leaderboard")
        let event = app.buttons["打乱项目"]
        event.tap()
        scrollChoices(in: app, from: "333mbf", to: "333", down: true)
        app.buttons["event.choice.333"].tap()
        XCTAssertTrue(app.buttons["results.view"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["results.view"].value as? String, "统计")
        event.tap()
        scrollChoices(in: app, from: "333", to: "333mbf", down: false)
        app.buttons["event.choice.333mbf"].tap()
        XCTAssertTrue(best.waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons.matching(identifier: "multi.rank.4").count, 2)
        XCTAssertFalse(app.buttons["multi.rank.5"].exists)
        app.swipeUp()
        XCTAssertTrue(app.buttons["multi.rank.12"].waitForExistence(timeout: 5))
        captureScreen("MB bottom")
        app.buttons["multi.rank.12"].tap()
        XCTAssertTrue(app.buttons["multi.edit"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMultiBlindCountInputs() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333mbf",
                               "-timer.entryMethod", "timer", "-timer.multiBlindCount", "2", "-timer.startDelayTenths", "2"]
        app.launch()
        func checkNumberPad() {
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
            let keys = keyboard.keys.allElementsBoundByIndex.map(\.label)
            XCTAssertTrue((0...9).allSatisfy { keys.contains(String($0)) })
            XCTAssertFalse(keys.contains { $0.lowercased() == "q" })
        }
        let scrambles = app.buttons["timer.relay-scrambles"]
        XCTAssertTrue(scrambles.wait(for: \.isHittable, toEqual: true, timeout: 20))
        scrambles.tap()
        XCTAssertTrue(app.descendants(matching: .any)["relay.diagram.0"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["multi.count"].tap()
        checkNumberPad()
        captureScreen("MB attemptsInput")
        app.alerts.buttons["取消"].tap()
        app.buttons["relay.scrambles.done"].tap()
        XCTAssertTrue(scrambles.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let touch = timerTouchTarget(app.descendants(matching: .any)["timer.readout"].firstMatch)
        touch.press(forDuration: 0.45)
        touch.tap()
        app.buttons["multi.count"].tap()
        checkNumberPad()
        captureScreen("MB solvedInput")
        app.alerts.buttons["取消"].tap()
        app.buttons["multi.penalty.count"].tap()
        let input = app.alerts.textFields.firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        checkNumberPad()
        captureScreen("MB penaltyInput")
        input.typeText("3")
        let ok = app.alerts.buttons["确定"]
        XCTAssertTrue(ok.wait(for: \.isEnabled, toEqual: false, timeout: 3))
        input.typeText(XCUIKeyboardKey.delete.rawValue + "2")
        XCTAssertTrue(ok.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        ok.tap()
        XCTAssertTrue(app.staticTexts["+4 秒"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["multi.penalty.plus"].isEnabled)
    }

    @MainActor
    func testMultiBlindResult() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_MULTI_SECONDS"] = "2731"
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.standard", "333mbf", "-scramble.mode", "standard",
                               "-timer.entryMethod", "timer", "-timer.confirmSolve", "1", "-timer.multiBlindCount", "9", "-timer.multiBlindVoiceEnabled", "NO",
                               "-timer.wcaInspection", "YES", "-timer.startDelayTenths", "2"]
        app.launch()
        let button = app.buttons["timer.relay-scrambles"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 20))
        captureScreen("MB entry")
        button.tap()
        app.buttons["multi.plus"].tap()
        XCTAssertTrue(app.staticTexts["1 / 10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["relay.diagram.0"].firstMatch.waitForExistence(timeout: 10))
        captureScreen("MB list")
        app.buttons["relay.scrambles.done"].tap()
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let touch = timerTouchTarget(app.descendants(matching: .any)["timer.readout"].firstMatch)
        touch.press(forDuration: 0.45)
        touch.tap()
        let minus = app.buttons["multi.minus"]
        XCTAssertTrue(minus.waitForExistence(timeout: 5))
        minus.tap()
        minus.tap()
        XCTAssertTrue(app.staticTexts["得分 6"].waitForExistence(timeout: 5))
        captureScreen("MB zero")
        let penalty = app.buttons["multi.penalty.plus"]
        penalty.tap()
        penalty.tap()
        XCTAssertTrue(app.staticTexts["+4 秒"].waitForExistence(timeout: 3))
        captureScreen("MB result")
        app.buttons["multi.save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer-summary.count"].firstMatch.waitForExistence(timeout: 25))
        XCTAssertFalse(button.label.contains("×"))
        let summary = app.descendants(matching: .any)
        XCTAssertEqual(summary["timer-summary.count"].firstMatch.value as? String, "1 / 1")
        XCTAssertEqual(summary["timer-summary.score"].firstMatch.value as? String, "6")
        XCTAssertEqual(summary["timer-summary.best"].firstMatch.label, "最佳成绩")
        XCTAssertFalse(app.buttons["删除这条成绩"].exists)
        XCTAssertFalse(app.buttons["timer.celebration-replay"].exists)
        XCTAssertFalse(app.buttons["确定"].exists)
        captureScreen("MB saved")
        app.buttons["成绩"].firstMatch.tap()
        let solve = app.buttons["solve-row-1"]
        XCTAssertTrue(solve.waitForExistence(timeout: 10))
        solve.tap()
        XCTAssertTrue(app.buttons["multi.edit"].waitForExistence(timeout: 5))
        let detail = app.descendants(matching: .any)["solve-detail.time"].firstMatch
        XCTAssertFalse((detail.value as? String ?? "").contains("."))
        captureScreen("MB details")
        let penaltyRow = app.descendants(matching: .any)["multi.penalty"].firstMatch
        XCTAssertEqual(penaltyRow.value as? String, "+4秒")
        let original = app.descendants(matching: .any)["multi.original"].firstMatch
        XCTAssertNotNil((original.value as? String)?.range(of: "^[0-9]+:[0-9]{2}[.][0-9]{3}$", options: .regularExpression))
        app.buttons["multi.edit"].tap()
        XCTAssertTrue(app.buttons["multi.penalty.minus"].waitForExistence(timeout: 5))
        captureScreen("MB edit")
        app.buttons["multi.penalty.minus"].tap()
        XCTAssertTrue(app.staticTexts["+2 秒"].waitForExistence(timeout: 3))
        XCTAssertTrue(minus.waitForExistence(timeout: 5))
        minus.tap()
        app.buttons["multi.save"].tap()
        let edited = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "+2秒"), object: penaltyRow)
        XCTAssertEqual(XCTWaiter.wait(for: [edited], timeout: 5), .completed)
        app.buttons["solve-detail.relay-scrambles"].tap()
        XCTAssertTrue(app.staticTexts["1 / 10"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["multi.plus"].exists)
        app.buttons["relay.scrambles.done"].tap()
        app.buttons["solve-detail.share"].tap()
        XCTAssertTrue(app.images["solve-share.preview"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["solve-share.scramble"].exists)
        captureScreen("MB share")
    }

    @MainActor
    func testMultiBlindVoiceIsIndependentOfInspection() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-timer.entryMethod", "timer",
                               "-timer.wcaInspection", "NO"]
        app.launch()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let multi = app.switches["settings.multiBlind.voice"]
        let link = app.buttons["settings.timer.voice"]
        XCTAssertTrue(app.switches["settings.inspection.enabled"].waitForExistence(timeout: 8))
        captureScreen("MB voiceTop")
        XCTAssertFalse(multi.exists)
        XCTAssertFalse(app.switches["settings.inspection.voice"].exists)
        XCTAssertLessThan(app.buttons["settings.timer.gestures"].frame.minY, app.switches["settings.inspection.enabled"].frame.minY)
        if !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        captureScreen("MB voiceSettings")
        link.tap()
        XCTAssertTrue(multi.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["settings.inspection.voice"].exists)
        let female = app.buttons["女声"]
        XCTAssertTrue(female.waitForExistence(timeout: 5))
        female.tap()
        XCTAssertTrue(app.buttons["settings.voice.zh-female-8"].waitForExistence(timeout: 5))
        captureScreen("MB voicePreview")
        let limit = app.buttons["settings.voice.zh-female-multi-60"]
        if !limit.isHittable { app.swipeUp() }
        func checkPlayback(_ button: XCUIElement) {
            button.tap()
            let started = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '播放中'"), object: button)
            wait(for: [started], timeout: 2)
            if button === limit { captureScreen("MB voicePlaying") }
            let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '试听'"), object: button)
            wait(for: [finished], timeout: 5)
        }
        checkPlayback(limit)
        limit.tap()
        limit.tap()
        XCTAssertEqual(limit.value as? String, "试听")
        limit.tap()
        app.buttons["男声"].tap()
        let male = app.buttons["settings.voice.zh-male-multi-60"]
        XCTAssertTrue(male.waitForExistence(timeout: 5))
        XCTAssertEqual(male.value as? String, "试听")
        checkPlayback(male)
        female.tap()
    }

    @MainActor
    func testEnglishVoicePreviewWithRemindersOff() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-timer.entryMethod", "timer",
                               "-timer.wcaInspection", "YES", "-timer.multiBlindVoiceEnabled", "NO",
                               "-timer.inspectionVoiceEnabled", "NO", "-timer.announcementVoice", "female"]
        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.timer.voice"]
        XCTAssertTrue(app.switches["settings.inspection.enabled"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["settings.inspection.voice"].exists)
        XCTAssertFalse(app.switches["settings.multiBlind.voice"].exists)
        if !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        captureScreen("MB voiceSettingsEN")
        link.tap()
        XCTAssertTrue(app.switches["settings.inspection.voice"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["settings.inspection.voice"].value as? String, "0")
        XCTAssertEqual(app.switches["settings.multiBlind.voice"].value as? String, "0")
        let preview = app.buttons["settings.voice.en-female-12"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        captureScreen("MB voicePreviewEN")
        preview.tap()
        XCTAssertEqual(preview.value as? String, "Playing")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.switches["settings.inspection.enabled"].waitForExistence(timeout: 5))
        if !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(app.switches["settings.inspection.voice"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["settings.inspection.voice"].value as? String, "0")
        XCTAssertEqual(app.switches["settings.multiBlind.voice"].value as? String, "0")
    }

    @MainActor
    func testMultiBlindReturnsAtLimitAndKeepsDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_MULTI_SECONDS"] = "3596"
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.standard", "333mbf", "-scramble.mode", "standard",
                               "-timer.entryMethod", "timer", "-timer.multiBlindCount", "5", "-timer.multiBlindVoiceEnabled", "NO",
                               "-timer.startDelayTenths", "2"]
        app.launch()
        XCTAssertTrue(app.buttons["timer.relay-scrambles"].wait(for: \.isHittable, toEqual: true, timeout: 20))
        timerTouchTarget(app.descendants(matching: .any)["timer.readout"].firstMatch).press(forDuration: 0.45)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        // Keep the app offscreen until the simulated 60-minute deadline passes.
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        XCTAssertTrue(app.staticTexts["已达到时间上限"].waitForExistence(timeout: 5))
        app.buttons["multi.minus"].tap()
        app.buttons["multi.penalty.plus"].tap()
        XCTAssertTrue(app.staticTexts["得分 3"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["得分 3"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["multi.adjusted"].label, "60:02")
        captureScreen("MB resumedDraft")
        app.buttons["multi.save"].tap()
        let summary = app.descendants(matching: .any)["timer-summary.best"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        XCTAssertEqual(summary.value as? String, "4/5 60:02")
    }

    @MainActor
    func testMultiBlindLimitAndDiscard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_MULTI_SECONDS"] = "3599"
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.standard", "333mbf", "-scramble.mode", "standard",
                               "-timer.entryMethod", "timer", "-timer.multiBlindCount", "5", "-timer.multiBlindVoiceEnabled", "NO",
                               "-timer.startDelayTenths", "2"]
        app.launch()
        let button = app.buttons["timer.relay-scrambles"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 20))
        timerTouchTarget(app.descendants(matching: .any)["timer.readout"].firstMatch).press(forDuration: 0.45)
        XCTAssertTrue(app.staticTexts["已达到时间上限"].waitForExistence(timeout: 8))
        for _ in 0..<2 { app.buttons["multi.penalty.plus"].tap() }
        XCTAssertTrue(app.staticTexts["multi.adjusted"].wait(for: \.label, toEqual: "60:04", timeout: 5))
        captureScreen("MB overtime")
        for _ in 0..<3 { app.buttons["multi.minus"].tap() }
        XCTAssertTrue(app.staticTexts["DNF"].waitForExistence(timeout: 3))
        captureScreen("MB limit")
        app.buttons["multi.discard"].tap()
        app.alerts.buttons["放弃"].tap()
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["timer-summary.count"].firstMatch.exists)
    }

    @MainActor
    func testMultiBlindManualEntry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.standard", "333mbf", "-scramble.mode", "standard",
                               "-timer.entryMethod", "manual", "-timer.multiBlindCount", "5"]
        app.launch()
        XCTAssertTrue(app.buttons["timer.relay-scrambles"].wait(for: \.isHittable, toEqual: true, timeout: 20))
        let timer = app.descendants(matching: .any)["timer.readout"].firstMatch
        timerTouchTarget(timer).tap()
        app.buttons["manual-result.hour"].tap()
        app.textFields["manual-result.time"].typeText("04532999")
        app.buttons["Next"].tap()
        let minus = app.buttons["multi.minus"]
        XCTAssertTrue(minus.waitForExistence(timeout: 5))
        minus.tap()
        captureScreen("MB English")
        app.buttons["multi.save"].tap()
        let predicate = NSPredicate(format: "value == %@", "4/5 45:32.999")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: timer)], timeout: 12), .completed)
        captureScreen("MB milliseconds")
        app.buttons.matching(identifier: "Results").firstMatch.tap()
        XCTAssertTrue(app.buttons["solve-row-1"].waitForExistence(timeout: 10))
        captureScreen("MB seconds")
        app.buttons["results.view"].tap()
        app.buttons["Statistics"].tap()
        XCTAssertTrue(app.buttons["multi.rank.1"].waitForExistence(timeout: 8))
        captureScreen("MB stats")
    }

    @MainActor
    func testRelayInspectsOnceBeforeTiming() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SELECTED_RELAY"] = "range:2:7"
        app.launchArguments = ["-app.language", "en", "-timer.entryMethod", "timer", "-timer.wcaInspection", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["timer.relay-scrambles"].wait(for: \.isHittable, toEqual: true, timeout: 20))
        let timer = app.descendants(matching: .any)["timer.readout"].firstMatch
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer.inspection"].firstMatch.waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["timer.inspection"].firstMatch.exists)
        center.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer.inspection"].firstMatch.waitForExistence(timeout: 5))
        center.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer-summary.count"].firstMatch.waitForExistence(timeout: 15))
    }

    @MainActor
    func testRelayManualEntryAtDisplayLimit() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = ["-app.language", "en", "-relay.projects.\(session)", "range:2:4", "-timer.entryMethod", "manual"]
        app.launch()
        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        app.buttons["relay.project.range:2:4"].tap()
        XCTAssertTrue(app.buttons["timer.relay-scrambles"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        let timer = app.descendants(matching: .any)["timer.readout"].firstMatch
        timerTouchTarget(timer).tap()
        let hour = app.buttons["manual-result.hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 5))
        hour.tap()
        app.textFields["manual-result.time"].typeText("95959999")
        captureScreen("RelayRange manual")
        app.buttons["Save"].tap()
        let maximum = NSPredicate(format: "value == %@", "9:59:59.999")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: maximum, object: timer)], timeout: 10), .completed)
        captureScreen("RelayRange saved")
    }

    @MainActor
    func testRelayTimingAndHistoryWithoutOpeningScrambles() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = ["-app.language", "en", "-relay.projects.\(session)", "repeat:333:100",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "2"]
        app.launch()
        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        app.buttons["relay.project.repeat:333:100"].tap()
        XCTAssertTrue(app.buttons["timer.relay-scrambles"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        let timer = app.descendants(matching: .any)["timer.readout"]
        let touch = timerTouchTarget(timer)
        touch.press(forDuration: 0.45)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer-summary.count"].firstMatch.waitForExistence(timeout: 25))
        app.tabBars.buttons["Results"].tap()
        let solve = app.buttons["solve-row-1"]
        XCTAssertTrue(solve.waitForExistence(timeout: 10))
        solve.tap()
        app.buttons["solve-detail.relay-scrambles"].tap()
        XCTAssertTrue(app.staticTexts["1 / 100"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["relay.diagram.0"].firstMatch.waitForExistence(timeout: 10))
        captureScreen("Relay100 history")
    }

    @MainActor
    func testRelayEntryPointsInChinese() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let event = app.buttons["打乱项目"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        let range = app.buttons["relay.add.range"]
        let single = app.buttons["relay.add.single"]
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        XCTAssertEqual(range.label, "添加正阶连拧")
        XCTAssertEqual(single.label, "添加单项连拧")
        XCTAssertEqual(range.frame.midY, single.frame.midY, accuracy: 1)
        XCTAssertEqual(single.frame.minX - range.frame.maxX, 24, accuracy: 1)
        XCTAssertTrue(app.staticTexts["暂无项目"].exists)
        XCTAssertTrue(app.staticTexts["点击下方按钮新建"].exists)
        let actions = XCTAttachment(screenshot: app.screenshot())
        actions.name = "中文连拧入口"
        actions.lifetime = .keepAlways
        add(actions)
        single.tap()
        XCTAssertTrue(app.navigationBars["添加单项连拧"].waitForExistence(timeout: 5))
        let count = app.textFields["relay.count"]
        let save = app.buttons["relay.save"]
        XCTAssertEqual(count.placeholderValue, "2–100 次")
        count.tap()
        count.typeText("101")
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(app.staticTexts["请输入 2 到 100 之间的整数"].waitForExistence(timeout: 5))
        count.typeText(XCUIKeyboardKey.delete.rawValue + "0")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["relay.project.repeat:333:100"].firstMatch.waitForExistence(timeout: 5))
        range.tap()
        XCTAssertTrue(app.navigationBars["添加正阶连拧"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["点选两个魔方，确定连拧区间"].waitForExistence(timeout: 5))
        app.buttons["relay.size.3"].tap()
        app.buttons["relay.size.6"].tap()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "中文正阶连拧"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["取消"].tap()
        single.tap()
        count.tap()
        count.typeText("100")
        XCTAssertEqual(save.label, "切换")
        save.tap()
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue((event.value as? String)?.hasSuffix("× 100") == true)
        checkRelayScrambles(app, chinese: true)
    }

    @MainActor
    private func checkRelayScrambles(_ app: XCUIApplication, chinese: Bool) {
        let button = app.buttons["timer.relay-scrambles"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(button.label, chinese ? "查看打乱" : "Scrambles")
        XCTAssertEqual(button.value as? String, chinese ? "100 条" : "6")
        XCTAssertGreaterThan(button.frame.width, app.frame.width * 0.65)
        let readout = app.descendants(matching: .any)["timer.readout"].firstMatch
        if UIDevice.current.userInterfaceIdiom == .phone && app.frame.height > app.frame.width,
           !usesFoldedTimer(in: app, readout: readout) {
            let project = app.buttons[chinese ? "打乱项目" : "Event"]
            let center = (project.frame.maxY + button.frame.minY) / 2
            XCTAssertEqual(readout.frame.midY, center, accuracy: 8)
        }
        let name = chinese ? "Relay100" : "RelayRange"
        captureScreen(name + " timer")
        button.tap()
        let first = app.staticTexts["relay.scramble.0"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        let algorithm = first.label
        XCTAssertFalse(algorithm.isEmpty)
        let done = app.buttons["relay.scrambles.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[chinese ? "1 / 100" : "1 / 6"].exists)
        let diagram = app.descendants(matching: .any)["relay.diagram.0"].firstMatch
        XCTAssertTrue(diagram.waitForExistence(timeout: 10))
        checkRelayRow(first, diagram: diagram)
        let title = app.staticTexts["relay.scramble-title.0"]
        if chinese {
            XCTAssertFalse(title.exists)
        } else {
            XCTAssertEqual(title.label, "2x2x2")
        }
        captureScreen(name + " list")
        done.tap()
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
        button.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(first.label, algorithm)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["relay.scramble.2"].waitForExistence(timeout: 10))
        if !chinese {
            let last = app.staticTexts["relay.scramble.5"]
            for _ in 0..<5 where !last.isHittable { app.swipeUp() }
            XCTAssertTrue(last.wait(for: \.isHittable, toEqual: true, timeout: 8))
            let lastAlgorithm = last.label
            done.tap()
            XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
            button.tap()
            XCTAssertTrue(last.wait(for: \.isHittable, toEqual: true, timeout: 8))
            XCTAssertEqual(last.label, lastAlgorithm)
            let lastDiagram = app.descendants(matching: .any)["relay.diagram.5"].firstMatch
            XCTAssertTrue(lastDiagram.waitForExistence(timeout: 12))
            checkRelayRow(last, diagram: lastDiagram)
        }
        captureScreen(name + " scrolled")
        done.tap()
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    private func checkRelayRow(_ formula: XCUIElement, diagram: XCUIElement) {
        if formula.frame.maxY < diagram.frame.minY {
            XCTAssertGreaterThanOrEqual(diagram.frame.width, 145)
        } else {
            XCTAssertLessThan(formula.frame.maxX, diagram.frame.minX)
            XCTAssertGreaterThanOrEqual(diagram.frame.width, 200)
        }
    }

    @MainActor
    func testRelayScrambleRotation() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = ["-app.language", "zh-Hans", "-relay.projects.\(session)", "range:2:7"]
        app.launch()
        let event = app.buttons["打乱项目"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        app.buttons["relay.project.range:2:7"].tap()
        app.buttons["timer.relay-scrambles"].tap()
        let first = app.staticTexts["relay.scramble.0"]
        let diagram = app.descendants(matching: .any)["relay.diagram.0"].firstMatch
        let second = app.descendants(matching: .any)["relay.diagram.1"].firstMatch
        XCTAssertTrue(diagram.waitForExistence(timeout: 15))
        XCTAssertTrue(second.waitForExistence(timeout: 15))
        let algorithm = first.label
        checkRelayRow(first, diagram: diagram)
        print("Relay portrait", app.frame, first.frame, diagram.frame)
        captureScreen("RelayRange portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(diagram.wait(for: \.isHittable, toEqual: true, timeout: 10))
        XCTAssertEqual(first.label, algorithm)
        checkRelayRow(first, diagram: diagram)
        print("Relay landscape", app.frame, first.frame, diagram.frame)
        captureScreen("RelayRange landscape")
    }

    @MainActor
    func testMegaminxRelayScrambles() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = ["-app.language", "en", "-relay.projects.\(session)", "repeat:minx:3"]
        app.launch()
        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        app.buttons["relay.project.repeat:minx:3"].tap()
        app.buttons["timer.relay-scrambles"].tap()
        let first = app.staticTexts["relay.scramble.0"]
        let diagram = app.descendants(matching: .any)["relay.diagram.0"].firstMatch
        XCTAssertTrue(diagram.waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["relay.scramble-title.0"].exists)
        let algorithm = first.label
        XCTAssertEqual(algorithm.split(separator: "\n").count, 7)
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(diagram.wait(for: \.isHittable, toEqual: true, timeout: 10))
            XCTAssertEqual(first.label, algorithm)
            // Seven lines at up to 14 pt with 3 pt spacing. An extra wrap exceeds this height.
            XCTAssertLessThanOrEqual(first.frame.height, 140)
            if first.frame.maxY >= diagram.frame.minY {
                XCTAssertLessThan(first.frame.maxX, diagram.frame.minX)
            }
            captureScreen(orientation == .portrait ? "RelayMinx portrait" : "RelayMinx landscape")
        }
    }

    @MainActor
    func testRelaySwitch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchEnvironment["CUBEGIN_UI_TEST_HISTORY_RELAY"] = "repeat:333:5"
        app.launchArguments = [
            "-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
            "-relay.projects.\(session)", "\"range:2:7\\nrepeat:333:5\""
        ]
        app.launch()
        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        let initial = event.value as? String
        event.tap()
        app.buttons["event.mode.relay"].tap()
        app.buttons["relay.add.range"].tap()
        app.buttons["relay.size.2"].tap()
        app.buttons["relay.size.7"].tap()
        let save = app.buttons["relay.save"]
        XCTAssertEqual(save.label, "Switch")
        save.tap()
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(event.value as? String, "2×2 – 7×7")
        checkRelayScrambles(app, chinese: false)
        event.tap()
        let range = app.buttons["relay.project.range:2:7"]
        XCTAssertTrue(range.isSelected)
        let single = app.buttons["relay.project.repeat:333:5"]
        single.tap()
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue((event.value as? String)?.hasSuffix("× 5") == true)
        let compact = app.buttons["timer.relay-scrambles"]
        let summary = app.descendants(matching: .any)["timer-summary.count"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(compact.isHittable)
        XCTAssertEqual(compact.frame.width, 82, accuracy: 1)
        XCTAssertLessThan(summary.frame.maxX, compact.frame.minX)
        captureScreen("RelayRange summary")
        event.tap()
        XCTAssertTrue(single.isSelected)
        app.buttons["event.mode.standard"].tap()
        app.buttons["event.choice.333"].tap()
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(event.value as? String, initial)
    }

    @MainActor
    func testRelayLongTrainingLabels() {
        continueAfterFailure = false
        for language in ["zh-Hans", "en"] {
            let chinese = language == "zh-Hans"
            let samples = [
                ("444.hoya.rldx_centers", "4x4x4 Yau/Hoya · RLDX center solved"),
                ("minx.lsll", (chinese ? "五魔方" : "Megaminx") + " · last slot + last layer"),
                ("333.lsll", "3x3x3 CFOP · " + (chinese ? "F2L单组" : "last slot + last layer"))
            ]
            let app = XCUIApplication()
            let session = UUID().uuidString
            let projects = samples.map { "repeat:\($0.0):100" }.joined(separator: "\\n")
            app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
            app.launchArguments = [
                "-app.language", language, "-scramble.mode", "standard", "-scramble.standard", "333",
                "-relay.projects.\(session)", "\"\(projects)\""
            ]
            app.launch()
            let event = app.buttons[chinese ? "打乱项目" : "Event"]
            XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
            event.tap()
            app.buttons["event.mode.relay"].tap()
            let addButton = app.buttons["relay.add.range"]
            XCTAssertTrue(addButton.waitForExistence(timeout: 5))
            for (id, title) in samples {
                let row = app.descendants(matching: .any)["relay.project.repeat:\(id):100"].firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 5))
                XCTAssertEqual(row.label, title + " × 100")
                XCTAssertLessThanOrEqual(row.frame.maxY, addButton.frame.minY + 1)
            }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Relay labels " + language
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    @MainActor
    func testRelayListKeepsActionsFixed() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        let projects = (2...20).map { "repeat:333:\($0)" }.joined(separator: "\\n")
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = [
            "-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
            "-relay.projects.\(session)", "\"\(projects)\""
        ]
        app.launch()
        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
        event.tap()
        app.buttons["event.mode.relay"].tap()
        let range = app.buttons["relay.add.range"]
        let single = app.buttons["relay.add.single"]
        let first = app.descendants(matching: .any)["relay.project.repeat:333:2"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let rangeFrame = range.frame
        let singleFrame = single.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: first.frame.midX, dy: rangeFrame.minY - 20))
        let end = origin.withOffset(CGVector(dx: first.frame.midX, dy: first.frame.midY))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertFalse(first.isHittable)
        XCTAssertTrue(range.isHittable)
        XCTAssertTrue(single.isHittable)
        XCTAssertEqual(range.frame, rangeFrame)
        XCTAssertEqual(single.frame, singleFrame)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Long relay list"
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testRelayList() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        func openList() {
            app.launch()
            let event = app.buttons["Event"]
            XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 20))
            event.tap()
            let relay = app.buttons["event.mode.relay"]
            XCTAssertTrue(relay.waitForExistence(timeout: 5))
            relay.tap()
        }
        openList()
        let range = app.descendants(matching: .any)["relay.project.range:2:7"].firstMatch
        let single = app.descendants(matching: .any)["relay.project.repeat:333.lsll:5"].firstMatch
        let addRange = app.buttons["relay.add.range"]
        let addSingle = app.buttons["relay.add.single"]
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            self.add(shot)
        }
        let save = app.buttons["relay.save"]
        XCTAssertTrue(addRange.waitForExistence(timeout: 5))
        XCTAssertFalse(range.exists)
        XCTAssertEqual(addRange.label, "Add NxN Relay")
        XCTAssertEqual(addSingle.label, "Add Single Event Relay")
        XCTAssertTrue(addSingle.isHittable)
        XCTAssertEqual(addRange.frame.midY, addSingle.frame.midY, accuracy: 1)
        XCTAssertEqual(addSingle.frame.minX - addRange.frame.maxX, 24, accuracy: 1)
        let emptyTitle = app.staticTexts["No relays yet"]
        let emptyHint = app.staticTexts["Tap a button below to create one."]
        XCTAssertTrue(emptyTitle.exists)
        XCTAssertTrue(emptyHint.exists)
        XCTAssertLessThan(emptyTitle.frame.maxY, emptyHint.frame.minY)
        XCTAssertLessThan(emptyHint.frame.maxY, addRange.frame.minY)
        capture("Relay actions")
        func cube(_ size: Int) -> XCUIElement { app.buttons["relay.size.\(size)"] }
        addRange.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(app.navigationBars["Add NxN Relay"].exists)
        let hint = app.staticTexts["Tap two cubes to set the range."]
        XCTAssertTrue(hint.exists)
        let initialFrames = (2...7).map { cube($0).frame }
        XCTAssertEqual(hint.frame.midX, initialFrames[0].union(initialFrames[5]).midX, accuracy: 1)
        cube(7).tap()
        XCTAssertFalse(save.isEnabled)
        XCTAssertEqual(cube(7).frame, initialFrames[5])
        capture("Range start")
        cube(7).tap()
        XCTAssertFalse(save.isEnabled)
        cube(2).tap()
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        XCTAssertFalse(emptyTitle.exists)
        XCTAssertFalse(emptyHint.exists)
        XCTAssertLessThanOrEqual(range.frame.maxY, addRange.frame.minY + 1)
        addRange.tap()
        cube(2).tap()
        cube(7).tap()
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(save.label, "Switch")
        XCTAssertTrue(app.staticTexts["This relay is already in the list."].exists)
        cube(6).tap()
        XCTAssertFalse(save.isEnabled)
        XCTAssertFalse(cube(2).isSelected)
        cube(3).tap()
        XCTAssertTrue(save.isEnabled)
        for size in 2...7 {
            XCTAssertEqual(cube(size).isSelected, (3...6).contains(size))
            XCTAssertEqual(cube(size).frame, initialFrames[size - 2])
            XCTAssertGreaterThanOrEqual(cube(size).frame.height, 44)
        }
        let rangeTop = save.frame.minY
        capture("Range relay")
        app.buttons["Cancel"].tap()
        addSingle.tap()
        XCTAssertTrue(app.buttons["relay.event"].waitForExistence(timeout: 5))
        XCTAssertFalse(cube(2).exists)
        XCTAssertLessThan(save.frame.minY, rangeTop)
        XCTAssertTrue(app.navigationBars["Add Single Event Relay"].exists)
        capture("Single Event")
        app.buttons["relay.event"].tap()
        app.buttons["relay.event.mode.training"].tap()
        app.buttons["3x3x3 CFOP"].tap()
        app.buttons["event.choice.333.lsll"].tap()
        capture("Long training name")
        let count = app.textFields["relay.count"]
        XCTAssertEqual(count.placeholderValue, "2–100")
        count.tap()
        count.typeText("5")
        capture("Repetitions")
        save.tap()
        XCTAssertTrue(single.waitForExistence(timeout: 5))
        app.terminate()
        openList()
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        XCTAssertTrue(single.exists)
        XCTAssertTrue(single.label.hasSuffix("× 5"))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        self.add(screenshot)
        func removeProject(_ project: XCUIElement) {
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let row = project.frame
            let right = origin.withOffset(CGVector(dx: row.maxX - 5, dy: row.midY))
            let left = origin.withOffset(CGVector(dx: row.minX + 10, dy: row.midY))
            right.press(forDuration: 0.05, thenDragTo: left)
            let remove = app.buttons["Remove"].firstMatch
            XCTAssertTrue(remove.wait(for: \.isHittable, toEqual: true, timeout: 5))
            capture("Relay remove action")
            remove.tap()
            XCTAssertTrue(project.waitForNonExistence(timeout: 5))
        }
        removeProject(single)
        XCTAssertTrue(range.exists)
        XCTAssertFalse(emptyTitle.exists)
        removeProject(range)
        XCTAssertTrue(emptyTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(emptyHint.exists)
        XCTAssertTrue(addRange.isHittable)
        XCTAssertTrue(addSingle.isHittable)
    }

#if targetEnvironment(simulator)
    @MainActor
    func testScreenshotDoesNotOfferShareAfterManualEntry() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SCREENSHOT_NOTIFICATION"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "manual"]
        app.launch()

        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 20))
        timerTouchTarget(timer).tap()
        let field = app.textFields["manual-result.time"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("0019800")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["timer.penalty.plusTwo"].waitForExistence(timeout: 5))
        XCTAssertEqual(timer.value as? String, "19.800")

        app.buttons["test.screenshot-notification"].tap()
        XCTAssertFalse(app.buttons["timer.screenshot-share"].waitForExistence(timeout: 1))
    }

    @MainActor
    func testScreenshotShareDismissTargetInChinese() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SCREENSHOT_NOTIFICATION"] = "1"
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0"]
        app.launch()
        XCTAssertTrue(app.buttons["timer.formula-hints"].waitForExistence(timeout: 20))
        let center = timerTouchTarget(app.descendants(matching: .any)["timer.readout"])
        center.press(forDuration: 0.4)
        center.tap()
        XCTAssertTrue(app.buttons["timer.penalty.plusTwo"].waitForExistence(timeout: 5))
        app.buttons["test.screenshot-notification"].tap()
        let prompt = app.buttons["timer.screenshot-share"]
        let dismiss = app.buttons["timer.screenshot-share.dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(dismiss.frame.width, 44)
        XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
        XCTAssertLessThanOrEqual(prompt.frame.maxX, dismiss.frame.minX)
        captureScreen("Share spacing zh")
        dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(prompt.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["timer.penalty.plusTwo"].exists)
    }

    @MainActor
    func testScreenshotOffersShareOnlyForStoppedTimerWithSolve() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SCREENSHOT_NOTIFICATION"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "YES", "-timer.startDelayTenths", "20"]
        app.launch()

        let screenshot = app.buttons["test.screenshot-notification"]
        let share = app.navigationBars["Share result"]
        let prompt = app.buttons["timer.screenshot-share"]
        let timer = app.descendants(matching: .any)["timer.readout"]
        let center = timerTouchTarget(timer)
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))

        screenshot.tap()
        XCTAssertFalse(prompt.waitForExistence(timeout: 1))

        center.tap()
        let inspection = app.descendants(matching: .any)["timer.inspection"]
        XCTAssertTrue(inspection.waitForExistence(timeout: 5))
        screenshot.tap()
        XCTAssertFalse(prompt.waitForExistence(timeout: 1))
        XCTAssertTrue(inspection.exists)

        timerTouchTarget(inspection).tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        screenshot.tap()
        XCTAssertFalse(prompt.waitForExistence(timeout: 1))
        XCTAssertEqual(timer.label, "Stop timer")

        center.tap()
        XCTAssertTrue(app.buttons["timer.penalty.plusTwo"].waitForExistence(timeout: 5))
        screenshot.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertFalse(share.exists)
        XCTAssertGreaterThan(prompt.frame.midY, app.frame.midY)
        if let tabBar = app.tabBars.allElementsBoundByIndex.first, tabBar.frame.midY > app.frame.midY {
            XCTAssertLessThan(prompt.frame.maxY, tabBar.frame.minY)
            XCTAssertLessThan(tabBar.frame.minY - prompt.frame.maxY, 24)
        }
        let diagram = app.descendants(matching: .any)["timer.scramble-diagram"].firstMatch
        XCTAssertTrue(diagram.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(diagram.frame.maxY, prompt.frame.minY)
        captureScreen("Screenshot offers to share without covering the timer")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(prompt.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertLessThanOrEqual(diagram.frame.maxY, prompt.frame.minY)
        captureScreen("Screenshot landscape")
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(prompt.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(prompt.waitForNonExistence(timeout: 6))
        XCTAssertFalse(share.exists)
        app.buttons["timer.screenshot-share.dismiss"].tap()
        XCTAssertFalse(prompt.exists)

        screenshot.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        app.buttons["timer.penalty.plusTwo"].tap()
        let stoppedTime = try XCTUnwrap(timer.value as? String)
        XCTAssertTrue(stoppedTime.hasSuffix("+"))
        XCTAssertTrue(prompt.isHittable)
        prompt.tap()
        let preview = app.images["solve-share.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.label, stoppedTime)
        XCTAssertTrue((preview.value as? String)?.contains("Personal Best") == true)
        captureScreen("Stopped timer screenshot opens the matching solve")

        share.buttons["Close"].tap()
        XCTAssertTrue(screenshot.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(prompt.exists)
        screenshot.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        app.buttons.matching(identifier: "Results").firstMatch.tap()
        XCTAssertTrue(app.buttons["solve-row-1"].waitForExistence(timeout: 10))
        screenshot.tap()
        XCTAssertFalse(prompt.waitForExistence(timeout: 1))
        app.buttons.matching(identifier: "Home").firstMatch.tap()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertFalse(prompt.exists)
        screenshot.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        timerTouchTarget(timer).tap()
        XCTAssertTrue(inspection.waitForExistence(timeout: 5))
        XCTAssertFalse(prompt.exists)
    }
#endif

    @MainActor
    func testMegaminxShareKeepsBottomControlsVisible() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "minx",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "2"]
        app.launch()

        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))
        let center = timerTouchTarget(timer)
        center.press(forDuration: 0.45)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()
        app.tabBars.buttons["Results"].tap()
        let solve = app.buttons["solve-row-1"]
        XCTAssertTrue(solve.waitForExistence(timeout: 10))
        solve.tap()
        app.buttons["solve-detail.share"].tap()

        let export = app.buttons["solve-share.export"]
        let save = app.buttons["solve-share.save"]
        let preview = app.images["solve-share.preview"]
        let scramble = app.buttons["solve-share.scramble"]
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        let controlsY = export.frame.midY
        let compactPreview = preview.frame
        XCTAssertTrue((preview.value as? String)?.contains("Megaminx") == true)
        XCTAssertEqual(scramble.value as? String, "Off")
        scramble.tap()
        XCTAssertEqual(scramble.value as? String, "On")
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(scramble.isHittable)
        XCTAssertTrue(save.isHittable)
        XCTAssertTrue(export.isHittable)
        XCTAssertTrue(app.frame.contains(save.frame))
        XCTAssertTrue(app.frame.contains(export.frame))
        XCTAssertEqual(scramble.label, "Show scramble")
        XCTAssertEqual(save.label, "Save image")
        XCTAssertEqual(export.label, "Share image")
        XCTAssertEqual(scramble.frame.midY, export.frame.midY, accuracy: 1)
        XCTAssertEqual(save.frame.midY, export.frame.midY, accuracy: 1)
        XCTAssertLessThan(scramble.frame.maxX, app.frame.midX)
        XCTAssertGreaterThan(save.frame.minX, app.frame.midX)
        XCTAssertLessThan(save.frame.maxX, export.frame.minX)
        XCTAssertGreaterThanOrEqual(save.frame.width, 44)
        XCTAssertEqual(save.frame.width, export.frame.width, accuracy: 1)
        XCTAssertEqual(scramble.frame.width, export.frame.width, accuracy: 1)
        XCTAssertEqual(export.frame.midY, controlsY, accuracy: 1)
        XCTAssertLessThan(preview.frame.width / preview.frame.height, compactPreview.width / compactPreview.height)
        XCTAssertLessThan(preview.frame.maxY, scramble.frame.minY)
        captureScreen("Megaminx share with all controls in view")
    }

    @MainActor
    func testSingleShareRendersWithAndWithoutScramble() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let olderRecord = app.buttons["solve-row-11"]
        XCTAssertTrue(olderRecord.waitForExistence(timeout: 10))
        olderRecord.tap()
        app.buttons["solve-detail.share"].tap()

        let export = app.buttons["solve-share.export"]
        let preview = app.images["solve-share.preview"]
        let scramble = app.buttons["solve-share.scramble"]
        let celebration = app.buttons["solve-share.celebration"]
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertEqual(preview.label, "19.520")
        let description = try XCTUnwrap(preview.value as? String)
        XCTAssertTrue(description.contains("2001"))
        XCTAssertNotNil(description.range(of: #"\b(?:[01][0-9]|2[0-3]):[0-5][0-9]\b"#, options: .regularExpression))
        XCTAssertNil(description.range(of: #"\b(?:AM|PM)\b"#, options: .regularExpression))
        XCTAssertFalse(description.contains("Personal Best"))
        XCTAssertEqual(scramble.value as? String, "Off")
        captureScreen("Older single without a PB badge")

        app.buttons["Close"].tap()
        app.navigationBars["Solve details"].buttons.firstMatch.tap()
        app.buttons["solve-row-12"].tap()
        app.buttons["solve-detail.share"].tap()
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertEqual(preview.label, "18.990")
        XCTAssertTrue((preview.value as? String)?.contains("Personal Best") == true)
        XCTAssertFalse(celebration.exists)
        captureScreen("Current PB without scramble")

        scramble.tap()
        XCTAssertEqual(scramble.value as? String, "On")
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(try XCTUnwrap(preview.value as? String).contains("Personal Best"))
        captureScreen("Share single with scramble")
        export.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testFirstTabLoadingRevealsContentAndSubsequentVisitsReuseIt() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchEnvironment["CUBEGIN_UI_TEST_SHOW_TAB_LOADING"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "2",
                               "-timer.confirmSolve", "0"]
        app.launch()

        let elements = app.descendants(matching: .any)
        let timer = elements["timer.readout"].firstMatch
        XCTAssertTrue(elements["timer.scramble"].firstMatch.waitForExistence(timeout: 20))
        let touch = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        touch.press(forDuration: 0.45)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))

        let settings = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "side-nav.settings", "Settings"
        )).firstMatch
        let results = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "side-nav.results", "Results"
        )).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.staticTexts["settings.title"].firstMatch.exists)
        XCTAssertTrue(elements["settings.loading"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["General"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Timer"].firstMatch.exists)
        captureScreen("Settings loading")
        let theme = elements["settings.theme"].firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertFalse(elements["settings.loading"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["General"].firstMatch.exists)

        results.tap()
        XCTAssertTrue(app.buttons["Group"].firstMatch.exists)
        XCTAssertTrue(elements["results.loading"].firstMatch.exists)
        let loadingTypes = elements["results.loading-types"].firstMatch
        XCTAssertTrue(loadingTypes.exists)
        let loadingTypesFrame = loadingTypes.frame
        let single = app.buttons["results.average-type.single"].firstMatch
        XCTAssertFalse(single.exists)
        captureScreen("Results loading")
        let newest = elements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "solve-row-")).firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 5))
        XCTAssertFalse(elements["results.loading"].firstMatch.exists)
        XCTAssertTrue(single.isEnabled)
        XCTAssertEqual(elements["results.average-types"].firstMatch.frame.midY, loadingTypesFrame.midY, accuracy: 2)

        settings.tap()
        XCTAssertTrue(theme.exists)
        XCTAssertFalse(elements["settings.loading"].firstMatch.exists)
        results.tap()
        XCTAssertTrue(newest.exists)
        XCTAssertFalse(elements["results.loading"].firstMatch.exists)
    }

    @MainActor
    func testFeedbackOpensNativeFormWithOptionalEmail() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_KEEP_FEEDBACK_NOTICE"] = "1"
        app.launchArguments = ["-app.language", "en", "-feedback.replyEmail", "cached@example.com"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let feedback = app.buttons["settings.about.feedback"]
        for _ in 0..<4 where !feedback.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(feedback.isHittable)
        feedback.tap()

        XCTAssertTrue(app.navigationBars["Feedback & Reviews"].waitForExistence(timeout: 5))
        let screenshots = app.buttons["settings.feedback.screenshots"]
        let send = app.buttons["settings.feedback.send"]
        let message = app.descendants(matching: .any)["settings.feedback.message"].firstMatch
        let email = app.textFields["settings.feedback.email"]
        let count = app.staticTexts["settings.feedback.characterCount"]
        XCTAssertEqual(email.value as? String, "cached@example.com")
        XCTAssertEqual(count.label, "0 of 200 characters")
        XCTAssertTrue(screenshots.exists)
        XCTAssertEqual(screenshots.frame.width, screenshots.frame.height, accuracy: 1)
        XCTAssertEqual(screenshots.frame.minX, message.frame.minX, accuracy: 2)
        XCTAssertEqual(screenshots.frame.maxY, count.frame.maxY, accuracy: 2)
        XCTAssertGreaterThan(count.frame.minX, screenshots.frame.maxX)
        XCTAssertGreaterThan(screenshots.frame.midY, message.frame.midY)
        XCTAssertLessThan(screenshots.frame.midY, email.frame.midY)
        XCTAssertEqual(email.frame.minX, message.frame.minX, accuracy: 2)
        let validation = app.descendants(matching: .any).matching(identifier: "settings.feedback.validation").firstMatch
        send.tap()
        XCTAssertTrue(validation.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Enter your feedback first."].exists)

        message.tap()
        message.typeText("A suggestion")
        XCTAssertFalse(validation.exists)
        XCTAssertEqual(count.label, "12 of 200 characters")
        XCTAssertFalse(app.buttons["settings.feedback.clearMessage"].exists)
        message.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(count.label, "11 of 200 characters")

        app.buttons["settings.feedback.clearEmail"].tap()
        XCTAssertEqual(email.value as? String, "Email (optional)")
        email.tap()
        email.typeText("invalid-email")
        for _ in 0..<2 where !send.isHittable { app.swipeUp() }
        send.tap()
        XCTAssertTrue(app.staticTexts["Enter a valid email address."].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAboutShowsChangelogAndAppStoreUpdate() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-cubegin-preview-app-update"]
        app.launch()

        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let changelog = app.buttons["settings.about.changelog"]
        for _ in 0..<4 where !changelog.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(changelog.isHittable)
        changelog.tap()
        let navigation = app.navigationBars["更新记录"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        let back = navigation.buttons.firstMatch
        XCTAssertTrue(back.exists)
        let version = app.staticTexts["1.0.0"]
        XCTAssertTrue(version.exists)
        XCTAssertEqual(version.frame.minX, back.frame.minX, accuracy: 1)
        XCTAssertTrue(app.staticTexts["支持触屏和实体键盘计时，可开启 WCA 观察并自定义轻扫手势。"].exists)
        let changelogScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        changelogScreenshot.name = "Changelog content insets"
        changelogScreenshot.lifetime = .keepAlways
        add(changelogScreenshot)
        back.tap()

        app.buttons["settings.about.checkForUpdates"].tap()
        let alert = app.alerts["Cubegin 1.1.0 已发布"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Improved timer gestures")).firstMatch.exists)
        XCTAssertTrue(alert.buttons["前往 App Store"].exists)
        alert.buttons["稍后"].tap()
        XCTAssertTrue(changelog.isHittable)
    }

    @MainActor
    func testVersionCopiesHiddenDeviceIDOnFifthTap() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        // The hosted runner can spend most of the normal toast lifetime taking AX snapshots.
        app.launchEnvironment["CUBEGIN_UI_TEST_EXTENDED_DEVICE_ID_TOAST"] = "1"
        app.launchArguments = ["-app.language", "en"]

        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let version = app.buttons["settings.about.version"]
        let privacy = app.buttons["settings.about.privacy"]
        for _ in 0..<4 where !privacy.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(version.isHittable)
        let displayedVersion = [version.label, version.value as? String ?? ""].joined(separator: " ")
        XCTAssertNotNil(displayedVersion.range(of: #"\d+(\.\d+)*\(\d+(\.\d+)*\)"#, options: .regularExpression))
        captureScreen("Installed version and build")
        let feedback = app.buttons["settings.about.feedback"]
        let checkForUpdates = app.buttons["settings.about.checkForUpdates"]
        let changelog = app.buttons["settings.about.changelog"]
        let importResults = app.buttons["settings.results.import"]
        let clearResults = app.buttons["settings.results.clear"]
        let includeDNF = app.switches["settings.results.includeDNFInWorst"]
        XCTAssertTrue(checkForUpdates.exists && changelog.exists && privacy.exists && feedback.exists)
        XCTAssertTrue(importResults.exists && clearResults.exists && includeDNF.exists)
        XCTAssertLessThan(checkForUpdates.frame.midY, version.frame.midY)
        XCTAssertLessThan(version.frame.midY, changelog.frame.midY)
        XCTAssertLessThan(changelog.frame.midY, privacy.frame.midY)
        XCTAssertLessThan(privacy.frame.midY, feedback.frame.midY)
        XCTAssertLessThan(importResults.frame.midY, clearResults.frame.midY)
        XCTAssertLessThan(clearResults.frame.midY, includeDNF.frame.midY)
        XCTAssertFalse(app.descendants(matching: .any)["settings.deviceID"].exists)
        let copied = app.descendants(matching: .any)["settings.deviceID.copied"].firstMatch
        for _ in 0..<4 { version.tap() }
        XCTAssertFalse(copied.exists)
        version.tap()
        XCTAssertTrue(copied.waitForExistence(timeout: 5))
    }

    @MainActor
    func testCelebrationReplaysOnlyWhileTheLatestSolveQualifies() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        // On hosted simulators, accessibility snapshots can outlast the normal toast.
        app.launchEnvironment["CUBEGIN_UI_TEST_EXTENDED_CELEBRATION"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.entryMethod", "timer", "-timer.startDelayTenths", "0", "-timer.wcaInspection", "NO"]
        app.launch()

        let replay = app.buttons["timer.celebration-replay"]
        let hints = app.buttons["timer.formula-hints"]
        let readout = app.descendants(matching: .any)["timer.readout"]
        let toast = app.descendants(matching: .any)["timer.celebration-toast"]
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
        XCTAssertTrue(readout.exists)
        XCTAssertFalse(app.buttons["timer.confetti-preview"].exists)
        XCTAssertFalse(replay.exists)
        XCTAssertFalse(toast.exists)

        let target = timerTouchTarget(readout)
        target.tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        target.tap()
        XCTAssertTrue(toast.wait(for: \.label, toEqual: "First result", timeout: 2))
        let toastFrame = toast.frame
        captureScreen("First result toast")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 12))
        XCTAssertEqual(toastFrame.midX, readout.frame.midX, accuracy: 2)
        XCTAssertGreaterThan(toastFrame.minY, readout.frame.maxY)
        let delete = app.buttons["Delete this solve"]
        XCTAssertTrue(replay.exists)
        XCTAssertGreaterThan(replay.frame.midX, delete.frame.midX)
        XCTAssertEqual(replay.frame.midY, delete.frame.midY, accuracy: 2)
        captureScreen("Post-solve controls")

        let dnf = app.buttons["timer.penalty.dnf"]
        dnf.tap()
        XCTAssertTrue(replay.waitForNonExistence(timeout: 3))
        dnf.tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 3))
        XCTAssertFalse(toast.waitForExistence(timeout: 2))
        replay.tap()
        XCTAssertTrue(toast.wait(for: \.label, toEqual: "First result", timeout: 2))
        delete.tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(replay.waitForNonExistence(timeout: 3))
        XCTAssertTrue(toast.waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testCombinedPersonalBestToastAppearsAtTheBottom() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        // On hosted simulators, accessibility snapshots can outlast the normal toast.
        app.launchEnvironment["CUBEGIN_UI_TEST_EXTENDED_CELEBRATION"] = "1"
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments += ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.entryMethod", "timer", "-timer.startDelayTenths", "0", "-timer.wcaInspection", "NO"]
        app.launch()

        let elements = app.descendants(matching: .any)
        let readout = elements["timer.readout"]
        let scramble = elements["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        XCTAssertTrue(readout.exists)
        let diagram = elements["timer.scramble-diagram"]
        let initialDiagramFrame = diagram.frame
        let target = timerTouchTarget(readout)
        target.tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "停止计时", timeout: 5))
        target.tap()

        let toasts = elements.matching(identifier: "timer.celebration-toast")
        let toast = toasts.firstMatch
        XCTAssertTrue(toast.wait(for: \.label, toEqual: "单次、Ao5、Ao12 新纪录", timeout: 3))
        XCTAssertEqual(toasts.count, 1)
        let toastFrame = toast.frame
        XCTAssertFalse(toastFrame.isEmpty)
        captureScreen("Combined personal best toast")
        let readoutCenterY = readout.frame.midY
        let isFoldedTimer = usesFoldedTimer(in: app, readout: readout)
        XCTAssertEqual(toastFrame.midX, readout.frame.midX, accuracy: 2)
        XCTAssertGreaterThan(toastFrame.minY, readout.frame.maxY)
        XCTAssertGreaterThan(toastFrame.midY, app.frame.minY + app.frame.height * 2 / 3)
        if isFoldedTimer {
            XCTAssertTrue(diagram.waitForExistence(timeout: 5))
            XCTAssertLessThan(diagram.frame.maxY, app.frame.midY)
            XCTAssertEqual(diagram.frame.maxY, initialDiagramFrame.maxY, accuracy: 1)
            XCTAssertGreaterThan(toastFrame.minY, app.buttons["timer.celebration-replay"].frame.maxY)
        }
        let tabBar = app.tabBars.firstMatch
        if tabBar.exists, tabBar.frame.minY > app.frame.midY {
            XCTAssertLessThan(toastFrame.maxY, tabBar.frame.minY)
            if !isFoldedTimer {
                let gap = tabBar.frame.minY - toastFrame.maxY
                XCTAssertGreaterThanOrEqual(gap, 20)
                XCTAssertLessThan(gap, 32)
            }
        }
        XCTAssertTrue(toast.waitForNonExistence(timeout: 12))
        XCTAssertEqual(readout.frame.midY, readoutCenterY, accuracy: 2)
        XCTAssertTrue(app.buttons["timer.celebration-replay"].exists)
        captureScreen("Record scores after the toast fades")
    }

    @MainActor
    func testAverageRecordCrownsAfterManualEntry() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
                      "The Duo has a separate timer touch surface.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait

        for (input, record, title) in [("0019800", "ao5", "Ao5 & Ao12 PBs"), ("0023000", "ao12", "Ao12 PB")] {
            let app = XCUIApplication()
            app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
            app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
            app.launchEnvironment["CUBEGIN_UI_TEST_EXTENDED_CELEBRATION"] = "1"
            app.launchArguments += ["-app.language", "en", "-scramble.standard", "333", "-timer.entryMethod", "manual"]
            app.launch()

            let elements = app.descendants(matching: .any)
            XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 20))
            timerTouchTarget(elements["timer.readout"]).tap()
            let field = app.textFields["manual-result.time"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.typeText(input)
            app.buttons["Save"].tap()
            let toasts = elements.matching(identifier: "timer.celebration-toast")
            XCTAssertTrue(toasts.firstMatch.wait(for: \.label, toEqual: title, timeout: 5))
            XCTAssertEqual(toasts.count, 1)
            captureScreen("Record crown \(record)")
            app.terminate()
        }
    }

    @MainActor
    func testTimerHeaderButtonsRespondAtTheirInnerEdges() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let project = app.buttons["Event"]
        let hints = app.buttons["timer.formula-hints"]
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
        XCTAssertTrue(project.isHittable)
        XCTAssertGreaterThanOrEqual(project.frame.width, 64)
        XCTAssertGreaterThanOrEqual(hints.frame.width, 64)
        XCTAssertEqual(project.frame.midY, hints.frame.midY, accuracy: 1)

        project.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let threeByThree = app.buttons["event.choice.333"]
        XCTAssertTrue(threeByThree.waitForExistence(timeout: 5))
        threeByThree.tap()

        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
        hints.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["assist.close"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testInlineRouxBottom() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.puzzles.assist"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let cube = app.buttons["inline.event.333"]
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["随打乱显示"].exists)
        XCTAssertFalse(app.buttons["辅助面板"].exists)
        XCTAssertFalse(app.buttons["随打乱显示"].exists)
        cube.tap()
        let done = app.buttons["inline.done"]
        let down = app.buttons["inline.face.D"]
        app.buttons["inline.method.roux-s1"].tap()
        XCTAssertTrue(down.isSelected)
        XCTAssertFalse(app.buttons["inline.all"].exists)
        app.buttons["inline.face.U"].tap()
        XCTAssertFalse(down.isSelected)
        down.tap()
        captureScreen("Config-RouxSettings")
        done.tap()
        app.tabBars.buttons["首页"].tap()
        let elements = app.descendants(matching: .any)
        let hints = elements["timer.inline-assist"]
        func checkRows() {
            XCTAssertTrue(hints.waitForExistence(timeout: 20))
            for block in ["LD", "FD", "RD", "BD"] {
                XCTAssertTrue(hints.label.contains(block + ":"))
            }
            XCTAssertLessThanOrEqual(elements["timer.scramble"].frame.maxY, hints.frame.minY + 1)
            let window = app.windows.firstMatch.frame
            XCTAssertTrue(window.contains(hints.frame), "window=\(window), hints=\(hints.frame)")
        }
        captureScreen("Config-Roux")
        checkRows()
        XCTAssertLessThan(hints.frame.maxY, elements["timer.readout"].frame.minY)
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCUIDevice.shared.orientation = .landscapeLeft
            defer { XCUIDevice.shared.orientation = .portrait }
            checkRows()
            captureScreen("Config-RouxWide")
        }
    }

    @MainActor
    func testInlineEOBottom() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.puzzles.assist"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let cube = app.buttons["inline.event.333"]
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["随打乱显示"].exists)
        XCTAssertFalse(app.buttons["辅助面板"].exists)
        XCTAssertFalse(app.buttons["随打乱显示"].exists)
        cube.tap()
        let done = app.buttons["inline.done"]
        let down = app.buttons["inline.face.D"]
        let front = app.buttons["inline.face.F"]
        app.buttons["inline.method.eoline"].tap()
        XCTAssertTrue(down.isSelected)
        XCTAssertFalse(app.buttons["inline.all"].exists)
        front.tap()
        XCTAssertTrue(front.isSelected)
        XCTAssertFalse(down.isSelected)
        front.tap()
        XCTAssertTrue(front.isSelected && done.isEnabled)
        down.tap()
        captureScreen("Config-EOSettings")
        done.tap()
        let hints = app.descendants(matching: .any)["timer.inline-assist"]
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertTrue(hints.label.contains("FB:") && hints.label.contains("LR:"))
        captureScreen("Config-EOLine")
        settings.tap()
        if !cube.exists { link.tap() }
        cube.tap()
        app.buttons["inline.method.eofc"].tap()
        XCTAssertTrue(down.isSelected)
        front.tap()
        done.tap()
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertEqual(hints.value as? String, "EOFC")
        XCTAssertTrue(hints.label.contains("UD:") && hints.label.contains("LR:"))
        captureScreen("Config-EOFC")
    }

    @MainActor
    func testPuzzleSettingsSection() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-timer.entryMethod", "timer"]
        app.launch()
        let settings = app.buttons.matching(NSPredicate(format: "label == %@", "设置")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let voice = app.buttons["settings.timer.voice"]
        let colors = app.buttons["settings.puzzles.colors"]
        let assist = app.buttons["settings.puzzles.assist"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        captureScreen("Settings-top")
        let imports = app.buttons["settings.results.import"]
        if !imports.isHittable {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let heading = app.staticTexts["魔方"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertTrue(voice.exists)
        XCTAssertLessThan(voice.frame.midY, heading.frame.midY)
        XCTAssertLessThan(heading.frame.midY, colors.frame.midY)
        XCTAssertLessThan(colors.frame.midY, assist.frame.midY)
        XCTAssertTrue(imports.waitForExistence(timeout: 5))
        XCTAssertLessThan(assist.frame.midY, imports.frame.midY)
        captureScreen("Settings-puzzles")
        colors.tap()
        XCTAssertTrue(app.buttons["palette.cube"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(assist.waitForExistence(timeout: 5))
        assist.tap()
        XCTAssertTrue(app.buttons["inline.event.333"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSyncedPaletteWaitsUntilLeavingTimer() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_PALETTE_SYNC"] = "1"
        app.launchArguments = ["-app.language", "zh-Hans"]
        app.launch()
        let sync = app.buttons["test.palette-sync"]
        XCTAssertTrue(sync.wait(for: \.isHittable, toEqual: true, timeout: 20))
        XCTAssertEqual(sync.value as? String, "blue")
        sync.tap()
        sync.tap()
        XCTAssertEqual(sync.value as? String, "blue")
        captureScreen("Timer pending palette")
        app.buttons.matching(identifier: "设置").firstMatch.tap()
        let entry = app.buttons["settings.appearance"]
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        XCTAssertEqual(entry.value as? String, "樱花粉")
        sync.tap()
        XCTAssertEqual(entry.value as? String, "薄荷绿")
        entry.tap()
        app.buttons["appearance.orange"].tap()
        app.buttons.matching(identifier: "首页").firstMatch.tap()
        XCTAssertEqual(sync.value as? String, "orange")
        sync.tap()
        XCTAssertEqual(sync.value as? String, "orange")
        app.terminate()
        app.launch()
        XCTAssertTrue(sync.waitForExistence(timeout: 20))
        XCTAssertEqual(sync.value as? String, "mint")
    }

    @MainActor
    func testPickerTintAfterChangingPalette() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchArguments = ["-app.language", "zh-Hans", "-cubegin-show-settings"]
        app.launch()
        let entry = app.buttons["settings.appearance"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        app.buttons["appearance.lavender"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        func checkValues() throws {
            let reference = try valueColor(app.buttons["settings.timer.confirmation"])
            for id in ["settings.theme", "settings.language"] {
                let actual = try valueColor(app.buttons[id])
                for channel in 0..<3 {
                    XCTAssertEqual(actual[channel], reference[channel], accuracy: 12, id)
                }
            }
        }
        try checkValues()
        captureScreen("initial")
        for color in ["blue", "mint", "orange", "mono"] {
            entry.tap()
            let option = app.buttons["appearance." + color]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            if !option.isHittable { app.swipeUp() }
            let optionName = option.label
            XCTAssertFalse(optionName.isEmpty)
            option.tap()
            XCTAssertTrue(option.isSelected)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(entry.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(entry.value as? String, optionName)
            captureScreen(color)
            try checkValues()
        }
        app.buttons.matching(identifier: "成绩").firstMatch.tap()
        XCTAssertTrue(app.buttons["results.view"].waitForExistence(timeout: 8))
        captureScreen("results")
    }

    // Sample the strongest text pixel on the value side, away from row separators.
    @MainActor
    private func valueColor(_ picker: XCUIElement) throws -> SIMD3<Double> {
        let image = try XCTUnwrap(picker.screenshot().image.cgImage)
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        func rgb(_ x: Int, _ y: Int) -> SIMD3<Double> {
            let i = 4 * (y * image.width + x)
            return SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2]))
        }
        let background = rgb(image.width / 2, image.height / 4).sum()
        var text = rgb(image.width / 2, image.height / 4)
        for y in (image.height / 4)..<(3 * image.height / 4) {
            for x in (image.width / 2)..<image.width {
                let sample = rgb(x, y)
                if abs(sample.sum() - background) > abs(text.sum() - background) { text = sample }
            }
        }
        return text
    }

    @MainActor
    func testAppColors() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-cubegin-show-settings"]
        app.launch()
        let entry = app.buttons["settings.appearance"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        let mint = app.buttons["appearance.mint"]
        XCTAssertTrue(mint.waitForExistence(timeout: 5))
        mint.tap()
        XCTAssertTrue(mint.isSelected)
        let preview = app.descendants(matching: .any)["appearance.preview"].firstMatch
        XCTAssertTrue(preview.exists)
        XCTAssertLessThan(preview.frame.maxY, mint.frame.minY)
        XCTAssertGreaterThan(mint.frame.midY, app.frame.midY)
        let mono = app.buttons["appearance.mono"]
        XCTAssertEqual(mono.frame.midY, mint.frame.midY, accuracy: 1)
        XCTAssertGreaterThanOrEqual(mono.frame.width, 44)
        XCTAssertGreaterThanOrEqual(mono.frame.height, 44)
        XCTAssertEqual(mono.label, "黑白")
        captureScreen("Mint")
        for removed in ["appearance.custom", "appearance.auto", "appearance.reset"] {
            XCTAssertFalse(app.buttons[removed].exists)
        }
        app.buttons["appearance.lavender"].tap()
        captureScreen("Presets")
        app.terminate()
        app.launchArguments.removeAll { $0 == "-cubegin-show-settings" }
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launch()
        let results = app.buttons.matching(identifier: "成绩").firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        captureScreen("Themed timer")
        results.tap()
        XCTAssertTrue(app.buttons["results.view"].waitForExistence(timeout: 8))
        captureScreen("Themed results")
        app.buttons.matching(identifier: "设置").firstMatch.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        let lavender = app.buttons["appearance.lavender"]
        XCTAssertTrue(lavender.waitForExistence(timeout: 5))
        XCTAssertTrue(lavender.isSelected)
        let blue = app.buttons["appearance.blue"]
        blue.tap()
        XCTAssertTrue(blue.isSelected)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(blue.wait(for: \.isHittable, toEqual: true, timeout: 5))
        captureScreen("Wide")
    }

    @MainActor
    func testPuzzleColors() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let settings = app.buttons.matching(NSPredicate(format: "label == %@", "设置")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let colors = app.buttons["settings.puzzles.colors"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        if !colors.isHittable { app.swipeUp() }
        XCTAssertTrue(colors.waitForExistence(timeout: 5))
        colors.tap()
        let cube = app.buttons["palette.cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        captureScreen("Palettes")
        let done = app.buttons["palette.done"]
        let up = app.buttons["palette.face.U"]
        let down = app.buttons["palette.face.D"]
        cube.tap()
        up.tap()
        let mode = app.segmentedControls["faceColor.mode"]
        let black = app.buttons["faceColor.#000000"]
        XCTAssertTrue(black.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["UIColorPicker"].exists)
        let yellow = app.buttons["faceColor.#FFFF00"]
        XCTAssertFalse(yellow.isEnabled)
        XCTAssertTrue(app.buttons["faceColor.#FFFFFF"].isEnabled)
        captureScreen("Palette-presets")
        black.tap()
        XCTAssertTrue(black.isSelected)
        captureScreen("Palette-black")
        let grid = mode.buttons.element(boundBy: 1)
        grid.tap()
        XCTAssertTrue(black.isSelected)
        XCTAssertFalse(yellow.isEnabled)
        captureScreen("Palette-grid")
        app.buttons["faceColor.#FFFFFF"].tap()
        let custom = mode.buttons.element(boundBy: 2)
        custom.tap()
        let red = app.textFields["faceColor.R"]
        XCTAssertEqual(red.value as? String, "255")
        let spectrum = app.descendants(matching: .any)["faceColor.spectrum"].firstMatch
        spectrum.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        captureScreen("Palette-spectrum")
        XCTAssertNotEqual(red.value as? String, "255")
        grid.tap()
        black.tap()
        custom.tap()
        red.tap()
        let confirmColor = app.buttons["faceColor.done"]
        red.typeText("255")
        XCTAssertFalse(confirmColor.isEnabled)
        captureScreen("Palette-occupied")
        red.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "42")
        XCTAssertTrue(confirmColor.isEnabled)
        XCTAssertEqual(red.value as? String, "42")
        captureScreen("Palette-rgb")
        // The floating iPad number pad can intercept the first tap outside it.
        confirmColor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if !confirmColor.waitForNonExistence(timeout: 2), confirmColor.isHittable {
            confirmColor.tap()
        }
        XCTAssertTrue(up.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(up.value as? String, "#2A0000")
        captureScreen("Palette-custom")
        up.tap()
        XCTAssertFalse(yellow.isEnabled)
        app.buttons["faceColor.#FF8433"].tap()
        confirmColor.tap()
        XCTAssertTrue(app.staticTexts["U 面和 L 面颜色过于接近"].waitForExistence(timeout: 5))
        XCTAssertTrue(done.isEnabled)
        captureScreen("Palette-similar")
        app.buttons["palette.reset"].tap()
        XCTAssertFalse(app.staticTexts["palette.conflict"].exists)
        XCTAssertTrue(done.isEnabled)
        app.buttons["取消"].tap()
        for family in ["fto", "minx", "pyram", "skewb", "sq1", "cube"] {
            app.buttons["palette." + family].tap()
            XCTAssertTrue(down.waitForExistence(timeout: 5))
            captureScreen("Palette-" + family)
            if family == "fto" {
                let backRight = app.buttons["palette.face.BR"]
                XCTAssertEqual(backRight.value as? String, "#808080")
                backRight.tap()
                XCTAssertTrue(app.buttons["faceColor.#808080"].isSelected)
                XCTAssertFalse(app.buttons["faceColor.#7C029E"].isEnabled)
                captureScreen("Palette-fto-presets")
                confirmColor.tap()
                down.press(forDuration: 0.8, thenDragTo: backRight, withVelocity: .slow, thenHoldForDuration: 0.3)
                XCTAssertEqual(backRight.value as? String, "#FFFF00")
                XCTAssertEqual(down.value as? String, "#808080")
                backRight.press(forDuration: 0.8, thenDragTo: down, withVelocity: .slow, thenHoldForDuration: 0.6)
                XCTAssertEqual(backRight.value as? String, "#808080")
                XCTAssertEqual(down.value as? String, "#FFFF00")
            }
            let first = family == "pyram" ? app.buttons["palette.face.F"] : up
            let original = first.value as? String
            let other = down.value as? String
            XCTAssertNotEqual(original, other)
            XCTAssertFalse(app.buttons["palette.swap"].exists)
            if family == "cube" {
                let center = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                center.press(forDuration: 0.65)
                XCTAssertFalse(mode.exists)
                XCTAssertFalse(app.buttons["palette.reset"].isEnabled)
                let blank = center.withOffset(CGVector(dx: first.frame.width + 6, dy: 0))
                center.press(forDuration: 0.8, thenDragTo: blank, withVelocity: .slow, thenHoldForDuration: 0.3)
                XCTAssertFalse(mode.exists)
                XCTAssertFalse(app.buttons["palette.reset"].isEnabled)
            }
            first.press(forDuration: 0.8, thenDragTo: down, withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertEqual(first.value as? String, other)
            XCTAssertEqual(down.value as? String, original)
            if family == "cube" { done.tap() } else { app.buttons["取消"].tap() }
            XCTAssertTrue(cube.waitForExistence(timeout: 5))
        }
        cube.tap()
        XCTAssertEqual(up.value as? String, "#FFFF00")
        app.buttons["palette.reset"].tap()
        XCTAssertEqual(up.value as? String, "#FFFFFF")
        app.buttons["取消"].tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "首页")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble-diagram"].waitForExistence(timeout: 15))
        captureScreen("Palette-timer")
    }

    @MainActor
    func testInlineAssistSettings() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.puzzles.assist"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let cube = app.buttons["inline.event.333"]
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["随打乱显示"].exists)
        XCTAssertFalse(app.buttons["辅助面板"].exists)
        XCTAssertFalse(app.buttons["随打乱显示"].exists)
        cube.tap()
        let done = app.buttons["inline.done"]
        let all = app.buttons["inline.all"]
        app.buttons["inline.method.off"].tap()
        XCTAssertFalse(all.exists)
        XCTAssertTrue(done.isEnabled)
        app.buttons["inline.method.xcross"].tap()
        if all.label == "全选" { all.tap() }
        let colors = app.switches["inline.faceColors"].firstMatch
        XCTAssertEqual(colors.value as? String, "0")
        colors.tap()
        XCTAssertEqual(colors.value as? String, "1")
        captureScreen("Config-all")
        all.tap()
        XCTAssertFalse(done.isEnabled)
        captureScreen("Config-empty")
        app.buttons["inline.face.D"].tap()
        app.buttons["inline.face.U"].tap()
        XCTAssertTrue(done.isEnabled)
        captureScreen("Config-faces")
        let down = app.buttons["inline.face.D"]
        let up = app.buttons["inline.face.U"]
        let left = app.buttons["inline.face.L"]
        XCTAssertEqual(down.frame.midY, left.frame.midY, accuracy: 1)
        XCTAssertEqual(up.frame.minX - down.frame.maxX, 8, accuracy: 1)
        XCTAssertGreaterThanOrEqual(down.frame.height, 44)
        XCTAssertEqual(app.buttons["inline.face.R"].frame.minY - down.frame.maxY, 6, accuracy: 1)
        let firstSlot = down.frame
        down.press(forDuration: 0.8, thenDragTo: up, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(up.wait(for: \.frame, toEqual: firstSlot, timeout: 5))
        XCTAssertLessThan(up.frame.midX, down.frame.midX)
        XCTAssertTrue(down.isSelected && up.isSelected)
        done.tap()
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        captureScreen("Config-list")
        app.buttons["inline.event.pyram"].tap()
        app.buttons["inline.method.pyraminx-v"].tap()
        XCTAssertEqual(down.frame.midY, left.frame.midY, accuracy: 1)
        XCTAssertEqual(app.buttons["inline.face.R"].frame.minY - down.frame.maxY, 6, accuracy: 1)
        captureScreen("Config-pyramid")
        app.buttons["取消"].tap()
        app.buttons["inline.event.sq1"].tap()
        app.buttons["inline.method.sq1-shape-ftm"].tap()
        XCTAssertFalse(all.exists)
        XCTAssertTrue(done.isEnabled)
        XCTAssertFalse(colors.exists)
        captureScreen("Config-square")
        app.buttons["取消"].tap()
        app.tabBars.buttons["首页"].tap()
        let hints = app.descendants(matching: .any)["timer.inline-assist"]
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertEqual(hints.value as? String, "XCross")
        XCTAssertTrue(hints.label.contains("D:") && hints.label.contains("U:"))
        XCTAssertFalse(hints.label.contains("L:"))
        captureScreen("Config-timer")
        settings.tap()
        if !cube.exists { link.tap() }
        cube.tap()
        down.tap()
        done.tap()
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertFalse(hints.label.contains(":"))
        XCTAssertTrue(hints.label.hasPrefix("z2"))
        let singleScramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertGreaterThan(hints.frame.minY - singleScramble.frame.maxY, 24)
        captureScreen("Config-single")
        settings.tap()
        if !cube.exists { link.tap() }
        cube.tap()
        all.tap()
        done.tap()
        app.tabBars.buttons["首页"].tap()
        let elements = app.descendants(matching: .any)
        let scramble = elements["timer.scramble"]
        let timer = elements["timer.readout"]
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        for face in ["D", "U", "L", "R", "F", "B"] {
            XCTAssertTrue(hints.label.contains(face + ":"))
        }
        XCTAssertLessThanOrEqual(scramble.frame.maxY, hints.frame.minY + 1)
        XCTAssertLessThan(hints.frame.maxY, timer.frame.minY)
        captureScreen("Config-six")
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCUIDevice.shared.orientation = .landscapeLeft
            defer { XCUIDevice.shared.orientation = .portrait }
            XCTAssertTrue(hints.waitForExistence(timeout: 5))
            captureScreen("Config-wide")
            XCTAssertLessThanOrEqual(scramble.frame.maxY, hints.frame.minY + 1)
            XCTAssertTrue(app.frame.contains(hints.frame))
        }
        settings.tap()
        if !cube.exists { link.tap() }
        cube.tap()
        app.buttons["inline.method.off"].tap()
        done.tap()
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(hints.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testInlineFormulaHintsFollowScrambleAndEvent() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "222",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0"]
        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.puzzles.assist"]
        XCTAssertTrue(app.buttons["settings.timer.gestures"].waitForExistence(timeout: 8))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        for (event, method) in [("222", "222-face"), ("pyram", "pyraminx-v"),
                                ("skewb", "skewb-face"), ("sq1", "sq1-shape-ftm")] {
            app.buttons["inline.event." + event].tap()
            app.buttons["inline.method." + method].tap()
            if event != "sq1" {
                app.buttons["inline.all"].tap()
                app.buttons["inline.face.D"].tap()
            }
            app.buttons["inline.done"].tap()
        }
        app.tabBars.buttons["Home"].tap()
        let elements = app.descendants(matching: .any)
        let formula = elements["timer.scramble"]
        let hints = elements["timer.inline-assist"]
        let timer = elements["timer.readout"]
        var selected = "222"
        for event in ["222", "pyram", "skewb", "sq1", "333"] {
            if event != "222" {
                app.buttons["Event"].tap()
                let choice = app.buttons["event.choice." + event]
                scrollChoices(in: app, from: selected, to: event, down: event == "333")
                selected = event
                XCTAssertTrue(choice.isHittable)
                choice.tap()
            }
            XCTAssertTrue(formula.waitForExistence(timeout: 20))
            if event == "333" {
                XCTAssertTrue(hints.waitForNonExistence(timeout: 5))
                break
            }
            XCTAssertTrue(hints.waitForExistence(timeout: 20))
            XCTAssertFalse(hints.label.isEmpty)
            XCTAssertFalse(hints.label.contains(":"))
            // Combined accessibility frames can meet at a fractional point between rows.
            XCTAssertLessThanOrEqual(formula.frame.maxY, hints.frame.minY + 1)
            XCTAssertLessThan(hints.frame.maxY, timer.frame.minY)
            XCTAssertTrue(app.frame.contains(hints.frame))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "inline-" + event
            shot.lifetime = .keepAlways
            add(shot)
            if event == "222" {
                let before = formula.label
                let nextMethod = hints.value as? String == "Face" ? "Layer" : "Face"
                app.buttons["timer.formula-hints"].tap()
                app.buttons["assist.method"].tap()
                app.buttons[nextMethod].tap()
                app.buttons["assist.close"].tap()
                XCTAssertEqual(hints.value as? String, "Face")
                let touch = timerTouchTarget(timer)
                touch.tap()
                XCTAssertTrue(hints.waitForNonExistence(timeout: 5))
                touch.tap()
                XCTAssertTrue(hints.waitForExistence(timeout: 20))
                XCTAssertNotEqual(formula.label, before)
            }
        }
    }

    @MainActor
    func testHintPanelSettings() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let hints = app.buttons["timer.formula-hints"]
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertTrue(hints.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        hints.tap()
        let picker = app.buttons["assist.method"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let solution = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'assist.solution.'")
        ).firstMatch
        XCTAssertTrue(solution.waitForExistence(timeout: 15))
        let method = picker.value as? String
        let formula = solution.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertFalse(formula.isEmpty)
        captureScreen("Config-panel")
        app.buttons["assist.settings"].tap()
        let cube = app.buttons["inline.event.333"]
        XCTAssertTrue(cube.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["随打乱显示"].exists)
        XCTAssertFalse(app.buttons["辅助面板"].exists)
        XCTAssertFalse(app.buttons["随打乱显示"].exists)
        captureScreen("Config-gear")
        cube.tap()
        app.buttons["inline.method.off"].tap()
        app.buttons["inline.done"].tap()
        app.navigationBars["随打乱显示"].buttons.firstMatch.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, method)
        XCTAssertEqual(solution.staticTexts.allElementsBoundByIndex.map(\.label), formula)
        app.buttons["assist.close"].tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testFormulaHintDescriptionsDoNotSelectMethods() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let hints = app.buttons["timer.formula-hints"]
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertTrue(hints.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        hints.tap()
        let picker = app.buttons["assist.method"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let initial = picker.value as? String
        let info = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assist.info.'")).firstMatch
        let current = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'assist.explanation.'")).firstMatch
        let outside = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        XCTAssertNotNil(initial)
        XCTAssertLessThanOrEqual(picker.frame.maxX, info.frame.minX + 1)
        XCTAssertLessThan(info.frame.minX - picker.frame.maxX, 8)
        captureScreen("Current method")
        info.tap()
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        captureScreen("Current explanation")
        outside.tap()
        XCTAssertTrue(current.waitForNonExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, initial)
        picker.tap()
        let lineInfo = app.buttons["assist.info.eoline"]
        let lineText = app.staticTexts["assist.explanation.eoline"]
        XCTAssertTrue(lineInfo.waitForExistence(timeout: 5))
        let lineName = app.buttons["EOLine"]
        XCTAssertLessThanOrEqual(lineName.frame.maxX, lineInfo.frame.minX + 1)
        XCTAssertLessThan(lineInfo.frame.minX - lineName.frame.maxX, 8)
        captureScreen("Method list")
        let nextRow = app.buttons["assist.info.eofc"]
        let rowFrame = nextRow.frame
        lineInfo.tap()
        XCTAssertTrue(lineText.waitForExistence(timeout: 5))
        XCTAssertTrue(lineText.label.contains("12"))
        captureScreen("EOLine explanation")
        outside.tap()
        XCTAssertTrue(lineText.waitForNonExistence(timeout: 5))
        XCTAssertEqual(nextRow.frame, rowFrame)
        app.navigationBars["求解"].buttons.firstMatch.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, initial)

        app.launchArguments = ["-app.language", "zh-Hans", "-app.theme", "dark",
                               "-scramble.mode", "standard", "-scramble.standard", "skewb"]
        app.launch()
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertTrue(hints.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        hints.tap()
        let faceInfo = app.buttons["assist.info.skewb-face"]
        XCTAssertTrue(faceInfo.waitForExistence(timeout: 5))
        XCTAssertFalse(picker.exists)
        faceInfo.tap()
        XCTAssertTrue(app.staticTexts["assist.explanation.skewb-face"].waitForExistence(timeout: 5))
        captureScreen("Skewb explanation")
    }

    @MainActor
    func testFormulaHintsShowSolutionsForCurrentScramble() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let hints = app.buttons["timer.formula-hints"]
        XCTAssertTrue(hints.waitForExistence(timeout: 20))
        XCTAssertTrue(hints.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        hints.tap()

        let sheet = app.navigationBars["Formula hints"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let method = app.buttons["assist.method"]
        XCTAssertTrue(method.waitForExistence(timeout: 5))
        method.tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["Two-Phase Full Solve"].exists)
        XCTAssertFalse(app.buttons["Goal Presets"].exists)
        app.buttons["Cross"].tap()
        XCTAssertTrue(app.staticTexts["Cross(D)"].waitForExistence(timeout: 20))
        method.tap()
        app.buttons["XCross"].tap()
        XCTAssertTrue(app.staticTexts["XCross(D)"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Cross(D)"].exists)

        let down = app.staticTexts["XCross(D)"]
        let up = app.staticTexts["XCross(U)"]
        XCTAssertTrue(up.exists)
        let upRow = app.cells.containing(.staticText, identifier: "XCross(U)").firstMatch
        XCTAssertTrue(upRow.staticTexts.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "z2", "z2 "))
            .firstMatch.exists)
        let startsWithDown = down.frame.minY < up.frame.minY
        let firstLabel = startsWithDown ? "XCross(D)" : "XCross(U)"
        let firstCell = app.cells.containing(.staticText, identifier: firstLabel).firstMatch
        XCTAssertTrue(firstCell.exists)
        let secondText = startsWithDown ? up : down
        let handle = firstCell.descendants(matching: .any)[startsWithDown ? "assist.reorder.D" : "assist.reorder.U"]
        XCTAssertTrue(handle.exists)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let drop = start.withOffset(CGVector(dx: 0, dy: secondText.frame.midY - firstCell.frame.minY))
        start.press(forDuration: 0.4, thenDragTo: drop, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertNotEqual(down.frame.minY < up.frame.minY, startsWithDown)

        sheet.buttons["assist.close"].tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(sheet.exists)
        hints.tap()
        XCTAssertTrue(down.waitForExistence(timeout: 20))
        XCTAssertTrue(up.exists)
        XCTAssertNotEqual(down.frame.minY < up.frame.minY, startsWithDown)
    }

    @MainActor
    func testTrainingShowsHintsOnlyForSupportedStages() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString

        for (event, expected) in [("333.easy_xcross", "XCross(D)"), ("333.pll", nil)] {
            app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard",
                                   "-scramble.standard", "333", "-scramble.training", event]
            app.launch()

            let project = app.buttons["Event"]
            XCTAssertTrue(project.waitForExistence(timeout: 20))
            XCTAssertTrue(project.wait(for: \.isEnabled, toEqual: true, timeout: 20))
            project.tap()
            let training = app.buttons["event.mode.training"]
            XCTAssertTrue(training.waitForExistence(timeout: 5))
            if event == "333.easy_xcross" { captureScreen("Standard projects") }
            training.tap()
            XCTAssertTrue(training.isSelected)
            if event == "333.easy_xcross" { captureScreen("Training projects") }
            let group = app.buttons["3x3x3 CFOP"]
            XCTAssertTrue(group.waitForExistence(timeout: 5))
            group.tap()
            let projectName = event == "333.easy_xcross" ? "easy xcross" : "PLL"
            let row = app.buttons["event.choice.\(event)"]
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: group.frame.midX - app.frame.minX,
                                                    dy: group.frame.midY - app.frame.minY + 120))
            let end = start.withOffset(CGVector(dx: 0, dy: -185))
            for _ in 0..<8 where !row.isHittable {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            }
            XCTAssertTrue(row.isHittable)
            row.tap()
            XCTAssertEqual(project.value as? String, "3x3x3 CFOP · \(projectName)")

            XCTAssertTrue(project.wait(for: \.isEnabled, toEqual: true, timeout: 20))
            project.tap()
            XCTAssertTrue(training.waitForExistence(timeout: 5))
            XCTAssertTrue(training.isSelected)
            XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(row.isSelected)
            row.tap()

            let hints = app.buttons["timer.formula-hints"]
            if let expected {
                XCTAssertTrue(hints.wait(for: \.isEnabled, toEqual: true, timeout: 20))
                hints.tap()
                XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 20))
                XCTAssertFalse(app.staticTexts["XCross(U)"].exists)
            } else {
                XCTAssertFalse(hints.exists)
            }
        }
    }

    @MainActor
    private func usesFoldedTimer(in app: XCUIApplication, readout: XCUIElement) -> Bool {
        let frame = app.frame
        return frame.width > 550 && frame.width < frame.height && readout.frame.midY > frame.minY + frame.height * 0.61
    }

    @MainActor
    private func timerTouchTarget(_ readout: XCUIElement) -> XCUICoordinate {
        return readout.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    @MainActor
    private func captureScreen(_ name: String) {
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = index == 0 ? name : "\(name) display \(index + 1)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testToolsGridPreview() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        let tab = app.buttons.matching(identifier: "工具").firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let match = app.buttons["tools.multiplayer"]
        let placeholder = app.descendants(matching: .any)["tools.comingSoon"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(placeholder.waitForExistence(timeout: 5))
            XCTAssertEqual(placeholder.label, "更多在路上")
            XCTAssertFalse(app.buttons["tools.comingSoon"].exists)
            XCTAssertFalse(app.staticTexts["tools.title"].exists)
            if UIDevice.current.userInterfaceIdiom == .pad {
                let row = match.frame.union(placeholder.frame)
                XCTAssertEqual(row.midX, app.frame.midX, accuracy: 1)
                XCTAssertEqual(row.width, min(760, app.frame.width - 48), accuracy: 1)
                XCTAssertGreaterThan(row.minY, tab.frame.maxY)
                XCTAssertEqual(match.frame.height, min(160, match.frame.width * 9 / 16), accuracy: 1)
            } else {
                XCTAssertEqual(match.frame.height, match.frame.width * 2 / 3, accuracy: 1)
                XCTAssertEqual(match.frame.width, min(280, (app.frame.width - 60) / 2), accuracy: 1)
            }
            XCTAssertEqual(match.frame.width, placeholder.frame.width, accuracy: 1)
            XCTAssertEqual(match.frame.midY, placeholder.frame.midY, accuracy: 1)
            XCTAssertEqual(placeholder.frame.minX - match.frame.maxX, 12, accuracy: 1)
            captureScreen(orientation == .portrait ? "Two tools portrait" : "Two tools landscape")
            let navigation = orientation == .landscapeLeft && UIDevice.current.userInterfaceIdiom == .phone
                ? app.buttons["side-nav.tools"] : tab
            XCTAssertTrue(navigation.exists)
            match.tap()
            XCTAssertTrue(app.buttons["match.players"].waitForExistence(timeout: 5))
            XCTAssertTrue(navigation.waitForNonExistence(timeout: 5))
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.isHittable)
            captureScreen(orientation == .portrait ? "Match portrait" : "Match landscape")
            app.buttons["match.start"].tap()
            XCTAssertTrue(app.buttons["match.player.2"].waitForExistence(timeout: 20))
            XCTAssertFalse(navigation.exists)
            captureScreen(orientation == .portrait ? "Ready portrait" : "Ready landscape")
            leaveMatch(app)
            XCTAssertTrue(app.buttons["match.start"].waitForExistence(timeout: 5))
            back.tap()
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            XCTAssertTrue(match.waitForExistence(timeout: 5))
        }
    }

    @MainActor
    private func openMatch(players: Int = 4, atLimit: Bool = false, event: String = "三阶速拧",
                           roundChoice: String? = nil, report: Bool = false, nickname: String? = nil,
                           diagramStalls: Int = 0) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        if diagramStalls > 0 { app.launchEnvironment["CUBEGIN_UI_TEST_MATCH_STALLS"] = String(diagramStalls) }
        if report { app.launchEnvironment["CUBEGIN_UI_TEST_MATCH_REPORT"] = "1" }
        if atLimit { app.launchEnvironment["CUBEGIN_UI_TEST_MATCH_LIMIT"] = "1" }
        app.launchArguments = ["-app.language", "zh-Hans", "-timer.startDelayTenths", "0"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let tools = app.buttons.matching(identifier: "工具").firstMatch
        XCTAssertTrue(tools.wait(for: \.isHittable, toEqual: true, timeout: 20))
        tools.tap()
        let match = app.buttons["tools.multiplayer"]
        XCTAssertTrue(match.wait(for: \.isHittable, toEqual: true, timeout: 10))
        match.tap()
        if event != "三阶速拧" {
            XCTAssertTrue(app.buttons["match.event"].waitForExistence(timeout: 5))
            app.buttons["match.event"].tap()
            let choice = app.buttons[event].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
        }
        if players != 2 {
            app.buttons["match.players"].tap()
            app.buttons["\(players) 人"].firstMatch.tap()
        }
        if let roundChoice {
            app.buttons["match.rounds"].tap()
            app.buttons[roundChoice].firstMatch.tap()
        }
        if let nickname {
            let entry = app.buttons["match.nicknames"]
            let field = app.textFields["match.nickname.2"]
            XCTAssertFalse(field.exists)
            captureScreen("Nickname entry")
            entry.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(nickname + "\n")
            captureScreen("Nickname setup")
            app.buttons["match.nicknames.done"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
            XCTAssertTrue(entry.label.contains("已设置 1 人"))
            captureScreen("Nickname summary")
        }
        app.buttons["match.start"].tap()
        XCTAssertTrue(app.buttons["match.player.\(players)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["match.scramble"].firstMatch.waitForExistence(timeout: 30))
        if UIDevice.current.userInterfaceIdiom == .phone {
            let portrait = NSPredicate { _, _ in MainActor.assumeIsolated { app.frame.width < app.frame.height } }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: portrait, object: app)], timeout: 5), .completed)
        }
        return app
    }

    @MainActor
    func testMatchTwoAndThreePlayers() {
        continueAfterFailure = false
        for count in [2, 3] {
            let app = openMatch(players: count)
            let players = (1...count).map { app.buttons["match.player.\($0)"] }
            let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
            let formula = strip.label
            XCTAssertFalse(app.buttons["match.player.\(count + 1)"].exists)
            XCTAssertEqual(players[0].frame.width, app.frame.width, accuracy: 1)
            XCTAssertEqual(players[0].frame.maxY, strip.frame.minY, accuracy: 1)
            for player in players.dropFirst() {
                XCTAssertEqual(player.frame.width, app.frame.width / CGFloat(count - 1), accuracy: 1)
                XCTAssertEqual(player.frame.minY, strip.frame.maxY, accuracy: 1)
            }
            let available = app.frame.height - strip.frame.height
            XCTAssertEqual(players[0].frame.height, available * (count == 3 ? 0.4 : 0.5), accuracy: 1)
            captureScreen("Seats\(count)")
            app.pinch(withScale: 0.7, velocity: -1)
            XCTAssertEqual(players.filter { $0.label.contains("计时中") }.count, 2)
            if count == 3 {
                let waiting = players.first { $0.label.contains("开始计时") }
                XCTAssertNotNil(waiting)
                waiting?.tap()
            }
            XCTAssertTrue(players.allSatisfy { $0.label.contains("计时中") })
            players[0].tap()
            captureScreen("First\(count)")
            let penalty = app.buttons["match.plusTwo.1"]
            penalty.tap()
            XCTAssertTrue(penalty.isSelected)
            XCTAssertTrue(players.dropFirst().allSatisfy { $0.label.contains("计时中") })
            for player in players.dropFirst() { player.tap() }
            XCTAssertTrue(players.allSatisfy { $0.label.contains("完成") })
            XCTAssertTrue(players.contains { $0.label.contains("本轮最快") })
            XCTAssertEqual(strip.label, formula)
            captureScreen("Finished\(count)")
            penalty.tap()
            XCTAssertFalse(penalty.isSelected)
            app.terminate()
        }
    }

    @MainActor
    private func checkDiagramFocus(_ app: XCUIApplication, event: String) {
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        let top = app.buttons["match.diagram.top"]
        let bottom = app.buttons["match.diagram.bottom"]
        let restoreTop = app.buttons["match.diagram.restore.top"]
        let restoreBottom = app.buttons["match.diagram.restore.bottom"]
        let player = app.buttons["match.player.1"]
        let original = player.frame
        let bounds = strip.frame
        let formula = strip.label
        let topFrame = top.frame
        let bottomFrame = bottom.frame

        top.tap()
        XCTAssertTrue(restoreTop.waitForExistence(timeout: 5))
        XCTAssertEqual(bottom.frame, bottomFrame)
        XCTAssertEqual(restoreTop.frame.midX, bounds.midX, accuracy: 1)
        XCTAssertEqual(restoreTop.frame.maxY, bounds.midY, accuracy: 1)
        XCTAssertEqual(restoreTop.frame.minY, bounds.minY, accuracy: 1)
        XCTAssertEqual(player.frame, original)
        captureScreen("Top " + event)
        bottom.tap()
        XCTAssertTrue(restoreBottom.waitForExistence(timeout: 5))
        XCTAssertTrue(restoreTop.exists)
        XCTAssertEqual(restoreBottom.frame.minY, bounds.midY, accuracy: 1)
        XCTAssertEqual(restoreBottom.frame.maxY, bounds.maxY, accuracy: 1)
        XCTAssertEqual(player.frame, original)
        captureScreen("Both " + event)
        restoreTop.tap()
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        XCTAssertEqual(top.frame, topFrame)
        XCTAssertTrue(restoreBottom.exists)
        captureScreen("Bottom " + event)
        restoreBottom.tap()
        XCTAssertTrue(bottom.waitForExistence(timeout: 5))
        XCTAssertEqual(bottom.frame, bottomFrame)
        XCTAssertEqual(strip.label, formula)
        XCTAssertEqual(player.frame, original)
        XCTAssertEqual(player.value as? String, "0.000")
    }

    @MainActor
    func testMatchRoundTransition() {
        continueAfterFailure = false
        let app = openMatch(players: 2)
        let first = app.buttons["match.player.1"]
        let second = app.buttons["match.player.2"]
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        XCTAssertTrue(first.label.contains("1/5"))
        let original = strip.label
        first.tap()
        second.tap()
        first.tap()
        let dnf = app.buttons["match.dnf.1"]
        let plus = app.buttons["match.plusTwo.1"]
        XCTAssertTrue(dnf.waitForExistence(timeout: 5))
        for button in [plus, dnf] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertEqual(dnf.frame.maxX, plus.frame.minX, accuracy: 1)
        dnf.tap()
        XCTAssertTrue(dnf.isSelected)
        XCTAssertFalse(first.label.contains("轻点"))
        first.tap()
        XCTAssertTrue(second.label.contains("计时中"))
        second.tap()
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点进入下一轮")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 5), .completed)
        XCTAssertTrue(second.label.contains("本轮最快"))
        XCTAssertTrue(second.label.contains("1/5"))
        captureScreen("Round finished")
        plus.tap()
        XCTAssertFalse(dnf.isSelected)
        XCTAssertTrue(plus.isSelected)
        dnf.tap()
        XCTAssertFalse(plus.isSelected)
        dnf.tap()
        XCTAssertFalse(dnf.isSelected)
        XCTAssertEqual(strip.label, original)
        second.tap()
        XCTAssertEqual(first.value as? String, "0.000")
        XCTAssertTrue(strip.waitForExistence(timeout: 10))
        XCTAssertNotEqual(strip.label, original)
        XCTAssertFalse(dnf.exists)
        XCTAssertEqual(second.value as? String, "0.000")
        XCTAssertFalse(second.label.contains("轻点"))
        XCTAssertTrue(first.label.contains("2/5"))
        XCTAssertTrue(second.label.contains("2/5"))
        captureScreen("New round")
        first.tap()
        XCTAssertTrue(first.label.contains("计时中"))
    }

    @MainActor
    func testMatchFinalResults() {
        continueAfterFailure = false
        let app = openMatch(players: 3, atLimit: true, event: "七阶速拧", roundChoice: "1 轮")
        let first = app.buttons["match.player.1"]
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点查看结果")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 5), .completed)
        app.buttons["match.dnf.2"].tap()
        captureScreen("Final round")
        first.tap()
        XCTAssertTrue(app.buttons["match.finish"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["match.standing.1"].firstMatch.label.contains("#1"))
        XCTAssertTrue(app.descendants(matching: .any)["match.standing.2"].firstMatch.label.contains("DNF"))
        let dnf = app.descendants(matching: .any)["match.round.1.player.2"].firstMatch
        XCTAssertEqual(dnf.label, "DNF (9:59:59.999)")
        captureScreen("Match results")
        app.buttons["match.finish"].tap()
        XCTAssertTrue(app.buttons["match.start"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMatchPreferencesAfterRelaunch() {
        continueAfterFailure = false
        let app = openMatch(players: 3, event: "二阶速拧", roundChoice: "1 轮")
        app.terminate()
        app.launch()
        let tab = app.buttons["工具"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        app.buttons["tools.multiplayer"].tap()
        let event = app.buttons["match.event"]
        let players = app.buttons["match.players"]
        let rounds = app.buttons["match.rounds"]
        func check(_ field: XCUIElement, _ option: String) {
            let selected = NSPredicate(format: "label CONTAINS %@ OR value == %@", option, option)
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: field)], timeout: 5), .completed)
        }
        check(event, "二阶速拧")
        check(players, "3 人")
        check(rounds, "1 轮")
        players.tap()
        app.buttons["4 人"].firstMatch.tap()
        event.tap()
        app.buttons["三阶速拧"].firstMatch.tap()
        check(players, "2 人")
        check(rounds, "5 轮")
        event.tap()
        app.buttons["二阶速拧"].firstMatch.tap()
        check(players, "3 人")
        check(rounds, "1 轮")
    }

    @MainActor
    func testMatchHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_MATCH_REPORT"] = "1"
        app.launchArguments = ["-app.language", "zh-Hans"]
        XCUIDevice.shared.orientation = .portrait
        func openSettings() {
            app.launch()
            let tab = app.buttons["工具"].firstMatch
            XCTAssertTrue(tab.wait(for: \.isHittable, toEqual: true, timeout: 20))
            tab.tap()
            app.buttons["tools.multiplayer"].tap()
            XCTAssertTrue(app.buttons["match.history"].waitForExistence(timeout: 5))
        }
        openSettings()
        let history = app.buttons["match.history"]
        captureScreen("History entry")
        let nicknames = app.buttons["match.nicknames"]
        nicknames.tap()
        let name = app.textFields["match.nickname.2"]
        name.tap()
        name.typeText("Alex\n")
        app.buttons["match.nicknames.done"].tap()
        history.tap()
        XCTAssertTrue(app.staticTexts["暂无 PK 记录"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("History empty")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(nicknames.waitForExistence(timeout: 5))
        XCTAssertTrue(nicknames.label.contains("已设置 1 人"))
        app.buttons["match.players"].tap()
        app.buttons["4 人"].firstMatch.tap()
        app.buttons["match.start"].tap()
        let first = app.buttons["match.player.1"]
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点查看结果")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 15), .completed)
        first.tap()
        XCTAssertTrue(app.buttons["match.finish"].waitForExistence(timeout: 5))
        app.buttons["match.finish"].tap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        app.terminate()
        openSettings()
        history.tap()
        let records = app.buttons.matching(identifier: "match.history.record")
        XCTAssertTrue(records.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(records.count, 1)
        captureScreen("History list")
        records.firstMatch.tap()
        XCTAssertTrue(app.buttons["match.share"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["match.replay"].exists)
        let standing = app.descendants(matching: .any)["match.standing.2"].firstMatch
        XCTAssertTrue(standing.label.contains("10.653"))
        XCTAssertTrue(app.staticTexts["15.078+"].firstMatch.exists)
        XCTAssertFalse(standing.label.contains("Alex"))
        captureScreen("History details")
        app.buttons["match.finish"].tap()
        XCTAssertTrue(records.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(records.count, 1)
        func requestDeletion() {
            records.firstMatch.swipeLeft()
            let delete = app.buttons["match.history.delete"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            captureScreen("History swipe")
            delete.tap()
            XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        }
        requestDeletion()
        captureScreen("History confirmation")
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(records.firstMatch.waitForExistence(timeout: 5))
        requestDeletion()
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["暂无 PK 记录"].firstMatch.waitForExistence(timeout: 5))
        app.terminate()
        openSettings()
        history.tap()
        XCTAssertTrue(app.staticTexts["暂无 PK 记录"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testMatchEarlyExit() {
        continueAfterFailure = false
        let app = openMatch(players: 2)
        let first = app.buttons["match.player.1"]
        let second = app.buttons["match.player.2"]
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        let original = strip.label
        first.tap()
        leaveMatch(app)
        XCTAssertTrue(first.label.contains("计时中"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        first.tap()
        second.tap()
        second.tap()
        let dnf = app.buttons["match.dnf.2"]
        dnf.tap()
        let value = first.value as? String
        leaveMatch(app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        captureScreen("Early exit")
        alert.buttons["继续比赛"].tap()
        XCTAssertTrue(dnf.isSelected)
        XCTAssertEqual(first.value as? String, value)
        XCTAssertEqual(strip.label, original)
        leaveMatch(app)
        alert.buttons["结束并结算"].tap()
        XCTAssertTrue(app.buttons["match.finish"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["match.standing.2"].firstMatch.label.contains("DNF"))
        captureScreen("Early results")
        app.buttons["match.finish"].tap()
        XCTAssertTrue(app.buttons["match.start"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMatchNicknames() {
        continueAfterFailure = false
        let name = "SpeedCube123"
        let app = openMatch(report: true, nickname: name)
        let player = app.buttons["match.player.2"]
        let ready = NSPredicate(format: "label CONTAINS %@", "轻点查看结果")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: player)], timeout: 5), .completed)
        XCTAssertTrue(player.label.contains(name))
        XCTAssertTrue(app.buttons["match.plusTwo.2"].label.contains(name))
        captureScreen("Nickname timer")
        player.tap()
        let winner = app.descendants(matching: .any)["match.standing.2"].firstMatch
        XCTAssertTrue(winner.waitForExistence(timeout: 5))
        XCTAssertTrue(winner.label.contains(name))
        XCTAssertTrue(app.buttons["match.share"].waitForExistence(timeout: 5))
        captureScreen("Nickname results")
        app.buttons["match.finish"].tap()
        let entry = app.buttons["match.nicknames"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let field = app.textFields["match.nickname.2"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertNotEqual(field.value as? String, name)
        field.tap()
        field.typeText("Alex\n")
        app.buttons["match.nicknames.done"].tap()
        for event in ["二阶速拧", "三阶速拧"] {
            app.buttons["match.event"].tap()
            app.buttons[event].firstMatch.tap()
            XCTAssertFalse(entry.label.contains("已设置"))
            entry.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            XCTAssertNotEqual(field.value as? String, "Alex")
            app.buttons["match.nicknames.done"].tap()
        }
    }

    @MainActor
    func testFourPlayerReport() {
        continueAfterFailure = false
        let app = openMatch(report: true)
        let first = app.buttons["match.player.1"]
        let original = app.descendants(matching: .any)["match.scramble"].firstMatch.label
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点查看结果")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 5), .completed)
        XCTAssertTrue(first.label.contains("5/5"))
        first.tap()
        XCTAssertTrue(app.buttons["match.replay"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["match.share"].waitForExistence(timeout: 5))
        for player in 1...4 {
            XCTAssertTrue(app.descendants(matching: .any)["match.standing.\(player)"].firstMatch.exists)
        }
        let winner = app.descendants(matching: .any)["match.standing.2"].firstMatch
        let runnerUp = app.descendants(matching: .any)["match.standing.1"].firstMatch
        XCTAssertTrue(winner.label.contains("10.653"))
        XCTAssertLessThan(winner.frame.minY, runnerUp.frame.minY)
        let left = app.descendants(matching: .any)["match.round.1.player.1"].firstMatch
        let right = app.descendants(matching: .any)["match.round.1.player.2"].firstMatch
        XCTAssertLessThan(left.frame.minX, right.frame.minX)
        XCTAssertEqual(left.label, "12.432")
        XCTAssertEqual(right.label, "10.185")
        captureScreen("Report")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["15.078+"].firstMatch.exists)
        captureScreen("Details")
        app.buttons["match.replay"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 10))
        XCTAssertNotEqual(strip.label, original)
        XCTAssertTrue(first.label.contains("1/5"))
        for player in 1...4 {
            XCTAssertEqual(app.buttons["match.player.\(player)"].value as? String, "0.000")
        }
        leaveMatch(app)
        XCTAssertTrue(app.buttons["match.start"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFourPlayerTiedReport() {
        continueAfterFailure = false
        let app = openMatch(atLimit: true, roundChoice: "1 轮")
        let first = app.buttons["match.player.1"]
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点查看结果")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 5), .completed)
        first.tap()
        XCTAssertTrue(app.buttons["match.replay"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["match.share"].waitForExistence(timeout: 5))
        captureScreen("Tied")
        app.buttons["match.finish"].tap()
        XCTAssertTrue(app.buttons["match.start"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMatchDiagramRecovery() {
        continueAfterFailure = false
        for stalls in [1, 2] {
            let app = openMatch(diagramStalls: stalls)
            let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
            let formula = strip.label
            let board = app.buttons["match.player.1"].frame
            let bottom = app.buttons["match.diagram.bottom"]
            XCTAssertTrue(bottom.waitForExistence(timeout: 10))
            bottom.tap()
            let restore = app.buttons["match.diagram.restore.bottom"]
            XCTAssertTrue(restore.waitForExistence(timeout: 5))
            if stalls == 2 {
                let retry = app.buttons["match.diagram.retry.top"]
                XCTAssertTrue(retry.waitForExistence(timeout: 12))
                XCTAssertTrue(restore.exists)
                captureScreen("Retry top")
                retry.tap()
            }
            XCTAssertTrue(app.buttons["match.diagram.top"].waitForExistence(timeout: 12))
            XCTAssertTrue(restore.exists)
            XCTAssertEqual(strip.label, formula)
            XCTAssertEqual(app.buttons["match.player.1"].frame, board)
            captureScreen("Recovered \(stalls)")
            app.terminate()
        }
    }

    @MainActor
    func testMatchScrambles() {
        checkMatchScrambles(players: 4)
    }

    @MainActor
    func testThreePlayerMatchScrambles() {
        checkMatchScrambles(players: 3)
    }

    @MainActor
    func testTwoPlayerMatchScrambles() {
        checkMatchScrambles(players: 2)
    }

    @MainActor
    private func checkMatchScrambles(players: Int) {
        continueAfterFailure = false
        for event in ["三阶速拧", "七阶速拧", "五魔方"] {
            let app = openMatch(players: players, event: event)
            let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
            XCTAssertTrue(strip.waitForExistence(timeout: 30))
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label.length > 0"), object: strip)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
            // Duo can report a portrait app frame even when the inner display is landscape.
            let window = app.frame
            let swapped = strip.frame.width > window.width + 1 && window.width < window.height
            let board = swapped ? CGRect(x: 0, y: 0, width: window.height, height: window.width) : window
            let compactFacing = UIDevice.current.userInterfaceIdiom == .phone && board.width < 600
            let longPair = compactFacing && event != "三阶速拧"
            let padMinx = UIDevice.current.userInterfaceIdiom == .pad && board.width >= 600 && event == "五魔方"
            let fraction: CGFloat = padMinx ? 0.35 : (longPair ? 0.5 : 0.25)
            XCTAssertLessThanOrEqual(strip.frame.height, board.height * fraction + 1)
            if event == "三阶速拧" {
                if board.width >= 600 {
                    // Two 22 pt rows plus the gap and outer padding.
                    XCTAssertGreaterThanOrEqual(strip.frame.height, 82)
                }
            }
            let topHeight = (board.height - strip.frame.height) * (players == 3 ? 0.4 : 0.5)
            XCTAssertEqual(strip.frame.minY, board.minY + topHeight, accuracy: 1)
            let formula = strip.label
            if !app.buttons["match.scramble"].exists {
                for side in ["top", "bottom"] {
                    let diagram = app.descendants(matching: .any)["match.diagram.\(side)"]
                    XCTAssertTrue(diagram.waitForExistence(timeout: 10))
                    XCTAssertEqual(diagram.frame.midY < strip.frame.midY, side == "top")
                    XCTAssertGreaterThan(diagram.frame.minX, board.midX)
                    XCTAssertGreaterThan(diagram.frame.width, diagram.frame.height)
                    if longPair && board.width >= 375 { XCTAssertGreaterThan(diagram.frame.width, 130) }
                }
                captureScreen("Shared " + event)
                checkDiagramFocus(app, event: event)
                continue
            }
            if (padMinx && board.height >= 1100) ||
                (compactFacing && board.width >= 375 && board.height >= 750) ||
                (event == "三阶速拧" && board.width >= 850 && board.height >= 660) {
                XCTFail("Expected inline diagrams on a \(players)-player board")
            }
            captureScreen("Shared " + event)
            strip.tap()
            for side in ["top", "bottom"] {
                let detail = app.staticTexts["match.fullScramble.\(side)"]
                XCTAssertTrue(detail.waitForExistence(timeout: 5))
                XCTAssertEqual(detail.label, formula)
                let diagram = app.descendants(matching: .any)["match.diagram.\(side)"]
                XCTAssertTrue(diagram.waitForExistence(timeout: 10))
                XCTAssertEqual(diagram.frame.midY < board.midY, side == "top")
            }
            captureScreen("Expanded " + event)
            app.buttons["match.close"].tap()
            XCTAssertTrue(strip.waitForExistence(timeout: 5))
            XCTAssertEqual(strip.label, formula)
            for player in 1...players {
                XCTAssertEqual(app.buttons["match.player.\(player)"].value as? String, "0.000")
            }
        }
    }

    @MainActor
    func testMatchConcurrentTouches() {
        continueAfterFailure = false
        let app = openMatch()
        let all = (1...4).map { app.buttons["match.player.\($0)"] }
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        let formula = strip.label
        XCTAssertFalse(formula.isEmpty)
        captureScreen("Four idle")
        // A pinch sends two real touch sequences to opposite halves of the simulator.
        app.pinch(withScale: 0.7, velocity: -1)
        let pair = all.filter { $0.label.contains("计时中") }
        XCTAssertEqual(pair.count, 2)
        XCTAssertEqual(strip.label, formula)
        let others = all.filter { $0.label.contains("开始计时") }
        XCTAssertEqual(others.count, 2)
        others[0].tap()
        others[1].tap()
        XCTAssertTrue(all.allSatisfy { $0.label.contains("计时中") })
        XCTAssertEqual(strip.label, formula)
        captureScreen("Four running")
        app.pinch(withScale: 0.7, velocity: -1)
        captureScreen("First finish")
        XCTAssertTrue(pair.allSatisfy { $0.label.contains("完成") })
        XCTAssertFalse(all.contains { $0.label.contains("本轮最快") })
        XCTAssertEqual(strip.label, formula)
        captureScreen("Partial finish")
        let penalty = app.buttons["match.plusTwo." + String(pair[0].identifier.suffix(1))]
        let original = pair[0].value as? String
        penalty.tap()
        XCTAssertTrue(penalty.isSelected)
        XCTAssertNotEqual(pair[0].value as? String, original)
        XCTAssertTrue(others.allSatisfy { $0.label.contains("计时中") })
        captureScreen("Partial penalty")
        penalty.tap()
        XCTAssertFalse(penalty.isSelected)
        XCTAssertEqual(pair[0].value as? String, original)
        let results = pair.map { $0.value as? String }
        XCTAssertNotNil(results[0])
        XCTAssertNotEqual(results[0], "0.000")
        XCTAssertEqual(results[0], results[1])
        XCTAssertTrue(others.allSatisfy { $0.label.contains("计时中") })
        others[0].tap()
        let stopped = others[0].value as? String
        XCTAssertTrue(others[0].label.contains("完成"))
        XCTAssertTrue(others[1].label.contains("计时中"))
        others[1].tap()
        XCTAssertTrue(all.allSatisfy { $0.label.contains("完成") })
        XCTAssertEqual(others[0].value as? String, stopped)
        XCTAssertEqual(pair.map { $0.value as? String }, results)
        XCTAssertTrue(all.contains { $0.label.contains("本轮最快") })
        XCTAssertEqual(strip.label, formula)
        captureScreen("Four finished")
        for i in 1...4 {
            let button = app.buttons["match.plusTwo.\(i)"]
            button.tap()
            XCTAssertTrue(button.isSelected)
            if i == 3 { captureScreen("Selected penalty") }
            button.tap()
            XCTAssertFalse(button.isSelected)
        }
    }

    @MainActor
    func testMatchUnlimitedRounds() {
        continueAfterFailure = false
        let app = openMatch(atLimit: true, event: "七阶速拧", roundChoice: "无限")
        let first = app.buttons["match.player.1"]
        let prompt = NSPredicate(format: "label CONTAINS %@", "轻点进入下一轮")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: prompt, object: first)], timeout: 5), .completed)
        XCTAssertTrue(first.label.contains("第 1 轮"))
        captureScreen("Unlimited finished")
        first.tap()
        XCTAssertTrue(app.descendants(matching: .any)["match.scramble"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["match.player.4"].label.contains("第 2 轮"))
        captureScreen("Unlimited round")
        leaveMatch(app)
        let end = app.alerts.firstMatch.buttons["结束并结算"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        XCTAssertTrue(app.buttons["match.share"].waitForExistence(timeout: 5))
        app.buttons["match.share"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testMatchLongestTime() {
        continueAfterFailure = false
        let app = openMatch(atLimit: true)
        defer { XCUIDevice.shared.orientation = .portrait }
        let penalty = app.buttons["match.plusTwo.3"]
        penalty.tap()
        XCTAssertEqual(app.buttons["match.player.3"].value as? String, "10:00:01.999")
        XCTAssertFalse(app.buttons["match.player.3"].label.contains("本轮最快"))
        captureScreen("Max penalty")
        penalty.tap()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            for player in 1...4 {
                let field = app.buttons["match.player.\(player)"]
                XCTAssertEqual(field.value as? String, "9:59:59.999")
                XCTAssertTrue(field.isHittable)
            }
            let label = NSPredicate(format: "label CONTAINS %@", "完成")
            let finished = XCTNSPredicateExpectation(predicate: label, object: app.buttons["match.player.4"])
            XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 5), .completed)
            if UIDevice.current.userInterfaceIdiom == .phone { XCTAssertLessThan(app.frame.width, app.frame.height) }
            captureScreen(app.frame.width < app.frame.height ? "Max portrait" : "Max landscape")
        }
    }

    @MainActor
    private func leaveMatch(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.15))
            .withOffset(CGVector(dx: 12, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 220, dy: 0)))
    }

    @MainActor
    func testMatchScoringInfo() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let tools = app.buttons["工具"].firstMatch
        XCTAssertTrue(tools.wait(for: \.isHittable, toEqual: true, timeout: 20))
        tools.tap()
        app.buttons["tools.multiplayer"].tap()
        let info = app.buttons["match.format.info"]
        let picker = app.buttons["match.format"]
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        XCTAssertLessThan(info.frame.maxX, picker.frame.midX)
        captureScreen("Scoring setup")
        info.tap()
        let average = app.staticTexts["match.rules.average"]
        XCTAssertTrue(average.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["match.rules.wins"].exists)
        captureScreen("Scoring rules")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.12)).tap()
        XCTAssertTrue(average.waitForNonExistence(timeout: 5))
        XCTAssertTrue(picker.label.contains("平均制") || picker.value as? String == "平均制")
        picker.tap()
        app.buttons["胜场制"].firstMatch.tap()
        XCTAssertTrue(picker.label.contains("胜场制") || picker.value as? String == "胜场制")
    }

    @MainActor
    func testToolsNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333", "-timer.startDelayTenths", "0"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        let original = scramble.label
        app.tabBars.buttons["工具"].tap()
        let match = app.buttons["tools.multiplayer"]
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        XCTAssertEqual(match.frame.minX, app.frame.minX + 24, accuracy: 1)
        let placeholder = app.descendants(matching: .any)["tools.comingSoon"]
        XCTAssertEqual(placeholder.frame.maxX, app.frame.maxX - 24, accuracy: 1)
        placeholder.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["match.start"].exists)
        XCTAssertTrue(match.isHittable)
        captureScreen("Tools portrait")
        match.tap()
        let players = app.buttons["match.players"]
        XCTAssertTrue(players.waitForExistence(timeout: 5))
        captureScreen("Multiplayer")
        func checkSelection(_ field: XCUIElement, _ option: String) {
            let selected = NSPredicate(format: "label CONTAINS %@ OR value == %@", option, option)
            let expectation = XCTNSPredicateExpectation(predicate: selected, object: field)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, field.debugDescription)
        }
        checkSelection(app.buttons["match.format"], "平均制")
        checkSelection(app.buttons["match.rounds"], "5 轮")
        for (field, option) in [(app.buttons["match.event"], "二阶速拧"), (players, "4 人"),
                                (app.buttons["match.rounds"], "3 轮"), (app.buttons["match.format"], "胜场制")] {
            field.tap()
            app.buttons[option].firstMatch.tap()
            checkSelection(field, option)
        }
        captureScreen("Multiplayer configured")
        app.buttons["match.start"].tap()
        let fourth = app.buttons["match.player.4"]
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars.firstMatch.exists)
        let strip = app.descendants(matching: .any)["match.scramble"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 20))
        checkSelection(fourth, "开始计时")
        func checkQuadrants() {
            let bounds = app.frame
            let height = (bounds.height - strip.frame.height) / 2
            for index in 0..<4 {
                let frame = app.buttons["match.player.\(index + 1)"].frame
                XCTAssertEqual(frame.width, bounds.width / 2, accuracy: 1)
                XCTAssertEqual(frame.height, height, accuracy: 1)
                XCTAssertEqual(frame.minX, index.isMultiple(of: 2) ? bounds.minX : bounds.midX, accuracy: 1)
                XCTAssertEqual(frame.minY, index < 2 ? bounds.minY : strip.frame.maxY, accuracy: 1)
            }
        }
        checkQuadrants()
        captureScreen("Four full screen")
        fourth.tap()
        checkSelection(fourth, "计时中")
        leaveMatch(app)
        checkSelection(app.buttons["match.player.1"], "开始计时")
        checkSelection(fourth, "计时中")
        captureScreen("Four players")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(fourth.isHittable)
        checkSelection(fourth, "计时中")
        checkQuadrants()
        captureScreen("Four landscape")
        fourth.tap()
        checkSelection(fourth, "完成")
        XCUIDevice.shared.orientation = .portrait
        checkSelection(fourth, "完成")
        leaveMatch(app)
        XCTAssertTrue(players.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        match.tap()
        XCTAssertTrue(players.waitForExistence(timeout: 5))
        checkSelection(players, "4 人")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(scramble.waitForExistence(timeout: 5))
        XCTAssertEqual(scramble.label, original)
        XCUIDevice.shared.orientation = .landscapeLeft
        let tools = app.buttons["side-nav.tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 5))
        tools.tap()
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        XCTAssertLessThan(placeholder.frame.maxX, tools.frame.minX)
        captureScreen("Tools landscape")
    }

    @MainActor
    func testLanguageCanReturnToFollowingTheSystem() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(en)"]
        app.launch()

        let settings = app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["Settings", "设置", "設定", "설정"])).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let language = app.buttons["settings.language"]
        XCTAssertTrue(language.waitForExistence(timeout: 5))
        for (name, tab, results) in [("繁體中文", "設定", "成績"), ("日本語", "設定", "記録"),
                                     ("한국어", "설정", "기록"), ("简体中文", "设置", "成绩")] {
            language.tap()
            let option = app.buttons[name]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
            XCTAssertTrue(app.tabBars.buttons[tab].waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons[results].waitForExistence(timeout: 5))
            captureScreen(name)
        }

        language.tap()
        let system = app.buttons["跟随系统"]
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        system.tap()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["设置"].waitForExistence(timeout: 20))
    }

    @MainActor
    func testResultsSyncShowsRetryAfterAnOptInError() {
        continueAfterFailure = false
        let app = openSyncPreview("--preview-icloud-error")
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertEqual(toggle.label, "iCloud 同步")
        tapSyncToggle(toggle)
        let error = app.staticTexts["settings.sync.cloudSyncError"]
        let retry = app.buttons["settings.sync.refresh"]
        let syncing = app.staticTexts["settings.sync.inProgress"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(retry.exists)
        XCTAssertLessThan(error.frame.maxX, retry.frame.minX)
        XCTAssertEqual(error.frame.midY, retry.frame.midY, accuracy: 2)
        // The switch's accessibility frame covers the card. Its control is inset by the card row padding.
        XCTAssertEqual(retry.frame.maxX, toggle.frame.maxX - 24, accuracy: 1)
        captureScreen("Settings — iCloud sync error")
        retry.tap()
        XCTAssertTrue(syncing.waitForExistence(timeout: 3))
        XCTAssertFalse(retry.exists)
        captureScreen("Settings — iCloud syncing")
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)
        XCTAssertFalse(error.exists)
    }

    @MainActor
    func testResultsSyncShowsTheLastSuccessfulTimeAndCanRefresh() {
        continueAfterFailure = false
        let app = openSyncPreview("--preview-icloud-success")
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)

        let lastSync = app.staticTexts["settings.sync.lastCloudSync"]
        let refresh = app.buttons["settings.sync.refresh"]
        XCTAssertTrue(lastSync.waitForExistence(timeout: 5))
        XCTAssertTrue(lastSync.label.hasPrefix("上次同步："))
        XCTAssertLessThan(lastSync.frame.maxX, refresh.frame.minX)
        captureScreen("Settings — iCloud sync success")
        refresh.tap()
        XCTAssertTrue(app.staticTexts["settings.sync.inProgress"].waitForExistence(timeout: 3))
        XCTAssertFalse(refresh.exists)
        XCTAssertTrue(lastSync.waitForExistence(timeout: 5))
    }

    @MainActor
    func testBackgroundSyncFillsAnEmptyResultsListWithoutSwitchingAway() {
        continueAfterFailure = false
        let app = openSyncPreview("--preview-icloud-late-results", language: "en",
                                  arguments: ["-scramble.mode", "standard", "-scramble.standard", "333"])
        let results = app.tabBars.buttons["Results"]
        let settings = app.tabBars.buttons["Settings"]
        let empty = app.staticTexts["No results yet"]
        results.tap()
        XCTAssertTrue(empty.waitForExistence(timeout: 5))

        settings.tap()
        let sync = app.buttons["settings.general.sync"]
        XCTAssertTrue(sync.waitForExistence(timeout: 5))
        tapCardRowEdge(sync)
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)

        results.tap()
        let solve = app.buttons["solve-row-1"]
        XCTAssertTrue(solve.waitForExistence(timeout: 15))
        XCTAssertTrue(solve.label.contains("12.345"))
        XCTAssertFalse(empty.exists)
    }

    @MainActor
    func testCloudSyncKeepsExistingResultRowsUntilTheUserRefreshes() {
        continueAfterFailure = false
        let app = openSyncPreview("--preview-icloud-late-results", language: "en",
                                  arguments: ["-scramble.mode", "standard", "-scramble.standard", "333"],
                                  environment: ["CUBEGIN_UI_TEST_LONG_SOLVE": "1"])
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)

        app.tabBars.buttons["Results"].tap()
        let existingSolve = app.buttons["solve-row-12"]
        let cloudSolve = app.buttons["solve-row-13"]
        XCTAssertTrue(existingSolve.waitForExistence(timeout: 5))
        let refresh = app.buttons["results.refreshCloudResults"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 15))
        XCTAssertTrue(existingSolve.exists)
        XCTAssertFalse(cloudSolve.exists)
        captureScreen("Results — iCloud update notice")

        refresh.tap()
        XCTAssertTrue(cloudSolve.waitForExistence(timeout: 5))
        XCTAssertTrue(cloudSolve.label.contains("12.345"))
        XCTAssertFalse(refresh.exists)
    }

    @MainActor
    func testResultsSyncShowsUploadProgress() {
        continueAfterFailure = false
        let app = openSyncPreview("--preview-icloud-upload", environment: ["CUBEGIN_UI_TEST_LONG_SOLVE": "1"])
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)

        let uploading = app.staticTexts["settings.sync.uploading"]
        let progress = app.staticTexts["settings.sync.uploadProgress"]
        XCTAssertTrue(uploading.waitForExistence(timeout: 8))
        XCTAssertEqual(uploading.label, "正在上传到 iCloud…")
        XCTAssertTrue(progress.exists)
        XCTAssertNotNil(progress.label.range(of: #"^\d+/\d+$"#, options: .regularExpression))
        XCTAssertGreaterThan(progress.frame.minX, uploading.frame.maxX)
        XCTAssertEqual(progress.frame.midY, uploading.frame.midY, accuracy: 2)
        XCTAssertFalse(app.buttons["settings.sync.refresh"].exists)
        captureScreen("Settings — iCloud upload progress")

        tapSyncToggle(toggle)
        XCTAssertTrue(uploading.waitForNonExistence(timeout: 5))
        XCTAssertFalse(progress.exists)
    }

    @MainActor
    func testResultsSyncKeepsRefreshAtTheTopOfAMultilineError() {
        continueAfterFailure = false
        let normal = openSyncPreview("--preview-icloud-account-error", language: "en")
        let normalToggle = normal.switches["settings.sync.icloudSync"]
        XCTAssertTrue(normalToggle.waitForExistence(timeout: 5))
        tapSyncToggle(normalToggle)
        let normalError = normal.staticTexts["settings.sync.cloudSyncError"]
        XCTAssertTrue(normalError.waitForExistence(timeout: 5))
        let normalToggleHeight = normalToggle.frame.height
        let normalErrorHeight = normalError.frame.height
        normal.terminate()

        let app = openSyncPreview("--preview-icloud-account-error", language: "en", largeText: true)
        let toggle = app.switches["settings.sync.icloudSync"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tapSyncToggle(toggle)
        let error = app.staticTexts["settings.sync.cloudSyncError"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        let refresh = app.buttons["settings.sync.refresh"]
        XCTAssertEqual(toggle.frame.height, normalToggleHeight, accuracy: 1)
        XCTAssertEqual(error.frame.height, normalErrorHeight, accuracy: 1)
        XCTAssertGreaterThan(error.frame.height, 20)
        XCTAssertEqual(refresh.frame.midY, error.frame.minY + 8, accuracy: 2)
        captureScreen("Settings — iCloud multiline error")
    }

    @MainActor
    private func tapSyncToggle(_ toggle: XCUIElement) {
        let before = toggle.value as? String
        if toggle.frame.width < 100 {
            toggle.tap()
        } else {
            // Some runtimes expose the entire card as the switch's accessibility frame.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -48, dy: 0)).tap()
            if (toggle.value as? String) == before { toggle.tap() }
        }
        XCTAssertNotEqual(toggle.value as? String, before)
    }

    @MainActor
    private func openSyncPreview(_ preview: String, language: String = "zh-Hans", largeText: Bool = false,
                                 arguments: [String] = [], environment: [String: String] = [:]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment = environment
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", language, preview, "-app.icloudSync", "NO"]
        app.launchArguments += arguments
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let settings = app.tabBars.buttons[language == "en" ? "Settings" : "设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let sync = app.buttons["settings.general.sync"]
        XCTAssertTrue(sync.waitForExistence(timeout: 5))
        tapCardRowEdge(sync)
        XCTAssertTrue(app.navigationBars[language == "en" ? "Sync" : "同步"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testDCTimerImportOpensFilesAndCanBeCancelled() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let imports = app.descendants(matching: .any)["settings.results.import"].firstMatch
        if !imports.isHittable { app.swipeUp() }
        XCTAssertTrue(imports.wait(for: \.isHittable, toEqual: true, timeout: 5))
        tapCardRowEdge(imports)
        XCTAssertTrue(app.navigationBars["Import"].waitForExistence(timeout: 5))
        let entry = app.buttons["settings.results.importDCTimer"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        let browseHelp = app.staticTexts["settings.import.dctimerBrowseHelp"]
        XCTAssertTrue(browseHelp.exists)
        XCTAssertTrue(browseHelp.label.contains("Browse") && browseHelp.label.contains("Locations"))
        XCTAssertLessThan(browseHelp.frame.maxY, entry.frame.minY)
        let backupPath = app.staticTexts["settings.import.dctimerBackupPath"]
        XCTAssertTrue(backupPath.label.contains("DCTimer²") && backupPath.label.contains("spdcube.sqlite"))
        tapCardRowEdge(entry)
        // The system picker follows the simulator language independently of the app.
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "取消"])).firstMatch
        // Cold Files launches can exceed 10 seconds on hosted simulators.
        guard cancel.waitForExistence(timeout: 45) else {
            XCTFail("The system file picker did not show its Cancel button")
            return
        }
        cancel.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
    }

    @MainActor
    func testDCTimerImportPreviewsAppendsAndCanBeUndoneAfterRelaunch() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_DCTIMER_BACKUP"] = try dctimerFixture()
        app.launchArguments += ["-app.language", "en", "--preview-icloud-success"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let imports = app.descendants(matching: .any)["settings.results.import"].firstMatch
        if !imports.isHittable { app.swipeUp() }
        XCTAssertTrue(imports.wait(for: \.isHittable, toEqual: true, timeout: 5))
        imports.tap()
        let entry = app.buttons["settings.results.importDCTimer"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()

        let confirm = app.buttons["dctimer.confirmImport"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["dctimer.preview.event.2"].exists)
        XCTAssertTrue(confirm.isEnabled)
        chooseImportDestination(app, viaImport: true)
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Imported 1 result."].waitForExistence(timeout: 5))

        entry.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["dctimer.preview.skipToggle"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dctimer.preview.duplicates"].firstMatch.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()

        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        if !imports.isHittable { app.swipeUp() }
        XCTAssertTrue(imports.wait(for: \.isHittable, toEqual: true, timeout: 5))
        imports.tap()
        let undo = app.buttons["settings.import.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        let alert = app.alerts["Undo last import?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["This will remove 1 result from the last import."].exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["settings.import.confirmUndo"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Removed 1 result."].waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists)

        entry.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.isEnabled)
        chooseImportDestination(app, viaImport: true)
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Imported 1 result."].waitForExistence(timeout: 5))
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
    }

    @MainActor
    func testPrivacySharingSwitchIsVisibleOnSimulatorByDefault() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans"]
        app.launch()

        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let privacy = app.buttons["settings.about.privacy"]
        XCTAssertFalse(app.alerts["帮助改进 Cubegin"].exists)
        for _ in 0..<4 where !privacy.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(privacy.isHittable)
        privacy.tap()
        let sharing = app.switches["settings.telemetry.sharing"]
        XCTAssertTrue(sharing.waitForExistence(timeout: 5))
        XCTAssertEqual(sharing.value as? String, "0")
    }

    @MainActor
    func testFirstLaunchSharingChoiceAndPrivacySettings() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "zh-Hans", "-cubegin-show-telemetry-consent"]
        app.launch()

        let prompt = app.alerts["帮助改进 Cubegin"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 20))
        XCTAssertTrue(prompt.buttons["同意"].exists)
        prompt.buttons["暂不共享"].tap()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        XCTAssertFalse(prompt.exists)
        settings.tap()
        let privacy = app.buttons["settings.about.privacy"]
        for _ in 0..<4 where !privacy.isHittable {
            app.swipeUp()
        }
        privacy.tap()
        XCTAssertTrue(app.navigationBars["隐私"].waitForExistence(timeout: 5))
        let sharing = app.switches["settings.telemetry.sharing"]
        XCTAssertEqual(sharing.value as? String, "0")
        let policyText = app.descendants(matching: .any)["settings.privacyPolicy"].firstMatch
        XCTAssertTrue(policyText.label.contains("开启后会发送崩溃报告"))
        XCTAssertTrue(policyText.label.contains("查看隐私政策"))
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Privacy settings (zh-Hans)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let sharingControl = sharing.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        sharingControl.tap()
        XCTAssertEqual(sharing.value as? String, "1")
        sharingControl.tap()
        XCTAssertEqual(sharing.value as? String, "0")

        let privacyPolicy = app.links["查看隐私政策"].firstMatch
        if privacyPolicy.isHittable {
            privacyPolicy.tap()
        } else {
            policyText.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.76)).tap()
        }
        XCTAssertTrue(app.navigationBars["隐私政策"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["成绩和设置"].exists)
        app.buttons["完成"].tap()
        XCTAssertTrue(sharing.exists)
    }

    @MainActor
    func testClearingResultsRequiresCountdownAndResetsSettingsNavigation() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_DCTIMER_BACKUP"] = try dctimerFixture(includeSecondGroup: true)
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        app.descendants(matching: .any)["settings.results.import"].firstMatch.tap()
        app.buttons["settings.results.importDCTimer"].tap()
        let confirmImport = app.buttons["dctimer.confirmImport"]
        XCTAssertTrue(confirmImport.waitForExistence(timeout: 10))
        XCTAssertTrue(confirmImport.isEnabled)
        chooseImportDestination(app)
        confirmImport.tap()
        XCTAssertTrue(app.staticTexts["Imported 3 results."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["settings.import.lastImportDetails"].exists)

        app.tabBars.buttons["Results"].tap()
        settings.tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        let clearPage = app.descendants(matching: .any)["settings.results.clear"].firstMatch
        app.swipeUp()
        tapCardRowEdge(clearPage)
        let clearAll = app.buttons["settings.results.clearAll"]
        XCTAssertTrue(clearAll.waitForExistence(timeout: 5))
        clearAll.tap()

        let confirm = app.buttons["settings.results.confirmClearAll"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertTrue(app.staticTexts["Clear all results?"].exists)
        XCTAssertTrue(app.staticTexts["This will permanently delete 3 results."].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(clearAll.isEnabled)

        let group = app.buttons["settings.clear.group.dctimer:333:1:Practice"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        tapCardRowEdge(group)
        XCTAssertFalse(clearAll.exists)
        app.buttons["settings.results.clearSelected"].tap()
        XCTAssertTrue(app.staticTexts["This will permanently delete 1 result."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Clear selected groups?"].exists)
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Deleted 1 result."].waitForExistence(timeout: 5))
        XCTAssertTrue(clearAll.isEnabled)
        XCTAssertTrue(app.buttons["settings.clear.group.dctimer:222:3:Keep"].exists)
        XCTAssertFalse(group.exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        app.swipeUp()
        XCTAssertTrue(clearPage.waitForExistence(timeout: 5))
        tapCardRowEdge(clearPage)
        XCTAssertTrue(clearAll.waitForExistence(timeout: 5))
        XCTAssertTrue(clearAll.isEnabled)
        XCTAssertTrue(app.buttons["settings.clear.group.dctimer:222:3:Keep"].exists)
        XCTAssertFalse(group.exists)
    }

    @MainActor
    func testDCTimerChangeEvent() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_DCTIMER_BACKUP"] = try dctimerFixture()
        app.launchArguments += ["-app.language", "en"]
        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        app.descendants(matching: .any)["settings.results.import"].firstMatch.tap()
        app.buttons["settings.results.importDCTimer"].tap()
        let confirm = app.buttons["dctimer.confirmImport"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        let picker = app.buttons["dctimer.preview.event.1"]
        func selectEvent(_ id: String) {
            let row = app.buttons["event.choice.\(id)"]
            let first = app.buttons["event.choice.333"]
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let top = origin.withOffset(CGVector(dx: first.frame.midX, dy: first.frame.midY + 20))
            let bottom = top.withOffset(CGVector(dx: 0, dy: 155))
            for _ in 0..<5 where !row.isHittable {
                bottom.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTAssertTrue(row.isHittable)
            row.tap()
        }
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertEqual(picker.value as? String, "3x3x3")
        chooseImportDestination(app)
        XCTAssertTrue(confirm.isEnabled)
        picker.tap()
        selectEvent("clock")
        XCTAssertTrue(app.buttons["dctimer.preview.group.1"].wait(for: \.isEnabled, toEqual: false, timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        picker.tap()
        let training = app.buttons["event.mode.training"]
        XCTAssertTrue(training.waitForExistence(timeout: 5))
        training.tap()
        app.buttons["3x3x3 CFOP"].tap()
        let pll = app.buttons["event.choice.333.pll"]
        pll.tap()
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertEqual(picker.value as? String, "3x3x3 CFOP · PLL")
        picker.tap()
        XCTAssertTrue(pll.waitForExistence(timeout: 5))
        XCTAssertTrue(training.isSelected)
        XCTAssertTrue(pll.isSelected)
        pll.tap()
        app.buttons["dctimer.preview.event.2"].tap()
        selectEvent("pyram")
        let unmatched = app.buttons["dctimer.preview.group.2"]
        XCTAssertTrue(unmatched.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(unmatched.isSelected)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Imported 2 results."].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDCTimerImportCanSkipGroups() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_DCTIMER_BACKUP"] = try dctimerFixture(includeSecondGroup: true)
        app.launchArguments += ["-app.language", "en"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        app.descendants(matching: .any)["settings.results.import"].firstMatch.tap()
        let entry = app.buttons["settings.results.importDCTimer"]
        entry.tap()
        let confirm = app.buttons["dctimer.confirmImport"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))

        let groups = app.buttons
        let keep = groups["dctimer.preview.group.1"].firstMatch
        let skip = groups["dctimer.preview.group.3"].firstMatch
        if !skip.isHittable { app.swipeUp() }
        XCTAssertTrue(skip.isSelected)
        XCTAssertTrue(keep.isSelected)
        let excluded = app.descendants(matching: .any)["dctimer.preview.excluded"].firstMatch
        let toggle = app.buttons["dctimer.preview.skipToggle"]
        XCTAssertFalse(excluded.exists)
        toggle.tap()
        XCTAssertTrue(excluded.waitForExistence(timeout: 5))
        let initialY = skip.frame.minY
        tapCardRowEdge(skip)
        XCTAssertFalse(skip.isSelected)
        XCTAssertEqual(skip.frame.minY, initialY, accuracy: 1)
        let info = app.buttons["dctimer.preview.skipInfo"]
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        info.tap()
        let explanation = app.staticTexts["dctimer.reason.excluded"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["dctimer.reason.unmatched"].exists)
        XCTAssertTrue(app.staticTexts["dctimer.reason.duplicates"].exists)
        XCTAssertTrue(app.staticTexts["dctimer.reason.incompatible"].exists)
        app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(excluded.exists)
        toggle.tap()
        XCTAssertTrue(excluded.waitForNonExistence(timeout: 5))
        XCTAssertTrue(confirm.isEnabled)
        chooseImportDestination(app, viaImport: true)
        XCTAssertTrue(confirm.isEnabled)
        keep.tap()
        XCTAssertFalse(confirm.isEnabled)
        keep.tap()
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Imported 1 result."].waitForExistence(timeout: 5))

        entry.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertTrue(skip.isSelected)
        chooseImportDestination(app, viaImport: true, title: "Merge into default groups")
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Imported 2 results."].waitForExistence(timeout: 5))
    }

    @MainActor
    private func chooseImportDestination(_ app: XCUIApplication, viaImport: Bool = false,
                                         title: String = "Keep original groups") {
        let destination = app.buttons["dctimer.destination"]
        XCTAssertTrue(destination.label.contains("Choose") || (destination.value as? String) == "Choose")
        let confirm = app.buttons["dctimer.confirmImport"]
        let hint = app.staticTexts["dctimer.destination.hint"]
        if viaImport {
            confirm.tap()
            XCTAssertTrue(hint.waitForExistence(timeout: 5))
            XCTAssertFalse(confirm.isEnabled)
            let header = app.staticTexts["dctimer.destination.header"]
            XCTAssertTrue(header.exists)
            XCTAssertLessThanOrEqual(header.frame.maxY, destination.frame.minY)
            XCTAssertGreaterThanOrEqual(hint.frame.minY, destination.frame.maxY)
            XCTAssertTrue(destination.isHittable)
            XCTAssertFalse(app.buttons[title].exists)
        }
        destination.tap()
        let option = app.buttons[title]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Choose import destination"].exists)
        option.tap()
        let updated = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@ OR label CONTAINS %@", title, title), object: destination)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        XCTAssertFalse(hint.exists)
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertTrue(confirm.isHittable)
    }

    @MainActor
    private func tapCardRowEdge(_ button: XCUIElement) {
        // Accessibility frames may be rounded to device pixels.
        XCTAssertGreaterThanOrEqual(button.frame.height, 47.5)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
    }

    private func dctimerFixture(includeSecondGroup: Bool = false) throws -> String {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        let openStatus = sqlite3_open(url.path, &db)
        defer { sqlite3_close(db) }
        guard openStatus == SQLITE_OK, sqlite3_exec(db, """
            CREATE TABLE sessiontb (rowid integer, name text);
            CREATE TABLE scrtypetb (sesid integer, type integer);
            CREATE TABLE resulttb (id integer, sesid integer, rest integer, resp integer, scr text, date text);
            INSERT INTO sessiontb VALUES (1, 'Practice'), (2, '2-7');
            INSERT INTO scrtypetb VALUES (1, -32), (2, 32);
            INSERT INTO resulttb VALUES
                (1, 1, 12000, 0, 'R U', '2024-02-02 11:12:10'),
                (2, 2, 12001, 0, 'U R', '2024-02-02 11:12:11');
            """, nil, nil, nil) == SQLITE_OK else {
            throw CocoaError(.fileWriteUnknown)
        }
        if includeSecondGroup {
            guard sqlite3_exec(db, """
                INSERT INTO sessiontb VALUES (3, 'Keep');
                INSERT INTO scrtypetb VALUES (3, -29);
                INSERT INTO resulttb VALUES
                    (3, 3, 13000, 0, 'R U', '2024-02-02 11:12:12'),
                    (4, 3, 14000, 0, 'U R', '2024-02-02 11:12:13');
                """, nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        }
        return try Data(contentsOf: url).base64EncodedString()
    }

    @MainActor
    func testResultsKeepsStatisticsOnProjectChangeAndReturnsToSinglesAfterTiming() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "2"]
        app.launch()

        let home = app.tabBars.buttons["Home"]
        let results = app.tabBars.buttons["Results"]
        let view = app.buttons["results.view"]
        let ao5 = app.buttons["results.average-type.ao5"]
        let single = app.buttons["results.average-type.single"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        XCTAssertTrue(app.buttons["solve-row-12"].waitForExistence(timeout: 5))

        ao5.tap()
        home.tap()
        results.tap()
        XCTAssertTrue(ao5.wait(for: \.isSelected, toEqual: true, timeout: 5))
        view.tap()
        app.buttons["Statistics"].tap()
        home.tap()
        results.tap()
        XCTAssertEqual(view.value as? String, "Statistics")

        home.tap()
        XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        let timer = app.descendants(matching: .any)["timer.readout"]
        let touch = timerTouchTarget(timer)
        touch.press(forDuration: 0.45)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))

        results.tap()
        XCTAssertTrue(app.buttons["solve-row-13"].waitForExistence(timeout: 5))
        XCTAssertTrue(single.isSelected)

        ao5.tap()
        home.tap()
        results.tap()
        XCTAssertTrue(ao5.wait(for: \.isSelected, toEqual: true, timeout: 5))
        view.tap()
        app.buttons["Statistics"].tap()

        let event = app.buttons["Event"]
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        event.tap()
        let twoByTwo = app.buttons["event.choice.222"]
        XCTAssertTrue(twoByTwo.waitForExistence(timeout: 5))
        twoByTwo.tap()
        XCTAssertTrue(view.waitForExistence(timeout: 5))
        XCTAssertEqual(view.value as? String, "Statistics")
        XCTAssertEqual(event.value as? String, "2x2x2")
        XCTAssertTrue(event.wait(for: \.isHittable, toEqual: true, timeout: 5))
        event.tap()
        app.buttons["event.choice.333"].tap()
        XCTAssertTrue(app.buttons["statistics.share"].waitForExistence(timeout: 8))
        XCTAssertEqual(view.value as? String, "Statistics")
        view.tap()
        app.buttons["Results"].firstMatch.tap()
        XCTAssertTrue(app.buttons["solve-row-13"].waitForExistence(timeout: 5))
        XCTAssertTrue(single.isSelected)
    }

    @MainActor
    func testAverageShareMatchesDetailSolves() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        for (kind, count) in [("ao5", 5), ("ao12", 12)] {
            let averageType = app.buttons["results.average-type.\(kind)"]
            XCTAssertTrue(averageType.waitForExistence(timeout: 5))
            averageType.tap()
            let average = app.buttons["average-row-0"]
            XCTAssertTrue(average.waitForExistence(timeout: 5))
            average.tap()
            let share = app.buttons["average-detail.share"]
            XCTAssertTrue(share.waitForExistence(timeout: 5))
            let expected = (0..<count).map { app.buttons["average-solve-\($0)"].label }
            if kind == "ao5" { captureScreen("Average details share button") }
            share.tap()

            let preview = app.images["solve-share.preview"]
            XCTAssertTrue(preview.waitForExistence(timeout: 10))
            let expectedPreview = ([kind] + expected + ["Personal Best"]).joined(separator: ", ")
            XCTAssertEqual(preview.value as? String, expectedPreview)
            XCTAssertFalse(app.buttons["solve-share.scramble"].exists)
            let export = app.buttons["solve-share.export"]
            XCTAssertTrue(export.isEnabled)
            XCTAssertTrue(app.buttons["solve-share.save"].isEnabled)
            captureScreen("\(kind) share with the same solves as details")

            let solveList = app.buttons["solve-share.solve-list"]
            XCTAssertEqual(solveList.value as? String, "On")
            solveList.tap()
            XCTAssertEqual(solveList.value as? String, "Off")
            XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            XCTAssertEqual(preview.value as? String, "\(kind), Personal Best")
            captureScreen("\(kind) share without the solve list")
            solveList.tap()
            XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            XCTAssertEqual(preview.value as? String, expectedPreview)
            app.navigationBars["Share result"].buttons["Close"].tap()
            app.navigationBars[kind].buttons.firstMatch.tap()
        }

        app.buttons["results.average-type.ao5"].tap()
        let olderAverage = app.buttons["average-row-1"]
        XCTAssertTrue(olderAverage.waitForExistence(timeout: 5))
        olderAverage.tap()
        let share = app.buttons["average-detail.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        let expected = (0..<5).map { app.buttons["average-solve-\($0)"].label }
        share.tap()
        let preview = app.images["solve-share.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.value as? String, (["ao5"] + expected).joined(separator: ", "))
    }

    @MainActor
    func testStatisticsShareWithLongNames() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let duo = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4"
        let training = pad || duo ? "444.hoya.rldx_centers" : "fto.corners_only"
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchEnvironment["CUBEGIN_UI_TEST_STATISTICS_GROUP"] = String(repeating: "W", count: 16)
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "training", "-scramble.training", training]
        app.launch()
        let results = app.buttons.matching(identifier: "Results").firstMatch
        XCTAssertTrue(results.wait(for: \.isHittable, toEqual: true, timeout: 20))
        results.tap()
        let picker = app.buttons["results.view"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()
        app.buttons["Statistics"].tap()
        let share = app.buttons["statistics.share"]
        XCTAssertTrue(share.wait(for: \.isHittable, toEqual: true, timeout: 10))
        let event = app.buttons["Event"]
        let window = app.windows.firstMatch.frame
        captureScreen("Statistics long names")
        XCTAssertFalse(event.frame.intersects(share.frame))
        if pad, results.frame.midY < window.midY {
            XCTAssertEqual(event.frame.midX, window.midX, accuracy: 2)
            XCTAssertEqual(share.frame.midY, results.frame.midY, accuracy: 5)
            XCTAssertGreaterThan(share.frame.minX, picker.frame.midX)
        } else if duo, results.frame.midX > window.midX, results.frame.midY > window.midY {
            XCTAssertEqual(share.frame.midX, results.frame.midX, accuracy: 2)
        }
        share.tap()
        XCTAssertTrue(app.images["solve-share.preview"].waitForExistence(timeout: 10))
        captureScreen("Statistics long group preview")
    }

    @MainActor
    func testStatisticsShareShowsBothChartsAndTogglesThemIndependently() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let results = app.buttons["Results"].firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let picker = app.buttons["results.view"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        app.buttons["Statistics"].tap()

        let share = app.buttons["statistics.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        captureScreen("Statistics share button")
        share.tap()
        let preview = app.images["solve-share.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        let trend = app.buttons["statistics-share.trend"]
        let distribution = app.buttons["statistics-share.distribution"]
        let export = app.buttons["solve-share.export"]
        let save = app.buttons["solve-share.save"]
        XCTAssertTrue(export.isEnabled && save.isEnabled)
        XCTAssertTrue(trend.isHittable && distribution.isHittable && export.isHittable && save.isHittable)
        XCTAssertTrue((preview.value as? String)?.contains("12 / 12") == true)
        let latestYear = Calendar.current.component(.year, from: Date(timeIntervalSinceReferenceDate: 11))
        XCTAssertTrue((preview.value as? String)?.contains(String(latestYear)) == true)
        XCTAssertEqual(trend.value as? String, "On")
        XCTAssertEqual(distribution.value as? String, "On")
        captureScreen("Statistics share with both charts")

        distribution.tap()
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertEqual(trend.value as? String, "On")
        XCTAssertEqual(distribution.value as? String, "Off")
        XCTAssertTrue((preview.value as? String)?.hasSuffix(", Trend") == true)
        captureScreen("Statistics share with trend only")

        trend.tap()
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertFalse((preview.value as? String)?.contains(", Trend") == true)
        XCTAssertTrue((preview.value as? String)?.contains(String(latestYear)) == true)
        captureScreen("Statistics share without charts")

        distribution.tap()
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertEqual(trend.value as? String, "Off")
        XCTAssertTrue((preview.value as? String)?.hasSuffix(", Time distribution") == true)
        captureScreen("Statistics share with time distribution only")
    }

    @MainActor
    func testAverageDetailsStayAvailableAfterSwitchingTabs() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let home = app.tabBars.buttons["Home"]
        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        XCTAssertTrue(app.buttons["solve-row-12"].waitForExistence(timeout: 5))

        for (kind, count) in [("ao5", 5), ("ao12", 12)] {
            app.buttons["results.average-type.\(kind)"].tap()
            let average = app.buttons["average-row-0"]
            XCTAssertTrue(average.wait(for: \.isHittable, toEqual: true, timeout: 5))
            average.tap()
            let first = app.buttons["average-solve-0"]
            let last = app.buttons["average-solve-\(count - 1)"]
            XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
            let firstTime = first.label
            let lastTime = last.label

            home.tap()
            XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 10))
            results.tap()
            XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(first.label, firstTime)
            XCTAssertEqual(last.label, lastTime)
            XCTAssertFalse(app.staticTexts["This average is no longer available"].exists)
            captureScreen("\(kind) detail after switching tabs")

            first.tap()
            let time = app.descendants(matching: .any)["solve-detail.time"]
            XCTAssertTrue(time.waitForExistence(timeout: 5))
            XCTAssertEqual(time.value as? String, firstTime)
            home.tap()
            results.tap()
            XCTAssertTrue(time.waitForExistence(timeout: 5))
            XCTAssertEqual(time.value as? String, firstTime)
            app.navigationBars["Solve details"].buttons.firstMatch.tap()
            XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
            app.navigationBars[kind].buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testAverageSummaryLinksOpenTheMatchingSolves() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-results.includeDNFInWorst", "NO"]
        app.launch()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let ao5 = app.buttons["results.average-type.ao5"]
        XCTAssertTrue(ao5.waitForExistence(timeout: 5))
        ao5.tap()
        let average = app.buttons["average-row-0"]
        XCTAssertTrue(average.waitForExistence(timeout: 5))
        average.tap()

        let fastest = app.descendants(matching: .any)["average-detail.fastest"].firstMatch
        let slowest = app.descendants(matching: .any)["average-detail.slowest"].firstMatch
        let time = app.descendants(matching: .any)["solve-detail.time"]
        let detailBack = app.navigationBars["Solve details"].buttons.firstMatch
        XCTAssertTrue(fastest.waitForExistence(timeout: 5))
        captureScreen("Average summary with solve links")
        fastest.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.value as? String, "18.990")
        detailBack.tap()

        slowest.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.value as? String, "21.110")
        app.buttons["solve-detail.DNF"].tap()
        XCTAssertEqual(time.value as? String, "DNF")
        detailBack.tap()
        app.navigationBars["ao5"].buttons.firstMatch.tap()

        XCTAssertTrue(average.waitForExistence(timeout: 5))
        average.tap()
        XCTAssertTrue(slowest.waitForExistence(timeout: 5))
        slowest.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.value as? String, "DNF")
    }

    @MainActor
    func testScrolledSinglesReturnToTheNewestResultAfterTiming() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "2"]
        app.launch()

        let home = app.buttons["side-nav.home"]
        let results = app.buttons["side-nav.results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let first = app.buttons["solve-row-12"]
        let older = app.buttons["solve-row-2"]
        XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let firstRowTop = first.frame.minY
        let listDrag = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.57))
        for _ in 0..<5 where !older.isHittable {
            listDrag.press(forDuration: 0.05, thenDragTo: listDrag.withOffset(CGVector(dx: 0, dy: -90)),
                           withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(older.isHittable)
        XCTAssertFalse(first.isHittable)

        home.tap()
        results.tap()
        XCTAssertTrue(older.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(first.isHittable)

        home.tap()
        XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        let timer = app.descendants(matching: .any)["timer.readout"]
        let touch = timerTouchTarget(timer)
        touch.press(forDuration: 0.45)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(results.wait(for: \.isHittable, toEqual: true, timeout: 5))

        results.tap()
        let newest = app.buttons["solve-row-13"]
        XCTAssertTrue(newest.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(newest.frame.minY, firstRowTop, accuracy: 2)
        XCTAssertTrue(app.buttons["results.average-type.single"].isSelected)
        captureScreen("Newest single after returning to results")
    }

    @MainActor
    func testStatisticsPublishesRollingAveragesWhenOpened() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        XCTAssertTrue(app.buttons["solve-row-12"].waitForExistence(timeout: 5))
        app.buttons["results.view"].tap()
        app.buttons["Statistics"].tap()

        let average = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ AND value CONTAINS %@ AND NOT (value CONTAINS %@)", "ao12", "best ", "…"
        )).firstMatch
        XCTAssertTrue(average.waitForExistence(timeout: 10))
        let best = average.value as? String
        app.tabBars.buttons["Home"].tap()
        results.tap()
        XCTAssertTrue(average.waitForExistence(timeout: 10))
        XCTAssertEqual(average.value as? String, best)
    }

    @MainActor
    func testPortraitSolveListKeepsPickersFixedWhileScrolling() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.startDelayTenths", "2"]
        app.launchArguments += ["-timer.entryMethod", "timer"]
        app.launch()

        let event = app.buttons["Event"]
        XCTAssertTrue(event.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 10))
        recordPortraitPage("Home", frames: [event.frame])

        // The 12 seeded rows fit on a 17 Pro in portrait. Add a solve to make the list scroll.
        let timer = app.descendants(matching: .any)["timer.readout"]
        let center = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.5)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        let actions = app.buttons["timer.penalty.dnf"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        recordPortraitPage("Stopped timer", frames: [timer.frame, actions.frame])

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        let haptics = app.switches["settings.timer.haptics"]
        XCTAssertTrue(haptics.waitForExistence(timeout: 5))
        let originalHapticsValue = try XCTUnwrap(haptics.value as? String)
        let updatedHapticsValue = originalHapticsValue == "1" ? "0" : "1"
        let hapticsThumb = haptics.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        hapticsThumb.tap()
        XCTAssertEqual(haptics.value as? String, updatedHapticsValue)
        hapticsThumb.tap()
        XCTAssertEqual(haptics.value as? String, originalHapticsValue)
        let worst = app.switches["settings.results.includeDNFInWorst"]
        XCTAssertTrue(worst.waitForExistence(timeout: 5))
        recordPortraitPage("Settings", frames: [worst.frame])

        app.tabBars.buttons["Results"].tap()
        let row = app.buttons["solve-row-13"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let group = app.buttons["Group"]
        let view = app.buttons["results.view"]
        let groupFrame = group.frame
        let viewFrame = view.frame
        let rowFrame = row.frame
        recordPortraitPage("Results before scroll", frames: [event.frame, groupFrame, viewFrame, rowFrame])

        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: rowFrame.midX, dy: rowFrame.midY + 45))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -88)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        recordPortraitPage("Results after scroll", frames: [group.frame, view.frame, row.frame])
        XCTAssertLessThan(row.frame.minY, groupFrame.maxY)
        XCTAssertEqual(group.frame, groupFrame)
        XCTAssertEqual(view.frame, viewFrame)
        view.tap()
        let statistics = app.buttons["Statistics"]
        XCTAssertTrue(statistics.waitForExistence(timeout: 5))
        statistics.tap()

        let metric = app.staticTexts["Valid / Total"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        let statisticsGroupFrame = group.frame
        let statisticsViewFrame = view.frame
        let dragStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48))
        dragStart.press(forDuration: 0.05, thenDragTo: dragStart.withOffset(CGVector(dx: 0, dy: -76)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(metric.exists)
        XCTAssertLessThan(metric.frame.minY, statisticsGroupFrame.maxY)
        XCTAssertEqual(group.frame, statisticsGroupFrame)
        XCTAssertEqual(view.frame, statisticsViewFrame)
        recordPortraitPage("Statistics after scroll", frames: [group.frame, view.frame, metric.frame])
    }

    @MainActor
    private func recordPortraitPage(_ page: String, frames: [CGRect]) {
        print("Portrait \(page): \(frames)")
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Portrait \(page)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testTimeDistributionShowsAndSelectsHorizontalRows() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()

        let results = app.buttons["Results"].firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let view = app.buttons["results.view"]
        XCTAssertTrue(view.waitForExistence(timeout: 10))
        view.tap()
        app.buttons["Statistics"].tap()

        let mode = app.segmentedControls["charts.mode"]
        for _ in 0..<4 where !mode.isHittable { app.swipeUp() }
        XCTAssertTrue(mode.isHittable)
        mode.buttons.element(boundBy: 1).tap()

        let distribution = app.descendants(matching: .any)["charts.distribution"].firstMatch
        XCTAssertTrue(distribution.waitForExistence(timeout: 10))
        let rows = distribution.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "charts.distribution.bin."))
        XCTAssertGreaterThan(rows.count, 1)
        let first = rows.element(boundBy: 0)
        let second = rows.element(boundBy: 1)
        XCTAssertLessThan(first.frame.maxY, second.frame.midY)
        XCTAssertGreaterThan(first.frame.width, first.frame.height)
        XCTAssertTrue(first.label.contains("–"))
        XCTAssertTrue(first.value as? String == "1 solve" || first.value as? String == "2 solves")

        let next = first.isSelected ? second : first
        next.tap()
        XCTAssertTrue(next.isSelected)
    }

    @MainActor
    func testLandscapeResultsKeepPickersFixedWhileScrolling() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333"]
        app.launch()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let viewPicker = app.buttons["results.view"]
        XCTAssertTrue(viewPicker.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["side-nav.home"].waitForExistence(timeout: 10))
        XCTAssertTrue(viewPicker.wait(for: \.isHittable, toEqual: true, timeout: 5))
        viewPicker.tap()
        app.buttons["Statistics"].tap()

        let groupPicker = app.buttons["Group"]
        let home = app.buttons["side-nav.home"]
        let metric = app.staticTexts["Valid / Total"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        let groupFrame = groupPicker.frame
        let viewFrame = viewPicker.frame
        let homeFrame = home.frame
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.64))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)

        XCTAssertTrue(metric.exists)
        XCTAssertLessThan(metric.frame.minY, groupFrame.maxY)
        XCTAssertEqual(groupPicker.frame, groupFrame)
        XCTAssertEqual(viewPicker.frame, viewFrame)
        XCTAssertTrue(groupPicker.isHittable)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Landscape Overview Scroll Edge"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        groupPicker.tap()
        let defaultGroup = app.buttons["Default"]
        XCTAssertTrue(defaultGroup.waitForExistence(timeout: 5))
        defaultGroup.tap()

        let mode = app.segmentedControls["charts.mode"]
        let range = app.buttons["charts.range"]
        let averages = app.buttons["charts.average"]
        let settings = app.buttons["side-nav.settings"]
        let scrollStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let scrollEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.56))
        // A full swipe can skip the controls in the short landscape viewport.
        for _ in 0..<8 {
            if mode.exists && mode.isHittable { break }
            scrollStart.press(forDuration: 0.05, thenDragTo: scrollEnd,
                              withVelocity: .slow, thenHoldForDuration: 0.25)
        }
        XCTAssertTrue(mode.isHittable)
        XCTAssertTrue(range.isHittable)
        XCTAssertTrue(averages.isHittable)
        XCTAssertEqual(home.frame, homeFrame)
        XCTAssertLessThan(mode.frame.maxX, settings.frame.minX)
        XCTAssertEqual(groupPicker.frame, groupFrame)
        XCTAssertEqual(viewPicker.frame, viewFrame)
        captureLandscapePage("Statistics chart controls", cutout: "left")

        mode.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["Time distribution"].waitForExistence(timeout: 5))
        XCTAssertFalse(averages.exists)
        XCTAssertTrue(range.isHittable)

        XCUIDevice.shared.orientation = .landscapeRight
        XCTAssertTrue(mode.wait(for: \.isHittable, toEqual: true, timeout: 5))
        mode.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["Solve trend"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertLessThan(mode.frame.maxX, settings.frame.minX)
        captureLandscapePage("Statistics chart controls", cutout: "right")

        viewPicker.tap()
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Results", "side-nav.results")).firstMatch.tap()
        let solveRow = app.buttons["solve-row-12"]
        XCTAssertTrue(solveRow.waitForExistence(timeout: 5))
        XCTAssertLessThan(viewPicker.frame.maxX, settings.frame.minX)
        XCTAssertLessThan(solveRow.frame.maxX, settings.frame.minX)
        XCTAssertFalse(mode.exists)

        let listScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        listScreenshot.name = "Landscape Results Right Cutout"
        listScreenshot.lifetime = .keepAlways
        add(listScreenshot)
    }

    @MainActor
    func testDuoCoverTabsAlignWithUpperLeftCamera() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en"]
        app.launchEnvironment["CUBEGIN_UI_TEST_DUO_TAB_SIDE"] = "left"
        app.launch()
        try XCTSkipUnless(app.frame.width > app.frame.height && app.frame.width < 750,
                          "Run with the Duo cover display active in landscape.")

        let home = app.buttons["side-nav.home"]
        let results = app.buttons["side-nav.results"]
        let settings = app.buttons["side-nav.settings"]
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        let leftTabs = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            home.frame.midX < app.frame.midX
        }, object: home)
        XCTAssertEqual(XCTWaiter.wait(for: [leftTabs], timeout: 5), .completed)
        XCTAssertEqual(home.frame.midX - app.frame.minX, 48, accuracy: 3)
        let event = app.buttons["Event"]
        let timerHeader = event.frame
        XCTAssertGreaterThan(timerHeader.minX, home.frame.maxX)
        captureLandscapePage("Duo cover", cutout: "left")

        results.tap()
        let group = app.buttons["Group"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(group.frame.minX, results.frame.maxX)
        let resultsHeader = event.frame
        settings.tap()
        let title = app.staticTexts["settings.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.frame.minX, resultsHeader.minX, accuracy: 2)
        XCTAssertEqual(title.frame.midY, resultsHeader.midY, accuracy: 2)
        XCTAssertEqual(title.frame.midY, timerHeader.midY, accuracy: 2)
        captureLandscapePage("Duo settings header", cutout: "left")
        home.tap()
        XCTAssertTrue(app.buttons["Event"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDuoFoldedPortraitSeparatesHeaderButtonsFromTimerTouchArea() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments = ["-app.language", "en", "-app.theme", "dark", "-scramble.mode", "standard",
                               "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0"]
        app.launch()

        let elements = app.descendants(matching: .any)
        let timer = elements["timer.readout"]
        let scramble = elements["timer.scramble"]
        let summary = elements["timer-summary.count"]
        let diagram = elements["timer.scramble-diagram"]
        let project = app.buttons["Event"]
        let hints = app.buttons["timer.formula-hints"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        try XCTSkipUnless(usesFoldedTimer(in: app, readout: timer), "Run with the Duo partially unfolded in portrait.")

        XCTAssertTrue(summary.exists)
        let initialCount = summary.value as? String
        XCTAssertNotNil(initialCount)
        XCTAssertTrue(diagram.exists)
        let summaryRows = ["count", "mean", "best", "mo3", "ao5", "ao12"].map { elements["timer-summary.\($0)"] }
        for (previous, current) in zip(summaryRows, summaryRows.dropFirst()) {
            XCTAssertTrue(current.exists)
            XCTAssertEqual(current.frame.minX, summary.frame.minX, accuracy: 1)
            XCTAssertGreaterThan(current.frame.midY, previous.frame.midY)
        }
        // The text's accessibility frame can end above its row's bottom edge.
        XCTAssertEqual(summaryRows.last?.frame.maxY ?? 0, diagram.frame.maxY, accuracy: 3)
        XCTAssertLessThan(scramble.frame.maxY, diagram.frame.minY)
        XCTAssertLessThan(summary.frame.maxX, diagram.frame.minX)
        XCTAssertLessThan(diagram.frame.maxY, app.frame.midY)
        XCTAssertGreaterThan(project.frame.minY, app.frame.midY)
        XCTAssertLessThan(project.frame.maxY, timer.frame.minY)
        XCTAssertEqual(project.frame.midY, hints.frame.midY, accuracy: 1)
        for button in [project, hints] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 79.5)
            XCTAssertEqual(button.frame.height, 56, accuracy: 0.5)
        }
        XCTAssertFalse(app.staticTexts["timer.folded-prompt"].exists)

        let toolbarGap = project.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: app.frame.midX - project.frame.midX, dy: 0))
        toolbarGap.tap()
        XCTAssertEqual(timer.label, "Start timer")

        let projectFrame = project.frame
        project.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.82)).tap()
        let standardTab = app.buttons["event.mode.standard"]
        XCTAssertTrue(standardTab.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(standardTab.frame.minY, projectFrame.maxY)
        let threeByThree = app.buttons["event.choice.333"]
        XCTAssertTrue(threeByThree.waitForExistence(timeout: 5))
        threeByThree.tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 10))
        let diagramFrame = diagram.frame
        hints.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.82)).tap()
        let panel = app.navigationBars["Formula hints"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(panel.frame.minY, app.frame.midY)
        let firstSolution = elements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "assist.solution.")).firstMatch
        XCTAssertTrue(firstSolution.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(firstSolution.frame.minY, app.frame.midY)
        XCTAssertTrue(scramble.exists)
        XCTAssertEqual(diagram.frame, diagramFrame)
        XCTAssertFalse(timer.exists)

        app.buttons["assist.close"].tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertEqual(summary.value as? String, initialCount)
    }

    @MainActor
    func testDuoFoldedPortraitKeepsInspectionAndSolveReadoutsInPlace() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "YES", "-timer.startDelayTenths", "20"]
        app.launch()
        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))
        try XCTSkipUnless(usesFoldedTimer(in: app, readout: timer), "Run with the Duo partially unfolded in portrait.")

        let readoutY = timer.frame.midY
        let toolbarY = app.buttons["Event"].frame.midY
        timerTouchTarget(timer).tap()
        let inspection = app.descendants(matching: .any)["timer.inspection"]
        XCTAssertTrue(inspection.waitForExistence(timeout: 5))
        XCTAssertEqual(inspection.frame.midY, readoutY, accuracy: 2)
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].exists)

        let inspectionTouch = timerTouchTarget(inspection)
        let cancel = inspectionTouch.withOffset(CGVector(dx: 0, dy: toolbarY - inspection.frame.midY))
        inspectionTouch.press(forDuration: 0.4, thenDragTo: cancel, withVelocity: .fast, thenHoldForDuration: 0.1)
        XCTAssertTrue(inspection.exists)
        XCTAssertEqual(inspection.frame.midY, readoutY, accuracy: 2)

        inspectionTouch.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        XCTAssertEqual(timer.frame.midY, readoutY, accuracy: 2)
        XCTAssertFalse(app.staticTexts["timer.folded-stop"].exists)
        timerTouchTarget(timer).tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        let plusTwo = app.buttons["timer.penalty.plusTwo"]
        XCTAssertTrue(plusTwo.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(plusTwo.frame.minY, timer.frame.maxY)
        plusTwo.tap()
        XCTAssertTrue(plusTwo.isSelected)
    }

    @MainActor
    func testDuoFoldedPortraitLongScrambleLeavesRoomForSummaryAndDiagram() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "minx",
                               "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0"]
        app.launch()

        let elements = app.descendants(matching: .any)
        let timer = elements["timer.readout"]
        let scramble = elements["timer.scramble"]
        let diagram = elements["timer.scramble-diagram"]
        let summary = elements["timer-summary.count"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        try XCTSkipUnless(usesFoldedTimer(in: app, readout: timer), "Run with the Duo partially unfolded in portrait.")

        XCTAssertFalse(summary.exists)
        XCTAssertTrue(diagram.waitForExistence(timeout: 10))
        let diagramBeforeSolve = diagram.frame

        let touch = timerTouchTarget(timer)
        touch.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(scramble.label.count, 200)
        XCTAssertGreaterThanOrEqual(diagram.frame.height, 120)
        XCTAssertLessThan(scramble.frame.maxY, summary.frame.minY)
        XCTAssertLessThan(scramble.frame.maxY, diagram.frame.minY)
        XCTAssertLessThan(summary.frame.maxX, diagram.frame.minX)
        let leftEdge = app.buttons["Event"].frame.minX
        let rightEdge = app.frame.maxX - (leftEdge - app.frame.minX)
        XCTAssertEqual(summary.frame.minX, leftEdge, accuracy: 1)
        XCTAssertEqual(diagram.frame.maxX, rightEdge, accuracy: 1)
        XCTAssertEqual(diagramBeforeSolve.maxX, rightEdge, accuracy: 1)
        XCTAssertEqual(diagramBeforeSolve.maxY, diagram.frame.maxY, accuracy: 1)
        XCTAssertEqual(elements["timer-summary.best"].frame.maxY, diagram.frame.maxY, accuracy: 3)
        XCTAssertLessThan(diagram.frame.maxY, app.frame.midY)
    }

    @MainActor
    func testDuoInnerRightStatusColumnTabsAreUsable() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchEnvironment["CUBEGIN_UI_TEST_UNRECOGNIZED_DUO"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333"]
        app.launch()
        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        let results = app.buttons["side-nav.results"]
        // On Duo, app.frame can stay in portrait coordinates after rotating the inner display.
        let width = max(app.frame.width, app.frame.height)
        let inner = XCUIScreen.screens.map { $0.screenshot() }.max {
            max($0.image.size.width, $0.image.size.height) < max($1.image.size.width, $1.image.size.height)
        }
        let screen = try XCTUnwrap(inner)
        try XCTSkipUnless(width >= 750 && screen.image.size.width > screen.image.size.height,
                          "Run with the Duo inner display active in landscape.")
        let shot = XCTAttachment(screenshot: screen)
        shot.name = "Duo inner landscape"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertLessThan(timer.frame.midX - app.frame.minX, width * 0.58)
        XCTAssertTrue(results.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(results.frame.midX - app.frame.minX, width * 0.9)
        XCTAssertTrue(results.isHittable)
        results.tap()
        XCTAssertTrue(app.buttons["solve-row-12"].waitForExistence(timeout: 5))
        app.buttons["side-nav.settings"].tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDuoCoverFormsLeaveRoomForRightTabs() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeRight
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333"]
        app.launchEnvironment["CUBEGIN_UI_TEST_DUO_TAB_SIDE"] = "right"
        app.launch()
        try XCTSkipUnless(app.frame.width > app.frame.height && app.frame.width < 750,
                          "Run with the Duo cover display active in landscape.")

        let settings = app.buttons["side-nav.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        let rightTabs = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            settings.frame.midX > app.frame.midX
        }, object: settings)
        XCTAssertEqual(XCTWaiter.wait(for: [rightTabs], timeout: 5), .completed)
        let event = app.buttons["Event"]
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let timerEventFrame = event.frame
        captureLandscapePage("Duo timer header", cutout: "right")
        app.buttons["side-nav.results"].tap()
        let picker = app.buttons["results.view"]
        let group = app.buttons["Group"]
        let firstRow = app.buttons["solve-row-12"]
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        XCTAssertEqual(event.frame.minX, timerEventFrame.minX, accuracy: 2)
        XCTAssertEqual(event.frame.midY, timerEventFrame.midY, accuracy: 2)
        let groupFrame = group.frame
        let pickerFrame = picker.frame
        let firstRowY = firstRow.frame.midY
        let listDrag = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        listDrag.press(forDuration: 0.05, thenDragTo: listDrag.withOffset(CGVector(dx: 0, dy: -72)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(!firstRow.exists || firstRow.frame.midY < firstRowY)
        XCTAssertEqual(group.frame, groupFrame)
        XCTAssertEqual(picker.frame, pickerFrame)
        captureLandscapePage("Duo results scrolled", cutout: "right")
        picker.tap()
        app.buttons["Statistics"].tap()
        let overview = app.staticTexts["Valid / Total"]
        XCTAssertTrue(overview.waitForExistence(timeout: 10))
        captureLandscapePage("Duo statistics", cutout: "right")
        let initialOverviewY = overview.frame.midY
        app.swipeUp()
        XCTAssertTrue(!overview.exists || overview.frame.midY < initialOverviewY)
        captureLandscapePage("Duo statistics scrolled", cutout: "right")

        settings.tap()
        let settingsTitle = app.staticTexts["settings.title"]
        let theme = app.buttons["settings.theme"]
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        let titleFrame = settingsTitle.frame
        let themeY = theme.frame.midY
        app.swipeUp()
        XCTAssertTrue(!theme.exists || theme.frame.midY < themeY)
        XCTAssertEqual(settingsTitle.frame, titleFrame)

        let dnf = app.switches["settings.results.includeDNFInWorst"]
        for _ in 0..<3 where !dnf.isHittable { app.swipeUp() }
        XCTAssertTrue(dnf.isHittable)
        XCTAssertLessThan(dnf.frame.maxX, settings.frame.minX)
        captureLandscapePage("Duo settings", cutout: "right")
        XCTAssertEqual(settingsTitle.frame, titleFrame)
        captureLandscapePage("Duo settings scrolled", cutout: "right")
    }

    @MainActor
    func testLandscapePageEdgesAlignInBothDirections() {
        continueAfterFailure = false
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333"]

        for (orientation, cutout) in [(UIDeviceOrientation.landscapeLeft, "left"), (.landscapeRight, "right")] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            let event = app.buttons["Event"]
            let hints = app.buttons["timer.formula-hints"]
            let home = app.buttons["side-nav.home"]
            let results = app.buttons["side-nav.results"]
            let settings = app.buttons["side-nav.settings"]
            XCTAssertTrue(home.waitForExistence(timeout: 10))
            home.tap()
            XCTAssertTrue(event.waitForExistence(timeout: 10))
            XCTAssertTrue(hints.waitForExistence(timeout: 20))
            let leading = event.frame.minX
            let trailing = hints.frame.maxX
            XCTAssertGreaterThanOrEqual(leading - app.frame.minX, 42)
            XCTAssertEqual(settings.frame.minX - trailing, 20, accuracy: 2) // Includes the capsule's 4pt inset.
            captureLandscapePage("Home", cutout: cutout)

            results.tap()
            let group = app.buttons["Group"]
            let picker = app.buttons["results.view"]
            let row = app.buttons["solve-row-12"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            let groupFrame = group.frame
            let pickerFrame = picker.frame
            XCTAssertEqual(groupFrame.minX, leading, accuracy: 2)
            XCTAssertEqual(pickerFrame.maxX, trailing, accuracy: 2)
            captureLandscapePage("Results", cutout: cutout)
            XCTAssertLessThan(row.frame.maxX, settings.frame.minX)

            app.buttons["results.average-type.ao5"].tap()
            let average = app.buttons["average-row-0"]
            XCTAssertTrue(average.waitForExistence(timeout: 10))
            XCTAssertLessThan(average.frame.maxX, settings.frame.minX)
            captureLandscapePage("Average results", cutout: cutout)
            app.buttons["results.average-type.single"].tap()
            XCTAssertTrue(row.waitForExistence(timeout: 5))

            picker.tap()
            app.buttons["Statistics"].tap()
            let overview = app.staticTexts["Valid / Total"]
            XCTAssertTrue(overview.waitForExistence(timeout: 10))
            XCTAssertEqual(event.frame.minX, leading, accuracy: 2)
            XCTAssertEqual(group.frame.minX, groupFrame.minX, accuracy: 2)
            XCTAssertEqual(picker.frame.maxX, pickerFrame.maxX, accuracy: 2)
            XCTAssertLessThan(overview.frame.maxX, settings.frame.minX)
            captureLandscapePage("Statistics", cutout: cutout)

            settings.tap()
            XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.switches["settings.timer.keepScreenOn"].exists)
            captureLandscapePage("Settings", cutout: cutout)
            app.terminate()
        }
    }

    @MainActor
    private func captureLandscapePage(_ page: String, cutout: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Aligned \(page) - Cutout \(cutout)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testLandscapeEventPickerCanSelectFirstEventAfterScrolling() {
        continueAfterFailure = false
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "sq1"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["side-nav.home"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))

        let picker = app.buttons["Event"]
        picker.tap()
        let selected = app.buttons["event.choice.sq1"]
        XCTAssertTrue(selected.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(selected.isSelected)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Landscape Event Picker"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.exists)
        XCTAssertLessThanOrEqual(list.frame.maxY, app.frame.maxY, "The scroll viewport must fit on screen")
        let viewport = list.frame.intersection(app.frame)
        XCTAssertTrue(viewport.contains(selected.frame), "The selected row must be fully visible when the picker opens")
        // XCTest can report an empty hittable frame for the collection in landscape.
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let top = origin.withOffset(CGVector(
            dx: viewport.midX - app.frame.minX,
            dy: viewport.minY + viewport.height * 0.25 - app.frame.minY
        ))
        let bottom = origin.withOffset(CGVector(
            dx: viewport.midX - app.frame.minX,
            dy: viewport.minY + viewport.height * 0.75 - app.frame.minY
        ))
        let firstEvent = app.buttons["event.choice.333"]
        for _ in 0..<8 where !firstEvent.isHittable {
            top.press(forDuration: 0.05, thenDragTo: bottom)
        }
        XCTAssertTrue(firstEvent.isHittable)
        firstEvent.tap()
        XCTAssertEqual(picker.value as? String, "3x3x3")
    }

    @MainActor
    func testLandscapeNavigationAndCenteredTimer() async throws {
        continueAfterFailure = false

        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333", "-timer.startDelayTenths", "2", "-timer.wcaInspection", "NO", "-timer.entryMethod", "timer"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft

        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        let timer = app.descendants(matching: .any)["timer.readout"]
        let diagram = app.descendants(matching: .any)["timer.scramble-diagram"]
        let count = app.descendants(matching: .any)["timer-summary.count"]
        let mo3 = app.descendants(matching: .any)["timer-summary.mo3"]
        let ao12 = app.descendants(matching: .any)["timer-summary.ao12"]
        let home = app.buttons["side-nav.home"]
        let results = app.buttons["side-nav.results"]
        let settings = app.buttons["side-nav.settings"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertTrue(diagram.exists)
        XCTAssertFalse(count.exists)
        XCTAssertFalse(mo3.exists)
        XCTAssertFalse(ao12.exists)
        XCTAssertTrue(results.exists)
        XCTAssertTrue(settings.exists)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)

        let idleTimer = timer.frame
        XCTAssertLessThan(scramble.frame.maxX, idleTimer.midX)
        XCTAssertLessThan(diagram.frame.maxX, idleTimer.midX)
        XCTAssertGreaterThan(home.frame.minX, idleTimer.maxX)
        XCTAssertEqual(home.frame.midX, results.frame.midX, accuracy: 2)
        XCTAssertEqual(home.frame.midX, settings.frame.midX, accuracy: 2)
        XCTAssertLessThan(home.frame.midY, results.frame.midY)
        XCTAssertLessThan(results.frame.midY, settings.frame.midY)
        // The 44pt button sits 4pt inside the 52pt capsule.
        let edgeGap = app.frame.maxX - settings.frame.maxX - 4
        XCTAssertEqual(edgeGap, 21, accuracy: 2)
        let hintsFrame = app.buttons["timer.formula-hints"].frame
        XCTAssertLessThan(hintsFrame.maxX, settings.frame.minX - 4)
        let columnTop = hintsFrame.maxY + 8
        let columnBottom = settings.frame.maxY + 4
        // On iOS 26.2, XCTest reports the selectable text's AX frame beyond
        // its visible glyphs. Check the rendered formula and diagram instead.
        let appFrame = app.frame
        // Exclude the physical display cutout at the left edge.
        let leading = max(scramble.frame.minX, appFrame.minX + appFrame.width * 0.08)
        let column = CGRect(x: leading, y: columnTop,
                            width: scramble.frame.maxX - leading, height: columnBottom - columnTop)
        // WebKit can finish painting the diagram after its AX element appears.
        let deadline = ContinuousClock.now + .seconds(20)
        var screen: XCUIScreenshot
        var renderedFrames: (formula: CGRect, diagram: CGRect)?
        repeat {
            screen = XCUIScreen.main.screenshot()
            renderedFrames = screen.image.cgImage.flatMap {
                renderedScrambleFrames($0, appFrame: appFrame, column: column)
            }
            if renderedFrames == nil && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(250))
            }
        } while renderedFrames == nil && ContinuousClock.now < deadline
        let attachment = XCTAttachment(screenshot: screen)
        attachment.name = "Landscape Timer Before Geometry Checks"
        attachment.lifetime = .keepAlways
        add(attachment)
        let rendered = try XCTUnwrap(renderedFrames, "The scramble formula and diagram must both be visible")
        XCTAssertGreaterThanOrEqual(rendered.diagram.minY - rendered.formula.maxY, 15)
        let scrambleGroup = rendered.formula.union(rendered.diagram)
        XCTAssertEqual(scrambleGroup.midY, (columnTop + columnBottom) / 2, accuracy: 3)

        let left = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: rendered.diagram.midX - appFrame.minX, dy: rendered.diagram.midY - appFrame.minY))
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: idleTimer.midX - appFrame.minX, dy: idleTimer.midY - appFrame.minY))
        start.press(forDuration: 0.5)
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        XCTAssertEqual(timer.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(timer.frame.midY, app.frame.midY, accuracy: 2)
        XCTAssertFalse(scramble.exists)
        XCTAssertFalse(count.exists)
        XCTAssertFalse(home.exists)

        left.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertEqual(timer.frame.midX, idleTimer.midX, accuracy: 2)
        XCTAssertEqual(timer.frame.midY, idleTimer.midY, accuracy: 2)
        XCTAssertTrue(app.buttons["timer.penalty.dnf"].waitForExistence(timeout: 5))
        XCTAssertEqual(count.value as? String, "1 / 1")
        XCTAssertGreaterThan(count.frame.minY, idleTimer.maxY)
        XCTAssertFalse(mo3.exists)
        XCTAssertFalse(ao12.exists)
        XCTAssertTrue(results.waitForExistence(timeout: 5))

        let formerRail = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: results.frame.midX - app.frame.minX, dy: results.frame.midY - app.frame.minY))
        start.press(forDuration: 0.5)
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        formerRail.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertEqual(count.value as? String, "2 / 2")

        results.tap()
        let solve = app.buttons["solve-row-2"]
        XCTAssertTrue(solve.waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        solve.tap()
        let time = app.descendants(matching: .any)["solve-detail.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.tabBars.buttons["Results"].waitForExistence(timeout: 5))
        XCTAssertTrue(time.exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertTrue(time.exists)

        settings.tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        XCUIDevice.shared.orientation = .landscapeRight
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.frame.maxX - settings.frame.maxX - 4, edgeGap)
        home.tap()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
    }

    @MainActor
    func testLandscapeLongestTimerAndSummary() {
        verifyLandscapeLongestTimerAndSummary(orientation: .landscapeRight, railOnLeft: false)
    }

    @MainActor
    func testDuoCoverLongestTimerWithLeftTabs() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")
        verifyLandscapeLongestTimerAndSummary(orientation: .landscapeLeft, railOnLeft: true)
    }

    @MainActor
    private func verifyLandscapeLongestTimerAndSummary(orientation: UIDeviceOrientation, railOnLeft: Bool) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = orientation
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments += ["-scramble.mode", "standard", "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO"]
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333", "-timer.startDelayTenths", "2"]
        if railOnLeft {
            app.launchEnvironment["CUBEGIN_UI_TEST_DUO_TAB_SIDE"] = "left"
        }
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))
        let timer = app.buttons["timer.readout"]
        let center = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.5)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        XCTAssertTrue((timer.value as? String)?.hasPrefix("9:59:") == true)
        XCTAssertEqual(timer.frame.midX, app.frame.midX, accuracy: 2)
        let running = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        running.name = "long-timer-running"
        running.lifetime = .keepAlways
        add(running)

        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 6))
        let plusTwo = app.buttons["timer.penalty.plusTwo"]
        XCTAssertTrue(plusTwo.waitForExistence(timeout: 5))
        plusTwo.tap()
        let penalized = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "9:59:59.999+"), object: timer)
        XCTAssertEqual(XCTWaiter.wait(for: [penalized], timeout: 5), .completed)
        XCTAssertTrue(app.buttons["timer.penalty.dnf"].isHittable)
        XCTAssertTrue(app.buttons["Delete this solve"].isHittable)
        let summary = app.descendants(matching: .any)
        for id in ["mean", "mo3", "ao5", "ao12"] {
            XCTAssertEqual(summary["timer-summary.\(id)"].value as? String, "9:59:59.999", id)
        }
        XCTAssertEqual(summary["timer-summary.best"].value as? String, "9:59:59.999+")
        XCTAssertEqual(summary["timer-summary.count"].value as? String, "13 / 13")
        let stopped = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        stopped.name = "long-timer-stopped"
        stopped.lifetime = .keepAlways
        add(stopped)
        let rail = app.buttons["side-nav.settings"]
        if railOnLeft {
            XCTAssertLessThan(rail.frame.maxX, timer.frame.minX)
        } else {
            XCTAssertLessThan(timer.frame.maxX, rail.frame.minX)
        }
        XCTAssertLessThan(plusTwo.frame.maxY, summary["timer-summary.count"].frame.minY)
    }

    @MainActor
    func testTimerGesturesOverScrambleAndResultControls() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.startDelayTenths", "3",
                               "-timer.wcaInspection", "NO", "-timer.swipe.left", "manualEntry",
                               "-timer.swipe.right", "newScramble"]
        app.launch()

        let elements = app.descendants(matching: .any)
        let scramble = elements["timer.scramble"]
        let hints = app.buttons["timer.formula-hints"]
        let readout = elements["timer.readout"]
        let manual = app.textFields["manual-result.time"]
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
        let original = scramble.label
        let center = scramble.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = center.withOffset(CGVector(dx: -65, dy: 0))
        let right = center.withOffset(CGVector(dx: 65, dy: 0))
        left.press(forDuration: 0.01, thenDragTo: right, withVelocity: .fast, thenHoldForDuration: 0)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", original), object: scramble)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed)
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        right.press(forDuration: 0.01, thenDragTo: left, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(manual.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(manual.waitForNonExistence(timeout: 5))
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 5))

        let diagram = elements["timer.scramble-diagram"]
        XCTAssertTrue(diagram.exists)
        diagram.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.55)
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        readout.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))

        let dnf = app.buttons["timer.penalty.dnf"]
        XCTAssertTrue(dnf.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(dnf.frame.height, 44)
        dnf.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(dnf.isSelected)
        XCTAssertEqual(readout.label, "Start timer")
        dnf.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.55)
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        readout.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertFalse(dnf.isSelected)

        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        let summary = elements["timer-summary.count"]
        XCTAssertTrue(summary.exists)
        summary.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.55)
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
    }

    @MainActor
    func testConfirmationNoticeClearsOnlyAfterOpeningDetail() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_PREVIOUS_VERSION"] = "1.0.0"
        app.launchEnvironment["CUBEGIN_UI_TEST_VERSION"] = "1.3.0"
        app.launchArguments = ["-app.language", "zh-Hans", "-timer.entryMethod", "timer"]
        let settings = app.buttons.matching(identifier: "设置").firstMatch
        let link = app.buttons["settings.timer.confirmation"]
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        XCTAssertEqual(link.value as? String, "新功能")
        captureScreen("Confirmation notice")
        link.tap()
        XCTAssertTrue(app.buttons["confirmation.auto"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertNotEqual(link.value as? String, "新功能")
        captureScreen("Confirmation read")
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        XCTAssertNotEqual(link.value as? String, "新功能")
    }

    @MainActor
    func testSolveConfirmationSetting() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-timer.entryMethod", "timer"]
        app.launch()
        let settings = app.buttons.matching(identifier: "设置").firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let link = app.buttons["settings.timer.confirmation"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        let auto = app.buttons["confirmation.auto"]
        let ask = app.buttons["confirmation.ask"]
        XCTAssertTrue(auto.waitForExistence(timeout: 5))
        XCTAssertTrue(ask.exists)
        let clean = app.buttons["confirmation.clean"]
        XCTAssertTrue(clean.exists)
        XCTAssertLessThan(auto.frame.maxY, ask.frame.minY)
        XCTAssertLessThan(ask.frame.maxY, clean.frame.minY)
        for row in [ask, clean] {
            XCTAssertEqual(row.frame.minX, auto.frame.minX, accuracy: 1)
            XCTAssertEqual(row.frame.width, auto.frame.width, accuracy: 1)
        }
        let original = clean.isSelected ? clean : (auto.isSelected ? auto : ask)
        clean.tap()
        XCTAssertTrue(clean.isSelected)
        captureScreen("Minimal selected")
        XCTAssertFalse(auto.isSelected || ask.isSelected)
        auto.tap()
        XCTAssertTrue(auto.isSelected)
        XCTAssertFalse(ask.isSelected)
        captureScreen("Auto save selected")
        XCTAssertTrue(ask.isHittable)
        ask.tap()
        XCTAssertTrue(ask.isSelected)
        XCTAssertFalse(auto.isSelected)
        ask.tap()
        XCTAssertTrue(ask.isSelected)
        captureScreen("Ask after solve selected")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(link.label.contains("弹窗确认") || link.value as? String == "弹窗确认", link.debugDescription)
        link.tap()
        XCTAssertTrue(ask.isSelected)
        original.tap()
        XCTAssertTrue(original.isSelected)
    }

    @MainActor
    func testMinimalTimerResultPanel() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.startDelayTenths", "0", "-timer.wcaInspection", "NO",
                               "-timer.confirmSolve", "2", "-timer.swipe.up", "resultPanel", "-timer.swipe.down", "deleteLastSolve"]
        app.launch()
        let readout = app.descendants(matching: .any)["timer.readout"]
        let hints = app.buttons["timer.formula-hints"]
        func finish() {
            XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 0.55)
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
            touch.tap()
            XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
            XCTAssertFalse(app.buttons["Delete this solve"].exists)
            XCTAssertFalse(app.buttons["Confirm"].exists)
        }
        func swipe(_ offset: CGFloat) {
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 0.01, thenDragTo: touch.withOffset(CGVector(dx: 0, dy: offset)),
                        withVelocity: .fast, thenHoldForDuration: 0)
        }
        func expectReadout(_ value: String) {
            let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: readout)
            XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed)
        }
        func confirmDeletion() {
            let alert = app.alerts["Delete this solve?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5))
            alert.buttons["Delete"].tap()
        }
        finish()
        captureScreen("Minimal timer")
        swipe(-110)
        XCTAssertTrue(app.buttons["+2"].waitForExistence(timeout: 5))
        captureScreen("Saved result panel")
        app.buttons["+2"].tap()
        XCTAssertTrue(app.buttons["+2"].waitForNonExistence(timeout: 5))
        let first = try XCTUnwrap(readout.value as? String)
        XCTAssertTrue(first.hasSuffix("+"))
        finish()
        swipe(110)
        confirmDeletion()
        expectReadout(first)
        swipe(-110)
        XCTAssertTrue(app.buttons["DNF"].waitForExistence(timeout: 5))
        app.buttons["DNF"].tap()
        expectReadout("DNF")
        swipe(-110)
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        confirmDeletion()
        expectReadout("0.000")
    }

    @MainActor
    func testConfirmSolveBeforeSaving() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "zh-Hans", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.startDelayTenths", "0", "-timer.wcaInspection", "NO",
                               "-timer.confirmSolve", "1"]
        app.launch()
        let hints = app.buttons["timer.formula-hints"]
        let readout = app.descendants(matching: .any)["timer.readout"]
        func finishSolve() {
            XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 0.55)
            touch.tap()
            XCTAssertTrue(app.buttons["确定"].waitForExistence(timeout: 5))
        }
        finishSolve()
        captureScreen("Solve confirmation")
        app.buttons["+2"].tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertFalse(app.buttons["删除这条成绩"].exists)
        XCTAssertFalse(app.buttons["timer.celebration-replay"].exists)
        let summary = app.descendants(matching: .any)["timer-summary.count"]
        XCTAssertEqual(summary.value as? String, "1 / 1")
        finishSolve()
        app.buttons["删除"].tap()
        XCTAssertTrue(app.buttons["确定"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts["确定删除这条成绩吗？"].exists)
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertEqual(summary.value as? String, "1 / 1")
        finishSolve()
        app.buttons["DNF"].tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertEqual(summary.value as? String, "1 / 2")
        finishSolve()
        app.buttons["确定"].tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertEqual(summary.value as? String, "2 / 3")
    }

    @MainActor
    func testDeleteButtonConfirmsOnTapAndStartsTimerOnHold() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                               "-timer.entryMethod", "timer", "-timer.startDelayTenths", "0", "-timer.wcaInspection", "NO",
                               "-timer.confirmSolve", "0"]
        app.launch()

        let hints = app.buttons["timer.formula-hints"]
        let readout = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
        let touch = timerTouchTarget(readout)
        touch.press(forDuration: 0.55)
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))

        let delete = app.buttons["Delete this solve"]
        let confirmation = app.alerts["Delete this solve?"]
        XCTAssertTrue(delete.wait(for: \.isHittable, toEqual: true, timeout: 5))
        delete.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(delete.wait(for: \.isHittable, toEqual: true, timeout: 5))

        delete.press(forDuration: 0.55)
        XCTAssertFalse(confirmation.exists)
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        touch.tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        let summary = app.descendants(matching: .any)["timer-summary.count"]
        XCTAssertEqual(summary.value as? String, "2 / 2")

        XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 15))
        let location = readout.frame
        let screen = app.frame
        let timerCenter = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: location.midX - screen.minX, dy: location.midY - screen.minY
        ))
        delete.tap()
        let confirmDelete = confirmation.buttons["Delete"]
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5))
        confirmDelete.tap()
        if ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" {
            // The system alert on the inner display overlaps the timer until its dismissal completes.
            XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
            touch.tap()
        } else {
            timerCenter.tap()
        }
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5),
                      "The first touch after confirming deletion must start timing")
        touch.tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertEqual(summary.value as? String, "2 / 2")
    }

    @MainActor
    func testThemedGroupActions() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let session = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
        app.launchEnvironment["CUBEGIN_UI_TEST_LONG_SOLVE"] = "1"
        app.launchArguments = ["-app.language", "en", "-app.palette." + session, "mint",
                               "-scramble.mode", "standard", "-scramble.standard", "333"]
        app.launch()
        let results = app.buttons.matching(identifier: "Results").firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let group = app.buttons.matching(NSPredicate(format: "label == %@", "Group")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 8))
        group.tap()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", "Default")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        captureScreen("Group handle")
        row.swipeLeft()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        captureScreen("Group edit")
    }

    @MainActor
    func testPresetColorsKeepPressFeedback() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        for palette in ["pink", "mint"] {
            let app = XCUIApplication()
            let session = UUID().uuidString
            app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = session
            app.launchArguments = ["-app.language", "en", "-app.palette." + session, palette,
                                   "-timer.startDelayTenths", "15",
                                   "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO",
                                   "-scramble.mode", "standard", "-scramble.standard", "333"]
            app.launch()
            let readout = app.descendants(matching: .any)["timer.readout"].firstMatch
            XCTAssertTrue(app.buttons["timer.formula-hints"].wait(for: \.isHittable, toEqual: true, timeout: 20))
            captureScreen("Preset idle " + palette)
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 2.8)
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
            touch.tap()
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
            app.terminate()
        }
    }

    @MainActor
    func testReadyTimerStartsAfterFingerMovement() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO",
                                "-timer.startDelayTenths", "3", "-timer.swipe.left", "manualEntry",
                                "-timer.swipe.right", "none"]
        app.launch()

        let readout = app.descendants(matching: .any)["timer.readout"]
        let hints = app.buttons["timer.formula-hints"]
        let offsets = [CGVector(dx: 14, dy: 0), CGVector(dx: 0, dy: 14), CGVector(dx: -70, dy: 0)]
        for offset in offsets {
            XCTAssertTrue(hints.wait(for: \.isHittable, toEqual: true, timeout: 20))
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 0.8, thenDragTo: touch.withOffset(offset),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5), "Offset: \(offset)")
            XCTAssertFalse(app.textFields["manual-result.time"].exists)
            touch.tap()
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        }
    }

    @MainActor
    func testShortHorizontalMovementStartsTimer() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.entryMethod", "timer",
                                "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0",
                                "-timer.swipe.left", "manualEntry", "-timer.swipe.right", "newScramble"]
        app.launch()

        let readout = app.descendants(matching: .any)["timer.readout"]
        let scramble = app.descendants(matching: .any)["timer.scramble"]
        for horizontal in [-22.0, 22.0] {
            XCTAssertTrue(scramble.waitForExistence(timeout: 20))
            let touch = timerTouchTarget(readout)
            touch.press(forDuration: 0.01, thenDragTo: touch.withOffset(CGVector(dx: horizontal, dy: 0)),
                        withVelocity: .fast, thenHoldForDuration: 0)
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Stop timer", timeout: 5), "Offset: \(horizontal)")
            touch.tap()
            XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        }
    }

    @MainActor
    func testTimerSwipeShortcutsPersistAndUseTheExistingSolveFlows() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
                      "The Duo has a separate touch surface.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-timer.entryMethod", "timer",
                                "-timer.wcaInspection", "NO", "-timer.startDelayTenths", "0"]
        app.launch()

        let scramble = app.descendants(matching: .any)["timer.scramble"]
        let readout = app.descendants(matching: .any)["timer.readout"]
        let diagram = app.descendants(matching: .any)["timer.scramble-diagram"]
        let gestures = app.buttons["settings.timer.gestures"]
        let form = app.scrollViews.firstMatch
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.5))

        func openGestures() {
            app.tabBars.buttons["Settings"].tap()
            if !gestures.isHittable { form.swipeUp() }
            XCTAssertTrue(gestures.isHittable)
            gestures.tap()
        }

        func select(_ option: String, for direction: String) {
            let picker = app.descendants(matching: .any).matching(identifier: "settings.timer.swipe.\(direction)").firstMatch
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            app.buttons[option].tap()
        }

        func swipe(to end: XCUICoordinate) {
            center.press(forDuration: 0.01, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        }

        func expectResult(_ result: String) {
            let value = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", result), object: readout)
            XCTAssertEqual(XCTWaiter.wait(for: [value], timeout: 5), .completed)
        }

        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        openGestures()
        let timerSettings = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        timerSettings.name = "Timer gesture settings"
        timerSettings.lifetime = .keepAlways
        add(timerSettings)
        select("Enter result manually", for: "left")
        select("Generate new scramble", for: "right")
        select("Open result panel", for: "up")
        select("Delete last result", for: "down")
        captureScreen("Timer gesture shortcuts")

        app.terminate()
        app.launch()
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        let originalScramble = scramble.label
        let field = app.textFields["manual-result.time"]
        swipe(to: right)
        let newScramble = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == YES AND label != %@", originalScramble), object: scramble
        )
        XCTAssertEqual(XCTWaiter.wait(for: [newScramble], timeout: 20), .completed)
        XCTAssertTrue(diagram.exists)
        swipe(to: left)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("0012345")
        let enteredDigits = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "00012345"), object: field
        )
        XCTAssertEqual(XCTWaiter.wait(for: [enteredDigits], timeout: 5), .completed)
        app.buttons["Save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        expectResult("12.345")
        XCTAssertEqual(readout.label, "Start timer")
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        XCTAssertTrue(diagram.exists)

        openGestures()
        select("Delete last result", for: "right")
        app.tabBars.buttons["Home"].tap()
        swipe(to: right)
        let confirmation = app.alerts["Delete this solve?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse(confirmation.staticTexts["12.345"].exists)
        confirmation.buttons["Delete"].tap()
        expectResult("0.000")

        openGestures()
        select("None", for: "right")
        select("None", for: "up")
        select("None", for: "down")
        app.tabBars.buttons["Home"].tap()
        let unchangedScramble = scramble.label
        swipe(to: right)
        XCTAssertEqual(scramble.label, unchangedScramble)
        XCTAssertEqual(readout.label, "Start timer")
        XCTAssertFalse(confirmation.exists)
    }

    @MainActor
    func testManualEntryCanCancelAndSaveAPenalizedResult() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
                      "The Duo has a separate touch surface.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-timer.wcaInspection", "YES"]
        app.launch()
        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        app.tabBars.buttons["Settings"].tap()
        let method = app.descendants(matching: .any).matching(identifier: "settings.timer.entryMethod").firstMatch
        let display = app.descendants(matching: .any).matching(identifier: "settings.timer.display").firstMatch
        XCTAssertTrue(method.waitForExistence(timeout: 5))
        let originallyUsedTimer = display.exists
        if originallyUsedTimer {
            method.tap()
            app.buttons["Manual"].tap()
        }
        XCTAssertFalse(display.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        let originalScramble = scramble.label
        let readout = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Enter result", timeout: 5))
        XCTAssertEqual(readout.value as? String, "0.000")
        let summary = app.descendants(matching: .any)
        XCTAssertFalse(summary["timer-summary.count"].exists)
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let idleScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        idleScreenshot.name = "Timer before manual entry"
        idleScreenshot.lifetime = .keepAlways
        add(idleScreenshot)
        center.tap()
        let field = app.textFields["manual-result.time"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertEqual(scramble.label, originalScramble)
        center.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let save = app.buttons["Save"]
        XCTAssertFalse(save.isEnabled)
        let lastDigit = app.buttons["manual-result.digit.6"]
        lastDigit.tap()
        field.typeText("1")
        XCTAssertEqual(lastDigit.value as? String, "1")
        XCTAssertTrue(save.isEnabled)
        lastDigit.tap()
        field.typeText("0")
        XCTAssertFalse(save.isEnabled)
        app.buttons["manual-result.digit.0"].tap()
        field.typeText("001234")
        let digitValues = (0..<7).map { app.buttons["manual-result.digit.\($0)"].value as? String ?? "" }
        XCTAssertEqual(digitValues.joined(), "0012340")
        let plusTwo = app.buttons["+2"]
        plusTwo.tap()
        XCTAssertTrue(plusTwo.isSelected)
        XCTAssertFalse(app.staticTexts["manual-result.preview"].exists)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Manual result entry"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        field.typeText("5")
        XCTAssertEqual(lastDigit.value as? String, "5")
        let editedDigit = app.buttons["manual-result.digit.5"]
        editedDigit.tap()
        XCTAssertTrue(editedDigit.isSelected)
        field.typeText("9")
        XCTAssertEqual(editedDigit.value as? String, "9")
        XCTAssertEqual(lastDigit.value as? String, "5")
        app.buttons["Save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "14.395+"), object: readout
        )], timeout: 5), .completed)
        let newScramble = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == YES AND label != %@", originalScramble), object: scramble
        )
        XCTAssertEqual(XCTWaiter.wait(for: [newScramble], timeout: 20), .completed)
        XCTAssertEqual(summary["timer-summary.count"].value as? String, "1 / 1")
        XCTAssertFalse(summary["timer-summary.ao12"].exists)

        center.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        app.buttons["DNF"].tap()
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        let timerDNF = app.buttons["timer.penalty.dnf"]
        XCTAssertTrue(timerDNF.waitForExistence(timeout: 5))
        XCTAssertTrue(timerDNF.isSelected)
        XCTAssertFalse(timerDNF.isEnabled)
        XCTAssertFalse(app.buttons["timer.penalty.plusTwo"].isEnabled)

        app.tabBars.buttons["Results"].tap()
        app.buttons["solve-row-2"].tap()
        let noPenalty = app.buttons["solve-detail.no-penalty"]
        let detailPlusTwo = app.buttons["solve-detail.+2"]
        let detailDNF = app.buttons["solve-detail.DNF"]
        XCTAssertTrue(detailDNF.waitForExistence(timeout: 5))
        XCTAssertTrue(detailDNF.isSelected)
        XCTAssertFalse(noPenalty.isEnabled)
        XCTAssertFalse(detailPlusTwo.isEnabled)
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["solve-row-1"].tap()
        XCTAssertTrue(detailPlusTwo.waitForExistence(timeout: 5))
        XCTAssertTrue(detailPlusTwo.isSelected)
        noPenalty.tap()
        XCTAssertTrue(noPenalty.isSelected)
        XCTAssertFalse(detailPlusTwo.isSelected)
        noPenalty.tap()
        XCTAssertTrue(noPenalty.isSelected)
        detailDNF.tap()
        XCTAssertTrue(detailDNF.isSelected)
        XCTAssertFalse(noPenalty.isSelected)

        if originallyUsedTimer {
            app.tabBars.buttons["Settings"].tap()
            method.tap()
            app.buttons["Timer"].tap()
            XCTAssertTrue(display.waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testObservationOnlyKeepsInspectionAndFinalTime() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
                      "The Duo has a separate touch surface.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-timer.display", "observation", "-timer.wcaInspection", "YES"]
        app.launchArguments += ["-timer.entryMethod", "timer"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble"].waitForExistence(timeout: 20))
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer.inspection"].waitForExistence(timeout: 5))
        center.tap()
        let readout = app.descendants(matching: .any)["timer.readout"]
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Solving"), object: readout
        )], timeout: 5), .completed)
        center.tap()
        XCTAssertTrue(readout.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        let result = try XCTUnwrap(readout.value as? String)
        XCTAssertNotNil(result.range(of: #"^\d+\.\d{3}$"#, options: .regularExpression))
    }

    @MainActor
    func testQuickInspectionTapsUseTheSharedTimer() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
                      "Use the Duo-specific case for its separate touch surface.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-scramble.mode", "standard"]
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333",
                                "-timer.wcaInspection", "YES", "-timer.startDelayTenths", "20"]
        app.launchArguments += ["-timer.entryMethod", "timer"]
        app.launch()
        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))

        center.tap()
        let inspection = app.descendants(matching: .any).matching(identifier: "timer.inspection").firstMatch
        XCTAssertTrue(inspection.waitForExistence(timeout: 5))
        center.tap()
        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
    }

    @MainActor
    func testInspectionContinuesAfterSwipeCancellation() {
        continueAfterFailure = false

        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.mode", "standard", "-scramble.standard", "333",
                                "-timer.wcaInspection", "YES", "-timer.startDelayTenths", "2",
                                "-timer.entryMethod", "timer"]
        app.launch()

        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(app.buttons["timer.formula-hints"].waitForExistence(timeout: 20))
        XCTAssertTrue(timer.waitForExistence(timeout: 20))
        let center = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.tap()

        let inspection = app.descendants(matching: .any).matching(identifier: "timer.inspection").firstMatch
        XCTAssertTrue(inspection.waitForExistence(timeout: 5))
        let inspectionFrame = inspection.frame
        let readout = inspection.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let cancelZone = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        readout.press(forDuration: 0.5, thenDragTo: cancelZone, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(inspection.exists)

        readout.press(forDuration: 0.5)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        XCTAssertFalse(inspection.exists)
        XCTAssertEqual(timer.frame.midX, inspectionFrame.midX, accuracy: 1)
        XCTAssertEqual(timer.frame.midY, inspectionFrame.midY, accuracy: 1)
    }

    @MainActor
    func testTimedSolveUsesTheCurrentScrambleWhenTheDiagramTimesOut() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["CUBEGIN_UI_TEST_DIAGRAM_TIMEOUT"] = "1"
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333", "-timer.startDelayTenths", "0",
                                "-timer.entryMethod", "timer", "-timer.wcaInspection", "NO"]
        app.launch()
        XCUIDevice.shared.orientation = .portrait

        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 15))
        let originalScramble = scramble.label
        XCTAssertFalse(originalScramble.isEmpty)
        XCTAssertFalse(app.descendants(matching: .any)["timer.scramble-diagram"].exists)

        app.tabBars.buttons["Settings"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(scramble.waitForExistence(timeout: 5))
        XCTAssertEqual(scramble.label, originalScramble)

        let timer = app.descendants(matching: .any)["timer.readout"]
        let center = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.5)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 5))
        results.tap()
        let solve = app.descendants(matching: .any).matching(identifier: "solve-row-1").firstMatch
        XCTAssertTrue(solve.waitForExistence(timeout: 5))
        solve.tap()
        let savedScramble = app.staticTexts["solve-detail.scramble"]
        XCTAssertTrue(savedScramble.waitForExistence(timeout: 5))
        XCTAssertEqual(savedScramble.label, originalScramble)
    }

    @MainActor
    func testTimedSolveAndPenaltySurviveRelaunch() {
        continueAfterFailure = false

        let app = XCUIApplication()
        app.launchEnvironment["CUBEGIN_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments += ["-app.language", "en", "-scramble.standard", "333", "-timer.startDelayTenths", "2"]
        app.launchArguments += ["-timer.entryMethod", "timer"]
        app.launch()
        XCUIDevice.shared.orientation = .portrait

        let scramble = app.descendants(matching: .any)["timer.scramble"]
        XCTAssertTrue(scramble.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any)["timer.scramble-diagram"].waitForExistence(timeout: 5))
        let originalScramble = scramble.label
        XCTAssertFalse(originalScramble.isEmpty)

        let timer = app.descendants(matching: .any)["timer.readout"]
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        let center = timer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.5, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)),
                     withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Start timer", timeout: 5))
        XCTAssertEqual(scramble.label, originalScramble)

        center.press(forDuration: 0.5)
        XCTAssertTrue(timer.wait(for: \.label, toEqual: "Stop timer", timeout: 5))
        center.tap()

        let dnf = app.buttons["timer.penalty.dnf"]
        XCTAssertTrue(dnf.waitForExistence(timeout: 5))
        dnf.tap()
        let markedDNF = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "DNF"), object: timer)
        XCTAssertEqual(XCTWaiter.wait(for: [markedDNF], timeout: 5), .completed)

        app.terminate()
        app.launch()
        XCUIDevice.shared.orientation = .portrait

        let results = app.tabBars.buttons["Results"]
        XCTAssertTrue(results.waitForExistence(timeout: 20))
        results.tap()
        let solve = app.descendants(matching: .any).matching(identifier: "solve-row-1").firstMatch
        XCTAssertTrue(solve.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["solve-row-2"].exists)
        solve.tap()

        let time = app.descendants(matching: .any)["solve-detail.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.value as? String, "DNF")
        let savedScramble = app.staticTexts["solve-detail.scramble"]
        XCTAssertTrue(savedScramble.waitForExistence(timeout: 5))
        XCTAssertEqual(savedScramble.label, originalScramble)
    }
}

private func renderedScrambleFrames(
    _ image: CGImage,
    appFrame: CGRect,
    column: CGRect
) -> (formula: CGRect, diagram: CGRect)? {
    guard let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    ), let data = context.data else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let pixels = data.assumingMemoryBound(to: UInt8.self)

    // XCTest may supply the landscape-left screen as a portrait bitmap.
    let rotatesLeft = image.width < image.height
    let width = rotatesLeft ? image.height : image.width
    let height = rotatesLeft ? image.width : image.height
    let scaleX = CGFloat(width) / appFrame.width
    let scaleY = CGFloat(height) / appFrame.height
    let xStart = max(0, Int((column.minX - appFrame.minX) * scaleX))
    let xEnd = min(width, Int((column.maxX - appFrame.minX) * scaleX))
    let yStart = max(0, Int((column.minY - appFrame.minY) * scaleY))
    let yEnd = min(height, Int((column.maxY - appFrame.minY) * scaleY))
    guard xStart < xEnd, yStart < yEnd else { return nil }

    func channels(atX x: Int, y: Int) -> (darkest: Int, brightest: Int) {
        let imageX = rotatesLeft ? image.width - 1 - y : x
        let imageY = rotatesLeft ? x : y
        let index = (imageY * image.width + imageX) * 4
        let red = Int(pixels[index])
        let green = Int(pixels[index + 1])
        let blue = Int(pixels[index + 2])
        return (min(red, green, blue), max(red, green, blue))
    }

    func bounds(through end: Int, matching predicate: (Int, Int) -> Bool) -> CGRect? {
        var left = xEnd, top = end, right = xStart - 1, bottom = yStart - 1
        for y in yStart..<end {
            for x in xStart..<xEnd {
                let (darkest, brightest) = channels(atX: x, y: y)
                if predicate(darkest, brightest) {
                    left = min(left, x)
                    top = min(top, y)
                    right = max(right, x)
                    bottom = max(bottom, y)
                }
            }
        }
        guard left <= right, top <= bottom else { return nil }
        return CGRect(x: appFrame.minX + CGFloat(left) / scaleX,
                      y: appFrame.minY + CGFloat(top) / scaleY,
                      width: CGFloat(right - left + 1) / scaleX,
                      height: CGFloat(bottom - top + 1) / scaleY)
    }

    guard let diagram = bounds(through: yEnd, matching: { $1 >= 180 && $1 - $0 >= 100 }) else { return nil }
    // Leave the dark outline of the top cube stickers out of the text bounds.
    let formulaEnd = max(yStart, Int((diagram.minY - appFrame.minY - 2) * scaleY))
    let lightBackground = channels(atX: xStart, y: yStart).darkest >= 128
    guard let formula = bounds(through: formulaEnd, matching: {
        lightBackground ? $1 < 96 : $0 > 159
    }) else { return nil }
    return (formula, diagram)
}
