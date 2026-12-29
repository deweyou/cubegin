import AVFoundation
import Foundation
import SQLite3
import SwiftUI
import Testing
import UIKit
import WebKit
@testable import CubeginApp

struct StandardScrambleTests {
    @Test func practiceScramblesUseTheEventGenerator() async throws {
        for event in ["skewb", "pyram"] {
            let scramble = try await Engine.scramble(event: event)
            let moves = scramble.algorithm.split(separator: " ")
            #expect(moves.filter { $0.first?.isUppercase == true }.count == 11)
            #expect(scramble.svg.contains("<svg"))
        }
    }
}

@MainActor
struct PadTimerLayoutTests {
    @Test func timerSizeFollowsWindowWidthAndRespectsHeight() {
        func size(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
            TimerTypography.padSize(frame: CGSize(width: width, height: height), contentWidth: width - 48)
        }

        #expect(size(375, 700) == 76)
        #expect(size(523, 700) == 76)
        #expect(size(648, 700) == 96)
        #expect(size(1032, 1376) == 120)
        #expect(size(1376, 1032) == 140)
        #expect(size(1032, 700) == 126)
    }
}

@MainActor
struct DuoTimerLayoutTests {
    @Test func recognizesTheInnerDisplayFromItsHinge() {
        #expect(DuoDisplay(hasHinge: true, matchesDuoModel: false, nativeShortEdge: 2100) == .inner)
        #expect(DuoDisplay(hasHinge: true, matchesDuoModel: true, nativeShortEdge: 1398) == .inner)
        #expect(DuoDisplay(hasHinge: false, matchesDuoModel: true, nativeShortEdge: 1398) == .outer)
        #expect(DuoDisplay(hasHinge: false, matchesDuoModel: true, nativeShortEdge: 2007) == .inner)
        #expect(DuoDisplay(hasHinge: false, matchesDuoModel: false, nativeShortEdge: 2007) == .other)
    }

    @Test func usesTheActiveHorizontalFold() {
        let fold = CGRect(x: 0, y: 432, width: 669, height: 32)

        #expect(ContentView.horizontalFold(in: [fold], pageHeight: 900) == fold)
    }

    @Test func onlyUsesDivisionsThatSplitThePageHorizontally() {
        let verticalFold = CGRect(x: 324, y: 0, width: 24, height: 900)
        let offscreenFold = CGRect(x: 0, y: 884, width: 669, height: 32)
        let horizontalFold = CGRect(x: 0, y: 432, width: 669, height: 32)

        #expect(ContentView.horizontalFold(in: [], pageHeight: 900) == nil)
        #expect(ContentView.horizontalFold(in: [verticalFold, offscreenFold], pageHeight: 900) == nil)
        #expect(ContentView.horizontalFold(in: [verticalFold, horizontalFold], pageHeight: 900) == horizontalFold)
    }
}

@MainActor
struct UILayoutAnalyticsTests {
    @Test func formatsDuoDisplayAndHingeIndependentlyOfWindowCoverage() {
        let landscapeScreen = CGRect(x: 0, y: 0, width: 951, height: 669)
        let portraitScreen = CGRect(x: 0, y: 0, width: 669, height: 951)
        let pane = CGRect(x: 0, y: 0, width: 430, height: 669)

        #expect(UILayout.value(surface: .duo(.outer, .closed), viewport: landscapeScreen.size,
                               windowFrame: landscapeScreen, screenBounds: landscapeScreen)
            == "duo_outer_landscape_closed_full")
        #expect(UILayout.value(surface: .duo(.inner, .partiallyOpen), viewport: portraitScreen.size,
                               windowFrame: portraitScreen, screenBounds: portraitScreen)
            == "duo_inner_portrait_partially_open_full")
        #expect(UILayout.value(surface: .duo(.inner, .fullyOpen), viewport: pane.size,
                               windowFrame: pane, screenBounds: landscapeScreen)
            == "duo_inner_portrait_fully_open_partial")
        #expect(UILayout.value(surface: .duo(.other, .unknown), viewport: portraitScreen.size,
                               windowFrame: .null, screenBounds: portraitScreen)
            == "duo_unknown_portrait_unknown_unknown")
    }

    @Test func measuresWindowCoverageInScreenCoordinates() {
        let screen = CGRect(x: 0, y: 0, width: 1376, height: 1032)
        let almostFull = screen.insetBy(dx: 0.5, dy: 0.5)
        let offsetWindow = screen.offsetBy(dx: 16, dy: 0)
        let floatingWindow = CGRect(x: 320, y: 90, width: 620, height: 840)

        #expect(UILayout.value(surface: .iPad, viewport: almostFull.size, windowFrame: almostFull, screenBounds: screen)
            == "ipad_landscape_full")
        #expect(UILayout.value(surface: .iPad, viewport: offsetWindow.size, windowFrame: offsetWindow,
                               screenBounds: screen) == "ipad_landscape_partial")
        #expect(UILayout.value(surface: .iPad, viewport: floatingWindow.size, windowFrame: floatingWindow,
                               screenBounds: screen) == "ipad_portrait_partial")
        #expect(UILayout.value(surface: .iPad, viewport: .zero, windowFrame: .zero, screenBounds: screen) == nil)
    }

    @Test func addsOneFieldWhenAnInterfaceIsAvailable() {
        let screen = CGRect(x: 0, y: 0, width: 393, height: 852)
        let layout = UILayout.value(surface: .iPhone, viewport: screen.size, windowFrame: screen, screenBounds: screen)
        let fields = ["cube_event": "333"]
        let parameters = AppTelemetry.analyticsParameters(fields, uiLayout: layout)
        #expect(parameters["ui_layout"] as? String == "iphone_portrait")
        #expect(parameters["cube_event"] as? String == "333")
        #expect(AppTelemetry.analyticsParameters(fields)["ui_layout"] == nil)
    }
}

@MainActor
struct MatchTimerTests {
    @Test func sharedMatchImagesIgnoreSessionNicknames() throws {
        let round = try #require(MatchRecord.Round(scramble: "R U", timers: [.stopped(.seconds(8)), .stopped(.seconds(9))]))
        let record = MatchRecord(settings: MatchSettings(), rounds: [round])
        let live = MatchReport(record: record, nicknames: [1: "PrivateName"], finish: {}, replay: {})
        let history = MatchReport(record: record, finish: {})
        let namedPage = try #require(live.sharePages.first)
        let anonymousPage = try #require(history.sharePages.first)
        for thumbnail in [true, false] {
            let named = try #require(namedPage.render(thumbnail)?.pngData())
            let anonymous = try #require(anonymousPage.render(thumbnail)?.pngData())
            #expect(named == anonymous)
        }
    }

    @Test func matchHistoryRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = MatchHistoryStore(directory: directory)
        let empty = try await store.load()
        #expect(empty.records.isEmpty && !empty.failed)
        #expect(MatchRecord.Round(scramble: "R", timers: [.idle, .stopped(.seconds(10))]) == nil)
        let timers: [MatchTimer] = [.stopped(.milliseconds(10123), penalty: .plusTwo),
                                    .stopped(MatchTimer.limit, penalty: .dnf)]
        let round = try #require(MatchRecord.Round(scramble: "R U", timers: timers))
        let settings = MatchSettings(format: .wins, event: "222", nicknames: [1: "PrivateName"])
        let first = MatchRecord(settings: settings, rounds: [round], finishedAt: Date(timeIntervalSince1970: 123))
        let second = MatchRecord(settings: settings, rounds: [round, round], finishedAt: Date(timeIntervalSince1970: 456))
        try await store.save(second)
        try await store.save(first)
        try await store.save(first)
        let loaded = try await MatchHistoryStore(directory: directory).load()
        #expect(!loaded.failed)
        #expect(loaded.records.map(\.id) == [second.id, first.id])
        let match = try #require(loaded.records.last)
        #expect(match.finishedAt == first.finishedAt && match.event == "222" && match.format == .wins)
        #expect(match.rounds.first?.scramble == "R U")
        #expect(match.timers == [timers])
        let json = try String(contentsOf: directory.appending(path: first.id.uuidString + ".json"), encoding: .utf8)
        #expect(!json.contains("PrivateName"))
        try Data("broken".utf8).write(to: directory.appending(path: "bad.json"))
        let partial = try await store.load()
        #expect(partial.failed && partial.records.count == 2)
    }

    @Test func sharedReportKeepsAllRoundNumbers() {
        #expect(MatchSharePage.ranges(for: 5) == [0..<5])
        #expect(MatchSharePage.ranges(for: 50) == [0..<50])
        #expect(MatchSharePage.ranges(for: 101) == [0..<50, 50..<100, 100..<101])
    }

    @Test func onlyFirstStopCelebratesIncludingSimultaneousTouches() {
        let start = ContinuousClock.now
        let running: [MatchTimer] = [.running(since: start), .running(since: start + .seconds(1)), .idle]
        var stopped: [MatchTimer] = [.stopped(.seconds(5)), .stopped(.seconds(4)), .idle]
        #expect(MatchTimer.firstFinishers(from: running, to: stopped) == [1, 2])
        stopped[0] = .stopped(.milliseconds(5_001))
        #expect(MatchTimer.firstFinishers(from: running, to: stopped) == [2])
        var later = stopped
        later[1].togglePenalty(.plusTwo)
        later[2] = .stopped(.seconds(3))
        #expect(MatchTimer.firstFinishers(from: stopped, to: later).isEmpty)
        #expect(MatchTimer.firstFinishers(from: running, to: [.stopped(MatchTimer.limit), .idle, .idle]).isEmpty)
    }

    @Test func plusTwoIsReversibleAndUpdatesTies() {
        let now = ContinuousClock.now
        var timers: [MatchTimer] = [.stopped(.milliseconds(59_123)), .stopped(.milliseconds(60_123)), .idle]
        timers[2].togglePenalty(.plusTwo)
        #expect(timers[2] == .idle)
        timers[2] = .stopped(.milliseconds(59_123))
        #expect(MatchTimer.fastestPlayers(in: timers) == [1, 3])
        timers[0].togglePenalty(.plusTwo)
        #expect(timers[0].resultMilliseconds(at: now) == 61_123)
        #expect(MatchTimer.fastestPlayers(in: timers) == [3])
        timers[2].togglePenalty(.plusTwo)
        #expect(MatchTimer.fastestPlayers(in: timers) == [2])
        timers[0].togglePenalty(.plusTwo)
        #expect(timers[0] == .stopped(.milliseconds(59_123)))
        #expect(MatchTimer.fastestPlayers(in: timers) == [1])
        var limit = MatchTimer.stopped(MatchTimer.limit)
        limit.togglePenalty(.plusTwo)
        #expect(TimerModel.displayParts(milliseconds: limit.resultMilliseconds(at: now)).joined() == "10:00:01.999")
    }

    @Test func pairedDiagramsKeepReadableSizeWithinStripBudget() {
        #expect(MatchScrambleLayout.diagramHeight(size: CGSize(width: 430, height: 932)) == nil)
        #expect(MatchScrambleLayout.diagramHeight(size: CGSize(width: 900, height: 639)) == nil)
        #expect(MatchScrambleLayout.diagramHeight(size: CGSize(width: 951, height: 669)) == 67)
        #expect(MatchScrambleLayout.diagramHeight(size: CGSize(width: 1024, height: 1366)) == 112)
    }

    @Test func facingScramblesOnCompactPhonesAndWideWindows() {
        let pad = CGSize(width: 1032, height: 1376)
        #expect(MatchScrambleLayout.stripLimit(size: pad, event: "minx", compactFacing: false, padMinx: true) == pad.height * 0.35)
        #expect(MatchScrambleLayout.facingFontSizes(width: pad.width, padMinx: true).last == 15)
        let phone = CGSize(width: 402, height: 874)
        #expect(MatchScrambleLayout.diagramHeight(size: phone, compactFacing: true) == 80)
        for event in ["777", "minx"] {
            #expect(MatchScrambleLayout.diagramHeight(size: phone, compactFacing: true, event: event) == 112)
            #expect(MatchScrambleLayout.diagramHeight(size: phone, event: event) == nil)
        }
        #expect(MatchScrambleLayout.facingFontSizes(width: phone.width, compactFacing: true) == [18, 16, 15])
        #expect(MatchScrambleLayout.facingFontSizes(width: phone.width).isEmpty)
        #expect(MatchScrambleLayout.facingFontSizes(width: 599).isEmpty)
        #expect(MatchScrambleLayout.facingFontSizes(width: 600).last == 18)
        #expect(MatchScrambleLayout.facingFontSizes(width: 669).first == 22)
    }

    @Test func fastestPlayersShareDisplayedTiesOnlyAfterEveryoneStops() {
        var timers: [MatchTimer] = [.stopped(.seconds(12)), .stopped(.seconds(10)), .running(since: .now)]
        #expect(MatchTimer.fastestPlayers(in: timers).isEmpty)
        timers[2] = .stopped(.seconds(11))
        #expect(MatchTimer.fastestPlayers(in: timers) == [2])
        timers[2] = .stopped(.seconds(10) + .microseconds(100))
        #expect(MatchTimer.fastestPlayers(in: timers) == [2, 3])
    }

    @Test func matchFormatsUseCompletedRoundsAndDifferentWinners() {
        #expect(MatchSettings().rounds == 5)
        #expect(MatchSettings().format == .average)
        let rounds: [[MatchTimer]] = [
            [.stopped(.seconds(8)), .stopped(.seconds(10))],
            [.stopped(.seconds(9)), .stopped(.seconds(10))],
            [.stopped(.seconds(20)), .stopped(.seconds(10))],
            [.idle, .stopped(.seconds(1))]
        ]
        let average = MatchStanding.standings(rounds: rounds, format: .average)
        #expect(average.first?.player == 2)
        #expect(average.first?.average == 10_000)
        let wins = MatchStanding.standings(rounds: rounds, format: .wins)
        #expect(wins.first?.player == 1)
        #expect(wins.first?.wins == 2)
    }

    @Test func matchAverageCountsPenaltiesAndBreaksTiesByBestSingle() {
        let invalid = MatchTimer.stopped(.seconds(1), penalty: .dnf)
        let rounds: [[MatchTimer]] = [
            [.stopped(.seconds(7)), .stopped(.seconds(8)), invalid],
            [.stopped(.seconds(8), penalty: .plusTwo), .stopped(.seconds(10)), invalid],
            [.stopped(.seconds(10)), .stopped(.seconds(10)), invalid],
            [.stopped(.seconds(10)), .stopped(.seconds(10)), invalid],
            [invalid, .stopped(.seconds(11)), invalid]
        ]
        let average = MatchStanding.standings(rounds: rounds, format: .average)
        #expect(average.map(\.average) == [10_000, 10_000, nil])
        #expect(average.map(\.rank) == [1, 2, nil])
        #expect(average.first?.player == 1)
        let wins = MatchStanding.standings(rounds: rounds, format: .wins)
        #expect(wins.map(\.wins) == [4, 4, 0])
        #expect(wins.map(\.rank) == [1, 1, nil])
    }

    @Test(arguments: [(4, 0), (5, 1), (20, 1), (21, 2), (50, 3), (100, 5), (1000, 50)])
    func matchAverageTrimsByActualRoundCount(count: Int, trim: Int) {
        let invalid = MatchTimer.stopped(.seconds(1), penalty: .dnf)
        var rounds = (0..<count).map { index in
            [index < trim ? invalid : MatchTimer.stopped(.seconds(10))]
        }
        #expect(MatchStanding.standings(rounds: rounds, format: .average).first?.average == 10_000)
        rounds[trim] = [invalid]
        #expect(MatchStanding.standings(rounds: rounds, format: .average).first?.average == nil)
    }

    @Test func matchRoundGateRejectsLateAndOverlappingTouches() {
        var gate = MatchStartGate()
        let now = ContinuousClock.now
        gate.reset(at: now)
        let early = gate.allowsPress(at: now + .milliseconds(499), otherTouches: false)
        #expect(!early)
        let held = gate.allowsPress(at: now + .seconds(2), otherTouches: true)
        #expect(!held)
        let fresh = gate.allowsPress(at: now + .seconds(3), otherTouches: false)
        #expect(fresh)
        let concurrent = gate.allowsPress(at: now + .seconds(3), otherTouches: true)
        #expect(concurrent)
    }

    @Test func matchDNFExcludesPlayersAndReplacesPlusTwo() {
        var timers: [MatchTimer] = [.stopped(.seconds(1)), .stopped(.seconds(2))]
        timers[0].togglePenalty(.plusTwo)
        timers[0].togglePenalty(.dnf)
        #expect(timers[0].resultMilliseconds(at: .now) == 1000)
        #expect(MatchTimer.fastestPlayers(in: timers) == [2])
        timers[1].togglePenalty(.dnf)
        #expect(MatchTimer.fastestPlayers(in: timers).isEmpty)
        timers[0].togglePenalty(.dnf)
        #expect(MatchTimer.fastestPlayers(in: timers) == [1])
    }

    @Test func threePlayerTouchesFollowOffsetScramble() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 900)
        let rows = MatchSettings(players: 3).rows
        func player(_ x: CGFloat, _ y: CGFloat) -> Int? {
            MatchContacts.playerIndex(at: CGPoint(x: x, y: y), bounds: bounds, rows: rows, strip: 320..<420)
        }
        #expect(player(300, 319) == 0)
        #expect(player(100, 320) == nil)
        #expect(player(300, 419) == nil)
        #expect(player(100, 420) == 1)
        #expect(player(300, 430) == 2)
    }

    @Test func matchEdgeTapUsesOriginalTimeAndRecognizesOnlyHorizontalSwipes() {
        let now = ContinuousClock.now
        let contact = MatchContacts.Contact(index: 0, origin: CGPoint(x: 12, y: 60), canExit: false, pressedAt: now)
        #expect(contact.isBackSwipe(to: CGPoint(x: 160, y: 70)))
        #expect(!contact.isBackSwipe(to: CGPoint(x: 12, y: 60)))
        #expect(!contact.isBackSwipe(to: CGPoint(x: 100, y: 190)))
        var timer = MatchTimer.running(since: now - .seconds(2))
        timer.press(at: contact.pressedAt, delay: .zero)
        #expect(timer.resultMilliseconds(at: now + .seconds(1)) == 2000)
    }

    @Test func fourContactsKeepTheirPlayerAndIgnoreDuplicateFingers() {
        let fingers = (0..<5).map { _ in NSObject() }
        let bounds = CGRect(x: 0, y: 0, width: 402, height: 874)
        let rows = MatchSettings(players: 4).rows
        var contacts = MatchContacts()
        for index in [2, 3, 1, 0, 4] {
            let point = CGPoint(x: index % 2 * 201 + 100, y: index % 4 / 2 * 437 + 200)
            let player = contacts.begin(ObjectIdentifier(fingers[index]), at: point, bounds: bounds,
                                        rows: rows, strip: 400..<474, canExit: false, now: .now)
            #expect(player == (index == 4 ? nil : index))
        }
        let duplicate = contacts.end(ObjectIdentifier(fingers[4]))
        #expect(duplicate == nil)
        for index in [3, 1, 0, 2] {
            let released = contacts.end(ObjectIdentifier(fingers[index]))
            #expect(released?.index == index)
        }
        #expect(contacts.isEmpty)
    }

    @Test func fourTimersStartAndStopTogetherOrIndependently() {
        let now = ContinuousClock.now
        for staggerStart in [false, true] {
            for staggerStop in [false, true] {
                var timers = Array(repeating: MatchTimer.idle, count: 4)
                for index in timers.indices {
                    let offset = Duration.milliseconds(staggerStart ? index * 100 : 0)
                    timers[index].press(at: now + offset, delay: .milliseconds(200))
                    timers[index].release(at: now + offset + .milliseconds(200))
                }
                for index in timers.indices.reversed() {
                    let offset = Duration.milliseconds(staggerStop ? (3 - index) * 150 : 0)
                    let stop = now + .seconds(5) + offset
                    timers[index].press(at: stop, delay: .seconds(1))
                    timers[index].release(at: stop + .seconds(1))
                    timers[index].press(at: stop + .seconds(2), delay: .zero)
                    let elapsed = 4800 + (staggerStop ? (3 - index) * 150 : 0) - (staggerStart ? index * 100 : 0)
                    #expect(timers[index] == .stopped(.milliseconds(elapsed)))
                    let remaining = timers.prefix(index).allSatisfy { $0.isRunning }
                    #expect(remaining)
                }
            }
        }
    }

    @Test func cancelledHoldAndLongMatch() {
        let now = ContinuousClock.now
        var timer = MatchTimer.idle
        timer.press(at: now, delay: .milliseconds(300))
        timer.release(at: now + .milliseconds(299))
        #expect(timer == .idle)
        timer.press(at: now, delay: .zero)
        timer.cancel()
        timer.release(at: now)
        #expect(timer == .idle)
        timer.press(at: now, delay: .zero)
        timer.release(at: now)
        for (offset, expected) in [(59_999, "59.999"), (60_000, "1:00.000"), (3_600_000, "1:00:00.000"),
                                   (35_999_999, "9:59:59.999"), (36_001_000, "9:59:59.999")] {
            #expect(TimerModel.format(timer.seconds(at: now + .milliseconds(offset))) == expected)
        }
        timer.press(at: now + .seconds(36_001), delay: .zero)
        #expect(timer == .stopped(MatchTimer.limit))
    }
}

