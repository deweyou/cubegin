import SwiftUI
import UIKit

enum MatchTimer: Equatable {
    case idle
    case holding(until: ContinuousClock.Instant)
    case running(since: ContinuousClock.Instant)
    case stopped(Duration, penalty: SolvePenalty? = nil)

    static let limit = Duration.seconds(TimerDisplay.limitSeconds)

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    var isStopped: Bool {
        if case .stopped = self { return true }
        return false
    }

    var penalty: SolvePenalty? {
        guard case .stopped(_, let penalty) = self else { return nil }
        return penalty
    }

    mutating func togglePenalty(_ choice: SolvePenalty) {
        guard case .stopped(let elapsed, let current) = self else { return }
        self = .stopped(elapsed, penalty: current == choice ? nil : choice)
    }

    @MainActor
    func resultMilliseconds(at now: ContinuousClock.Instant) -> Int {
        // The timer limit applies to the solve before penalties.
        TimerModel.displayMilliseconds(seconds(at: now)) + (penalty == .plusTwo ? 2_000 : 0)
    }

    static func firstFinishers(from previous: [MatchTimer], to current: [MatchTimer]) -> Set<Int> {
        guard !previous.contains(where: \.isStopped) else { return [] }
        // SwiftUI can batch separate touches. Compare stop instants, including simultaneous taps.
        var first: ContinuousClock.Instant?
        var players = Set<Int>()
        for (index, pair) in zip(previous, current).enumerated() {
            guard case .running(let start) = pair.0, case .stopped(let elapsed, _) = pair.1,
                  elapsed < limit else { continue }
            let stop = start + elapsed
            if let first, stop > first { continue }
            if stop != first {
                first = stop
                players.removeAll()
            }
            players.insert(index + 1)
        }
        return players
    }

    @MainActor
    static func fastestPlayers(in timers: [MatchTimer]) -> Set<Int> {
        guard timers.allSatisfy(\.isStopped) else { return [] }
        let valid = timers.indices.filter { timers[$0].penalty != .dnf }
        let times = timers.map { $0.resultMilliseconds(at: .now) }
        guard let best = valid.map({ times[$0] }).min() else { return [] }
        return Set(valid.filter { times[$0] == best }.map { $0 + 1 })
    }

    var needsUpdates: Bool {
        if case .holding = self { return true }
        return isRunning
    }

    mutating func press(at now: ContinuousClock.Instant, delay: Duration) {
        switch self {
        case .idle: self = .holding(until: now + delay)
        case .running(let start): self = .stopped(min(Self.limit, start.duration(to: now)))
        case .holding, .stopped: break
        }
    }

    mutating func release(at now: ContinuousClock.Instant) {
        guard case .holding(let deadline) = self else { return }
        self = now >= deadline ? .running(since: now) : .idle
    }

    mutating func cancel() {
        if case .holding = self { self = .idle }
    }

    func seconds(at now: ContinuousClock.Instant) -> Double {
        let elapsed: Duration
        switch self {
        case .idle, .holding: return 0
        case .running(let start): elapsed = min(Self.limit, start.duration(to: now))
        case .stopped(let duration, _): elapsed = duration
        }
        let parts = elapsed.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }
}

struct MatchScreenPreference: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

// Require a fresh press after the transition, even if a previous finger is still down.
struct MatchStartGate {
    private var deadline: ContinuousClock.Instant?

    mutating func reset(at now: ContinuousClock.Instant) {
        deadline = now + .milliseconds(500)
    }

    mutating func allowsPress(at now: ContinuousClock.Instant, otherTouches: Bool) -> Bool {
        guard let deadline else { return true }
        guard now >= deadline, !otherTouches else { return false }
        self.deadline = nil
        return true
    }
}

extension MatchSettings {
    static func playerColor(_ player: Int) -> Color {
        [.blue, .orange, .purple, .teal][player - 1]
    }
}

struct MatchTimerView: View {
    @Environment(\.locale) private var locale
    @State private var rounds: [MatchRecord.Round] = []
    @State private var result: MatchRecord?
    @State private var confirmingExit = false
    @State private var readyToAdvance = false
    @State private var startGate = MatchStartGate()

    private var finalRound: Bool { settings.rounds == rounds.count + 1 }
    private var finished: Bool { timers.allSatisfy(\.isStopped) }

    private var roundLabel: String {
        let current = rounds.count + 1
        if let total = settings.rounds { return "\(current)/\(total)" }
        return locale.appLanguage.text("第 %@ 轮", "Round %@", String(current))
    }

    private var prompt: String? {
        guard readyToAdvance, finished else { return nil }
        let language = locale.appLanguage
        return finalRound ? language.text("轻点查看结果", "Tap to view results")
                          : language.text("轻点进入下一轮", "Tap for next round")
    }

    private func advance() {
        guard readyToAdvance, finished, result == nil, !confirmingExit, !expanded else { return }
        if finalRound {
            settle()
            return
        }
        readyToAdvance = false
        guard let round = currentRound else { return }
        rounds.append(round)
        timers = Array(repeating: .idle, count: settings.players)
        celebration = nil
        algorithm = nil
        attempt += 1
    }

