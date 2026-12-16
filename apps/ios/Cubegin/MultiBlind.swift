import AVFoundation
import SwiftUI

@MainActor
final class VoicePlaybackSession {
    private static var users = 0
    private static var original: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    private let session = AVAudioSession.sharedInstance()
    private var active = false

    func activate() throws {
        guard !active else { return }
        if Self.users == 0 {
            let previous = (session.category, session.mode, session.categoryOptions)
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            do {
                try session.setActive(true)
            } catch {
                try? session.setCategory(previous.0, mode: previous.1, options: previous.2)
                throw error
            }
            Self.original = previous
        }
        Self.users += 1
        active = true
    }

    func end() {
        guard active else { return }
        active = false
        Self.users -= 1
        guard Self.users == 0, let (category, mode, options) = Self.original else { return }
        Self.original = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(category, mode: mode, options: options)
    }
}

@MainActor
final class TimerVoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playing: String?
    @Published var failed = false
    private var player: AVAudioPlayer?
    private let session = VoicePlaybackSession()

    func toggle(_ clip: String) {
        if playing == clip { stop() } else { play(clip) }
    }

    func play(_ clip: String) {
        stop()
        do {
            guard let audio = try TimerModel.bundledInspectionPlayer(clip) else {
                failed = true
                return
            }
            try session.activate()
            audio.delegate = self
            guard audio.prepareToPlay(), audio.play() else {
                stop()
                failed = true
                return
            }
            player = audio
            playing = clip
        } catch {
            stop()
            failed = true
        }
    }

    func stop() {
        player?.delegate = nil
        player?.stop()
        player = nil
        playing = nil
        session.end()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        finish(ObjectIdentifier(player), success: flag)
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        finish(ObjectIdentifier(player), success: false)
    }

    private nonisolated func finish(_ id: ObjectIdentifier, success: Bool) {
        Task { @MainActor [weak self] in
            guard let self, let player = self.player, ObjectIdentifier(player) == id else { return }
            self.stop()
            self.failed = !success
        }
    }
}

@MainActor
struct MultiBlindVoice {
    let announce: (String) -> Void
    let cancel: () -> Void

    init(announce: @escaping (String) -> Void, cancel: @escaping () -> Void) {
        self.announce = announce
        self.cancel = cancel
    }

    init() {
        let player = TimerVoicePlayer()
        announce = { player.play($0) }
        cancel = { player.stop() }
    }

    static func clip(minutes: Int, voice: InspectionVoice, language: AppLanguage) -> String {
        let prefix = language == .english ? "en" : "zh"
        return "\(prefix)-\(voice.rawValue)-multi-\(minutes)"
    }
}

struct MultiBlind {
    static let event = "333mbf"
    static let counts = 2...100
    static let limit = 3600
    static let countKey = "timer.multiBlindCount"
    static let voiceKey = "timer.multiBlindVoice"

    let solved: Int
    let attempted: Int
    var penalties = 0
    static func penaltyRange(for attempts: Int) -> ClosedRange<Int> { 0...attempts }
    var header: String { ratio + (penalties == 0 ? "" : ":\(penalties)") + "\n" }
    func adjusted(_ seconds: Double) -> Double { seconds + Double(penalties) * 2 }

    var failed: Int { attempted - solved }
    var points: Int { solved - failed }
    var penalty: SolvePenalty? { points < 0 || solved < 2 ? .dnf : nil }
    var ratio: String { "\(solved)/\(attempted)" }
    var project: RelayProject { .repeated("333bld", attempted) }

    static func time(_ seconds: Double) -> String {
        let whole = Int(seconds)
        return String(format: "%ld:%02ld", whole / 60, whole % 60)
    }