@MainActor
struct ToolGridTests {
    @Test func matchNicknamesStayInThisMatch() throws {
        let suite = "MatchNames." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var match = MatchSettings()
        match.nicknames = [1: "  Cubegin  ", 2: "   "]
        #expect(match.playerName(1, in: .chinese) == "Cubegin")
        #expect(match.playerName(2, in: .english) == "Player 2")
        #expect(MatchSettings.limitedNickname("一二三四五六七") == "一二三四五六")
        #expect(MatchSettings.limitedNickname("abcdefghijklmn") == "abcdefghijkl")
        #expect(MatchSettings.limitedNickname("魔方123456👍🏽X") == "魔方123456👍🏽")
        match.remember(in: defaults)
        #expect(MatchSettings.restore(from: defaults).nicknames.isEmpty)
        #expect(!String(describing: defaults.persistentDomain(forName: suite)).contains("Cubegin"))
    }

    @Test func matchPreferencesRememberOnlyStartedEvents() throws {
        let suite = "MatchSettingsTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MatchSettings.restore(from: defaults).event == "333")
        let cube = MatchSettings(players: 4, rounds: nil, format: .wins, event: "333")
        cube.remember(in: defaults)
        var other = MatchSettings.restore(event: "222", from: defaults)
        #expect(other.players == 2 && other.rounds == 5 && other.format == .average)
        other.players = 3
        other.rounds = 10
        #expect(MatchSettings.restore(from: defaults).event == "333")
        other.remember(in: defaults)
        let last = MatchSettings.restore(from: defaults)
        #expect(last.event == "222" && last.players == 3 && last.rounds == 10 && last.format == .average)
        let restored = MatchSettings.restore(event: "333", from: defaults)
        #expect(restored.players == 4 && restored.rounds == nil && restored.format == .wins)
        #expect(MatchSettings.restore(event: "333bf", from: defaults).event == "333")
    }

    @Test func matchRowsKeepEachPlayerOnce() {
        for count in 2...4 {
            let settings = MatchSettings(players: count)
            #expect(settings.rows.flatMap { $0 } == Array(1...count))
            #expect(settings.rows.count == 2)
        }
    }

    @Test func matchExcludesBlindfoldedAndMultiPuzzleEvents() async throws {
        let ids = MatchSettings.events.map(\.id)
        #expect(ids == ["333", "222", "444", "555", "666", "777", "333oh",
                        "clock", "minx", "pyram", "skewb", "sq1", "fto"])
        let standard = Set(ScrambleCatalog.standard.map(\.id))
        #expect(standard.isSuperset(of: ["333bld", "444bld", "555bld", MultiBlind.event]))
        for id in ids {
            let algorithm = try await Engine.algorithm(event: id)
            #expect(!algorithm.isEmpty, "\(id)")
            let svg = try await Engine.diagram(event: id, algorithm: algorithm)
            #expect(svg.contains("<svg"), "\(id)")
        }
    }

    @Test func padGridKeepsTwoColumnsWithinTheContentLimit() {
        let wide = ToolGrid.Metrics(availableWidth: 1328, count: 5, isPad: true)
        #expect(wide.columns == 2)
        #expect(wide.width == 374)
        #expect(wide.height == 160)
        let narrow = ToolGrid.Metrics(availableWidth: 332, count: 2, isPad: true)
        #expect(narrow.width == 160)
        #expect(narrow.height == 90)
        #expect(ToolGrid.Metrics(availableWidth: 311, count: 2, isPad: true).columns == 1)
        #expect(ToolGrid.Metrics(availableWidth: 976, count: 1, isPad: true).height == 110)
    }

    @Test(arguments: [272, 327, 354, 640])
    func singlePhoneToolFillsContentWidth(width: CGFloat) {
        let card = ToolGrid.Metrics(availableWidth: width, count: 1)
        #expect(card.width == width)
        #expect(card.height == 110)
    }

    @Test func adaptsColumnsToAvailableWidthAndCapsSparseRows() {
        let pair = ToolGrid.Metrics(availableWidth: 1328, count: 2)
        #expect(pair.columns == 2)
        #expect(pair.width == 280)
        #expect(pair.height * 3 == pair.width * 2)
        #expect(ToolGrid.Metrics(availableWidth: 976, count: 6).columns == 4)
        #expect(ToolGrid.Metrics(availableWidth: 1328, count: 6).columns == 5)
        #expect(ToolGrid.Metrics(availableWidth: 311, count: 2).columns == 1)
        #expect(ToolGrid.Metrics(availableWidth: 312, count: 2).columns == 2)
    }

    @Test(arguments: [1, 2, 3, 4])
    func compactGridWrapsAfterTwoCards(count: Int) {
        let grid = ToolGrid() {
            ForEach(0..<count, id: \.self) { _ in
                Color.clear
            }
        }
        let host = UIHostingController(rootView: grid)
        let size = host.sizeThatFits(in: CGSize(width: 332, height: 800))
        let expectedHeight: CGFloat = switch count {
        case 1: 110
        case 2: 320.0 / 3
        default: 640.0 / 3 + 12
        }
        #expect(abs(size.height - expectedHeight) < 1)
    }
}

@MainActor
struct PuzzleColorTests {
    @Test func occupiedColorsFollowDraftAndExcludeCurrentFace() {
        for family in PuzzleFamily.allCases {
            var palette = PuzzlePalette(family)
            for face in family.faces {
                let occupied = palette.occupiedColors(excluding: face.id)
                #expect(occupied.count == family.faces.count - 1)
                #expect(occupied[face.rgb] == nil)
            }
            let previous = palette.colors["D"] ?? 0
            palette.colors["D"] = 0x112233
            let occupied = palette.occupiedColors(excluding: "L")
            #expect(occupied[previous] == nil)
            #expect(occupied[0x112233] == "D")
        }
    }

    @Test func paletteConflictsPrioritizeDuplicatesAndClearAfterCorrection() {
        for family in PuzzleFamily.allCases {
            var palette = PuzzlePalette(family)
            #expect(palette.conflict == nil)
            let faces = family.faces
            palette.colors[faces[1].id] = faces[0].rgb ^ 1
            #expect(palette.conflict == .similar(faces[0].id, faces[1].id))
            #expect(palette.conflict?.blocksSave == false)
            #expect(PuzzlePalette(family, saved: palette.encoded) == palette)
            palette.colors[faces[3].id] = faces[2].rgb
            #expect(palette.conflict == .duplicate(faces[2].id, faces[3].id))
            #expect(palette.conflict?.blocksSave == true)
            #expect(PuzzlePalette(family, saved: palette.encoded) == nil)
            palette.colors[faces[3].id] = faces[3].rgb
            palette.colors[faces[1].id] = faces[1].rgb
            #expect(palette.conflict == nil)
        }
    }

    @Test func pickerCoversDefaultColorsAndKeepsRGBPrecision() {
        for family in PuzzleFamily.allCases {
            let presets = Set(FaceColors.presets(for: family))
            #expect(Set(family.faces.map(\.rgb)).isSubset(of: presets))
            #expect(presets.count == 18)
        }
        #expect(Set(FaceColors.grid).count == 120)
        for rgb in FaceColors.grid + FaceColors.presets(for: .cube) + [0x123456] {
            #expect(FaceColors.rgb(FaceColors.components(rgb)) == rgb)
        }
        #expect(FaceColors.rgb(["", "0", "0"]) == nil)
        #expect(FaceColors.rgb(["0", "256", "0"]) == nil)
        #expect(FaceColors.spectrum(x: 0.5, y: 0.5) == 0x00ffff)
        #expect(FaceColors.spectrum(x: 0.25, y: 0) == 0xffffff)
        #expect(FaceColors.spectrum(x: 0.75, y: 1) == 0)
    }

    @Test func supportedEventsShareOnlyTheirOwnFamily() {
        for event in ["222", "333", "444", "555", "666", "777", "333oh", "333bld", "444bld",
                      "555bld", MultiBlind.event, "333.easy_cross", "222.cll"] {
            #expect(PuzzleFamily.family(for: event) == .cube)
        }
        for event in ["fto", "fto.l3t", "fto.l3t_lbt", "fto.tcp", "fto.edges_only", "fto.centers_only", "fto.corners_only"] {
            #expect(PuzzleFamily.family(for: event) == .fto)
        }
        for event in ["clock", "unknown"] {
            #expect(PuzzleFamily.family(for: event) == nil)
        }
        var custom = PuzzlePalette(.cube)
        custom.colors["R"] = 0x123456
        let palettes = PuzzlePalettes(custom: [.cube: custom])
        #expect(palettes.faceColor("R", event: "333oh") == custom.color("R"))
        #expect(palettes.palette(for: "skewb") == nil)
    }

    @Test func realDiagramsMatchEveryFace() async throws {
        for family in PuzzleFamily.allCases {
            let event = family == .cube ? "333" : family.id
            let svg = try await Engine.diagram(event: event, algorithm: "")
            var palette = PuzzlePalette(family)
            #expect(palette.applying(to: svg) == svg)
            for (index, face) in family.faces.enumerated() {
                let source = String(format: "fill=\"#%06x\"", face.rgb)
                #expect(svg.contains(source), "\(event) \(face.id)")
                palette.colors[face.id] = 0x112200 + index
            }
            let output = palette.applying(to: svg)
            for index in family.faces.indices {
                let fill = String(format: "fill=\"#%06x\"", 0x112200 + index)
                #expect(output.contains(fill))
            }
            #expect(PuzzlePalette(family, saved: palette.encoded) == palette)
        }
    }

    @Test func octahedronKeepsWhiteBackingsAndRecolorsNineStickersPerFace() async throws {
        let svg = try await Engine.diagram(event: "fto.l3t", algorithm: "U R BL BR D")
        var palette = PuzzlePalette(.fto)
        for (index, face) in palette.family.faces.enumerated() { palette.colors[face.id] = 0x112200 + index }
        let output = palette.applying(to: svg)
        #expect(output.components(separatedBy: "fill=\"#ffffff\"").count - 1 == 8)
        for index in 0..<8 {
            let fill = String(format: "fill=\"#%06x\"", 0x112200 + index)
            #expect(output.components(separatedBy: fill).count - 1 == 9)
        }
    }

    @Test func swapPreservesOutlineAndUsesOriginalFills() {
        var palette = PuzzlePalette(.cube)
        palette.colors["D"] = 0xffffff
        palette.colors["U"] = 0xffff00
        let svg = ##"<path fill="#ffffff" stroke="#ffffff"/><path fill="#ffff00"/>"##
        #expect(palette.applying(to: svg) == ##"<path fill="#ffff00" stroke="#ffffff"/><path fill="#ffffff"/>"##)
    }

    @Test func cloudSeedsImportsResetsAndRejectsInvalidPalettes() throws {
        let localID = UUID().uuidString
        let cloudID = UUID().uuidString
        let local = try #require(UserDefaults(suiteName: localID))
        let cloud = try #require(UserDefaults(suiteName: cloudID))
        defer {
            local.removePersistentDomain(forName: localID)
            cloud.removePersistentDomain(forName: cloudID)
        }
        for family in PuzzleFamily.allCases {
            var palette = PuzzlePalette(family)
            palette.colors["D"] = 0x112233
            SettingsSync.savePalette(palette, defaults: local, cloud: nil)
            #expect(cloud.object(forKey: family.key) == nil)
            SettingsSync.syncPalette(family, defaults: local, cloud: cloud)
            #expect(cloud.string(forKey: family.key) == palette.encoded)
            var invalid = palette
            invalid.colors["D"] = invalid.colors["L"]
            SettingsSync.savePalette(invalid, defaults: local, cloud: cloud)
            #expect(local.string(forKey: family.key) == palette.encoded)
            #expect(cloud.string(forKey: family.key) == palette.encoded)
            cloud.set(invalid.encoded, forKey: family.key)
            SettingsSync.syncPalette(family, defaults: local, cloud: cloud)
            #expect(local.string(forKey: family.key) == palette.encoded)
            invalid.colors["D"] = 0x1000000
            for value in ["{}", "invalid", invalid.encoded] {
                cloud.set(value, forKey: family.key)
                SettingsSync.syncPalette(family, defaults: local, cloud: cloud)
                #expect(local.string(forKey: family.key) == palette.encoded)
            }
            SettingsSync.savePalette(palette, defaults: local, cloud: cloud)
            #expect(cloud.string(forKey: family.key) == palette.encoded)
            let reset = PuzzlePalette(family).encoded
            cloud.set(reset, forKey: family.key)
            SettingsSync.syncPalette(family, defaults: local, cloud: cloud)
            #expect(local.string(forKey: family.key) == reset)
        }
    }
}

struct AppLanguageTests {
    @Test func assistMethodsHaveLocalizedExplanations() {
        for event in ["333", "333fm", "222", "pyram", "skewb", "sq1"] {
            for method in AssistMethod.available(for: event) {
                let english = method.explanation(in: .english)
                #expect(!english.isEmpty)
                for language in AppLanguage.allCases where language != .english {
                    let explanation = method.explanation(in: language)
                    #expect(!explanation.isEmpty)
                    #expect(explanation != english)
                }
            }
        }
    }

    @Test func translationTablesShareKeysAndFormatArguments() throws {
        var reference: Set<String>?
        for language in [AppLanguage.traditionalChinese, .japanese, .korean] {
            let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings",
                                                   subdirectory: nil, localization: language.rawValue))
            let table = try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url))
            let keys = Set(table.keys)
            #expect(!keys.isEmpty)
            if let reference { #expect(keys == reference) }
            reference = keys
            for (key, value) in table {
                #expect(!value.isEmpty)
                #expect(key.components(separatedBy: "%@").count == value.components(separatedBy: "%@").count)
            }
        }
    }

    @Test func localizedTextPreservesArgumentsAndUsesAvailableRecordings() {
        #expect(AppLanguage.traditionalChinese.text("设置", "Settings") == "設定")
        #expect(AppLanguage.japanese.text("已选 %@ 条", "%@ selected", "2") == "2件選択中")
        #expect(AppLanguage.korean.text("%@ 的项目", "Event for %@", "50%") == "50%의 종목")
        #expect(RelayProject.interval(2, 5).title(in: .english, includeCount: false) == "2×2 – 5×5")
        #expect(RelayProject.interval(2, 5).title(in: .traditionalChinese, includeCount: false) == "2–5 階")
        #expect(AppLanguage.traditionalChinese.audioPrefix == "zh")
        #expect(AppLanguage.japanese.audioPrefix == "en")
        #expect(AppLanguage.korean.audioPrefix == "en")
    }

    @Test func followsPreferredSystemLanguagesUnlessTheUserChoosesOne() {
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["zh-Hant-TW", "en"]) == .traditionalChinese)
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["zh-HK"]) == .traditionalChinese)
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["zh-TW"]) == .traditionalChinese)
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["zh-Hans-HK"]) == .chinese)
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["fr", "ja-JP", "en"]) == .japanese)
        #expect(AppLanguage.resolve(nil, preferredLanguages: ["ko-KR", "ja"]) == .korean)
        for language in AppLanguage.allCases {
            #expect(AppLanguage.resolve(language.rawValue, preferredLanguages: ["en"]) == language)
            #expect(language.locale.appLanguage == language)
        }
        #expect(AppLanguage.resolve(AppLanguage.systemPreference, preferredLanguages: ["fr", "en-GB"]) == .english)
        #expect(AppLanguage.resolve(AppLanguage.systemPreference, preferredLanguages: ["fr"]) == .english)
        #expect(AppLanguage.resolve("en", preferredLanguages: ["zh-Hans"]) == .english)
        #expect(AppLanguage.resolve("zh-Hans", preferredLanguages: ["en"]) == .chinese)
    }
}

@MainActor
struct AnalyticsIdentityStartupTests {
    @Test func usesAnExistingIdentityBeforeStartingWithoutOne() async throws {
        let startup = AnalyticsIdentityStartup()
        let id = UUID()
        let (events, continuation) = AsyncStream<UUID?>.makeStream()
        startup.start(lookup: { .found(id) }, create: { nil }, apply: { continuation.yield($0) })
        var updates = events.makeAsyncIterator()
        #expect(await updates.next() == .some(id))
        startup.cancel()
    }

    @Test func startsAfterTimeoutAndAttachesAnIdentityThatArrivesLater() async throws {
        let startup = AnalyticsIdentityStartup()
        let (lookup, response) = AsyncStream<CloudAnalyticsIdentityLookup>.makeStream()
        let (events, continuation) = AsyncStream<UUID?>.makeStream()
        startup.start(timeout: .milliseconds(10), lookup: {
            var responses = lookup.makeAsyncIterator()
            return await responses.next() ?? .unavailable
        }, create: { nil }, apply: { continuation.yield($0) })

        var updates = events.makeAsyncIterator()
        #expect(await updates.next() == .some(nil))
        let id = UUID()
        response.yield(.found(id))
        #expect(await updates.next() == .some(id))
        startup.cancel()
    }

    @Test func startsImmediatelyWhenTheRecordIsMissingAndThenAttachesTheCreatedIdentity() async throws {
        let startup = AnalyticsIdentityStartup()
        let (events, continuation) = AsyncStream<UUID?>.makeStream()
        let id = UUID()
        startup.start(lookup: { .missing }, create: { id }, apply: { continuation.yield($0) })
        var updates = events.makeAsyncIterator()
        #expect(await updates.next() == .some(nil))
        #expect(await updates.next() == .some(id))
        startup.cancel()
    }