    private var currentRound: MatchRecord.Round? {
        guard let algorithm, finished else { return nil }
        return MatchRecord.Round(scramble: algorithm, timers: timers)
    }

    private func settle() {
        guard result == nil else { return }
        var completed = rounds
        if let currentRound { completed.append(currentRound) }
        guard !completed.isEmpty else { return }
        result = MatchRecord(settings: settings, rounds: completed)
        AppTelemetry.record(.featureUsed(.match(.settle(limit: settings.rounds, completed: completed.count))))
    }

    private var completedCount: Int { rounds.count + (finished ? 1 : 0) }

    private func replay() {
        AppTelemetry.record(.featureUsed(.match(.start(settings, replay: true))))
        result = nil
        readyToAdvance = false
        rounds.removeAll()
        timers = Array(repeating: .idle, count: settings.players)
        celebration = nil
        startGate.reset(at: .now)
        algorithm = nil
        attempt += 1
    }

    private func leave() {
        guard !timers.contains(where: \.needsUpdates), result == nil, !confirmingExit else { return }
        if completedCount == 0 {
            AppTelemetry.record(.featureUsed(.match(.abandon)))
            dismiss()
        } else if finished && finalRound {
            settle()
        } else {
            confirmingExit = true
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(TimerModel.startDelayKey) private var delayTenths = TimerModel.defaultStartDelayTenths
    @AppStorage(TimerModel.keepTimerScreenOnKey) private var keepScreenOn = true
    let settings: MatchSettings
    @State private var timers: [MatchTimer]
    @State private var celebration: (players: Set<Int>, effect: TimerConfetti)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(settings: MatchSettings) {
        self.settings = settings
        var initial = MatchTimer.idle
#if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if UUID(uuidString: environment["CUBEGIN_UI_TEST_SESSION"] ?? "") != nil,
           environment["CUBEGIN_UI_TEST_MATCH_LIMIT"] == "1" {
            initial = .stopped(MatchTimer.limit)
        }
#endif
        _timers = State(initialValue: Array(repeating: initial, count: settings.players))
#if DEBUG && targetEnvironment(simulator)
        if UUID(uuidString: environment["CUBEGIN_UI_TEST_SESSION"] ?? "") != nil,
           environment["CUBEGIN_UI_TEST_MATCH_REPORT"] == "1", settings.players == 4 {
            let times = [[12432, 10185, 13502, 14671], [11284, 11612, 12561, 13078],
                         [11935, 9856, 12820, 13419], [12530, 10741, 11068, 14920],
                         [10342, 11034, 12226, 14591]]
            var samples: [[MatchTimer]] = times.map { $0.map { .stopped(.milliseconds($0)) } }
            samples[1][3].togglePenalty(.plusTwo)
            samples[3][2].togglePenalty(.dnf)
            _timers = State(initialValue: samples.removeLast())
            _rounds = State(initialValue: samples.compactMap { MatchRecord.Round(scramble: "", timers: $0) })
        }
#endif
    }

    @State private var algorithm: String?
    @State private var failed = false
    @State private var attempt = 0
    @State private var expanded = false
    @State private var stripHeight: CGFloat = 44

    var body: some View {
        GeometryReader { window in
            board(insets: window.safeAreaInsets)
                .ignoresSafeArea()
        }
    }

    private func board(insets: EdgeInsets) -> some View {
        GeometryReader { geometry in
            let size = geometry.size
            let rows = settings.rows
            let compactFacing = UIDevice.current.userInterfaceIdiom == .phone && size.width < 600
            let padMinx = UIDevice.current.userInterfaceIdiom == .pad && size.width >= 600 && settings.event == "minx"
            let limit = MatchScrambleLayout.stripLimit(size: size, event: settings.event,
                                                       compactFacing: compactFacing, padMinx: padMinx)
            let height = min(stripHeight, limit)
            let available = max(0, size.height - height)
            let topHeight = available * (settings.players == 3 ? 0.4 : 0.5)
            let strip = topHeight..<(topHeight + height)
            // Give all players the same type scale, even when one occupies an entire row.
            let readoutWidth = size.width / CGFloat(rows.map(\.count).max() ?? 1)
            let fontSize = min(110, readoutWidth * (compactFacing ? 0.24 : 0.29), topHeight * 0.32)
            let round = roundLabel
            let names = (1...settings.players).map { settings.playerName($0, in: locale.appLanguage) }
            let fastest = MatchTimer.fastestPlayers(in: timers)
            let paused = !timers.contains(where: \.needsUpdates)
            ZStack {
                TimelineView(.animation(minimumInterval: 0.03, paused: paused)) { _ in
                    // Sample once so simultaneous starts show the same millisecond on every frame.
                    let now = ContinuousClock.now
                    VStack(spacing: height) {
                        ForEach(rows, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(row, id: \.self) { player in
                                    let cell = CGSize(width: size.width / CGFloat(row.count),
                                                      height: row == rows.first ? topHeight : available - topHeight)
                                    let outside: Alignment = player == row.first ? .trailing : .leading
                                    MatchReadout(player: player, playerName: names[player - 1],
                                                 round: round, timer: $timers[player - 1], size: cell,
                                                 readoutWidth: readoutWidth, fontSize: fontSize,
                                                 bottomInset: row == rows.first ? insets.top : insets.bottom,
                                                 upperEdge: row == rows.first ? outside : nil,
                                                 delay: delayTenths, now: now,
                                                 fastest: fastest.contains(player), prompt: prompt,
                                                 advance: advance, startGate: $startGate)
                                        .background {
                                            if let celebration, celebration.players.contains(player) {
                                                celebration.effect.view(reduceMotion: reduceMotion)
                                                    .clipped()
                                                    .allowsHitTesting(false)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        .rotationEffect(row == rows.first ? .degrees(180) : .zero)
                                        .overlay(alignment: .trailing) {
                                            if player != row.last { HStack { Divider() } }
                                        }
                                }
                            }
                        }
                    }
                }
                .disabled(algorithm == nil || expanded)
                .accessibilityHidden(expanded)
                .overlay {
                    MatchTouches(rows: rows, timers: $timers, delay: .milliseconds(min(20, max(0, delayTenths)) * 100),
                                 strip: strip, enabled: algorithm != nil && !expanded, startGate: $startGate,
                                 exit: leave)
                        .accessibilityHidden(true)
                }
                MatchScrambleStrip(algorithm: algorithm, event: settings.event,
                                   failed: failed, size: size, compactFacing: compactFacing, limit: limit,
                                   padMinx: padMinx, stripHeight: $stripHeight,
                                   canExpand: paused, retry: { attempt += 1 }, expand: { expanded = true })
                    .id(attempt)
                    .frame(width: size.width, height: height)
                    .offset(y: topHeight - available / 2)
                    .accessibilityHidden(expanded)
                if expanded, let algorithm {
                    MatchScrambleDetail(algorithm: algorithm, event: settings.event) { expanded = false }
                }
            }
        }
        .background { AppBackground() }
        .background(MatchOrientation())
        .task(id: attempt) {
            guard algorithm == nil else { return }
            failed = false
            do {
                let generated = try await Engine.algorithm(event: settings.event)
                try Task.checkCancellation()
                if !rounds.isEmpty { startGate.reset(at: .now) }
                algorithm = generated
            } catch {
                guard !Task.isCancelled else { return }
                AppTelemetry.record(.generateScramble, .engineFailed)
                failed = true
            }
        }
        .task(id: finished && algorithm != nil) {
            readyToAdvance = false
            guard finished, algorithm != nil else { return }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            readyToAdvance = true
        }
        .alert(locale.appLanguage.text("确定提前结束 PK 吗？", "End this match early?"), isPresented: $confirmingExit) {
            Button(locale.appLanguage.text("继续比赛", "Continue playing"), role: .cancel) {}
            Button(locale.appLanguage.text("结束并结算", "End and view results")) {
                settle()
            }
        } message: {
            Text(locale.appLanguage.text("将按已完成的 %@ 轮成绩结算。", "Only completed rounds will count (%@).",
                                         String(completedCount)))
        }
        .fullScreenCover(item: $result) { record in
            MatchReport(record: record, nicknames: settings.nicknames, finish: {
                result = nil
                dismiss()
            }, replay: replay)
        }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar, .tabBar)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .accessibilityAction(.escape) { if expanded { expanded = false } else { leave() } }
        .preference(key: TimerVisiblePreference.self, value: result == nil)
        .preference(key: MatchScreenPreference.self, value: keepScreenOn || timers.contains(where: \.isRunning))
        .onChange(of: timers) { previous, current in
            let players = MatchTimer.firstFinishers(from: previous, to: current)
            if !players.isEmpty { celebration = (players, TimerConfetti()) }
        }
        .task(id: celebration?.effect.start) {
            guard celebration != nil else { return }
            do { try await Task.sleep(for: .seconds(TimerConfetti.duration)) } catch { return }
            celebration = nil
        }
        .onChange(of: scenePhase) {
            if scenePhase != .active {
                for index in timers.indices { timers[index].cancel() }
            }
        }
    }
}

struct MatchStanding {
    let player: Int
    let wins: Int
    let average: Int?
    let best: Int?
    var rank: Int?

    @MainActor
    static func standings(rounds: [[MatchTimer]], format: MatchFormat) -> [Self] {
        let completed = rounds.filter { $0.allSatisfy(\.isStopped) }
        guard let first = completed.first else { return [] }
        let trim = SolveAverage.trimPerSide(count: completed.count)
        let winners = completed.map { MatchTimer.fastestPlayers(in: $0) }
        let now = ContinuousClock.now
        var results = first.indices.map { index in
            let times = completed.compactMap { round -> Int? in
                let timer = round[index]
                return timer.penalty == .dnf ? nil : timer.resultMilliseconds(at: now)
            }.sorted()
            // DNF occupies a slot at the slow end, before trimming.
            let keptCount = completed.count - 2 * trim
            let kept = times.dropFirst(trim).prefix(keptCount)
            let mean = kept.count == keptCount ? kept.reduce(0, +) / keptCount : nil
            let wins = winners.count { $0.contains(index + 1) }
            return Self(player: index + 1, wins: wins, average: mean, best: times.first)
        }
        func key(_ result: Self) -> (Int, Int) {
            switch format {
            case .average: (result.average ?? .max, result.best ?? .max)
            case .wins: (result.best == nil ? .max : -result.wins, result.average ?? .max)
            }
        }
        results.sort { key($0) < key($1) }
        var rank = 1
        for index in results.indices {
            let result = results[index]
            guard result.best != nil, format == .wins || result.average != nil else { continue }
            if index > 0, key(results[index - 1]) != key(result) { rank = index + 1 }
            results[index].rank = rank
        }
        return results
    }
}

private struct MatchReadout: View {
    @Environment(\.timerPressColors) private var pressColors
    @Environment(\.timerDigits) private var timerDigits
    @Environment(\.locale) private var locale
    let player: Int
    let playerName: String
    let round: String
    @Binding var timer: MatchTimer
    let size: CGSize
    let readoutWidth: CGFloat
    let fontSize: CGFloat
    let bottomInset: CGFloat
    let upperEdge: Alignment?
    let delay: Int
    let now: ContinuousClock.Instant
    let fastest: Bool
    let prompt: String?
    let advance: () -> Void
    @Binding var startGate: MatchStartGate

    var body: some View {
        readout(at: now)
            .task(id: timer) {
                guard case .running(let start) = timer else { return }
                do { try await ContinuousClock().sleep(until: start + MatchTimer.limit) } catch { return }
                guard !Task.isCancelled, timer == .running(since: start) else { return }
                timer = .stopped(MatchTimer.limit)
            }
    }

    private func readout(at now: ContinuousClock.Instant) -> some View {
        let language = locale.appLanguage
        let color = MatchSettings.playerColor(player)
        let parts = TimerModel.displayParts(milliseconds: timer.resultMilliseconds(at: now))
        let status: String
        let foreground: Color
        switch timer {
        case .idle:
            status = delay > 0 ? language.text("按住准备", "Hold to prepare") : language.text("开始计时", "Start timer")
            foreground = timerDigits
        case .holding(let deadline):
            status = now >= deadline ? language.text("松开开始", "Release to start") : language.text("按住准备", "Keep holding")
            foreground = now >= deadline ? pressColors.ready : pressColors.holding
        case .running:
            status = language.text("计时中", "Running")
            foreground = timerDigits
        case .stopped:
            status = language.text("完成", "Finished")
            foreground = timerDigits
        }
        return VStack(spacing: min(10, size.height * 0.035)) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(playerName).font(.headline)
                Text("· \(round)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.appSecondary)
                    .layoutPriority(1)
            }
            timeText(parts)
                // The crown extends past the last digit. Keep the same scale when a tie changes.
                .padding(.horizontal, min(8, readoutWidth * 0.04))
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity)
                .frame(height: fontSize * 1.2)
            Text(status)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.appSecondary)
                // Reserve the row so the digits stay in place when timing starts.
                .frame(minHeight: 28)
                .opacity(timer.isStopped || (timer == .idle && delay <= 0) ? 0 : 1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.25)
        .padding(.horizontal, min(18, readoutWidth * 0.06))
        .frame(width: readoutWidth)
        .padding(.bottom, timer.isStopped ? 28 : 0)
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            if let prompt {
                roundPrompt(prompt)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if prompt != nil { advance() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel([playerName, round, status, prompt, fastest ? language.text("本轮最快", "Fastest this round") : nil]
            .compactMap { $0 }.joined(separator: " "))
        .accessibilityValue(timer.penalty == .dnf ? "DNF " + parts.joined() : parts.joined())
        .accessibilityIdentifier("match.player.\(player)")
        .accessibilityAction {
            if timer.isStopped { advance(); return }
            let now = ContinuousClock.now
            guard startGate.allowsPress(at: now, otherTouches: false) else { return }
            timer.press(at: now, delay: .zero)
            timer.release(at: now)
        }
        .overlay {
            if timer.isStopped {
                HStack(spacing: 0) {
                    penaltyButton(.plusTwo, title: "+2", id: "plusTwo")
                    penaltyButton(.dnf, title: "DNF", id: "dnf")
                }
                .offset(y: penaltyOffset)
            }
        }
    }

    private var penaltyOffset: CGFloat { fontSize * 0.6 - 3 + min(10, size.height * 0.035) }

    private func roundPrompt(_ prompt: String) -> some View {
        // Leave the 44pt penalty targets clear. A short upper panel can use the space beside the camera.
        let clearance = size.height / 2 - penaltyOffset - 22 - 20
        let edge = bottomInset > clearance ? upperEdge : nil
        return Text(prompt)
            .font(.caption)
            .foregroundStyle(.appSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 8)
            .frame(width: edge == nil ? nil : min(124, readoutWidth * 0.62))
            .frame(maxWidth: .infinity, alignment: edge ?? .center)
            .padding(.bottom, edge == nil ? max(12, min(clearance, bottomInset)) : 16)
    }

    @ViewBuilder
    private func timeText(_ parts: [String]) -> some View {
        let plus = timer.penalty == .plusTwo
        let text = Text(TimerModel.timerReadout(parts: parts, fontSize: fontSize, showsPlus: plus))
        if fastest {
            text.textRenderer(RecordCrownRenderer(digits: nil, hasTrailingPlus: plus))
        } else {
            text
        }
    }

    private func penaltyButton(_ choice: SolvePenalty, title: String, id: String) -> some View {
        let selected = timer.penalty == choice
        return Button { timer.togglePenalty(choice) } label: {
            TimerPenaltyLabel(title: title, selected: selected, minimumWidth: 44,
                              horizontalOffset: choice == .plusTwo ? 2 : -2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerName + " " +
                             (choice == .dnf ? "DNF" : locale.appLanguage.text("加两秒", "Add two seconds")))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("match.\(id).\(player)")
    }
}

// A finger owns its original player until release or cancellation, even across dividers.
struct MatchContacts {
    static let edgeWidth: CGFloat = 32

    struct Contact {
        let index: Int
        let origin: CGPoint
        let canExit: Bool
        let pressedAt: ContinuousClock.Instant

        func isBackSwipe(to point: CGPoint) -> Bool {
            let dx = point.x - origin.x
            return origin.x < MatchContacts.edgeWidth && dx > 80 && dx > abs(point.y - origin.y)
        }
    }

    private var fingers: [ObjectIdentifier: Contact] = [:]

    static func playerIndex(at point: CGPoint, bounds: CGRect, rows: [[Int]], strip: Range<CGFloat>) -> Int? {
        guard bounds.contains(point), !strip.contains(point.y) else { return nil }
        let row = rows[point.y < strip.lowerBound ? 0 : 1]
        return row[Int((point.x - bounds.minX) / bounds.width * CGFloat(row.count))] - 1
    }

    mutating func begin(_ id: ObjectIdentifier, at point: CGPoint, bounds: CGRect,
                        rows: [[Int]], strip: Range<CGFloat>, canExit: Bool, now: ContinuousClock.Instant) -> Int? {
        guard let index = Self.playerIndex(at: point, bounds: bounds, rows: rows, strip: strip) else { return nil }
        guard !fingers.values.contains(where: { $0.index == index }) else { return nil }
        fingers[id] = Contact(index: index, origin: point, canExit: canExit && fingers.isEmpty, pressedAt: now)
        return index
    }

    mutating func end(_ id: ObjectIdentifier) -> Contact? {
        fingers.removeValue(forKey: id)
    }

    var isEmpty: Bool { fingers.isEmpty }
}

private struct MatchTouches: UIViewRepresentable {
    let rows: [[Int]]
    @Binding var timers: [MatchTimer]
    let delay: Duration
    let strip: Range<CGFloat>
    let enabled: Bool
    @Binding var startGate: MatchStartGate
    let exit: () -> Void

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isMultipleTouchEnabled = true
        return view
    }

    func updateUIView(_ view: Surface, context: Context) { view.input = self }

    final class Surface: UIView {
        var input: MatchTouches?
        private var contacts = MatchContacts()

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard let input, let index = MatchContacts.playerIndex(at: point, bounds: bounds, rows: input.rows,
                                                                  strip: input.strip) else { return false }
            // Let stopped players use their SwiftUI controls while preserving the edge swipe.
            if point.x >= MatchContacts.edgeWidth, input.timers[index].isStopped { return false }
            return super.point(inside: point, with: event)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let input, bounds.width > 0, bounds.height > 0 else { return }
            let now = ContinuousClock.now
            let otherTouches = event?.allTouches?.contains {
                !touches.contains($0) && $0.phase != .ended && $0.phase != .cancelled
            } ?? false
            let enabled = input.enabled && input.startGate.allowsPress(at: now, otherTouches: otherTouches)
            let canExit = touches.count == 1 && !input.timers.contains(where: \.isRunning)
            for touch in touches {
                let point = touch.location(in: self)
                guard let index = contacts.begin(ObjectIdentifier(touch), at: point,
                                                 bounds: bounds, rows: input.rows, strip: input.strip,
                                                 canExit: canExit, now: now) else { continue }
                // A running timer must distinguish an edge tap from a back swipe before stopping.
                if point.x < MatchContacts.edgeWidth && input.timers[index].isRunning { continue }
                if enabled { input.timers[index].press(at: now, delay: input.delay) }
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let input else { return }
            let now = ContinuousClock.now
            for touch in touches {
                guard let finger = contacts.end(ObjectIdentifier(touch)) else { continue }
                let point = touch.location(in: self)
                if finger.isBackSwipe(to: point) {
                    input.timers[finger.index].cancel()
                    if finger.canExit, contacts.isEmpty, !input.timers.contains(where: \.isRunning) {
                        input.exit()
                        return
                    }
                    continue
                }
                if finger.origin.x < MatchContacts.edgeWidth, input.timers[finger.index].isRunning {
                    input.timers[finger.index].press(at: finger.pressedAt, delay: .zero)
                } else {
                    input.timers[finger.index].release(at: now)
                }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                if let finger = contacts.end(ObjectIdentifier(touch)) {
                    input?.timers[finger.index].cancel()
                }
            }
        }
    }
}

enum MatchScrambleLayout {
    static func usesLargeDiagrams(event: String, compactFacing: Bool) -> Bool {
        compactFacing && (event == "777" || event == "minx")
    }

    static func stripLimit(size: CGSize, event: String, compactFacing: Bool, padMinx: Bool = false) -> CGFloat {
        if padMinx { return size.height * 0.35 }
        return usesLargeDiagrams(event: event, compactFacing: compactFacing) ? size.height / 2 : size.height / 4
    }

    static func diagramHeight(size: CGSize, compactFacing: Bool = false, event: String = "333",
                              padMinx: Bool = false) -> CGFloat? {
        // Reserve the strip padding and the gap between the two sides.
        let limit = stripLimit(size: size, event: event, compactFacing: compactFacing, padMinx: padMinx)
        let height = floor((limit - 32) / 2)
        if compactFacing {
            guard height >= 56 else { return nil }
            let large = usesLargeDiagrams(event: event, compactFacing: compactFacing)
            let cap: CGFloat = large ? min(112, floor(size.width * 0.28)) : 80
            return min(cap, height)
        }
        guard size.width >= 600, height >= 64 else { return nil }
        return min(112, height)
    }

    static func facingFontSizes(width: CGFloat, compactFacing: Bool = false, padMinx: Bool = false) -> [CGFloat] {
        if padMinx { return [22, 20, 18, 16, 15] }
        if compactFacing { return [18, 16, 15] }
        return width >= 600 ? [22, 20, 18] : []
    }
}

private struct MatchScrambleStrip: View {
    @Environment(\.locale) private var locale
    let algorithm: String?
    let event: String
    let failed: Bool
    let size: CGSize
    let compactFacing: Bool
    let limit: CGFloat
    let padMinx: Bool
    @Binding var stripHeight: CGFloat
    let canExpand: Bool
    let retry: () -> Void
    let expand: () -> Void
    @State private var diagram: Scramble?
    @State private var generationFailed = false
    @State private var focusedSides: Set<String> = []

    private var isMegaminx: Bool { event == "minx" }

    private var largeDiagrams: Bool { MatchScrambleLayout.usesLargeDiagrams(event: event, compactFacing: compactFacing) }

    private var diagramGap: CGFloat { compactFacing ? 8 : 16 }
    private let minxTracking: CGFloat = -0.5

    @ViewBuilder
    private func diagramView(position: String, focused: Bool) -> some View {
        if let diagram {
            MatchDiagram(event: event, scramble: diagram, position: position, focused: focused, onTap: {
                if focused { focusedSides.remove(position) } else { focusedSides.insert(position) }
            })
        } else {
            ProgressView()
        }
    }

    private func diagramFonts(_ algorithm: String, height: CGFloat, inset: CGFloat, defaults: [CGFloat]) -> [CGFloat] {
        guard largeDiagrams else { return defaults }
        guard isMegaminx else { return [14, 13, 12, 11, 10, 9, 8] }
        let width = size.width - 2 * inset - diagramGap - height * 4 / 3
        let columns = algorithm.split(separator: "\n").map(\.count).max() ?? 0
        let untrackedWidth = width - CGFloat(columns) * minxTracking
        return [AppTypography.scrambleFontSize(for: algorithm, preferredSize: 14, width: untrackedWidth)]
    }

    private func facingPair(_ algorithm: String, font: CGFloat, diagramHeight: CGFloat? = nil) -> some View {
        func side(_ position: String) -> some View {
            let rotation: Angle = position == "top" ? .degrees(180) : .zero
            let focused = diagramHeight != nil && focusedSides.contains(position)
            return HStack(spacing: diagramGap) {
                Text(algorithm)
                    .font(.system(size: font, design: .monospaced))
                    .tracking(largeDiagrams && isMegaminx && diagramHeight != nil ? minxTracking : 0)
                    .multilineTextAlignment(isMegaminx ? .leading : .center)
                    .lineSpacing(isMegaminx ? 3 : 0)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .rotationEffect(rotation)
                    .opacity(focused ? 0 : 1)
                    .accessibilityHidden(focused)
                if let diagramHeight {
                    // Measure the same row in both modes so the other side never moves.
                    Color.clear.frame(width: diagramHeight * 4 / 3, height: diagramHeight)
                }
            }
            .padding(.vertical, diagramHeight == nil ? 0 : 8)
            .overlay(alignment: focused ? .center : .trailing) {
                if let diagramHeight {
                    diagramView(position: position, focused: focused)
                        .frame(width: focused ? nil : diagramHeight * 4 / 3, height: focused ? nil : diagramHeight)
                        .rotationEffect(rotation)
                }
            }
        }
        return VStack(spacing: diagramHeight == nil ? 16 : 0) {
            side("top")
            side("bottom")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func loadDiagram(_ algorithm: String) async {
        guard diagram == nil else { return }
        do {
            let svg = try await Engine.diagram(event: event, algorithm: algorithm)
            try Task.checkCancellation()
            diagram = Scramble(algorithm: algorithm, svg: svg)
        } catch {
            if !Task.isCancelled { generationFailed = true }
        }
    }

    var body: some View {
        let language = locale.appLanguage
        let widePhone = UIDevice.current.userInterfaceIdiom == .phone && size.width > size.height
        let inset: CGFloat = widePhone ? 64 : (largeDiagrams ? 8 : 12)
        Group {
            if let algorithm {
                let fonts = MatchScrambleLayout.facingFontSizes(width: size.width, compactFacing: compactFacing,
                                                               padMinx: padMinx)
                ViewThatFits(in: .vertical) {
                    if !generationFailed,
                       let height = MatchScrambleLayout.diagramHeight(size: size, compactFacing: compactFacing,
                                                                     event: event, padMinx: padMinx) {
                        let sizes = diagramFonts(algorithm, height: height, inset: inset, defaults: fonts)
                        ForEach(sizes, id: \.self) { font in
                            facingPair(algorithm, font: font, diagramHeight: height)
                                // Keep both diagrams clear of the Duo status rail.
                                .padding(.horizontal, compactFacing ? 0 : (widePhone ? 32 : 12))
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(focusedSides.count == 2 ? "" : algorithm)
                                .accessibilityIdentifier("match.scramble")
                                .task(id: algorithm) { await loadDiagram(algorithm) }
                        }
                    }
                    compactStrip(algorithm, fonts: fonts, inset: inset, limit: limit)
                }
                .padding(.horizontal, inset)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripHeight = $0 }
                .frame(height: limit)
                .frame(height: min(stripHeight, limit))
            } else if failed {
                Button(language.text("生成失败，点按重试", "Generation failed. Tap to retry"), action: retry)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, minHeight: min(44, limit))
        .onChange(of: size) { focusedSides.removeAll() }
        .onChange(of: algorithm) { focusedSides.removeAll() }
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }

    private func compactStrip(_ algorithm: String, fonts: [CGFloat], inset: CGFloat, limit: CGFloat) -> some View {
        let language = locale.appLanguage
        return Button {
            if canExpand { expand() }
        } label: {
            HStack(spacing: 6) {
                ViewThatFits(in: .vertical) {
                    let width = max(1, size.width - 2 * inset - 24)
                    ForEach(fonts, id: \.self) { font in
                        facingPair(algorithm, font: font).padding(.leading, 24)
                    }
                    if isMegaminx {
                        let font = AppTypography.scrambleFontSize(for: algorithm, preferredSize: 22, width: width)
                        Text(algorithm)
                            .font(.system(size: font, design: .monospaced))
                            .multilineTextAlignment(.leading)
                            .lineSpacing(3)
                            .fixedSize()
                    }
                    ForEach([22, 20, 18, 16, 14], id: \.self) { font in
                        Text(algorithm)
                            .font(.system(size: CGFloat(font), design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if canExpand {
                        Text(algorithm)
                            .font(.system(size: 14, design: .monospaced))
                            .lineLimit(max(1, Int((limit - 16) / 18)))
                    } else {
                        ScrollView {
                            Text(algorithm)
                                .font(.system(size: 14, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(height: max(1, limit - 16))
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.subheadline)
                    .foregroundStyle(.appSecondary)
                    .frame(width: 18)
                    .opacity(canExpand ? 1 : 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: min(44, limit))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(algorithm)
        .accessibilityHint(canExpand ? language.text("查看打乱", "View scramble") : "")
        .accessibilityIdentifier("match.scramble")
    }
}

private struct MatchScrambleDetail: View {
    @Environment(\.locale) private var locale
    let algorithm: String
    let event: String
    let close: () -> Void
    @State private var diagram: Scramble?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            side("top")
                .rotationEffect(.degrees(180))
            ZStack {
                Divider()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(locale.appLanguage.text("关闭", "Close"))
                .accessibilityIdentifier("match.close")
            }
            side("bottom")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, UIDevice.current.userInterfaceIdiom == .phone ? 56 : 44)
        .background(Color(uiColor: .systemBackground))
        .accessibilityAction(.escape, close)
        .task(id: attempt) { await loadDiagram() }
    }

    private func loadDiagram() async {
        failed = false
        do {
            let svg = try await Engine.diagram(event: event, algorithm: algorithm)
            try Task.checkCancellation()
            diagram = Scramble(algorithm: algorithm, svg: svg)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func side(_ position: String) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let horizontal = size.width > size.height * 1.65
            let layout = horizontal ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
            let width = horizontal ? (size.width - 20) * 0.6 : size.width
            let font = UIFont.monospacedSystemFont(ofSize: 26, weight: .regular)
            let bounds = (algorithm as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
            let preferred = max(size.height * 0.32, bounds.height * 1.15 + 20)
            let height = horizontal ? size.height : min(preferred, (size.height - 12) * 0.56)
            layout {
                formula(algorithm, width: width)
                    .frame(width: width, height: height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityLabel(algorithm)
                    .accessibilityIdentifier("match.fullScramble.\(position)")
                Group {
                    if let diagram {
                        MatchDiagram(event: event, scramble: diagram, position: position)
                            .id(diagram.id)
                    } else if failed {
                        Button(locale.appLanguage.text("打乱图加载失败，点按重试", "Diagram failed to load. Tap to retry.")) {
                            failed = false
                            attempt += 1
                        }
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func formula(_ algorithm: String, width: CGFloat) -> some View {
        let minx = event == "minx"
        return ViewThatFits(in: .vertical) {
            ForEach([26, 24, 22, 20, 18, 16, 14], id: \.self) { value in
                let preferred = CGFloat(value)
                let font = minx ? AppTypography.scrambleFontSize(for: algorithm, preferredSize: preferred, width: width) : preferred
                Text(algorithm)
                    .font(.system(size: font, design: .monospaced))
                    .lineSpacing(font * 0.14)
                    .fixedSize(horizontal: minx, vertical: true)
            }
            ScrollView {
                Text(algorithm)
                    .font(.system(size: 16, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(minx ? .leading : .center)
    }
}

private struct MatchDiagram: View {
    let event: String
    @Environment(\.locale) private var locale
    let scramble: Scramble
    let position: String
    var focused = false
    var onTap: (() -> Void)?
    @State private var result: SVGView.RenderResult?
    @State private var attempt = 0

#if DEBUG
    private static let simulatedStalls: Int = {
        let environment = ProcessInfo.processInfo.environment
        guard environment["CUBEGIN_UI_TEST_SESSION"].flatMap(UUID.init(uuidString:)) != nil else { return 0 }
        return environment["CUBEGIN_UI_TEST_MATCH_STALLS"].flatMap(Int.init) ?? 0
    }()
#endif

    private var renderer: SVGView {
        var view = SVGView(event: event, request: .init(scramble), nextRequest: nil, alignment: .center, renderResult: $result, source: .match)
#if DEBUG
        view.stallForTesting = position == "top" && attempt < Self.simulatedStalls
#endif
        return view
    }

    private func retry() {
        result = nil
        attempt += 1
    }

    var body: some View {
        let language = locale.appLanguage
        ZStack {
            renderer
                .id(attempt)
                .onChange(of: result) {
                    // A lost WebKit process must not leave the formula hidden behind a failed zoom.
                    if focused && result?.isDisplayed == false { onTap?() }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if let result {
                if result.isDisplayed {
                    Group {
                        if let onTap {
                            Button(action: onTap) {
                                Color.clear.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Color.clear.accessibilityElement()
                        }
                    }
                    .accessibilityLabel(focused ? language.text("显示打乱", "Show scramble")
                                        : language.text("打乱状态图", "Scramble diagram"))
                    .accessibilityIdentifier(focused ? "match.diagram.restore.\(position)" : "match.diagram.\(position)")
                } else if attempt == 0 {
                    // A timed-out navigation can still succeed. Keep the other side and its zoom intact.
                    ProgressView().task {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        guard !Task.isCancelled, self.result == result else { return }
                        retry()
                    }
                } else {
                    Button(action: retry) {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(language.text("打乱图加载失败，点按重试", "Diagram failed to load. Tap to retry."))
                    .accessibilityIdentifier("match.diagram.retry.\(position)")
                }
            } else {
                ProgressView()
            }
        }
    }
}

struct MatchOrientation: UIViewControllerRepresentable {
    @MainActor static weak var active: Controller?

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        private weak var scene: UIWindowScene?
        private var previous: UIInterfaceOrientationMask = .portrait

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard traitCollection.userInterfaceIdiom == .phone, let scene = view.window?.windowScene,
                  MatchOrientation.active !== self else { return }
            self.scene = scene
            switch scene.effectiveGeometry.interfaceOrientation {
            case .landscapeLeft: previous = .landscapeLeft
            case .landscapeRight: previous = .landscapeRight
            default: previous = .portrait
            }
            MatchOrientation.active = self
            view.window?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            guard MatchOrientation.active === self else { return }
            MatchOrientation.active = nil
            scene?.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene?.requestGeometryUpdate(.iOS(interfaceOrientations: previous))
        }
    }
}
