import SwiftUI

struct MatchRecord: Identifiable, Codable, Sendable {
    struct Result: Codable, Sendable {
        let elapsed: Duration
        let penalty: SolvePenalty?
    }

    struct Round: Codable, Sendable {
        let scramble: String
        let results: [Result]

        init?(scramble: String, timers: [MatchTimer]) {
            let results = timers.compactMap { timer -> Result? in
                guard case .stopped(let elapsed, let penalty) = timer else { return nil }
                return Result(elapsed: elapsed, penalty: penalty)
            }
            guard results.count == timers.count, (2...4).contains(results.count) else { return nil }
            self.scramble = scramble
            self.results = results
        }
    }

    let id: UUID
    let finishedAt: Date
    let event: String
    let players: Int
    let format: MatchFormat
    let rounds: [Round]

    init(settings: MatchSettings, rounds: [Round], finishedAt: Date = Date()) {
        id = UUID()
        self.finishedAt = finishedAt
        event = settings.event
        players = settings.players
        format = settings.format
        self.rounds = rounds
    }

    var timers: [[MatchTimer]] {
        rounds.map { round in round.results.map { .stopped($0.elapsed, penalty: $0.penalty) } }
    }

    var isValid: Bool {
        (2...4).contains(players) && !rounds.isEmpty && rounds.allSatisfy { round in
            round.results.count == players && round.results.allSatisfy {
                $0.elapsed >= .zero && $0.elapsed <= MatchTimer.limit
            }
        }
    }
}

actor MatchHistoryStore {
    static let shared: MatchHistoryStore = {
        var root = URL.applicationSupportDirectory
#if DEBUG
        if let session = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_SESSION"],
           let id = UUID(uuidString: session) {
            root = FileManager.default.temporaryDirectory.appending(path: id.uuidString)
        }
#endif
        return MatchHistoryStore(directory: root.appending(path: "MatchHistory/v1"))
    }()

    private let directory: URL

    init(directory: URL) { self.directory = directory }

    func save(_ record: MatchRecord) throws {
        guard record.isValid else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: record.id.uuidString + ".json")
        try JSONEncoder().encode(record).write(to: file, options: .atomic)
    }

    func load() throws -> (records: [MatchRecord], failed: Bool) {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch CocoaError.fileReadNoSuchFile {
            return ([], false)
        }
        var records: [MatchRecord] = []
        var failed = false
        let decoder = JSONDecoder()
        for file in files where file.pathExtension == "json" {
            try Task.checkCancellation()
            guard let record = try? decoder.decode(MatchRecord.self, from: Data(contentsOf: file)),
                  record.isValid, record.id.uuidString == file.deletingPathExtension().lastPathComponent else {
                failed = true
                continue
            }
            records.append(record)
        }
        return (records.sorted { $0.finishedAt > $1.finishedAt }, failed)
    }
}

struct MatchHistoryView: View {
    @Environment(\.locale) private var locale
    @State private var records: [MatchRecord]?
    @State private var selected: MatchRecord?
    @State private var failed = false
    @State private var attempt = 0
    @State private var trackedOpen = false

    var body: some View {
        let language = locale.appLanguage
        Group {
            if let records {
                if records.isEmpty && !failed {
                    ContentUnavailableView(language.text("暂无 PK 记录", "No matches yet"),
                                           systemImage: "clock.arrow.circlepath",
                                           description: Text(language.text("结算后，对局会自动保存在这里。", "Matches appear here after scoring.")))
                        .accessibilityIdentifier("match.history.empty")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if failed {
                                Label(language.text("部分 PK 记录读取失败", "Some matches could not be loaded"),
                                      systemImage: "exclamationmark.triangle")
                                Button(language.text("重试", "Retry")) { attempt += 1 }
                            }
                            ForEach(records) { record in
                                Button {
                                    AppTelemetry.record(.featureUsed(.match(.historyDetail)))
                                    selected = record
                                } label: {
                                    row(record, language: language)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("match.history.record")
                            }
                        }
                        .frame(maxWidth: 640)
                        .padding(.horizontal, LandscapeContentInsets.contentMargin)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .appBackground()
        .navigationTitle(language.text("PK 历史", "Match history"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: attempt) {
            if !trackedOpen {
                trackedOpen = true
                AppTelemetry.record(.featureUsed(.match(.historyOpen)))
            }
            do {
                let result = try await MatchHistoryStore.shared.load()
                guard !Task.isCancelled else { return }
                if result.failed {
                    AppTelemetry.record(.loadMatches, .validationFailed, impact: result.records.isEmpty ? .blocked : .degraded)
                }
                records = result.records
                failed = result.failed
            } catch {
                guard !Task.isCancelled else { return }
                AppTelemetry.record(.loadMatches, .readFailed)
                records = []
                failed = true
            }
        }
        .fullScreenCover(item: $selected) { record in
            MatchReport(record: record, finish: { selected = nil })
        }
    }

    private func row(_ record: MatchRecord, language: AppLanguage) -> some View {
        let players = language.text("%@ 人", "%@ players", String(record.players))
        let count = record.rounds.count
        let rounds = language.text("%@ 轮", count == 1 ? "%@ round" : "%@ rounds", String(count))
        return HStack(spacing: 12) {
            Image("Event-\(record.event)")
                .resizable().scaledToFit().frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(ScrambleCatalog.title(record.event, in: language)).font(.headline)
                Text([players, record.format.title(in: language), rounds].joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(shareRecordedAt(record.finishedAt, locale: locale))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(18)
        .background { cardSurface(RoundedRectangle(cornerRadius: 24)) }
        .contentShape(Rectangle())
    }
}