    @Test func onlyRecordsTheNewIdentityAfterReplacingAnInFlightLookup() async throws {
        let startup = AnalyticsIdentityStartup()
        let (lookup, response) = AsyncStream<CloudAnalyticsIdentityLookup>.makeStream()
        let (events, continuation) = AsyncStream<UUID?>.makeStream()
        startup.start(lookup: {
            var responses = lookup.makeAsyncIterator()
            return await responses.next() ?? .unavailable
        }, create: { nil }, apply: { continuation.yield($0) })
        startup.cancel()
        response.yield(.found(UUID()))
        let newID = UUID()
        startup.start(lookup: { .found(newID) }, create: { nil }, apply: { continuation.yield($0) })
        var updates = events.makeAsyncIterator()
        #expect(await updates.next() == .some(newID))
        startup.cancel()
    }
}

@MainActor
struct TimerModelTests {
    @Test func matchAnalyticsExcludeNamesAndDistinguishReplayAndUnlimitedRounds() {
        var settings = MatchSettings()
        settings.nicknames = [1: "Private"]
        settings.rounds = nil
        let start = FeatureUse.match(.start(settings, replay: false)).fields
        #expect(start == ["feature": "multiplayer_pk", "action": "start", "source": "setup",
                          "cube_event": "event_333", "player_count": "2", "match_format": "average",
                          "round_limit": "unlimited"])
        #expect(MatchUse.start(settings, replay: true).fields["source"] == "replay")
        #expect(MatchUse.settle(limit: nil, completed: 25).fields ==
                ["feature": "multiplayer_pk", "action": "settle", "end_type": "unlimited", "round_bucket": "20_plus"])
        #expect(MatchUse.settle(limit: 5, completed: 3).fields["end_type"] == "early")
        #expect(MatchUse.settle(limit: 5, completed: 5).fields["end_type"] == "completed")
        #expect(FeatureUse.shareRequested(.matchHistory).fields ==
                ["feature": "share", "action": "request", "source": "match_history"])
        #expect(FeatureUse.imageSaved(.statistics).fields["action"] == "save_image")
        #expect(FeatureSettingValue.multiBlindVoice(false).value == "off")
        #expect(FeatureSettingValue.announcementVoice(.male).key == "announcement_voice")
    }

    @Test func relayAnalyticsKeepMultiBlindSeparateAndRejectUnknownProjects() {
        #expect(ProductEvent.solveSaved(project: RelayProject.interval(2, 5).eventID, entryMethod: .timer).fields ==
                ["cube_event": "event_relay", "relay_type": "range", "entry_method": "timer"])
        #expect(ProductEvent.solveSaved(project: RelayProject.repeated("333", 10).eventID, entryMethod: .manual).fields ==
                ["cube_event": "event_relay", "relay_type": "repeat", "entry_method": "manual"])
        #expect(ProductEvent.solveSaved(project: MultiBlind.event, entryMethod: .timer).fields["cube_event"] == "event_333mbf")
        #expect(ProductEvent.solveSaved(project: "relay:repeat:private:3", entryMethod: .timer).fields["cube_event"] == "other")
    }

    @Test func productEventFieldsUseTheApprovedValues() {
        #expect(ProductEvent.solveSaved(project: "333.pll", entryMethod: .timer).fields ==
                ["cube_event": "event_333", "entry_method": "timer"])
        #expect(ProductEvent.solveSaved(project: "333.unknown", entryMethod: .timer).fields ==
                ["cube_event": "other", "entry_method": "timer"])
        #expect(ProductEvent.solveSaved(project: "minx", entryMethod: .manual).fields ==
                ["cube_event": "event_minx", "entry_method": "manual"])
        #expect(ProductEvent.wcaInspectionStarted(.off).fields == ["inspection_voice": "off"])
        #expect(ProductEvent.solveListViewed(includesDNF: false).fields == ["include_dnf_in_worst": "off"])
        #expect(ProductEvent.statisticsViewed.fields.isEmpty)
        #expect(ProductEvent.dctimerImportStarted.fields.isEmpty)
        #expect(ProductEvent.dctimerImportCompleted.fields.isEmpty)
        let setting = ProductEvent.featureUsed(.settingChanged(from: .swipe(.left, .newScramble), to: .swipe(.left, .none)))
        #expect(setting.name == "feature_used")
        #expect(setting.fields == ["feature": "settings", "action": "change", "setting": "swipe_left",
                                   "previous_value": "newScramble", "setting_value": "none"])
        #expect(ProductEvent.featureUsed(.assistMethodSelected(.xcross)).fields ==
                ["feature": "assist_formula", "action": "select_method", "method": "xcross"])
        #expect(ProductEvent.featureUsed(.chartSelected(.distribution)).fields ==
                ["feature": "statistics_chart", "action": "select", "chart_type": "distribution"])
        #expect(ProductEvent.featureUsed(.chartViewed(.trend)).fields ==
                ["feature": "statistics_chart", "action": "view", "chart_type": "trend"])
        #expect(ProductEvent.featureUsed(.assistMethodViewed(.cross)).fields ==
                ["feature": "assist_formula", "action": "view_method", "method": "cross"])
        #expect(ProductEvent.featureUsed(.resultsMoved(.batch)).fields ==
                ["feature": "result_group", "action": "move_results", "scope": "batch"])
        #expect(ProductEvent.featureUsed(.dctimerImportUndone).fields ==
                ["feature": "dctimer_import", "action": "undo"])
        #expect(ProductEvent.featureUsed(.resultsCleared(.selectedGroups)).fields ==
                ["feature": "settings", "action": "clear_results", "scope": "selected_groups"])
    }

    @Test func recordsGroupCreationAndOnlyChangedOrder() async throws {
        try await withFixture { fixture in
            var events: [ProductEvent] = []
            let model = fixture.model(recordProductEvent: { events.append($0) })
            #expect(!model.saveGroup(name: " ", isDefault: false))
            #expect(model.saveGroup(name: "Practice", isDefault: false))
            let groupID = try #require(model.currentGroup?.id)
            #expect(model.saveGroup(id: groupID, name: "Edited", isDefault: false))
            let order = model.eventGroups.map(\.id)
            #expect(!model.reorderGroups([]))
            #expect(model.reorderGroups(order))
            #expect(model.reorderGroups(Array(order.reversed())))
            #expect(events == [.featureUsed(.groupCreated), .featureUsed(.groupReordered)])
        }
    }

    @Test func recordsNewSolvesOnceAfterSavingAndCountsSilentInspection() async throws {
        try await withFixture { fixture in
            var events: [ProductEvent] = []
            let model = fixture.model(recordProductEvent: { events.append($0) })
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: nil, penalty: .dnf, context: context) == nil)
            let saved = try #require(model.lastSolve)
            #expect(model.setPenalty(.plusTwo, for: saved.id) == false)
            #expect(events == [.solveSaved(project: "333", entryMethod: .manual)])

            try await waitForGeneration(model)
            let second = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 12_000, penalty: nil, context: second) == nil)
            let editable = try #require(model.lastSolve)
            #expect(model.setPenalty(.plusTwo, for: editable.id))
            #expect(events == [.solveSaved(project: "333", entryMethod: .manual), .solveSaved(project: "333", entryMethod: .manual)])

            try await waitForGeneration(model)
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            model.activateAccessibleTimer()
            #expect(model.inspectionStarted != nil)
            #expect(events == [.solveSaved(project: "333", entryMethod: .manual), .solveSaved(project: "333", entryMethod: .manual), .wcaInspectionStarted(.off)])
            model.setTimerSceneActive(false)
        }
    }

    @Test
    func reviewInvitationRequiresTwelveValidResultsAcrossThreeDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = Date(timeIntervalSince1970: 0)
        let firstEleven = (0..<11).map { index in
            Solve(seconds: 10, event: "333", scramble: "", date: day.addingTimeInterval(Double(index % 2) * 86_400))
        }
        let thirdDay = day.addingTimeInterval(172_800)
        let dnf = Solve(seconds: 10, event: "333", scramble: "", date: thirdDay, penalty: .dnf)
        let sameDay = Solve(seconds: 10, event: "333", scramble: "", date: day)
        let qualifying = Solve(seconds: 10, event: "333", scramble: "", date: thirdDay, penalty: .plusTwo)

        #expect(!ResultsReviewEligibility.qualifies(firstEleven, calendar: calendar))
        #expect(!ResultsReviewEligibility.qualifies(firstEleven + [dnf, sameDay], calendar: calendar))
        #expect(ResultsReviewEligibility.qualifies(firstEleven + [qualifying], calendar: calendar))
    }

    @Test
    func savesAnExplicitSharingChoicePerInstallation() throws {
        let suite = "sharing-choice-test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(true, forKey: "telemetry.diagnosticsEnabled")
        #expect(AppTelemetry.sharingChoice(in: defaults) == .undecided)
        AppTelemetry.chooseSharing(.declined, in: defaults)
        #expect(AppTelemetry.sharingChoice(in: defaults) == .declined)
        AppTelemetry.chooseSharing(.allowed, in: defaults)
        let reopened = try #require(UserDefaults(suiteName: suite))
        #expect(AppTelemetry.sharingChoice(in: reopened) == .allowed)
    }

    @Test
    func createsOneInstallationIDPerDefaultsStore() throws {
        let firstSuite = "installation-test.\(UUID())"
        let secondSuite = "installation-test.\(UUID())"
        let first = try #require(UserDefaults(suiteName: firstSuite))
        let second = try #require(UserDefaults(suiteName: secondSuite))
        defer {
            first.removePersistentDomain(forName: firstSuite)
            second.removePersistentDomain(forName: secondSuite)
        }
        let id = AppTelemetry.deviceID(in: first)
        #expect(UUID(uuidString: id) != nil)
        let reopened = try #require(UserDefaults(suiteName: firstSuite))
        #expect(AppTelemetry.deviceID(in: reopened) == id)
        #expect(AppTelemetry.deviceID(in: second) != id)
    }

    @Test func formatsTheDiagnosticClipboardWithAnOptionalUserID() throws {
        let uid = try #require(UUID(uuidString: "A0B1C2D3-1074-4908-B6C0-96F36B31F36B"))
        #expect(AppTelemetry.formatSupportIdentifiers(deviceID: "sample", userID: nil) == "did: sample")
        #expect(AppTelemetry.formatSupportIdentifiers(deviceID: "sample", userID: uid)
                == "did: sample\nuid: a0b1c2d3-1074-4908-b6c0-96f36b31f36b")
    }

    @Test
    func sendsOnlyUnexpectedErrorsToSentry() {
        #expect(FailureReason.writeFailed.needsDiagnostic(for: .saveSolve))
        #expect(FailureReason.writeFailed.needsDiagnostic(for: .importDCTimer))
        #expect(FailureReason.decodeFailed.needsDiagnostic(for: .loadResults))
        #expect(FailureReason.engineFailed.needsDiagnostic(for: .generateScramble))
        #expect(!FailureReason.engineFailed.needsDiagnostic(for: .loadDiagram))
        #expect(!FailureReason.readFailed.needsDiagnostic(for: .importDCTimer))
        #expect(!FailureReason.invalidBackup.needsDiagnostic(for: .importDCTimer))
        #expect(!FailureReason.incompatibleBackup.needsDiagnostic(for: .importDCTimer))
        #expect(FailureReason.validationFailed.needsDiagnostic(for: .importDCTimer))
        #expect(FailureReason.webContentTerminated.needsDiagnostic(for: .renderDiagram))
        #expect(FailureReason.audioResourceMissing.needsDiagnostic(for: .playInspectionAudio))
        #expect(FailureReason.audioDecodeFailed.needsDiagnostic(for: .playInspectionAudio))
        #expect(!FailureReason.audioScheduleFailed.needsDiagnostic(for: .playInspectionAudio))
        let diskFull = CocoaError(.fileWriteOutOfSpace)
        #expect(FailureReason.writingResults(diskFull) == .diskFull)
        #expect(!FailureReason.writingResults(diskFull).needsDiagnostic(for: .saveSolve))
    }

    @Test
    func serializesTheSharedFailureSchema() {
        let failure = OperationFailure(operation: .renderDiagram, reason: .webContentTerminated,
                                       impact: .degraded, diagramSource: .match)
        #expect(OperationFailure.eventName == "operation_failed")
        #expect(failure.fields == [
            "operation": "render_diagram",
            "reason": "web_content_terminated",
            "impact": "degraded",
            "diagram_source": "match"
        ])
        let partial = OperationFailure(operation: .loadMatches, reason: .validationFailed, impact: .degraded)
        #expect(partial.fields == ["operation": "load_matches", "reason": "validation_failed", "impact": "degraded"])
        let write = OperationFailure(operation: .saveMatch, reason: .writeFailed, impact: .blocked)
        #expect(write.fields == ["operation": "save_match", "reason": "write_failed", "impact": "blocked"])
    }

    @Test
    func addsTheInstalledBuildNumberToAnalyticsParameters() throws {
        let buildNumber = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #expect(!buildNumber.isEmpty)
        let failure = OperationFailure(operation: .loadResults, reason: .readFailed, impact: .blocked)
        var expected = failure.fields
        expected["app_build"] = buildNumber
        #expect(AppTelemetry.analyticsParameters(failure.fields) as? [String: String] == expected)
    }

    @Test
    func discardsPerformanceMeasurementsFromPreviousConsent() {
        let start = ContinuousClock.now
        let measurement = AppTelemetry.PerformanceMeasurement(startedAt: start, consentGeneration: 1)
        let end = start.advanced(by: .milliseconds(42))
        #expect(measurement.duration(in: 1, endingAt: end) == .milliseconds(42))
        #expect(measurement.duration(in: 2, endingAt: end) == nil)
    }

    @Test
    func serializesTimerPerformanceWithNumericMilliseconds() {
        let launch = TimerPerformanceMetric.launchToTimerReady
        #expect(TimerPerformanceMetric.eventName == "operation_performance")
        let launchFields = launch.parameters(duration: .seconds(1) + .milliseconds(250))
        #expect(Set(launchFields.keys) == ["operation", "outcome", "duration_ms"])
        #expect(launchFields["operation"] as? String == "launch_to_timer_ready")
        #expect(launchFields["outcome"] as? String == "success")
        #expect(launchFields["duration_ms"] as? Double == 1_250)

        let preparation = TimerPerformanceMetric.scramblePreparation(
            trigger: .afterSolve, path: .prefetchPending, project: "333", projectChanged: false
        )
        let preparationFields = preparation.parameters(duration: .microseconds(500))
        #expect(Set(preparationFields.keys) == [
            "operation", "outcome", "duration_ms", "trigger", "preparation_path", "cache_hit",
            "project_changed", "scramble_project"
        ])
        #expect(preparationFields["operation"] as? String == "scramble_preparation")
        #expect(preparationFields["duration_ms"] as? Double == 0.5)
        #expect(preparationFields["trigger"] as? String == "after_solve")
        #expect(preparationFields["preparation_path"] as? String == "prefetch_pending")
        #expect(preparationFields["cache_hit"] as? String == "false")
        #expect(preparationFields["project_changed"] as? String == "false")
        #expect(preparationFields["scramble_project"] as? String == "event_333")

        let diagram = TimerPerformanceMetric.scrambleDiagram(.prefetchReady)
        let diagramFields = diagram.parameters(duration: .milliseconds(2))
        #expect(Set(diagramFields.keys) == ["operation", "outcome", "duration_ms", "preparation_path", "diagram_source"])
        #expect(diagramFields["diagram_source"] as? String == "timer")
        let match = TimerPerformanceMetric.scrambleDiagram(.onDemand, source: .match)
        #expect(match.parameters(duration: .milliseconds(1))["diagram_source"] as? String == "match")
        #expect(diagramFields["operation"] as? String == "scramble_diagram_ready")
        #expect(diagramFields["preparation_path"] as? String == "prefetch_ready")
    }

    @Test
    func serializesCacheHitsAndProjectChangesForScramblePreparation() {
        let cached = TimerPerformanceMetric.scramblePreparation(
            trigger: .manual, path: .prefetchReady, project: "222.cll", projectChanged: false
        ).parameters(duration: .zero)
        #expect(cached["cache_hit"] as? String == "true")
        #expect(cached["scramble_project"] as? String == "event_222.cll")

        let switched = TimerPerformanceMetric.scramblePreparation(
            trigger: .projectChange, path: .onDemand, project: "777", projectChanged: true
        ).parameters(duration: .zero)
        #expect(switched["cache_hit"] as? String == "false")
        #expect(switched["project_changed"] as? String == "true")
        #expect(switched["scramble_project"] as? String == "event_777")

        let unknown = TimerPerformanceMetric.scramblePreparation(
            trigger: .initial, path: .onDemand, project: "unknown", projectChanged: false
        ).parameters(duration: .zero)
        #expect(unknown["scramble_project"] as? String == "other")
    }

    @Test
    func serializesStatisticsAndCloudSyncPerformance() {
        let statistics = TimerPerformanceMetric.statisticsReady(trigger: .groupChange, solveCount: 100)
        let statisticsFields = statistics.parameters(duration: .milliseconds(15))
        #expect(statisticsFields["operation"] as? String == "statistics_ready")
        #expect(statisticsFields["trigger"] as? String == "group_change")
        #expect(statisticsFields["solve_count_bucket"] as? String == "100_to_999")

        let success = TimerPerformanceMetric.cloudSync(.init(
            phase: .initial, network: .wifi, localSolveCount: 99, remoteRecordCount: 10_000, failure: nil
        ))
        let successFields = success.parameters(duration: .seconds(2))
        #expect(successFields["operation"] as? String == "icloud_sync")
        #expect(successFields["sync_phase"] as? String == "initial")
        #expect(successFields["outcome"] as? String == "success")
        #expect(successFields["reason"] == nil)
        #expect(successFields["network_type"] as? String == "wifi")
        #expect(successFields["local_solve_count_bucket"] as? String == "1_to_99")
        #expect(successFields["remote_record_count_bucket"] as? String == "10000_or_more")

        let failure = TimerPerformanceMetric.cloudSync(.init(
            phase: .subsequent, network: .cellular, localSolveCount: 0,
            remoteRecordCount: nil, failure: .serviceUnavailable
        ))
        let failureFields = failure.parameters(duration: .seconds(1))
        #expect(failureFields["operation"] as? String == "icloud_sync")
        #expect(failureFields["sync_phase"] as? String == "subsequent")
        #expect(failureFields["outcome"] as? String == "failure")
        #expect(failureFields["reason"] as? String == "service_unavailable")
        #expect(failureFields["local_solve_count_bucket"] as? String == "empty")
        #expect(failureFields["remote_record_count_bucket"] as? String == "unknown")
    }

    @Test
    func aTerminatedWebViewCannotConsumeTheNextAttemptsRetry() throws {
        var captured: [DiagramRenderFailure] = []
        let coordinator = SVGView.Coordinator(onFailure: { captured.append($0) })
        defer { coordinator.stop() }
        let container = UIView()
        let request = SVGView.Request(id: UUID(), svg: "<svg xmlns=\"http://www.w3.org/2000/svg\"/>")
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        let webView = try #require(container.subviews.first as? WKWebView)

        coordinator.webViewWebContentProcessDidTerminate(webView)
        let replacement = try #require(container.subviews.first as? WKWebView)
        #expect(replacement !== webView)
        #expect(webView.superview == nil)
        coordinator.webViewWebContentProcessDidTerminate(webView)
        #expect(captured.isEmpty)

        coordinator.webViewWebContentProcessDidTerminate(replacement)
        coordinator.webViewWebContentProcessDidTerminate(replacement)
        #expect(captured == [.init(reason: .webContentTerminated, firstReason: .webContentTerminated,
                                   firstWasForeground: true, didRetry: true)])
    }

    @Test
    func restoresTheSameDiagramOnForegroundWithItsRetryStillAvailable() throws {
        var captured: [DiagramRenderFailure] = []
        let coordinator = SVGView.Coordinator(onFailure: { captured.append($0) })
        defer { coordinator.stop() }
        let container = UIView()
        let request = SVGView.Request(id: UUID(), svg: "<svg xmlns=\"http://www.w3.org/2000/svg\"/>")
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        let webView = try #require(container.subviews.first as? WKWebView)

        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: false)
        coordinator.webViewWebContentProcessDidTerminate(webView)
        #expect(container.subviews.isEmpty)
        #expect(captured.isEmpty)

        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        let restoredView = try #require(container.subviews.first as? WKWebView)
        #expect(restoredView !== webView)
        coordinator.webViewWebContentProcessDidTerminate(restoredView)
        let retryView = try #require(container.subviews.first as? WKWebView)
        #expect(captured.isEmpty)
        coordinator.webViewWebContentProcessDidTerminate(retryView)
        #expect(captured.first?.diagnosticTags == [
            "first_reason": "web_content_terminated",
            "first_foreground": "false",
            "retry_outcome": "failed"
        ])
    }

    @Test
    func fallsBackAfterTwoIndependentNavigationFailures() {
        var attempts: [WKWebView] = []
        var captured: [DiagramRenderFailure] = []
        let coordinator = SVGView.Coordinator(loadPage: { view, _ in
            attempts.append(view)
            return nil
        }, onFailure: { captured.append($0) })
        defer { coordinator.stop() }
        let container = UIView()
        let request = SVGView.Request(id: UUID(), svg: "<svg/>")
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)

        #expect(attempts.count == 2)
        #expect(Set(attempts.map(ObjectIdentifier.init)).count == 2)
        #expect(captured == [.init(reason: .webNavigationFailed, firstReason: .webNavigationFailed,
                                   firstWasForeground: true, didRetry: true)])
        #expect(container.subviews.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [true, false])
    func restoresTheCurrentResultWhenTheBindingIsCleared(isDisplayed: Bool) async throws {
        var navigation: WKNavigation?
        var loadCount = 0
        let coordinator = SVGView.Coordinator(loadPage: { view, page in
            loadCount += 1
            navigation = isDisplayed ? view.loadHTMLString(page, baseURL: nil) : nil
            return navigation
        }, onFailure: { _ in })
        defer { coordinator.stop() }
        let (results, continuation) = AsyncStream<SVGView.RenderResult>.makeStream()
        var result: SVGView.RenderResult?
        coordinator.renderResult = Binding(get: { result }, set: {
            result = $0
            if let result { continuation.yield(result) }
        })
        let container = UIView()
        let request = SVGView.Request(id: UUID(), svg: "<svg/>")
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        if isDisplayed {
            let webView = try #require(container.subviews.first as? WKWebView)
            coordinator.webView(webView, didFinish: try #require(navigation))
        }

        var updates = results.makeAsyncIterator()
        let expected = SVGView.RenderResult(requestID: request.id, isDisplayed: isDisplayed)
        #expect(await updates.next() == expected)
        let loadsBeforeReset = loadCount
        result = nil
        coordinator.update(in: container, request: request, nextRequest: nil, isForeground: true)
        #expect(await updates.next() == expected)
        #expect(loadCount == loadsBeforeReset)
    }

    @Test(.timeLimit(.minutes(1)))
    func aSlowLoadFallsBackAndCanStillDisplayTheCurrentScramble() async throws {
        var captured: [DiagramRenderFailure] = []
        var navigation: WKNavigation?
        let coordinator = SVGView.Coordinator(timeout: .milliseconds(50), loadPage: { view, page in
            navigation = view.loadHTMLString(page, baseURL: nil)
            return navigation
        }, onFailure: { captured.append($0) })
        defer { coordinator.stop() }
        let (results, continuation) = AsyncStream<SVGView.RenderResult>.makeStream()
        var result: SVGView.RenderResult?
        coordinator.renderResult = Binding(get: { result }, set: {
            result = $0
            if let result { continuation.yield(result) }
        })
        let container = UIView()
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"
        let old = SVGView.Request(id: UUID(), svg: svg)
        let current = SVGView.Request(id: UUID(), svg: svg)
        coordinator.update(in: container, request: old, nextRequest: nil, isForeground: true)
        let oldView = try #require(container.subviews.first as? WKWebView)

        coordinator.update(in: container, request: current, nextRequest: nil, isForeground: true)
        let currentView = try #require(container.subviews.first as? WKWebView)
        #expect(currentView !== oldView)
        coordinator.webViewWebContentProcessDidTerminate(oldView)
        currentView.navigationDelegate = nil
        var updates = results.makeAsyncIterator()
        #expect(await updates.next() == .init(requestID: current.id, isDisplayed: false))
        #expect(captured == [.init(reason: .webRenderTimedOut, firstReason: .webRenderTimedOut,
                                   firstWasForeground: true, didRetry: false)])

        coordinator.webView(currentView, didFinish: try #require(navigation))
        #expect(await updates.next() == .init(requestID: current.id, isDisplayed: true))
        #expect(container.subviews.first === currentView)
    }

    @Test
    func reportsOneAudioFailurePerObservationAndStillAllowsTiming() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            fixture.defaults.set(InspectionVoice.female.rawValue, forKey: TimerModel.inspectionVoiceKey)
            var captured: [FailureReason] = []
            let model = TimerModel(storage: fixture.storage, defaults: fixture.defaults,
                                   loadInspectionPlayer: { _ in nil }, onInspectionAudioFailure: { captured.append($0) },
                                   generateScramble: { _ in Scramble(algorithm: "R", svg: "") })
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            #expect(model.inspectionStarted != nil)
            #expect(captured == [.audioResourceMissing])
            model.activateAccessibleTimer()
            #expect(model.started != nil)
            model.activateAccessibleTimer()
            try await waitForGeneration(model)
            #expect(captured == [.audioResourceMissing])
            model.activateAccessibleTimer()
            #expect(captured == [.audioResourceMissing, .audioResourceMissing])
        }
    }

    @Test
    func celebratesFirstValidResultOncePerSolveAndScopesRecordsToTheSelectedGroup() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            var context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 10_000, penalty: .dnf, context: context) == nil)
            #expect(model.lastSolveCelebration == nil)
            let first = try #require(model.lastSolve)
            #expect(model.setPenalty(nil, for: first.id))
            #expect(model.celebratedLastSolve == nil)
            #expect(model.takeAutomaticCelebration()?.achievements == [.init(kind: .first, result: "10.000")])
            #expect(model.celebratedLastSolve?.solveID == first.id)
            #expect(model.lastSolveCelebration?.crownKind == nil)
            #expect(model.setPenalty(.dnf, for: first.id))
            #expect(model.lastSolveCelebration == nil)
            #expect(model.celebratedLastSolve == nil)
            #expect(model.setPenalty(nil, for: first.id))
            #expect(model.lastSolveCelebration?.solveID == first.id)
            #expect(model.takeAutomaticCelebration() == nil)
            #expect(model.celebratedLastSolve?.solveID == first.id)

            #expect(model.saveGroup(name: "Other group", isDefault: false))
            #expect(model.lastSolveCelebration == nil)
            #expect(model.celebratedLastSolve == nil)
            try await waitForGeneration(model)
            context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 30_000, penalty: .plusTwo, context: context) == nil)
            #expect(model.takeAutomaticCelebration()?.achievements == [.init(kind: .first, result: "32.000+")])
            let other = try #require(model.lastSolve)
            #expect(model.deleteSolve(other.id))
            #expect(model.lastSolveCelebration == nil)
        }
    }

    @Test
    func reevaluatesSingleAo5AndAo12AfterPenaltyWithoutReplayingAutomatically() async throws {
        try await withFixture { fixture in
            let history = [9.0, 10, 10, 10, 11, 11, 11, 11, 11, 11, 11, 11].enumerated().map { index, time in
                Solve(seconds: time, event: "333", scramble: "R U",
                      date: Date(timeIntervalSinceReferenceDate: Double(-index)))
            }
            try JSONEncoder().encode(history).write(to: fixture.legacyStorage)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 8_000, penalty: nil, context: context) == nil)
            let solve = try #require(model.lastSolve)
            #expect(model.takeAutomaticCelebration()?.achievements == [
                .init(kind: .single, result: "8.000"),
                .init(kind: .ao5, result: "9.666"),
                .init(kind: .ao12, result: "10.500")
            ])
            #expect(model.lastSolveCelebration?.crownKind == .single)
            #expect(model.setPenalty(.plusTwo, for: solve.id))
            #expect(model.celebratedLastSolve?.achievements == [.init(kind: .ao12, result: "10.600")])
            #expect(model.lastSolveCelebration?.crownKind == .ao12)
            #expect(model.takeAutomaticCelebration() == nil)
            #expect(model.setPenalty(.dnf, for: solve.id))
            #expect(model.lastSolveCelebration == nil)
            #expect(model.setPenalty(nil, for: solve.id))
            #expect(model.celebratedLastSolve?.achievements.count == 3)
            #expect(model.takeAutomaticCelebration() == nil)
            try await waitForGeneration(model)
            let nextContext = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 20_000, penalty: nil, context: nextContext) == nil)
            #expect(model.celebratedLastSolve == nil)
        }
    }

    @Test
    func includesFutureDatedHistoryAndMatchesTheDisplayedRollingWindows() async throws {
        try await withFixture { fixture in
            let tomorrow = Date().addingTimeInterval(86_400)
            let history = (0..<12).map { index in
                Solve(seconds: 8 + Double(index) * 0.25, event: "333", scramble: "R U",
                      date: tomorrow.addingTimeInterval(Double(-index)))
            }
            try JSONEncoder().encode(history).write(to: fixture.legacyStorage)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)

            var context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 10_000, penalty: nil, context: context) == nil)
            #expect(model.lastSolveCelebration == nil)

            try await waitForGeneration(model)
            context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 7_000, penalty: nil, context: context) == nil)
            #expect(model.takeAutomaticCelebration()?.achievements == [.init(kind: .single, result: "7.000")])
        }
    }

    @Test(arguments: [
        (count: 5, time: 23.0, kinds: [SolveCelebration.Kind.ao5]),
        (count: 12, time: 19.8, kinds: [SolveCelebration.Kind.ao5, .ao12]),
        (count: 12, time: 23.0, kinds: [SolveCelebration.Kind.ao12])
    ])
    func prefersAo5BeforeAo12WhenTheSingleDidNotImprove(
        count: Int, time: Double, kinds: [SolveCelebration.Kind]
    ) {
        let history = (0..<count).reversed().map { index in
            Solve(seconds: 24.82 - Double(index) * 0.53, event: "333", scramble: "R U",
                  date: Date(timeIntervalSinceReferenceDate: Double(index)))
        }
        let solve = Solve(seconds: time, event: "333", scramble: "R U")
        let celebration = SolveCelebration(solve: solve, history: history)
        #expect(celebration?.achievements.map(\.kind) == kinds)
        #expect(celebration?.crownKind == kinds.first)
    }

    @Test
    func usesOneLocalizedToastTitlePerCelebration() {
        let titles: [(Set<SolveCelebration.Kind>, String, String)] = [
            ([.first], "首次成绩", "First result"),
            ([.single], "单次新纪录", "Single PB"),
            ([.ao5], "Ao5 新纪录", "Ao5 PB"),
            ([.ao12], "Ao12 新纪录", "Ao12 PB"),
            ([.single, .ao5], "单次、Ao5 新纪录", "Single & Ao5 PBs"),
            ([.single, .ao12], "单次、Ao12 新纪录", "Single & Ao12 PBs"),
            ([.ao5, .ao12], "Ao5、Ao12 新纪录", "Ao5 & Ao12 PBs"),
            ([.single, .ao5, .ao12], "单次、Ao5、Ao12 新纪录", "Single, Ao5 & Ao12 PBs")
        ]
        for (kinds, chinese, english) in titles {
            #expect(SolveCelebration.toastTitle(for: kinds, in: .chinese) == chinese)
            #expect(SolveCelebration.toastTitle(for: kinds, in: .english) == english)
        }
    }

    @Test
    func firstAveragesAndDisplayedTiesDoNotQualify() {
        let history = (0..<11).map { _ in Solve(seconds: 10.0009, event: "333", scramble: "R U") }
        let solve = Solve(seconds: 10.0001, event: "333", scramble: "R U")
        #expect(SolveCelebration(solve: solve, history: Array(history.prefix(4))) == nil)
        #expect(SolveCelebration(solve: solve, history: history) == nil)
        let invalidBaseline = (0..<12).map { _ in
            Solve(seconds: 10, event: "333", scramble: "R U", penalty: .dnf)
        }
        #expect(SolveCelebration(solve: solve, history: invalidBaseline)?.achievements.map(\.kind) == [.first])
    }

    @Test
    func swipeDefaultsApplyOnlyWithoutAValidSavedAction() async throws {
        try await withFixture { fixture in
            let left = TimerSwipeDirection.left
            let right = TimerSwipeDirection.right
            #expect(left.action(in: fixture.defaults) == .none)
            #expect(right.action(in: fixture.defaults) == .none)

            fixture.defaults.set(TimerSwipeAction.none.rawValue, forKey: left.preferenceKey)
            fixture.defaults.set(TimerSwipeAction.manualEntry.rawValue, forKey: right.preferenceKey)
            #expect(left.action(in: fixture.defaults) == .none)
            #expect(right.action(in: fixture.defaults) == .manualEntry)

            fixture.defaults.set("unknown-action", forKey: right.preferenceKey)
            #expect(right.action(in: fixture.defaults) == .none)
        }
    }

    @Test
    func swipeDirectionRequiresClearTravelAlongOneAxis() {
        #expect(TimerSwipeDirection(translation: CGSize(width: -70, height: 20)) == .left)
        #expect(TimerSwipeDirection(translation: CGSize(width: 70, height: -20)) == .right)
        #expect(TimerSwipeDirection(translation: CGSize(width: 43, height: 0)) == nil)
        #expect(TimerSwipeDirection(translation: CGSize(width: 60, height: 50)) == nil)
        #expect(TimerSwipeDirection(translation: CGSize(width: 0, height: -70)) == .up)
        #expect(TimerSwipeDirection(translation: CGSize(width: 0, height: 70)) == .down)
        #expect(TimerSwipeDirection(translation: CGSize(width: 0, height: -43)) == nil)
        #expect(TimerSwipeDirection(translation: CGSize(width: 50, height: 60)) == nil)
    }

    @Test
    func quickSwipeSurvivesHoldDeadlineButSettledPressCanCancel() {
        let up = CGSize(width: 0, height: -90)
        let quick = TimerTouchMovement.press.next(translation: up, isReady: true, canSwipe: true, keepsTimerPress: true)
        #expect(quick == .committedSwipe)
        #expect(quick.next(translation: up, isReady: true, canSwipe: false, keepsTimerPress: true) == .committedSwipe)
        #expect(TimerTouchMovement.press.next(translation: up, isReady: true, canSwipe: false, keepsTimerPress: true) == .cancelZone)
    }

    @Test
    func upwardCancellationCanFollowShortHorizontalMovement() {
        let sideways = TimerTouchMovement.press.next(translation: CGSize(width: 22, height: 0),
                                                      isReady: true, canSwipe: true, keepsTimerPress: true)
        #expect(sideways == .swipe)
        let upward = CGSize(width: 22, height: -160)
        #expect(sideways.next(translation: upward, isReady: true, canSwipe: false,
                              keepsTimerPress: true) == .cancelZone)
        #expect(sideways.next(translation: upward, isReady: true, canSwipe: false,
                              keepsTimerPress: false) == .swipe)
    }

    @Test
    func timerModeAllowsOneOffManualEntryOnlyWhileIdle() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())

            model.press(.touch, delayTenths: 0)
            #expect(model.manualSolveContext() == nil)
            model.release(.touch)
            #expect(model.inspectionStarted != nil)
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: context) != nil)
            model.activateAccessibleTimer()
            #expect(model.started != nil)
            #expect(model.manualSolveContext() == nil)
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            #expect(model.manualSolveContext() == nil)
            model.activateAccessibleTimer()
            try await waitForGeneration(model)
            let next = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: next) == nil)
            #expect(model.lastSolve?.resultText == "12.345")
            #expect(model.lastSolve?.scramble == next.scramble)
            #expect(model.usesInspection)
        }
    }

    @Test
    func manualTimeUsesLeftAlignedDigitsAndValidatesSeconds() {
        #expect(ManualSolveTime("0012345").milliseconds == 12_345)
        #expect(ManualSolveTime("01:02.345").milliseconds == 62_345)
        #expect(ManualSolveTime("9:59:59.999").milliseconds == ManualSolveTime.maximumMilliseconds)
        #expect(ManualSolveTime("1:00:00.000").milliseconds == 3_600_000)
        #expect(ManualSolveTime("60:00.000").milliseconds == nil)
        #expect(ManualSolveTime("0060").milliseconds == nil)
        #expect(ManualSolveTime("0012").milliseconds == 12_000)
        #expect(ManualSolveTime("00123").displayedDigits == "00012300")
        #expect(ManualSolveTime("").milliseconds == 0)
        #expect(ManualSolveTime("1").milliseconds == 600_000)
        var edited = ManualSolveTime("0012345")
        #expect(edited.insert("9", at: 6) == 7)
        #expect(edited.displayedDigits == "00012395")
        edited.clearDigit(at: 6)
        #expect(edited.displayedDigits == "00012305")
        #expect(TimerDisplay.wholeSeconds(.milliseconds(59_999)) == "59")
        #expect(TimerDisplay.wholeSeconds(.seconds(60)) == "1:00")
    }

    @Test func relayScrambleLayoutUsesContentWidth() {
        let phone = RelayScrambleSheet.RowMetrics(width: 362)
        #expect(phone.textWidth == 362)
        #expect(phone.diagramWidth == 198)
        #expect(!RelayScrambleSheet.RowMetrics(width: 499).horizontal)
        let boundary = RelayScrambleSheet.RowMetrics(width: 500)
        #expect(boundary.horizontal)
        #expect(boundary.diagramWidth == 200)
        #expect(boundary.textWidth == 280)
        #expect(RelayScrambleSheet.RowMetrics(width: 720).diagramWidth == 240)
    }

    @Test func megaminxRelayReservesRoomForTheLongestRow() {
        let row = String(repeating: "R++ D-- ", count: 5) + "U'"
        for width: CGFloat in [362, 500, 540, 710] {
            let metrics = RelayScrambleSheet.RowMetrics(width: width, isMegaminx: true)
            let size = AppTypography.scrambleFontSize(for: row, preferredSize: 14, width: metrics.textWidth)
            #expect(size >= 13)
            let font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
            #expect((row as NSString).size(withAttributes: [.font: font]).width <= metrics.textWidth)
            if metrics.horizontal {
                #expect(metrics.textWidth + metrics.diagramWidth + RelayScrambleSheet.RowMetrics.columnSpacing == width)
            }
        }
    }

    @Test func relayFormulaWrapsBetweenMoves() {
        let formula = "R++ D-- R++ D++ U'\nR-- D++ U"
        #expect(RelayScrambleSheet.wrappedFormula(formula, columns: 10) == "R++ D--\nR++ D++ U'\nR-- D++ U")
        #expect(RelayScrambleSheet.wrappedFormula(formula, columns: 50) == formula)
    }

    @Test func relayScrambleBatch() async throws {
        let range = RelayScrambles(project: .interval(2, 7), generate: { $0 })
        #expect((0..<range.count).map(range.event) == ["222", "333", "444", "555", "666", "777"])
        let batch = RelayScrambles(project: .repeated("333.lsll", 100), generate: { $0 })
        batch.prioritize(99)
        await batch.preload().value
        #expect(batch.algorithms[99] == "333.lsll")
        #expect(batch.algorithms.count == 100)
    }

    @Test func sharedVoiceMigrationPreservesSwitchesAndSubsequentChoices() async throws {
        try await withFixture { fixture in
            let defaults = fixture.defaults
            defaults.set("male", forKey: TimerModel.inspectionVoiceKey)
            defaults.set("female", forKey: MultiBlind.voiceKey)
            InspectionVoice.migrate(in: defaults)
            #expect(InspectionVoice.selected(in: defaults) == .male)
            #expect(defaults.bool(forKey: InspectionVoice.inspectionEnabledKey))
            #expect(defaults.bool(forKey: InspectionVoice.multiBlindEnabledKey))

            defaults.set("female", forKey: InspectionVoice.voiceKey)
            defaults.set(false, forKey: InspectionVoice.multiBlindEnabledKey)
            InspectionVoice.migrate(in: defaults)
            #expect(InspectionVoice.selected(in: defaults) == .female)
            #expect(!defaults.bool(forKey: InspectionVoice.multiBlindEnabledKey))
        }
    }

    @Test func sharedVoiceIsUsedForBothTimers() async throws {
        try await withFixture { fixture in
            let defaults = fixture.defaults
            defaults.set(true, forKey: TimerModel.inspectionKey)
            defaults.set(true, forKey: InspectionVoice.inspectionEnabledKey)
            defaults.set(true, forKey: InspectionVoice.multiBlindEnabledKey)
            defaults.set("male", forKey: InspectionVoice.voiceKey)
            var clips: [String] = []
            var clock = ContinuousClock.now
            let model = TimerModel(storage: fixture.storage, defaults: defaults, now: { clock },
                                   reminders: MultiBlindVoice(announce: { clips.append($0) }, cancel: {}),
                                   loadInspectionPlayer: { clips.append($0); return nil },
                                   onInspectionAudioFailure: { _ in },
                                   generateRelayAlgorithm: { _ in "R U" },
                                   generateScramble: { _ in Scramble(algorithm: "R", svg: "") })
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            model.cancelTimerPreparation()
            model.eventSelection = MultiBlind.event
            model.refresh()
            model.activateAccessibleTimer()
            clock += .seconds(600)
            model.checkMultiBlindTime()
            model.setTimerSceneActive(false)
            let prefix = AppLanguage.saved.audioPrefix + "-male-"
            #expect(clips == ["8", "12", "multi-10"].map { prefix + $0 })
        }
    }

    @Test func timerVoiceClipsDecode() throws {
        for language in AppLanguage.allCases {
            for voice in InspectionVoice.allCases where voice != .off {
                let prefix = language.audioPrefix
                let inspection = [8, 12].map { "\(prefix)-\(voice.rawValue)-\($0)" }
                let multiBlind = stride(from: 10, through: 60, by: 10).map {
                    MultiBlindVoice.clip(minutes: $0, voice: voice, language: language)
                }
                for name in inspection + multiBlind {
                    let player = try #require(try TimerModel.bundledInspectionPlayer(name))
                    #expect(player.format.sampleRate == 24_000)
                    #expect(player.numberOfChannels == 1)
                    #expect(player.duration > 0.5 && player.duration < 5)
                }
            }
        }
    }

    @Test(arguments: [nil, InspectionVoice.male, .off])
    func multiBlindRemindersOnlyAnnounceOncePerMilestone(voice: InspectionVoice?) async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            fixture.defaults.set(voice?.rawValue, forKey: MultiBlind.voiceKey)
            var prompts: [String] = []
            let model = TimerModel(storage: fixture.storage, defaults: fixture.defaults, now: { clock },
                                   reminders: MultiBlindVoice(announce: { prompts.append($0) }, cancel: {}),
                                   generateRelayAlgorithm: { _ in "R U" })
            model.eventSelection = MultiBlind.event
            model.refresh()
            model.activateAccessibleTimer()
            for minute in 1...60 {
                clock += .seconds(60)
                model.checkMultiBlindTime()
                model.checkMultiBlindTime()
                #expect(prompts.count == (voice == .off ? 0 : minute / 10))
            }
            let expected = [10, 20, 30, 40, 50, 60].map {
                MultiBlindVoice.clip(minutes: $0, voice: voice ?? .female, language: .saved)
            }
            #expect(prompts == (voice == .off ? [] : expected))
            #expect(model.draft?.seconds == 3600)
        }
    }

    @Test func multiBlindLifecycle() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            fixture.defaults.set(InspectionVoice.off.rawValue, forKey: MultiBlind.voiceKey)
            let model = fixture.model(now: { clock })
            model.eventSelection = MultiBlind.event
            model.refresh()
            #expect(!model.usesInspection)
            let batch = try #require(model.relayScrambles)
            await batch.preload().value
            let first = batch.algorithms[0]
            #expect(first?.hasPrefix("333bld:") == true)
            model.resizeBatch(2)
            model.resizeBatch(100)
            #expect(batch.algorithms[0] == first)
            model.activateAccessibleTimer()
            clock += .seconds(600)
            model.checkMultiBlindTime()
            #expect(model.started != nil)
            clock += .seconds(3010)
            model.checkMultiBlindTime()
            #expect(model.started == nil)
            #expect(model.draft?.seconds == 3600)
            #expect(model.solves.isEmpty)
            model.discardDraft()
            #expect(model.relayScrambles === batch)
            model.activateAccessibleTimer()
            clock += .milliseconds(2732999)
            model.activateAccessibleTimer()
            #expect(!model.saveDraft(solved: 101))
            #expect(model.saveDraft(solved: 80))
            try await waitUntil { model.lastSolve != nil }
            let solve = try #require(model.lastSolve)
            #expect(solve.seconds == 2732.999)
            #expect(solve.resultText == "80/100 45:32")
            #expect(RelayScrambles(solve: solve)?.algorithms == batch.algorithms)
            #expect(model.editMultiBlind(solve.id, solved: 49, penalties: 0))
            let restored = fixture.model()
            #expect(restored.attempts == 100)
            #expect(restored.solves.first?.seconds == 2732.999)
            #expect(restored.solves.first?.penalty == .dnf)
            #expect(restored.solves.first?.batchText == solve.batchText)
            model.resizeBatch(4)
            let context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 3600001, penalty: nil, context: context) != nil)
            #expect(model.saveManualSolve(milliseconds: 20000, penalty: nil, context: context) == nil)
            #expect(!model.saveDraft(solved: 2, penalties: 5))
            #expect(model.saveDraft(solved: 2, penalties: 4))
            try await waitUntil { model.groupSolves.count == 2 }
            let latest = try #require(model.lastSolve)
            #expect(latest.resultText == "2/4 0:28")
            #expect(!model.editMultiBlind(latest.id, solved: 2, penalties: 5))
            #expect(model.editMultiBlind(latest.id, solved: 2, penalties: 0))
            #expect(model.lastSolve?.resultText == "2/4 0:20")
            #expect(model.editMultiBlind(solve.id, solved: 51, penalties: 0))
            let reader = model.resultsPersistence.reader(for: ResultsGroupKey(solve))
            let page = try await reader.page(offset: 0, limit: 2, includesDNF: false)
            #expect(page.bestID == solve.id)
            #expect(page.worstID == model.lastSolve?.id)
        }
    }

    @Test func multiBlindPenaltiesPreserveTimeAndRankByAdjustedTime() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.eventSelection = MultiBlind.event
            model.refresh()
            model.resizeBatch(10)
            for (seconds, penalties) in [(3600, 0), (3597, 2)] {
                let context = try #require(model.manualSolveContext())
                #expect(model.saveManualSolve(milliseconds: seconds * 1000, penalty: nil, context: context) == nil)
                #expect(!model.saveDraft(solved: 8, penalties: -1))
                #expect(model.saveDraft(solved: 8, penalties: penalties))
                try await waitUntil { model.lastSolve?.seconds == Double(seconds) }
            }
            let latest = try #require(model.lastSolve)
            let first = try #require(model.solves.last)
            #expect(first.multiBlind?.penalties == 0)
            #expect(latest.resultText == "8/10 60:01")
            #expect(latest.resultSeconds == 3601)
            #expect(model.lastSolveCelebration == nil)
            let reader = model.resultsPersistence.reader(for: ResultsGroupKey(latest))
            let page = try await reader.page(offset: 0, limit: 2, includesDNF: false)
            #expect(page.bestID == first.id)
            #expect(page.worstID == latest.id)
            #expect(model.editMultiBlind(first.id, solved: 8, penalties: 2))
            let reloaded = fixture.model()
            let edited = try #require(reloaded.solves.first { $0.id == first.id })
            #expect(edited.resultText == "8/10 60:04")
            #expect(edited.seconds == 3600)
            #expect(edited.batchText == first.batchText)
            #expect(MultiBlind.better(latest, edited))
            #expect(model.editMultiBlind(latest.id, solved: 8, penalties: 1))
            #expect(model.lastSolve?.resultText == "8/10 59:59")
            #expect(model.editMultiBlind(latest.id, solved: 8, penalties: 0))
            #expect(model.lastSolve?.resultSeconds == 3597)
        }
    }

    @Test func multiBlindRanksWholeSecondsAndPersistsManualMilliseconds() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.eventSelection = MultiBlind.event
            model.refresh()
            for (attempts, solved, milliseconds, penalties) in [(6, 6, 20999, 0), (10, 8, 18001, 1)] {
                model.resizeBatch(attempts)
                let context = try #require(model.manualSolveContext())
                #expect(model.saveManualSolve(milliseconds: milliseconds, penalty: nil, context: context) == nil)
                #expect(model.saveDraft(solved: solved, penalties: penalties))
                try await waitUntil { model.lastSolve?.multiBlind?.attempted == attempts }
            }
            let restored = fixture.model()
            let first = try #require(restored.solves.last)
            let latest = try #require(restored.solves.first)
            #expect(first.seconds == 20.999)
            #expect(latest.seconds == 18.001)
            #expect(latest.resultText == "8/10 0:20")
            #expect(MultiBlind.better(first, latest))
            #expect(model.lastSolveCelebration == nil)
            let reader = restored.resultsPersistence.reader(for: ResultsGroupKey(first))
            let page = try await reader.page(offset: 0, limit: 2, includesDNF: false)
            #expect(page.bestID == first.id)
            #expect(page.worstID == latest.id)
        }
    }

    @Test func multiBlindLeaderboardUsesCompetitionRanksAndIncludesTwelfthPlaceTies() {
        func solve(_ header: String, _ time: Double) -> Solve {
            Solve(seconds: time, event: MultiBlind.event, scramble: header + "\nR U")
        }
        var solves = [solve("1/2", 1), solve("2/5", 2), solve("8/10", 100), solve("6/6:1", 98.9),
                      solve("6/6", 100.1), solve("9/12", 99), solve("2/4", 1)]
        var rows = MultiBlind.leaderboard(solves.compactMap(MultiBlind.Entry.init))
        #expect(rows.map(\.rank) == [1, 2, 2, 4, 5])
        #expect(rows.map(\.ratio) == ["9/12", "6/6", "6/6", "8/10", "2/4"])
        solves += (1...8).map { solve("5/5", Double($0)) }
        solves.append(solve("5/5", 8.9))
        rows = MultiBlind.leaderboard(solves.compactMap(MultiBlind.Entry.init))
        #expect(rows.count == 13)
        #expect(rows.suffix(2).map(\.rank) == [12, 12])
        #expect(MultiBlind.leaderboard([]).isEmpty)
    }

    @Test func multiBlindScoring() {
        #expect(MultiBlind(solved: 1, attempted: 2).penalty == .dnf)
        #expect(MultiBlind(solved: 2, attempted: 4).penalty == nil)
        func solve(_ score: String, _ seconds: Double) -> Solve {
            Solve(seconds: seconds, event: MultiBlind.event, scramble: score + "\nR U")
        }
        let best = solve("8/10", 200)
        #expect(MultiBlind.better(best, solve("5/5", 20)))
        #expect(MultiBlind.better(best, solve("6/6", 201)))
        #expect(MultiBlind.better(best, solve("9/12", 200)))
        #expect(SolveCelebration(solve: best, history: [solve("5/5", 20)])?.crownKind == .single)
    }

    @Test func timerDeletionStepsThroughOnlyTheCurrentGroup() async throws {
        try await withFixture { fixture in
            let prior = Solve(seconds: 10, event: "333", scramble: "R", date: .distantPast, penalty: .plusTwo)
            let other = Solve(seconds: 8, event: "222", scramble: "U")
            try JSONEncoder().encode([other, prior]).write(to: fixture.legacyStorage)
            fixture.defaults.set(SolveConfirmationMode.clean.rawValue, forKey: TimerModel.confirmationKey)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            model.activateAccessibleTimer()
            try await waitForGeneration(model)
            #expect(model.unconfirmedSolve == nil)
            let latest = try #require(model.lastSolve)
            let scramble = model.scramble?.algorithm
            model.deleteTimerSolve(latest.id)
            #expect(model.lastSolve?.resultText == "12.000+")
            #expect(model.takeAutomaticCelebration() == nil)
            model.togglePenalty(.dnf)
            #expect(model.lastSolve?.penalty == .dnf)
            model.deleteTimerSolve(prior.id)
            #expect(model.lastSolve == nil)
            #expect(model.solves.map(\.id) == [other.id])
            #expect(model.scramble?.algorithm == scramble)
        }
    }

    @Test func confirmationChangeUsesSettingsEvent() {
        let event = ProductEvent.featureUsed(.settingChanged(from: .solveConfirmation(.auto), to: .solveConfirmation(.ask)))
        #expect(event.name == "feature_used")
        #expect(event.fields == ["feature": "settings", "action": "change", "setting": "solve_confirmation",
                                 "previous_value": "auto_save", "setting_value": "prompt"])
    }

    @Test func confirmationDefersSavingAndCelebrationUntilDecision() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.confirmationKey)
            fixture.defaults.set(false, forKey: TimerModel.inspectionKey)
            var clock = ContinuousClock.now
            var events: [ProductEvent] = []
            let model = fixture.model(now: { clock }, recordProductEvent: { events.append($0) })
            model.refresh()
            try await waitForGeneration(model)
            let scramble = model.scramble?.algorithm
            model.activateAccessibleTimer()
            clock = clock.advanced(by: .seconds(10))
            model.activateAccessibleTimer()
            let pending = try #require(model.unconfirmedSolve)
            #expect(events.isEmpty)
            #expect(pending.scramble == scramble)
            #expect(model.solves.isEmpty)
            #expect(fixture.model().solves.isEmpty)
            #expect(model.takeAutomaticCelebration() == nil)
            model.activateAccessibleTimer()
            #expect(model.started == nil)
            model.confirmSolve(penalty: .plusTwo)
            model.confirmSolve(penalty: .dnf)
            #expect(events == [.solveSaved(project: model.event, entryMethod: .timer)])
            #expect(model.unconfirmedSolve == nil)
            #expect(model.lastSolve?.resultSeconds == 12)
            #expect(model.takeAutomaticCelebration()?.solveID == pending.id)
            #expect(fixture.model().solves.map(\.id) == [pending.id])
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            model.activateAccessibleTimer()
            model.discardUnconfirmedSolve()
            try await waitForGeneration(model)
            #expect(model.lastSolve?.id == pending.id)
            #expect(events == [.solveSaved(project: model.event, entryMethod: .timer)])
            #expect(model.solves.count == 1)
            #expect(model.takeAutomaticCelebration() == nil)
        }
    }

    @Test func confirmationPreservesInspectionPenalty() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.confirmationKey)
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            var clock = ContinuousClock.now
            let model = fixture.model(now: { clock })
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            clock = clock.advanced(by: .seconds(17))
            model.activateAccessibleTimer()
            clock = clock.advanced(by: .seconds(8))
            model.activateAccessibleTimer()
            let pending = try #require(model.unconfirmedSolve)
            #expect(pending.penalty == .dnf)
            model.confirmSolve(penalty: pending.penalty)
            #expect(model.lastSolve?.penalty == .dnf)
            #expect(model.takeAutomaticCelebration() == nil)
        }
    }

    @Test func confirmationKeepsPendingSolveAfterWriteFailure() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.confirmationKey)
            var events: [ProductEvent] = []
            let model = fixture.model(recordProductEvent: { events.append($0) })
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            model.activateAccessibleTimer()
            let pending = try #require(model.unconfirmedSolve)
            try FileManager.default.removeItem(at: fixture.directory)
            model.confirmSolve(penalty: nil)
            #expect(events.isEmpty)
            #expect(model.error != nil)
            #expect(model.unconfirmedSolve == pending)
            #expect(model.solves.isEmpty)
        }
    }

    @Test func relayConfirmationPreservesBatchAndTime() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.confirmationKey)
            let model = fixture.model()
            model.selectRelay(.repeated("333", 3))
            let batch = try #require(model.relayScrambles)
            model.activateAccessibleTimer()
            model.activateAccessibleTimer()
            let pending = try #require(model.unconfirmedSolve)
            #expect(model.solves.isEmpty)
            model.confirmSolve(penalty: .plusTwo)
            try await waitUntil { model.lastSolve != nil }
            let saved = try #require(model.lastSolve)
            #expect(saved.id == pending.id)
            #expect(saved.date == pending.date)
            #expect(saved.penalty == .plusTwo)
            #expect(RelayScrambles(solve: saved)?.algorithms == batch.algorithms)
        }
    }

    @Test func relayTimesWithoutOpeningAndPersistsAllScrambles() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            let model = fixture.model(now: { clock })
            model.selectRelay(.repeated("333", 100))
            let batch = try #require(model.relayScrambles)
            #expect(batch.algorithms.isEmpty)
            model.press(.touch, delayTenths: 0)
            model.release(.touch)
            #expect(model.started != nil)
            clock = clock.advanced(by: .seconds(3_620))
            model.press(.touch, delayTenths: 0)
            #expect(model.pendingRelay?.seconds == 3_620)
            model.activateAccessibleTimer()
            #expect(model.started == nil)
            try await waitUntil { model.lastSolve != nil }
            let solve = try #require(fixture.model().solves.first)
            #expect(solve.seconds == 3_620)
            #expect(solve.groupID == model.currentGroup?.id)
            let history = try #require(RelayScrambles(solve: solve))
            #expect(history.algorithms.count == 100)
            #expect(history.algorithms == batch.algorithms)
            let next = try #require(model.relayScrambles)
            #expect(next !== batch)
            try await waitUntil { next.algorithms.count == 100 }
            model.togglePenalty(.plusTwo)
            #expect(model.relayScrambles === next)
        }
    }

    @Test func relayAtTimeLimitKeepsEveryScrambleAndInspectionPenalty() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            let model = fixture.model(now: { clock })
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            model.selectRelay(.interval(2, 4))
            model.activateAccessibleTimer()
            clock += .seconds(16)
            model.activateAccessibleTimer()
            model.setTimerSceneActive(false)
            clock += .seconds(36_001)
            model.setTimerSceneActive(true)
            #expect(model.started == nil)
            try await waitUntil { model.lastSolve != nil }
            let solve = try #require(fixture.model().solves.first)
            #expect(solve.seconds == 35_999.999)
            #expect(solve.penalty == .plusTwo)
            #expect(RelayScrambles(solve: solve)?.algorithms.count == 3)
        }
    }

    @Test func relayUsesBaseInspectionAndKeepsBatchOnInterruption() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            model.mode = .training
            model.selectRelay(.interval(2, 7))
            let batch = model.relayScrambles
            model.activateAccessibleTimer()
            #expect(model.inspectionStarted != nil)
            model.activateAccessibleTimer()
            #expect(model.started != nil)
            let start = model.started
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            #expect(model.started == start)
            #expect(model.relayScrambles === batch)
            #expect(model.solves.isEmpty)
            model.activateAccessibleTimer()
            try await waitUntil { model.lastSolve != nil }
            model.mode = .standard
            model.selectRelay(.repeated("333.lsll", 5))
            #expect(!model.usesInspection)
            fixture.defaults.set(true, forKey: TimerModel.trainingInspectionKey)
            #expect(model.usesInspection)
            for blind in ["333bld", "444bld", "555bld"] {
                model.selectRelay(.repeated(blind, 3))
                #expect(!model.usesInspection)
            }
        }
    }

    @Test func relayManualSaveRetriesOnlyFailedRows() async throws {
        actor Generator {
            var attempts = 0
            func generate(_ event: String) throws -> String {
                if event == "333" {
                    attempts += 1
                    if attempts == 1 { throw CancellationError() }
                }
                return event + "\nU'"
            }
        }
        try await withFixture { fixture in
            let generator = Generator()
            let model = TimerModel(storage: fixture.storage, defaults: fixture.defaults,
                                   generateRelayAlgorithm: { try await generator.generate($0) })
            model.selectRelay(.interval(2, 4))
            let context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 35_999_999, penalty: nil, context: context) == nil)
            try await waitUntil { model.relaySaveError != nil }
            #expect(model.solves.isEmpty)
            let id = model.pendingRelay?.id
            model.retryRelaySave()
            try await waitUntil { model.lastSolve != nil }
            #expect(model.lastSolve?.id == id)
            #expect(model.lastSolve?.resultText == "9:59:59.999")
            #expect(model.lastSolve?.scramble == "222\nU'\n\n333\nU'\n\n444\nU'")
            #expect(model.saveManualSolve(milliseconds: 10, penalty: nil, context: context) != nil)
        }
    }

    @Test func relaySummaryFollowsCurrentGroup() async throws {
        try await withFixture { fixture in
            let relay = RelayProject.interval(2, 7)
            let solve = Solve(seconds: 120, event: relay.eventID, scramble: "R U")
            try JSONEncoder().encode([solve]).write(to: fixture.legacyStorage)
            let model = fixture.model()
            model.selectRelay(relay)
            let original = try #require(model.currentGroup)
            #expect(model.hasSolvesInCurrentGroup)
            #expect(model.saveGroup(name: "Empty", isDefault: false))
            #expect(!model.hasSolvesInCurrentGroup)
            model.selectGroup(original.id)
            #expect(model.hasSolvesInCurrentGroup)
        }
    }

    @Test func relayGroupSelection() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            try await waitForPrefetch(model)
            let standard = model.currentGroup
            let relay = RelayProject.repeated("333", 5)
            model.selectRelay(relay)
            #expect(model.scramble == nil && model.nextScramble == nil && !model.busy)
            #expect(model.currentGroup?.event == relay.eventID)
            #expect(model.saveGroup(name: "Practice", isDefault: false))
            let practice = try #require(model.currentGroup)
            for other in [RelayProject.repeated("333", 10), .interval(2, 7), .repeated("333.lsll", 5)] {
                model.selectRelay(other)
                #expect(model.eventGroups.count == 1)
                #expect(model.currentGroup?.event == other.eventID)
            }
            model.selectRelay(relay)
            #expect(model.currentGroup?.id == practice.id)
            model.eventSelection = model.standardEvent
            model.refresh()
            try await waitForGeneration(model)
            #expect(model.currentGroup?.id == standard?.id)
            #expect(model.scramble != nil)
            let reopened = fixture.model()
            reopened.selectRelay(relay)
            #expect(reopened.currentGroup?.id == practice.id)
            #expect(reopened.deleteGroup(practice.id))
            reopened.selectRelay(.interval(2, 7))
            reopened.selectRelay(relay)
            #expect(reopened.currentGroup?.isDefault == true)
        }
    }

    @Test
    func manualEntrySkipsInspectionAndSavesTheCurrentScramble() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(SolveEntryMethod.manual.rawValue, forKey: TimerModel.entryMethodKey)
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())
            model.press(.touch, delayTenths: 0)
            model.release(.touch)
            model.activateAccessibleTimer()
            #expect(model.started == nil)
            #expect(model.inspectionStarted == nil)
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: .plusTwo, context: context) == nil)
            #expect(model.lastSolve?.resultText == "14.345+")
            #expect(model.lastSavedTimedSolveID == nil)
            #expect(model.lastSolve?.scramble == context.scramble)
            #expect(model.lastSolve?.groupID == context.groupID)
            try await waitForGeneration(model)
            #expect(model.scramble?.algorithm != context.scramble)
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: context) != nil)
            let next = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: nil, penalty: .dnf, context: next) == nil)
            #expect(model.lastSolve?.resultText == "DNF")
            let dnf = try #require(model.lastSolve)
            #expect(!dnf.allowsPenaltyChange)
            #expect(!model.setPenalty(.plusTwo, for: dnf.id))
            #expect(!model.setPenalty(nil, for: dnf.id))
            #expect(!model.togglePenalty(.dnf, for: dnf.id))
            #expect(fixture.model().solves.first?.penalty == .dnf)
            #expect(fixture.model().solves.count == 2)
        }
    }

    @Test
    func failedManualSaveKeepsTheScrambleForRetry() async throws {
        try await withFixture { fixture in
            fixture.defaults.set(SolveEntryMethod.manual.rawValue, forKey: TimerModel.entryMethodKey)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())
            try FileManager.default.createDirectory(at: fixture.storage, withIntermediateDirectories: false)
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: context) != nil)
            #expect(model.solves.isEmpty)
            #expect(model.scramble?.algorithm == context.scramble)
            try FileManager.default.removeItem(at: fixture.storage)
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: context) == nil)
            #expect(model.solves.count == 1)
        }
    }

    @Test
    func inlineHintsCoverStandardSmallPuzzles() async throws {
        let cases: [(String, String, [AssistMethod], [String])] = [
            ("222", "R U F", [.cubeFace, .cubeLayer], ["D", "U", "L", "R", "F", "B"]),
            ("skewb", "R U B", [.skewbFace], ["U", "R", "F", "D", "L", "B"]),
            ("pyram", "R U L", [.pyraminxV], ["D", "L", "R", "F"]),
            ("sq1", "(1,0) / (0,3) /", [.shapeFTM, .shapeTwist], ["shape"])
        ]
        for (event, algorithm, methods, targets) in cases {
            #expect(AssistMethod.inlineMethods(for: event) == methods)
            for method in methods {
                let results = try await Engine.assistSolutions(event: event, method: method, algorithm: algorithm)
                #expect(results.map(\.target) == targets)
                #expect(results.allSatisfy { $0.setupRotation.isEmpty })
            }
        }
        for event in ["333", "333oh"] {
            #expect(AssistMethod.inlineMethods(for: event) == [.cross, .xcross, .eoline, .eofc, .rouxFirst])
            let filtered = try await Engine.assistSolutions(event: event, method: .xcross, algorithm: "R U F",
                                                            directions: ["U", "D"])
            #expect(filtered.map(\.target) == ["U", "D"])
        }
        for event in ["333bld", "333fm", "333.easy_cross", "222.cll", "444"] {
            #expect(AssistMethod.inlineMethods(for: event) == nil)
        }
    }

    @Test
    func inlineRouxKeepsBottomAndPanelTargetsSeparate() async throws {
        for event in ["333", "333oh"] {
            var draft = InlineAssistSelection(event: event)
            draft.methodID = AssistMethod.rouxFirst.rawValue
            #expect(draft.usesBottomFace)
            for face in draft.order {
                draft.bottomFace = face
                let saved = InlineAssistSelection(event: event, saved: draft.encoded)
                let results = try await Engine.assistSolutions(event: event, method: .rouxFirst,
                                                               algorithm: "R U F", directions: saved.targets.map(\.id))
                #expect(Set(results.map(\.target)).count == 4)
                #expect(results.allSatisfy { $0.target.hasSuffix(face) })
            }
            let panel = try await Engine.assistSolutions(event: event, method: .rouxFirst, algorithm: "R U F")
            #expect(panel.count == 8)
        }
    }

    @Test
    func inlineEOUsesTwoAxesPerBottom() async throws {
        for event in ["333", "333oh"] {
            var draft = InlineAssistSelection(event: event, saved: #"{"methodID":"cross","order":["D","U","L","R","F","B"],"selected":["U","L"]}"#)
            #expect(draft.bottom == "D")
            for method in [AssistMethod.eoline, .eofc] {
                draft.methodID = method.rawValue
                for face in draft.order {
                    draft.bottomFace = face
                    let saved = InlineAssistSelection(event: event, saved: draft.encoded)
                    #expect(saved.bottom == face)
                    let ids = saved.targets.map(\.id)
                    #expect(ids.count == 2)
                    let results = try await Engine.assistSolutions(event: event, method: method, algorithm: "R U F",
                                                                   directions: ids)
                    #expect(results.map(\.target) == ids)
                    #expect(results.last?.setupRotation.hasSuffix("y") == true)
                }
            }
            draft.methodID = "xcross"
            #expect(draft.targets.map(\.id) == ["U", "L"])
        }
    }

    @Test
    func inlineFaceColorsPreserveTargets() {
        let legacy = #"{"methodID":"cross","order":["D","U","L","R","F","B"],"selected":["U","L"]}"#
        var draft = InlineAssistSelection(event: "333", saved: legacy)
        #expect(!draft.useFaceColors)
        draft.useFaceColors = true
        let saved = InlineAssistSelection(event: "333", saved: draft.encoded)
        #expect(saved.useFaceColors)
        #expect(saved.targets.map(\.id) == ["U", "L"])
        #expect(PuzzlePalettes().faceColor("U", event: "333") == Color(.sRGB, red: 1, green: 1, blue: 1))
        #expect(PuzzlePalettes().faceColor("R", event: "333") == Color(.sRGB, red: 1, green: 0, blue: 0))
        #expect(PuzzlePalettes().faceColor("R", event: "skewb") == Color(.sRGB, red: 0, green: 0, blue: 1))
        #expect(PuzzlePalettes().faceColor("L", event: "pyram") == Color(.sRGB, red: 1, green: 0, blue: 0))
    }

    @Test
    func inlineSelectionKeepsOrderWhenDisabled() {
        var draft = InlineAssistSelection(event: "333")
        #expect(draft.method == nil)
        draft.methodID = "cross"
        draft.selected = []
        #expect(!draft.canSave)
        draft.order.swapAt(0, 1)
        draft.selected = ["D", "U"]
        #expect(draft.canSave)
        draft.methodID = nil
        let saved = InlineAssistSelection(event: "333", saved: draft.encoded)
        #expect(saved.targets.map(\.id) == ["U", "D"])
        #expect(saved.method == nil)
        draft.methodID = "xcross"
        #expect(InlineAssistSelection(event: "222", saved: draft.encoded).method == nil)
        var shape = InlineAssistSelection(event: "sq1")
        shape.methodID = AssistMethod.shapeFTM.rawValue
        #expect(shape.canSave && shape.targets.isEmpty)
    }

    @Test
    func panelMethodsFollowEventAndDisplayOrder() {
        let speed: [AssistMethod] = [.cross, .xcross, .eoline, .eofc, .rouxFirst, .petrusFirst,
                                     .cfopF2L, .zzF2L, .rouxStages, .petrusStages]
        for event in ["333", "333oh"] {
            #expect(AssistMethod.available(for: event) == speed)
            #expect(AssistMethod.inlineMethods(for: event) == [.cross, .xcross, .eoline, .eofc, .rouxFirst])
        }
        #expect(AssistMethod.available(for: "333fm") == [.block, .petrusFirst, .petrusStages, .eoDr])
        #expect(AssistMethod.available(for: "333bld").isEmpty)
        #expect(AssistMethod.available(for: MultiBlind.event).isEmpty)
    }

    @Test
    func trainingHintsMatchThePracticedStage() async throws {
        #expect(AssistMethod.available(for: "333.easy_cross") == [.cross])
        #expect(AssistMethod.available(for: "333.easy_xcross") == [.xcross])
        #expect(AssistMethod.available(for: "333.f2l") == [.cfopF2L])
        #expect(AssistMethod.available(for: "333.pll").isEmpty)
        #expect(AssistMethod.available(for: "222.cll").isEmpty)

        for (event, method) in [("333.easy_cross", AssistMethod.cross), ("333.easy_xcross", .xcross)] {
            let solutions = try await Engine.assistSolutions(event: event, method: method, algorithm: "R U F")
            #expect(solutions.map(\.target) == ["D"])
            #expect(solutions.first?.setupRotation == "")
        }

        let scramble = "L' B U D F2 D2 B D' R B2 U B2 D' L2 U' R2 B2 D' L2 B2 D'"
        let f2l = try await Engine.assistSolutions(event: "333.f2l", method: .cfopF2L, algorithm: scramble)
        #expect(f2l.map(\.target) == ["F2L-1", "F2L-2", "F2L-3", "F2L-4"])

        let standard = try await Engine.assistSolutions(event: "333", method: .cfopF2L, algorithm: scramble)
        #expect(standard.first?.target == "Cross")
        #expect(standard.first?.solution == "")
    }

    @Test
    func formulaHintPreferencesAreScopedToEventGroupAndMethod() async throws {
        try await withFixture { fixture in
            let preferences = AssistPreferences(event: "333", groupID: "practice", defaults: fixture.defaults)
            let otherGroup = AssistPreferences(event: "333", groupID: "speed", defaults: fixture.defaults)
            let otherEvent = AssistPreferences(event: "333oh", groupID: "practice", defaults: fixture.defaults)
            let methods = AssistMethod.available(for: "333")
            preferences.saveMethod(.xcross)
            #expect(preferences.selectedMethod(from: methods) == .xcross)
            #expect(preferences.selectedMethod(from: [.cross]) == .cross)
            #expect(otherGroup.selectedMethod(from: methods) == .cross)
            #expect(otherEvent.selectedMethod(from: methods) == .cross)

            func solution(_ target: String, formula: String = "R") -> AssistSolution {
                AssistSolution(target: target, targetLabel: target, setupRotation: "", solution: formula, metric: nil)
            }
            preferences.saveOrder([solution("U"), solution("D"), solution("L")], for: .xcross)
            let next = [solution("D"), solution("U", formula: "F"), solution("R")]
            let restored = preferences.ordered(next, for: .xcross)
            #expect(restored.map(\.id) == ["U", "D", "R"])
            #expect(restored.first?.solution == "F")
            #expect(preferences.ordered(next, for: .cross).map(\.id) == ["D", "U", "R"])
            #expect(otherGroup.ordered(next, for: .xcross).map(\.id) == ["D", "U", "R"])
            #expect(otherEvent.ordered(next, for: .xcross).map(\.id) == ["D", "U", "R"])

            preferences.saveOrder([solution("U"), solution("D")], for: .cfopF2L)
            #expect(preferences.ordered(next, for: .cfopF2L).map(\.id) == ["D", "U", "R"])
        }
    }

    @Test(arguments: [0, 1])
    func settledHoldFeedbackFiresWhilePressing(delayTenths: Int) async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)

            var feedbackCount = 0
            model.press(.touch, delayTenths: delayTenths) {
                #expect(model.hasSettledPress)
                #expect(model.started == nil)
                feedbackCount += 1
            }

            #expect(model.isPressing)
            #expect(model.isReady == (delayTenths == 0))
            #expect(!model.hasSettledPress)
            try await waitUntil { model.isReady }
            #expect(model.isPressing)
            try await waitUntil { model.hasSettledPress }
            #expect(feedbackCount == 1)
            model.release(.touch)
            #expect(model.started != nil)
            #expect(!model.isPressing)
            #expect(feedbackCount == 1)
        }
    }

    @Test func pressColorFollowsDelayAndReadiness() async throws {
        try await withFixture { fixture in
            let colors = TimerPressColors(digits: Color(faceRGB: 0xff0000), scheme: .light)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            model.press(.touch, delayTenths: 0, minimumHold: .milliseconds(250))
            #expect(ContentView.pressColor(for: model, delayTenths: 0, colors: colors) == nil)
            try await waitUntil { model.isReady }
            #expect(ContentView.pressColor(for: model, delayTenths: 0, colors: colors) == colors.ready)
            model.cancelPress()

            model.press(.touch, delayTenths: 3, minimumHold: .milliseconds(250))
            #expect(ContentView.pressColor(for: model, delayTenths: 3, colors: colors) == colors.holding)
            model.cancelPress()

            model.press(.touch, delayTenths: 0)
            #expect(ContentView.pressColor(for: model, delayTenths: 0, colors: colors) == colors.ready)
            model.cancelPress()
        }
    }

    @Test(arguments: [false, true])
    func readyTouchTakesPriorityOverTheLastSolveAction(usesInspection: Bool) async throws {
        try await withFixture { fixture in
            fixture.defaults.set(usesInspection, forKey: TimerModel.inspectionKey)
            var now = ContinuousClock.now
            let model = fixture.model(now: { now })
            model.refresh()
            try await waitForGeneration(model)
            let context = try #require(model.manualSolveContext())
            #expect(model.saveManualSolve(milliseconds: 12_345, penalty: nil, context: context) == nil)
            try await waitForGeneration(model)
            let solveID = try #require(model.lastSolve?.id)

            #expect(model.canPerformPostSolveAction(for: solveID))
            model.press(.touch, delayTenths: 0, minimumHold: .milliseconds(250))
            now = now.advanced(by: .milliseconds(249))
            #expect(model.canPerformPostSolveAction(for: solveID))
            now = now.advanced(by: .milliseconds(1))
            #expect(!model.canPerformPostSolveAction(for: solveID))

            model.release(.touch)
            #expect(!model.canPerformPostSolveAction(for: solveID))
            #expect((model.inspectionStarted != nil) == usesInspection)
            #expect((model.started != nil) == !usesInspection)
        }
    }

    @Test(arguments: [14_999, 15_000, 16_999, 17_000])
    func inspectionUsesReleaseTimeAndPersistsPenalty(milliseconds: Int) async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            var now = ContinuousClock.now
            let model = fixture.model(now: { now })
            model.refresh()
            try await waitForGeneration(model)

            model.press(.keyboard, delayTenths: 20)
            #expect(model.isReady)
            #expect(!model.isTouchReady)
            model.cancelPress(.keyboard)

            model.press(.touch, delayTenths: 20)
            #expect(model.isReady)
            #expect(model.isTouchReady)
            #expect(model.inspectionStarted == nil)
            model.release(.touch)
            let inspectionStart = try #require(model.inspectionStarted)
            #expect(inspectionStart == now)
            #expect(model.started == nil)

            model.press(.touch, delayTenths: 0)
            model.cancelPress(.touch)
            model.release(.touch)
            #expect(model.inspectionStarted == inspectionStart)

            now += .milliseconds(milliseconds)
            model.press(.touch, delayTenths: 20)
            #expect(model.isReady)
            model.release(.touch)
            #expect(model.started == now)
            #expect(model.inspectionStarted == nil)

            now += .seconds(3)
            model.press(.touch, delayTenths: 2)
            let solve = try #require(model.lastSolve)
            let expected: SolvePenalty? = switch milliseconds {
            case 15_000, 16_999: .plusTwo
            case 17_000: .dnf
            default: nil
            }
            #expect(solve.seconds == 3)
            #expect(solve.penalty == expected)
            #expect(fixture.model().solves == [solve])
        }
    }

    @Test func inspectionRequiresOptInForTrainingAndExcludesBlindfoldedEvents() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            #expect(!model.usesInspection)
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            #expect(model.usesInspection)

            for event in ["333bld", "444bld", "555bld"] {
                model.standardEvent = event
                #expect(!model.usesInspection)
            }

            model.mode = .training
            #expect(!model.usesInspection)
            fixture.defaults.set(true, forKey: TimerModel.trainingInspectionKey)
            #expect(model.usesInspection)
        }
    }

    @Test(arguments: [TimerInput.touch, .keyboard])
    func inspectionReleaseDoesNotWaitForTheHoldToSettle(_ input: TimerInput) async throws {
        try await withFixture { fixture in
            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)

            model.press(input, delayTenths: 20)
            #expect(model.isReady)
            #expect(!model.hasSettledPress)
            model.release(input)
            #expect(model.inspectionStarted != nil)
            #expect(!model.hasSettledPress)

            model.press(input, delayTenths: 20)
            #expect(model.isReady)
            #expect(!model.hasSettledPress)
            try await waitUntil { model.hasSettledPress }
            model.release(input)
            #expect(model.started != nil)
            #expect(!model.hasSettledPress)
        }
    }

    @Test func holdReleaseAndStopPersistTheOriginalScrambleAndExactTime() async throws {
        try await withFixture { fixture in
            var now = ContinuousClock.now
            let model = fixture.model(now: { now })
            model.refresh()
            try await waitForGeneration(model)
            let original = try #require(model.scramble)
            try await waitForPrefetch(model)
            let prefetched = try #require(model.nextScramble)
            #expect(prefetched.algorithm != original.algorithm)
            #expect(model.saveGroup(name: "Practice", isDefault: false))
            let group = try #require(model.currentGroup)

            model.press(.touch, delayTenths: 2)
            now += .milliseconds(199)
            model.release(.touch)
            #expect(model.started == nil)

            model.press(.keyboard, delayTenths: 2)
            #expect(!model.isReady)
            #expect(!model.isTouchReady)
            now += .milliseconds(200)
            model.release(.touch)
            #expect(model.started == nil)
            model.release(.keyboard)
            #expect(model.started == now)
            now += .milliseconds(12_345)
            model.press(.touch, delayTenths: 2)
            #expect(model.started == nil)
            let solve = try #require(model.lastSolve)
            #expect(model.lastSavedTimedSolveID == solve.id)
            #expect(solve.seconds == 12.345)
            #expect(solve.event == "333")
            #expect(solve.groupID == group.id)
            #expect(solve.scramble == original.algorithm)
            #expect(model.scramble?.algorithm == prefetched.algorithm)
            #expect(model.scramble?.svg == prefetched.svg)
            try await waitForPrefetch(model)
            #expect(model.nextScramble?.algorithm != prefetched.algorithm)
            #expect(fixture.model().solves == [solve])
        }
    }

    @Test func timerStopsOnceAtDisplayLimitAfterSuspension() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            let model = fixture.model(now: { clock })
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            model.setTimerSceneActive(false)
            clock += .seconds(35_999)
            model.setTimerSceneActive(true)
            #expect(model.started != nil)
            model.setTimerSceneActive(false)
            clock += .seconds(60)
            model.setTimerSceneActive(true)
            #expect(model.started == nil)
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            #expect(model.solves.count == 1)
            #expect(model.lastSolve?.seconds == 35_999.999)
        }
    }

    @Test func voiceSessionsMixUntilLastPlaybackEnds() throws {
        let audio = AVAudioSession.sharedInstance()
        let previous = (audio.category, audio.mode, audio.categoryOptions)
        let first = VoicePlaybackSession()
        let second = VoicePlaybackSession()
        defer { first.end(); second.end() }
        try first.activate()
        try first.activate()
        try second.activate()
        first.end()
        #expect(audio.category == .playback)
        #expect(audio.categoryOptions.contains(.mixWithOthers))
        second.end()
        #expect(audio.category == previous.0)
        #expect(audio.mode == previous.1)
        #expect(audio.categoryOptions == previous.2)
    }

    @Test func backgroundCancelsPreparationButPreservesTimedSolveAndPenalty() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            let model = fixture.model(now: { clock })
            model.refresh()
            try await waitForGeneration(model)
            model.press(.touch, delayTenths: 0)
            #expect(model.isReady)
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            model.release(.touch)
            #expect(!model.isReady && model.started == nil)

            fixture.defaults.set(true, forKey: TimerModel.inspectionKey)
            let scramble = model.scramble?.algorithm
            model.activateAccessibleTimer()
            #expect(model.inspectionStarted != nil)
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            #expect(model.inspectionStarted == nil && model.started == nil)
            #expect(model.solves.isEmpty)
            model.activateAccessibleTimer()
            clock += .seconds(16)
            model.activateAccessibleTimer()
            let start = try #require(model.started)
            try await waitForPrefetch(model)
            let prefetched = try #require(model.nextScramble)
            model.setTimerSceneActive(false)
            model.press(.touch, delayTenths: 0)
            clock += .seconds(45)
            model.setTimerSceneActive(true)
            #expect(model.started == start)
            #expect(model.nextScramble?.algorithm == prefetched.algorithm)
            #expect(model.error == nil && model.solves.isEmpty)
            #expect(model.lastSavedTimedSolveID == nil)
            #expect(!FileManager.default.fileExists(atPath: fixture.storage.path))
            clock += .milliseconds(125)
            model.activateAccessibleTimer()
            let solve = try #require(model.lastSolve)
            #expect(solve.seconds == 45.125)
            #expect(solve.scramble == scramble)
            #expect(solve.penalty == .plusTwo)
        }
    }

    @Test func multiBlindBackgroundSkipsElapsedRemindersAndStopsOnceAtLimit() async throws {
        try await withFixture { fixture in
            var clock = ContinuousClock.now
            var prompts: [String] = []
            let model = TimerModel(storage: fixture.storage, defaults: fixture.defaults, now: { clock },
                                   reminders: MultiBlindVoice(announce: { prompts.append($0) }, cancel: {}),
                                   generateRelayAlgorithm: { _ in "R U" })
            model.eventSelection = MultiBlind.event
            model.refresh()
            let batch = try #require(model.relayScrambles)
            model.activateAccessibleTimer()
            let start = try #require(model.started)
            model.setTimerSceneActive(false)
            clock += .seconds(1_350)
            model.checkMultiBlindTime()
            model.setTimerSceneActive(true)
            model.checkMultiBlindTime()
            #expect(prompts.isEmpty && model.started == start)
            clock += .seconds(450)
            model.checkMultiBlindTime()
            #expect(prompts.count == 1 && prompts.first?.hasSuffix("-30") == true)
            model.setTimerSceneActive(false)
            clock += .seconds(2_000)
            model.setTimerSceneActive(true)
            let draft = try #require(model.draft)
            #expect(draft.seconds == 3600 && model.started == nil)
            model.setTimerSceneActive(false)
            model.setTimerSceneActive(true)
            #expect(model.draft?.id == draft.id)
            #expect(model.solves.isEmpty && model.relayScrambles === batch)
            #expect(prompts.count == 2 && prompts.last?.hasSuffix("-60") == true)
            #expect(model.saveDraft(solved: 4, penalties: 2))
            try await waitUntil { model.lastSolve != nil }
            #expect(model.solves.count == 1 && model.lastSolve?.seconds == 3600)
            #expect(model.lastSolve?.resultText == "4/5 60:04")
        }
    }

    @Test func eventSwitchDiscardsPrefetchAndRestoresEachModeSelection() async throws {
        try await withFixture { fixture in
            let model = fixture.model()
            model.refresh()
            try await waitForGeneration(model)
            model.activateAccessibleTimer()
            try await waitForPrefetch(model)
            model.activateAccessibleTimer()

            model.eventSelection = "222"
            model.refresh()
            try await waitForGeneration(model)
            #expect(model.scramble?.algorithm.hasPrefix("222:") == true)
            try await waitForPrefetch(model)
            #expect(model.nextScramble?.algorithm.hasPrefix("222:") == true)
            #expect(model.lastSolve == nil)

            model.mode = .training
            model.eventSelection = "333.oll"
            model.refresh()
            try await waitForGeneration(model)
            #expect(model.scramble?.algorithm.hasPrefix("333.oll:") == true)
            #expect(model.currentGroup?.id == "default:333.oll")

            let reopened = fixture.model()
            #expect(reopened.mode == .training)
            #expect(reopened.event == "333.oll")
            reopened.mode = .standard
            #expect(reopened.event == "222")
        }
    }

    @Test func legacySolvesSurviveGroupEditsMovesAndPenalties() async throws {
        try await withFixture { fixture in
            let first = Solve(seconds: 13.25, event: "333", scramble: "R U", date: Date(timeIntervalSince1970: 100))
            let second = Solve(seconds: 15, event: "333", scramble: "F U", date: Date(timeIntervalSince1970: 90))
            let unrelated = Solve(seconds: 8, event: "222", scramble: "R2", date: Date(timeIntervalSince1970: 80))
            try JSONEncoder().encode([first, second, unrelated]).write(to: fixture.legacyStorage)
            var events: [ProductEvent] = []
            let model = fixture.model(recordProductEvent: { events.append($0) })
            let initial = try #require(model.currentGroup)
            #expect(initial.id == "default:333")
            #expect(AppLanguage.japanese.groupName(initial) == "デフォルト")
            #expect(model.saveGroup(id: initial.id, name: nil, isDefault: true))
            #expect(model.currentGroup?.name == "")
            #expect(!model.saveGroup(name: nil, isDefault: false))
            #expect(model.groupSolves == [first, second])

            #expect(!model.saveGroup(name: "Line\nbreak", isDefault: false))
            #expect(model.saveGroup(name: "  Practice  ", isDefault: true))
            let practice = try #require(model.currentGroup)
            #expect(practice.name == "Practice")
            #expect(AppLanguage.korean.groupName(practice) == "Practice")
            #expect(model.eventGroups.filter(\.isDefault).map(\.id) == [practice.id])
            #expect(!model.deleteGroup(practice.id))
            #expect(!model.reorderGroups([practice.id, practice.id]))
            #expect(model.moveGroup(practice.id, to: initial.id))
            model.selectGroup(initial.id)
            #expect(!model.moveSolves([first.id, unrelated.id], toGroup: practice.id))
            #expect(!model.moveSolve(first.id, toGroup: "default:222"))
            #expect(events == [.featureUsed(.groupCreated), .featureUsed(.groupReordered)])
            #expect(model.moveSolves([first.id, second.id], toGroup: practice.id))
            #expect(events.last == .featureUsed(.resultsMoved(.batch)))
            #expect(model.groupSolves.isEmpty)

            #expect(model.togglePenalty(.plusTwo, for: first.id))
            #expect(model.solves.first?.resultSeconds == 15.25)
            #expect(model.togglePenalty(.dnf, for: first.id))
            #expect(model.solves.first?.resultSeconds == nil)
            #expect(model.togglePenalty(.dnf, for: first.id))
            #expect(model.solves.first?.resultSeconds == first.seconds)

            let reopened = fixture.model(recordProductEvent: { events.append($0) })
            #expect(reopened.eventGroups.map(\.id) == [practice.id, initial.id])
            #expect(reopened.groupSolves.map(\.id) == [first.id, second.id])
            #expect(reopened.groupSolves.first?.scramble == first.scramble)
            #expect(reopened.groupSolves.first?.date == first.date)
            #expect(reopened.moveSolve(first.id, toGroup: initial.id))
            #expect(events.last == .featureUsed(.resultsMoved(.single)))
            #expect(reopened.deleteSolves([second.id]))
            #expect(reopened.saveGroup(id: initial.id, name: "Restored", isDefault: true))
            reopened.selectGroup(practice.id)
            #expect(reopened.deleteGroup(practice.id))
            #expect(reopened.currentGroup?.id == initial.id)
            #expect(fixture.model().solves.map(\.id) == [first.id, unrelated.id])
        }
    }

    @Test func groupDeletionRemovesOnlyItsOwnSolves() async throws {
        try await withFixture { fixture in
            let keep = Solve(seconds: 10, event: "333", scramble: "R")
            let remove = Solve(seconds: 11, event: "333", scramble: "U")
            try JSONEncoder().encode([keep, remove]).write(to: fixture.legacyStorage)
            let model = fixture.model()
            #expect(model.saveGroup(name: "Disposable", isDefault: false))
            let group = try #require(model.currentGroup)
            #expect(model.moveSolve(remove.id, toGroup: group.id))
            #expect(model.deleteGroup(group.id))
            #expect(model.currentGroup?.id == "default:333")
            #expect(fixture.model().solves == [keep])
        }
    }

    @Test func failedStorageWriteLeavesGroupAndSolveEditsUnapplied() async throws {
        try await withFixture { fixture in
            let solve = Solve(seconds: 10, event: "333", scramble: "R")
            try JSONEncoder().encode([solve]).write(to: fixture.legacyStorage)
            let model = fixture.model()
            try FileManager.default.removeItem(at: fixture.directory)
            #expect(!model.setPenalty(.plusTwo, for: solve.id))
            #expect(!model.deleteSolve(solve.id))
            #expect(!model.saveGroup(name: "Practice", isDefault: true))
            #expect(model.error != nil)
            #expect(model.solves == [solve])
            #expect(model.eventGroups.map(\.id) == ["default:333"])
        }
    }

    @Test func corruptHistoryReportsAReadError() async throws {
        try await withFixture { fixture in
            try Data("{invalid JSON".utf8).write(to: fixture.legacyStorage)
            let model = fixture.model()
            #expect(model.error != nil)
            #expect(model.solves.isEmpty)
            #expect(model.currentGroup?.id == "default:333")
        }
    }

    @Test func timerDisplayTruncatesAtMillisecondsAndFormatsBoundaries() {
        #expect(TimerModel.format(-1) == "0.000")
        #expect(TimerModel.format(59.9999) == "59.999")
        #expect(TimerModel.format(60.001) == "1:00.001")
        #expect(TimerModel.format(3_605.125) == "1:00:05.125")
        #expect(TimerModel.format(35_999.999) == "9:59:59.999")
        #expect(TimerModel.format(36_000) == "9:59:59.999")
        let penalized = Solve(seconds: 35_999, event: "333", scramble: "R U", penalty: .plusTwo)
        #expect(penalized.resultText == "9:59:59.999+")
    }

    private func waitForGeneration(_ model: TimerModel) async throws {
        try await waitUntil { !model.busy }
        _ = try #require(model.scramble)
    }

    private func waitForPrefetch(_ model: TimerModel) async throws {
        try await waitUntil { model.nextScramble != nil }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition(), "Scramble generation did not reach the expected state")
    }

    @Test func readsDCTimerBackupIncludingTheDefaultSessionAndPenalties() async throws {
        try await withFixture { fixture in
            let url = fixture.directory.appending(path: "spdcube.sqlite")
            try makeDatabase(url, sql: """
                CREATE TABLE sessiontb (rowid integer, name text, sorting integer);
                CREATE TABLE resulttb (id integer, sesid integer, rest integer, resp integer, scr text, date text, note text);
                INSERT INTO sessiontb VALUES (1, 'Practice', 1), (2, 'Empty', 2);
                INSERT INTO resulttb VALUES
                    (1, 0, 12345, 0, 'R U', '2024-02-02 11:12:10', NULL),
                    (2, 0, 12001, 1, 'R U2', '2024-02-02 11:12:11', NULL),
                    (3, 1, 14800, 2, 'U R', '2024-02-02 11:12:12', NULL);
                """)
            let original = try Data(contentsOf: url)
            let timezone = try #require(TimeZone(identifier: "Asia/Shanghai"))
            let backup = try DCTimerBackup.read(url, timeZone: timezone)
            #expect(backup.sessions.map(\.id) == [0, 1, 2])
            #expect(backup.sessions.map { $0.entries.count } == [2, 1, 0])
            #expect(backup.sessions[1].name == "Practice")
            let plusTwo = backup.sessions[0].entries[1]
            #expect(plusTwo.milliseconds == 12_001)
            #expect(plusTwo.scramble == "R U2")
            #expect(plusTwo.penalty == .plusTwo)
            #expect(plusTwo.date == ISO8601DateFormatter().date(from: "2024-02-02T03:12:11Z"))
            #expect(backup.sessions[0].entries[0].penalty == nil)
            #expect(backup.sessions[1].entries[0].penalty == .dnf)
            #expect(try Data(contentsOf: url) == original)
            #expect(!FileManager.default.fileExists(atPath: fixture.storage.path))
        }
    }

    @Test func plansDCTimerImportWithClockConversionAndSeparateSkipReasons() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            #expect(plan.compatibilityFailure == nil)
            let clock = try #require(plan.sessions.first { $0.id == 1 })
            #expect(clock.event == "clock")
            #expect(clock.converted == 1)
            #expect(clock.skipped == 1)
            let solve = try #require(clock.solves.first)
            #expect(solve.scramble == "UR3+ ALL0+ y2 ALL0+")
            #expect(solve.seconds == 12.001)
            #expect(solve.resultSeconds == 14.001)
            #expect(clock.solves.count == 1)
            let relay = try #require(plan.sessions.first { $0.id == 2 })
            #expect(relay.name == "2-7")
            #expect(relay.event == nil)
            #expect(relay.skipped == 1)
            let unknown = try #require(plan.sessions.first { $0.id == 3 })
            #expect(unknown.event == nil)
            #expect(unknown.skipped == 1)
        }
    }

    @Test func changesDCTimerEventFromRawEntriesAndCachesOnlyCompletedScans() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            var plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let index = try #require(plan.sessions.firstIndex { $0.id == 1 })
            let original = plan.sessions[index].solves
            try plan.sessions[index].select("333", validate: Engine.acceptsImportedScramble)
            #expect(plan.sessions[index].solves.map(\.scramble) == ["R U"])
            #expect(plan.sessions[index].converted == 0)
            try plan.sessions[index].select("clock") { _, _ in throw CancellationError() }
            #expect(plan.sessions[index].solves == original)
            #expect(plan.sessions[index].converted == 1)
            var unknown = try #require(plan.sessions.first { $0.id == 3 })
            #expect(throws: DCTimerImportPlan.ValidationFailure.self) {
                try unknown.select("pyram") { _, _ in throw CocoaError(.fileReadUnknown) }
            }
            #expect(unknown.event == nil)
            try unknown.select("pyram", validate: Engine.acceptsImportedScramble)
            #expect(unknown.solves.first?.event == "pyram")
        }
    }

    @Test func importsDCTimerTrainingWithItsFullEventID() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            var plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let index = try #require(plan.sessions.firstIndex { $0.id == 0 })
            try plan.sessions[index].select("333.pll", validate: Engine.acceptsImportedScramble)
            let model = fixture.model()
            let current = model.event
            #expect(try model.importDCTimer(plan, destination: .defaultGroups, language: .english, excluding: [1]) == 1)
            #expect(model.event == current)
            let reopened = fixture.model()
            let solve = try #require(reopened.solves.first)
            #expect(solve.event == "333.pll")
            #expect(reopened.groups.contains { $0.id == solve.groupID && $0.event == "333.pll" && $0.isDefault })
        }
    }

    @Test func correctsDCTimerPyraminxWithoutReimportingExistingResults() async throws {
        try await withFixture { fixture in
            let entries = ["R U B L R u b", "B L R U L r", "F2 D"].map {
                DCTimerBackup.Entry(id: UUID(), milliseconds: 11000, penalty: nil, scramble: $0, date: Date())
            }
            let source = DCTimerBackup.Session(id: 1, name: "py", entries: entries, scrambleType: 32)
            var plan = try DCTimerImportPlan(backup: .init(sessions: [source]), validate: Engine.acceptsImportedScramble)
            #expect(plan.sessions[0].solves.count == 3)
            let existing = try #require(plan.sessions[0].solves.first)
            try JSONEncoder().encode([existing]).write(to: fixture.legacyStorage)
            try plan.sessions[0].select("clock", validate: Engine.acceptsImportedScramble)
            #expect(plan.sessions[0].solves.isEmpty)
            try plan.sessions[0].select("pyram", validate: Engine.acceptsImportedScramble)
            #expect(plan.sessions[0].skipped == 1)
            let model = fixture.model()
            #expect(try model.importDCTimer(plan, destination: .originalSessions, language: .english) == 1)
            let reopened = fixture.model()
            #expect(reopened.solves.count == 2)
            #expect(reopened.solves.contains(existing))
            let added = try #require(reopened.solves.first { $0.id == entries[1].id })
            #expect(added.event == "pyram")
            #expect(reopened.groups.contains { $0.id == added.groupID && $0.event == "pyram" && $0.name == "py" })
        }
    }

    @Test func classifiesDCTimerBackupsWithNoCompatibleResults() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let rejectedScrambles = try DCTimerImportPlan(backup: backup) { _, _ in false }
            #expect(rejectedScrambles.compatibilityFailure == .incompatibleBackup)

            let unsupportedGroups = DCTimerBackup(sessions: backup.sessions.filter { $0.id == 2 || $0.id == 3 })
            let unsupportedPlan = try DCTimerImportPlan(backup: unsupportedGroups, validate: Engine.acceptsImportedScramble)
            #expect(!unsupportedPlan.sessions.isEmpty)
            #expect(unsupportedPlan.compatibilityFailure == .incompatibleBackup)
        }
    }

    @Test func separatesUnexpectedDCTimerValidationErrorsFromInvalidScrambles() async throws {
        struct InternalEngineError: Error {}
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            #expect(try !Engine.acceptsImportedScramble(event: "333", algorithm: "invalid"))
            #expect(throws: DCTimerImportPlan.ValidationFailure.self) {
                try DCTimerImportPlan(backup: backup) { _, _ in throw InternalEngineError() }
            }
            #expect(throws: CancellationError.self) {
                try DCTimerImportPlan(backup: backup) { _, _ in throw CancellationError() }
            }
        }
    }

    @Test func importsDCTimerToEitherDestinationAndDeduplicatesAfterReload() async throws {
        for destination in DCTimerImportDestination.allCases {
            try await withFixture { fixture in
                let backup = try dctimerImportFixture(in: fixture.directory)
                let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
                let original = Solve(seconds: 7, event: "333", scramble: "U2")
                try JSONEncoder().encode([original]).write(to: fixture.legacyStorage)
                var events: [ProductEvent] = []
                let model = fixture.model(recordProductEvent: { events.append($0) })
                #expect(try model.importDCTimer(plan, destination: destination, language: .english) == 2)
                #expect(events == [.dctimerImportCompleted])

                let reopened = fixture.model(recordProductEvent: { events.append($0) })
                #expect(reopened.solves.count == 3)
                #expect(reopened.solves.contains(original))
                let clock = try #require(reopened.solves.first { $0.event == "clock" })
                let group = try #require(reopened.groups.first { $0.id == clock.groupID })
                #expect(group.isDefault == (destination == .defaultGroups))
                if destination == .originalSessions { #expect(group.name == "Clock practice") }

                let reread = try DCTimerBackup.read(fixture.directory.appending(path: "spdcube.sqlite"))
                let newPlan = try DCTimerImportPlan(backup: reread, validate: Engine.acceptsImportedScramble)
                #expect(newPlan.compatibilityFailure == nil)
                let otherDestination: DCTimerImportDestination = destination == .defaultGroups ? .originalSessions : .defaultGroups
                #expect(try reopened.importDCTimer(newPlan, destination: otherDestination, language: .english) == 0)
                #expect(events == [.dctimerImportCompleted])
                #expect(reopened.solves.count == 3)
            }
        }
    }

    @Test func importExcludesWholeSessionsAndLeavesTheirResultsAvailableForLater() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let model = fixture.model()
            #expect(try model.importDCTimer(plan, destination: .originalSessions, language: .english,
                                           excluding: [0, 1]) == 0)
            #expect(try model.importDCTimer(plan, destination: .originalSessions, language: .english,
                                           excluding: [1]) == 1)
            let reopened = fixture.model()
            #expect(reopened.solves.map(\.event) == ["333"])
            #expect(!reopened.groups.contains { $0.name == "Clock practice" })
            #expect(try reopened.importDCTimer(plan, destination: .defaultGroups, language: .english) == 1)
            #expect(Set(reopened.solves.map(\.event)) == ["333", "clock"])
        }
    }

    @Test func undoRemovesOnlyRemainingResultsFromTheLatestImportAfterReload() async throws {
        try await withFixture { fixture in
            let firstBackup = try dctimerImportFixture(in: fixture.directory)
            let firstPlan = try DCTimerImportPlan(backup: firstBackup, validate: Engine.acceptsImportedScramble)
            let existing = Solve(seconds: 7, event: "333", scramble: "U2")
            try JSONEncoder().encode([existing]).write(to: fixture.legacyStorage)
            let model = fixture.model()
            #expect(model.lastImportCount == 0)
            #expect(try model.importDCTimer(firstPlan, destination: .defaultGroups, language: .english) == 2)
            let olderIDs = Set(model.solves.map(\.id))

            let source = fixture.directory.appending(path: "spdcube.sqlite")
            try makeDatabase(source, sql: """
                INSERT INTO resulttb VALUES
                    (6, 0, 12006, 0, 'F R', '2024-02-02 11:12:15'),
                    (7, 0, 12007, 0, 'F U', '2024-02-02 11:12:16');
                """)
            let latest = try DCTimerImportPlan(backup: DCTimerBackup.read(source),
                                               validate: Engine.acceptsImportedScramble)
            #expect(try model.importDCTimer(latest, destination: .originalSessions, language: .english) == 2)
            #expect(try model.importDCTimer(firstPlan, destination: .defaultGroups, language: .english) == 0)
            let added = model.solves.filter { !olderIDs.contains($0.id) }
            try #require(added.count == 2)
            #expect(model.moveSolve(added[0].id, toGroup: SolveGroup.initialID(for: "333")))
            #expect(model.deleteSolve(added[1].id))

            var events: [ProductEvent] = []
            let reopened = fixture.model(recordProductEvent: { events.append($0) })
            #expect(reopened.lastImportCount == 1)
            #expect(reopened.undoLastImport() == 1)
            #expect(reopened.lastImportCount == 0)
            #expect(Set(reopened.solves.map(\.id)) == olderIDs)
            #expect(reopened.groups.contains { $0.id == added[1].groupID })
            #expect(reopened.undoLastImport() == nil)
            #expect(events == [.featureUsed(.dctimerImportUndone)])
            let reloaded = fixture.model()
            #expect(reloaded.lastImportCount == 0)
            #expect(reloaded.solves == reopened.solves)
        }
    }

    @Test func undoRemainsAvailableWhenTheWriteFails() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let model = fixture.model()
            #expect(try model.importDCTimer(plan, destination: .defaultGroups, language: .english) == 2)
            let results = model.solves
            try FileManager.default.removeItem(at: fixture.directory)
            #expect(model.undoLastImport() == nil)
            #expect(model.lastImportCount == 2)
            #expect(model.solves == results)
            #expect(model.error != nil)
        }
    }

    @Test func clearingAllResultsAcrossGroupsPreservesGroupsAndClearsUndo() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let model = fixture.model()
            let importedAt = Date(timeIntervalSince1970: 1_700_000_000)
            #expect(try model.importDCTimer(plan, destination: .originalSessions, language: .english,
                                           importedAt: importedAt) == 2)
            #expect(fixture.model().lastImportDate == importedAt)
            let idsByGroup = model.solveIDsByGroup
            #expect(idsByGroup.count == 2)
            let clock = try #require(model.solves.first { $0.event == "clock" })
            let clockGroup = try #require(clock.groupID)
            #expect(model.deleteSolves(try #require(idsByGroup[clockGroup])))
            #expect(model.solves.map(\.event) == ["333"])
            #expect(fixture.model().lastImportDate == importedAt)
            let groupIDs = model.groups.map(\.id)
            #expect(model.deleteSolves(Set(model.solves.map(\.id))))
            #expect(model.lastImportCount == 0)
            let reopened = fixture.model()
            #expect(reopened.lastImportCount == 0)
            #expect(reopened.lastImportDate == nil)
            #expect(reopened.solves.isEmpty)
            #expect(reopened.groups.map(\.id) == groupIDs)
        }
    }

    @Test func GroupSavePreservesUnreadableResults() async throws {
        try await withFixture { fixture in
            let bytes = Data("unreadable".utf8)
            try bytes.write(to: fixture.storage)
            let model = fixture.model()
            model.error = nil

            #expect(!model.saveGroup(name: "Practice", isDefault: false))
            #expect(model.error != nil)
            #expect(!model.eventGroups.contains { $0.name == "Practice" })
            #expect(try Data(contentsOf: fixture.storage) == bytes)
        }
    }

    @Test func DCTimerImportPreservesUnreadableCubeginStorage() async throws {
        try await withFixture { fixture in
            let backup = try dctimerImportFixture(in: fixture.directory)
            let plan = try DCTimerImportPlan(backup: backup, validate: Engine.acceptsImportedScramble)
            let bytes = Data("unreadable".utf8)
            try bytes.write(to: fixture.storage)
            let model = fixture.model()
            #expect(throws: CocoaError.self) {
                try model.importDCTimer(plan, destination: .originalSessions, language: .english)
            }
            #expect(model.solves.isEmpty)
            #expect(try Data(contentsOf: fixture.storage) == bytes)
        }
    }

    private func dctimerImportFixture(in directory: URL) throws -> DCTimerBackup {
        let url = directory.appending(path: "spdcube.sqlite")
        try makeDatabase(url, sql: """
            CREATE TABLE sessiontb (rowid integer, name text);
            CREATE TABLE scrtypetb (sesid integer, type integer);
            CREATE TABLE resulttb (id integer, sesid integer, rest integer, resp integer, scr text, date text);
            INSERT INTO sessiontb VALUES (1, 'Clock practice'), (2, '2-7'), (3, 'Unknown');
            INSERT INTO scrtypetb VALUES (0, -32), (1, -21), (2, 32), (3, 1000);
            INSERT INTO resulttb VALUES
                (1, 0, 12000, 0, 'R U', '2024-02-02 11:12:10'),
                (2, 1, 12001, 1, 'UR3+ ALL0+ y2 ALL0+ UR DL', '2024-02-02 11:12:11'),
                (3, 1, 12002, 0, 'R U', '2024-02-02 11:12:12'),
                (4, 2, 12003, 0, 'R U', '2024-02-02 11:12:13'),
                (5, 3, 12004, 0, 'R U', '2024-02-02 11:12:14');
            """)
        return try DCTimerBackup.read(url)
    }

    @Test func rejectsUnrelatedDatabaseAndInvalidDCTimerRows() async throws {
        try await withFixture { fixture in
            let url = fixture.directory.appending(path: "other.sqlite")
            try makeDatabase(url, sql: "CREATE TABLE unrelated (id integer)")
            #expect(throws: DCTimerBackup.Failure.invalidBackup) { try DCTimerBackup.read(url) }
            try makeDatabase(url, sql: """
                CREATE TABLE sessiontb (rowid integer, name text);
                CREATE TABLE resulttb (id integer, sesid integer, rest integer, resp integer, scr text, date text);
                INSERT INTO resulttb VALUES (0, 0, 1000, 7, 'R', '2024-01-01 00:00:00');
                """)
            #expect(throws: DCTimerBackup.Failure.invalidResult) { try DCTimerBackup.read(url) }
        }
    }

    private func makeDatabase(_ url: URL, sql: String) throws {
        var db: OpaquePointer?
        let openStatus = sqlite3_open(url.path, &db)
        defer { sqlite3_close(db) }
        try #require(openStatus == SQLITE_OK)
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }

    private func withFixture(_ body: @MainActor (Fixture) async throws -> Void) async throws {
        let name = "CubeginTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        let directory = FileManager.default.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        try await body(Fixture(directory: directory, defaults: defaults))
    }

    private struct Fixture {
        let directory: URL
        let defaults: UserDefaults
        var storage: URL { directory.appending(path: "solves.sqlite") }
        var legacyStorage: URL { directory.appending(path: "solves.json") }

        @MainActor func model(now: @escaping () -> ContinuousClock.Instant = { .now },
                             recordProductEvent: @escaping @MainActor (ProductEvent) -> Void = { _ in }) -> TimerModel {
            let generator = ScrambleGenerator()
            return TimerModel(storage: storage, defaults: defaults, now: now, recordProductEvent: recordProductEvent, generateRelayAlgorithm: { event in
                await generator.generate(event).algorithm
            }, generateScramble: { event in
                await generator.generate(event)
            })
        }
    }

    private actor ScrambleGenerator {
        private var count = 0

        func generate(_ event: String) -> Scramble {
            count += 1
            return Scramble(algorithm: "\(event):\(count)", svg: "<svg id=\"\(count)\"/>")
        }
    }
}