    // WCA 9f12c. Milliseconds are retained for the timer but never break a tie.
    struct Score: Comparable {
        let points: Int
        let seconds: Int
        let failed: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            if lhs.points != rhs.points { return lhs.points > rhs.points }
            if lhs.seconds != rhs.seconds { return lhs.seconds < rhs.seconds }
            return lhs.failed < rhs.failed
        }
    }

    func score(_ seconds: Double) -> Score {
        Score(points: points, seconds: Int(adjusted(seconds)), failed: failed)
    }

    static func better(_ lhs: Solve, _ rhs: Solve) -> Bool {
        guard let a = lhs.multiBlind, let b = rhs.multiBlind else { return false }
        if a.penalty != b.penalty { return a.penalty == nil }
        return a.score(lhs.seconds) < b.score(rhs.seconds)
    }

    struct Entry: Identifiable {
        let id: Solve.ID
        let score: Score
        let result: MultiBlind
        var ratio: String { result.ratio }
        var rank = 0

        init?(_ solve: Solve) {
            guard solve.penalty != .dnf, let result = solve.multiBlind, result.penalty == nil else { return nil }
            id = solve.id
            score = result.score(solve.seconds)
            self.result = result
        }

        var resultText: String { ratio + " " + MultiBlind.time(Double(score.seconds)) }
    }

    static func leaderboard(_ entries: [Entry]) -> [Entry] {
        let ordered = entries.sorted { $0.score < $1.score }
        var leaders: [Entry] = []
        for (index, var entry) in ordered.enumerated() {
            if let previous = leaders.last, previous.score == entry.score {
                entry.rank = previous.rank
            } else {
                guard index < 12 else { break }
                entry.rank = index + 1
            }
            leaders.append(entry)
        }
        return leaders
    }
}

extension Solve {
    // Multi-blind batches have one score line followed by the original relay payload.
    var multiBlind: MultiBlind? {
        guard event == MultiBlind.event else { return nil }
        let header = scramble.prefix(while: { $0 != "\n" }).split(separator: ":", omittingEmptySubsequences: false)
        guard header.count == 1 || header.count == 2 else { return nil }
        let penalties = header.count == 2 ? Int(header[1]) ?? -1 : 0
        // Older saved results allowed higher counts. Keep them readable until edited.
        guard (0...Int(Int32.max)).contains(penalties) else { return nil }
        let parts = header[0].split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let solved = Int(parts[0]), let count = Int(parts[1]),
              MultiBlind.counts.contains(count), (0...count).contains(solved) else { return nil }
        return MultiBlind(solved: solved, attempted: count, penalties: penalties)
    }

    var batchText: String {
        event == MultiBlind.event ? String(scramble.drop(while: { $0 != "\n" }).dropFirst()) : scramble
    }
}

struct MultiBlindDraft: Identifiable {
    let id = UUID()
    let seconds: Double
    let attempted: Int
    let method: SolveEntryMethod
}

struct CubeCountControl: View {
    @Binding var count: Int
    let range: ClosedRange<Int>
    enum Field { case attempted, solved, penalties }
    var field: Field = .attempted
    private var prefix: String { field == .penalties ? "multi.penalty" : "multi" }
    private var title: String {
        let language = locale.appLanguage
        switch field {
        case .attempted: return language.text("尝试数量", "Cubes attempted")
        case .solved: return language.text("成功还原", "Solved")
        case .penalties: return language.text("罚时次数", "+2 penalties")
        }
    }
    @State private var editing = false
    @State private var number = ""
    @Environment(\.locale) private var locale

