import SwiftUI

struct MatchRecord: Identifiable, Codable, Equatable, Sendable {
    struct Result: Codable, Equatable, Sendable {
        let elapsed: Duration
        let penalty: SolvePenalty?
    }

    struct Round: Codable, Equatable, Sendable {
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

extension SyncRecord {
    // Matches are immutable. The same match on two devices has the same version.
    static func matchEntry(id: UUID, record: MatchRecord?) -> Self {
        SyncRecord(id: id, revision: record == nil ? 2 : 1, replicaID: id, solve: nil, match: record)
    }

    var isMatchEntry: Bool {
        guard solve == nil, metadata == nil, importGeneration == nil else { return false }
        guard let match else { return revision == 2 }
        return revision == 1 && match.id == id && match.isValid
    }
}

actor MatchHistoryStore {
    static let localChange = Notification.Name("MatchHistory.localChange")
    static let remoteChange = Notification.Name("MatchHistory.remoteChange")

    private struct Deletion: Codable {
        let deletedMatch: UUID
    }

    private struct Snapshot {
        var entries: [UUID: SyncRecord] = [:]
        var failed = false
    }

    private var cached: Snapshot?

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
        // A report can reappear after dismissal. Never replace a previously saved ID or its deletion.
        guard !FileManager.default.fileExists(atPath: file(for: record.id).path) else { return }
        try write(.matchEntry(id: record.id, record: record))
        NotificationCenter.default.post(name: Self.localChange, object: nil)
    }

    func delete(_ id: UUID) throws {
        try write(.matchEntry(id: id, record: nil))
        NotificationCenter.default.post(name: Self.localChange, object: nil)
    }

    private func file(for id: UUID) -> URL {
        directory.appending(path: id.uuidString + ".json")
    }

    private func write(_ entry: SyncRecord) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Replace the entire match atomically, retaining only its ID after deletion.
        let encoder = JSONEncoder()
        let data = try entry.match.map { try encoder.encode($0) } ?? encoder.encode(Deletion(deletedMatch: entry.id))
        try data.write(to: file(for: entry.id), options: .atomic)
        cached?.entries[entry.id] = entry
    }

    func load() throws -> (records: [MatchRecord], failed: Bool) {
        let state = try snapshot(refresh: true)
        let records = state.entries.values.compactMap(\.match)
        return (records.sorted { $0.finishedAt > $1.finishedAt }, state.failed)
    }

    private func snapshot(refresh: Bool = false) throws -> Snapshot {
        if !refresh, let cached, !cached.failed { return cached }
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch CocoaError.fileReadNoSuchFile {
            cached = Snapshot()
            return Snapshot()
        }
        var state = Snapshot()
        let decoder = JSONDecoder()
        for file in files where file.pathExtension == "json" {
            try Task.checkCancellation()
            let name = file.deletingPathExtension().lastPathComponent
            guard let id = UUID(uuidString: name), id.uuidString == name,
                  let data = try? Data(contentsOf: file) else {
                state.failed = true
                continue
            }
            if let record = try? decoder.decode(MatchRecord.self, from: data), record.isValid, record.id == id {
                state.entries[id] = .matchEntry(id: id, record: record)
            } else if (try? decoder.decode(Deletion.self, from: data))?.deletedMatch == id {
                state.entries[id] = .matchEntry(id: id, record: nil)
            } else {
                state.failed = true
            }
        }
        cached = state
        return state
    }

    func synchronize(with transport: any ResultsCloudTransport, account: String) async throws {
        try Task.checkCancellation()
        try await transport.prepareZone(for: account)
        let local = try snapshot()
        var replica = ResultsSyncReplica(state: .init(replicaID: UUID(), records: local.entries))
        _ = try await replica.sync(with: transport)
        guard try await transport.accountID() == account else { throw CloudSyncFailure.accountChanged }
        try Task.checkCancellation()
        // A local deletion may have happened while CloudKit was returning an older match.
        let current = try snapshot()
        var changed = false
        defer {
            if changed { NotificationCenter.default.post(name: Self.remoteChange, object: nil) }
        }
        for entry in replica.state.records.values where entry.wins(over: current.entries[entry.id]) {
            try Task.checkCancellation()
            guard entry.isMatchEntry else { throw SyncBatchFailure.invalidRecord }
            try write(entry)
            changed = true
        }
        if current.failed { throw CloudSyncFailure.localStorage }
    }
}

struct MatchHistoryView: View {
    @Environment(\.locale) private var locale
    @State private var records: [MatchRecord]?
    @State private var selected: MatchRecord?
    @State private var pendingDeletion: UUID?
    @State private var deleteFailed = false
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
                    List {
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
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 6, leading: LandscapeContentInsets.contentMargin,
                                                      bottom: 6, trailing: LandscapeContentInsets.contentMargin))
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button { pendingDeletion = record.id } label: {
                                    Image(uiImage: GroupSwipeIcons.standaloneDelete)
                                }
                                .accessibilityLabel(language.text("删除", "Delete"))
                                .accessibilityIdentifier("match.history.delete")
                                .tint(.clear)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.vertical, 6, for: .scrollContent)
                    .frame(maxWidth: 640 + 2 * LandscapeContentInsets.contentMargin)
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
        .onReceive(NotificationCenter.default.publisher(for: MatchHistoryStore.remoteChange)
            .receive(on: RunLoop.main)) { _ in attempt += 1 }
        .alert(language.text("删除这场 PK 记录？", "Delete this match?"), isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), presenting: pendingDeletion) { id in
            Button(language.text("取消", "Cancel"), role: .cancel) {}
            Button(language.text("删除", "Delete"), role: .destructive) {
                Task {
                    do {
                        try await MatchHistoryStore.shared.delete(id)
                        attempt += 1
                    } catch {
                        deleteFailed = true
                    }
                }
            }
        } message: { _ in
            Text(language.text("删除后无法恢复。同步时，其他设备上的这场记录也会删除。",
                               "This cannot be undone. Syncing also deletes this match on your other devices."))
        }
        .alert(language.text("PK 记录删除失败", "Could not delete match"), isPresented: $deleteFailed) {
            Button(language.text("确定", "OK")) {}
        }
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
                if let selected, !result.records.contains(where: { $0.id == selected.id }) { self.selected = nil }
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
                    .font(.subheadline).foregroundStyle(.appSecondary)
                Text(shareRecordedAt(record.finishedAt, locale: locale))
                    .font(.caption.monospacedDigit()).foregroundStyle(.appSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(18)
        .background { cardSurface(RoundedRectangle(cornerRadius: 24)) }
        .contentShape(Rectangle())
    }
}