@MainActor
struct RelayProjectTests {
    @Test func relayTrainingNamesFollowPickerLabels() {
        for language in AppLanguage.allCases {
            for choice in ScrambleCatalog.training {
                let project = RelayProject.repeated(choice.id, 5)
                let short = ScrambleCatalog.trainingSelectionTitle(choice.id, in: language)
                #expect(project.title(in: language, includeCount: false) == short)
                #expect(project.accessibilityTitle(in: language) == ScrambleCatalog.title(choice.id, in: language) + " × 5")
            }
        }
        #expect(RelayProject.repeated("333.subset.ru", 5).title(in: .chinese, includeCount: true) == "R,U × 5")
        #expect(RelayProject.eventTitle("444.hoya.rldx_centers", in: .english, showsIcon: false) == "4x4x4 · RLDX center solved")
        #expect(RelayProject.eventTitle("444.edge_pairing", in: .english, showsIcon: false) == "4x4x4 edges")
        #expect(RelayProject.eventTitle("minx.pll", in: .chinese, showsIcon: false) == "五魔方 · PLL")
        #expect(RelayProject.eventTitle("333.pll", in: .chinese, showsIcon: false) == "3x3x3 · PLL")
        #expect(RelayProject.eventTitle("333", in: .chinese, showsIcon: true) == "三阶速拧")
    }