    var body: some View {
        let language = locale.appLanguage
        HStack(spacing: 6) {
            step(-1)
            Button {
                number = String(count)
                editing = true
            } label: {
                HStack(spacing: 4) {
                    Text(String(count))
                    if field == .solved { Text("/ \(range.upperBound)").foregroundStyle(.secondary) }
                }
                .font(field == .attempted ? .headline : .title3.weight(.medium))
                .monospacedDigit()
                .frame(minWidth: field == .attempted ? 44 : 96, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(prefix + ".count")
            step(1)
        }
        .alert(title, isPresented: $editing) {
            TextField("\(range.lowerBound)–\(range.upperBound)", text: $number)
                .keyboardType(.asciiCapableNumberPad)
            Button(language.text("取消", "Cancel"), role: .cancel) {}
            Button(language.text("确定", "OK")) { if let validNumber { count = validNumber } }
                .disabled(validNumber == nil)
        } message: {
            Text("\(range.lowerBound)–\(range.upperBound)")
        }
    }

    private var validNumber: Int? {
        guard number.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(number), range.contains(value) else { return nil }
        return value
    }

    private func step(_ delta: Int) -> some View {
        Button { count += delta } label: {
            Image(systemName: delta > 0 ? "plus" : "minus")
                .font(.body.weight(.medium))
                .frame(width: 34, height: 34)
                .background(.quaternary, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!range.contains(count + delta))
        .accessibilityIdentifier(prefix + (delta > 0 ? ".plus" : ".minus"))
    }
}

struct MultiBlindSheet: View {
    let seconds: Double
    let attempted: Int
    var discard: (() -> Void)?
    let save: (Int, Int) -> Bool
    @State var solved: Int
    @State var penalties = 0
    @State private var confirming = false
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let height: CGFloat = seconds >= Double(MultiBlind.limit) ? 290 : 255
        if UIDevice.current.userInterfaceIdiom == .pad {
            panel.frame(idealHeight: height)
                .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        } else {
            panel.presentationDetents([.height(height), .large])
        }
    }

    private var panel: some View {
        let language = locale.appLanguage
        let result = MultiBlind(solved: solved, attempted: attempted, penalties: penalties)
        return NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if seconds >= Double(MultiBlind.limit) {
                        Text(language.text("已达到时间上限", "Time limit reached")).foregroundStyle(.orange)
                    }
                    VStack(spacing: 6) {
                        HStack {
                            Text(language.text("成功还原", "Solved"))
                            Spacer()
                            CubeCountControl(count: $solved, range: 0...attempted, field: .solved)
                        }
                        HStack {
                            Text(language.text("罚时次数", "+2 penalties"))
                            Spacer()
                            CubeCountControl(count: $penalties, range: MultiBlind.penaltyRange(for: attempted), field: .penalties)
                        }
                    }
                    .frame(maxWidth: 360)
                    HStack(spacing: 10) {
                        Text(result.penalty == nil ? language.text("得分 \(result.points)", "Points: \(result.points)") : "DNF")
                            .foregroundStyle(result.penalty == nil ? Color.primary : Color.red)
                        if penalties > 0 {
                            Text("·").foregroundStyle(.tertiary)
                            Text(MultiBlind.time(result.adjusted(seconds)))
                                .accessibilityIdentifier("multi.adjusted")
                            Text(language.text("+\(penalties * 2) 秒", "+\(penalties * 2)s"))
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                        }
                    }
                    .font(.headline.monospacedDigit())
                    .padding(.top, 4)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(language.text("本次成绩", "Result"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if discard != nil {
                        Button(language.text("放弃", "Discard"), role: .destructive) { confirming = true }
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("multi.discard")
                    } else {
                        Button(language.text("取消", "Cancel")) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("保存", "Save")) { if save(solved, penalties) { dismiss() } }
                        .disabled(!MultiBlind.penaltyRange(for: attempted).contains(penalties))
                        .accessibilityIdentifier("multi.save")
                }
            }
            .alert(language.text("放弃本次成绩？", "Discard this result?"), isPresented: $confirming) {
                Button(language.text("取消", "Cancel"), role: .cancel) {}
                Button(language.text("放弃", "Discard"), role: .destructive) { discard?() }
            }
        }
        .interactiveDismissDisabled(discard != nil)
    }
}

struct MultiBlindStatistics {
    let leaders: [MultiBlind.Entry]
    let count: String
    let score: String
    let solved: String
    let time: String