    @Test func repetitionLimitsPreserveExistingProjects() {
        #expect(!RelayProject.repetitionRange.contains(1))
        #expect(RelayProject.repetitionRange.contains(2))
        #expect(RelayProject.repetitionRange.contains(100))
        #expect(!RelayProject.repetitionRange.contains(101))
        #expect(RelayProject.parse("repeat:333:101") == .repeated("333", 101))
    }

    @Test func repetitionBadgeFitsUpToThreeDigits() {
        #expect(RelayProject.interval(2, 7).badgeCount == nil)
        #expect(RelayProject.repeated("333", 999).badgeCount == 999)
        #expect(RelayProject.repeated("333", 1000).badgeCount == nil)
    }

    @Test func allIntervalsAndEligibleEventsRoundTrip() {
        for start in 2...6 {
            for end in (start + 1)...7 {
                let project = RelayProject.interval(start, end)
                #expect(RelayProject.parse(project.key) == project)
            }
        }
        for choice in ScrambleCatalog.standard + ScrambleCatalog.training where choice.id != MultiBlind.event {
            let project = RelayProject.repeated(choice.id, 12)
            #expect(RelayProject.parse(project.key) == project)
        }
        for invalid in ["range:1:3", "range:4:4", "range:5:3", "range:5:8", "repeat:333:1",
                        "repeat:333mbf:5", "repeat:333fm:5", "repeat:unknown:3", ""] {
            #expect(RelayProject.parse(invalid) == nil)
        }
    }
}

struct AppPaletteTests {
    @Test func paletteAnalyticsOnlyIncludeSettingActionAndFamily() {
        #expect(ProductEvent.featureUsed(.appPaletteOpened).fields ==
                ["feature": "settings", "action": "open", "setting": "app_palette"])
        #expect(ProductEvent.featureUsed(.puzzlePaletteOpened).fields ==
                ["feature": "settings", "action": "open", "setting": "puzzle_palette"])
        for family in PuzzleFamily.allCases {
            for isDefault in [false, true] {
                let event = ProductEvent.featureUsed(.puzzlePaletteSaved(family, isDefault: isDefault))
                #expect(event.name == "feature_used")
                #expect(event.fields == ["feature": "settings", "setting": "puzzle_palette",
                                         "action": isDefault ? "reset" : "save", "puzzle_family": family.rawValue])
            }
        }
    }

    @Test func pressColorsStayDistinctFromDisplayedDigits() {
        for scheme in [ColorScheme.light, .dark] {
            let samples = AppPalette.allCases.map { $0.digits(scheme) }
            for digits in samples {
                let idle = DisplayColor(digits, scheme: scheme)
                let states = TimerPressColors(digits: digits, scheme: scheme)
                let red = DisplayColor(states.holding, scheme: scheme)
                let green = DisplayColor(states.ready, scheme: scheme)
                #expect(red.distance(to: green) > 0.25)
                for color in [red, green] {
                    #expect(color.distance(to: idle) >= 0.16)
                    #expect(color.contrast(against: scheme == .dark ? 0.025 : 0.80) >= 3)
                }
            }
        }
    }

    @Test func prominentLabelsContrastWithThemeFills() {
        for palette in AppPalette.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let colors = AppButtonColors(palette: palette, scheme: scheme)
                let background = DisplayColor(colors.fill, scheme: scheme)
                let label = DisplayColor(colors.label, scheme: scheme)
                #expect(label.contrast(against: background.luminance) >= 4.5)
            }
        }
    }

    @Test func textFollowsAppearanceIndependentlyOfTimerDigits() {
        for scheme in [ColorScheme.light, .dark] {
            for palette in [AppPalette.blue, .mono] {
                #expect(palette.text(scheme) == .primary)
                #expect(palette.text(scheme, secondary: true) != .primary)
            }
            for palette in [AppPalette.mint, .orange, .lavender, .pink] {
                let primary = palette.text(scheme)
                let secondary = palette.text(scheme, secondary: true)
                #expect(primary != secondary)
                #expect(primary != palette.digits(scheme))
                #expect(primary != palette.text(scheme == .light ? .dark : .light))
            }
        }
    }

    @Test func timerDigitsFollowPalette() {
        for scheme in [ColorScheme.light, .dark] {
            #expect(AppPalette.blue.digits(scheme) == .primary)
            #expect(AppPalette.mono.digits(scheme) == .primary)
            for palette in [AppPalette.mint, .orange, .lavender, .pink] {
                #expect(palette.digits(scheme) == Color(faceRGB: palette.rgb(scheme)))
            }
        }
        #expect(FeatureSettingValue.palette(.mint).value == "mint")
    }
}