    init(valid: [MultiBlind.Entry], total: Int) {
        leaders = MultiBlind.leaderboard(valid)
        let best = leaders.first
        let numeratorWidth = String(max(valid.count, best?.result.solved ?? 0)).count
        let denominatorWidth = String(max(total, best?.result.attempted ?? 0)).count
        // Match both line widths so the monospaced values also scale together.
        let ratio = { (numerator: Int, denominator: Int) in
            String(format: "%*ld / %-*ld", Int32(numeratorWidth), numerator, Int32(denominatorWidth), denominator)
        }
        count = ratio(valid.count, total)
        score = best.map { String($0.score.points) } ?? "—"
        solved = best.map { ratio($0.result.solved, $0.result.attempted) } ?? "—"
        time = best.map { MultiBlind.time(Double($0.score.seconds)) } ?? "—"
    }
}

struct MultiBlindSummary: View {
    let solves: [Solve]
    let openSolve: (Solve.ID) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        let language = locale.appLanguage
        let valid = solves.compactMap(MultiBlind.Entry.init)
        let stats = MultiBlindStatistics(valid: valid, total: solves.count)
        let green = resultBestColor(for: colorScheme)
        Section {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16) {
                statisticsMetric(language.text("有效 / 总次数", "Valid / Total"), value: stats.count)
                statisticsMetric(language.text("最高得分", "Best score"), value: stats.score)
                statisticsMetric(language.text("最佳成绩 · 还原", "Best result · Solved"),
                                 value: stats.solved, color: green)
                statisticsMetric(language.text("最佳成绩 · 用时", "Best result · Time"),
                                 value: stats.time, color: green)
            }
            .padding(.vertical, 10)
        }
        if !stats.leaders.isEmpty {
            Section {
                StatisticsCardSection(title: language.text("成绩排行", "Rankings")) {
                    MultiBlindRankings(entries: stats.leaders, language: language, openSolve: openSolve)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }
}

struct MultiBlindRankings: View {
    let entries: [MultiBlind.Entry]
    let language: AppLanguage
    var openSolve: ((Solve.ID) -> Void)?
    @ScaledMetric(relativeTo: .caption) private var rankWidth: CGFloat = 36
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            rankColumns(language.text("排名", "Rank"), time: language.text("用时", "Time"),
                        points: language.text("得分", "Points")) {
                Text(language.text("还原", "Solved"))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            ForEach(entries) { entry in
                if let openSolve {
                    Button { openSolve(entry.id) } label: {
                        row(entry).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text("第 \(entry.rank) 名，\(entry.resultText)，\(entry.score.points) 分",
                                                      "Rank \(entry.rank), \(entry.resultText), \(entry.score.points) points"))
                    .accessibilityIdentifier("multi.rank.\(entry.rank)")
                } else {
                    row(entry).frame(minHeight: 24)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }

    private func row(_ entry: MultiBlind.Entry) -> some View {
        rankColumns(String(entry.rank), time: MultiBlind.time(Double(entry.score.seconds)),
                    points: String(entry.score.points)) {
            HStack(spacing: 5) {
                Text(String(entry.result.solved)).frame(maxWidth: .infinity, alignment: .trailing)
                Text("/").foregroundStyle(.tertiary).accessibilityHidden(true)
                Text(String(entry.result.attempted)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font((openSolve == nil ? Font.caption : .subheadline).monospacedDigit())
        .foregroundStyle(entry.rank == 1 ? resultBestColor(for: colorScheme) : Color.primary)
    }

    private func rankColumns(_ rank: String, time: String, points: String,
                             @ViewBuilder solved: () -> some View) -> some View {
        HStack(spacing: 7) {
            Text(rank).fontWeight(.medium).frame(width: rankWidth, alignment: .leading)
            solved().frame(maxWidth: .infinity)
            Text(time).frame(maxWidth: .infinity, alignment: .trailing)
            Text(points).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
