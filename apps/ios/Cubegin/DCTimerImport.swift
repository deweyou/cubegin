import CryptoKit
import Foundation
import SQLite3
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct DCTimerBackup: Sendable {
    struct Entry: Sendable {
        let id: UUID
        let milliseconds: Int64
        let penalty: SolvePenalty?
        let scramble: String
        let date: Date
    }

    struct Session: Identifiable, Sendable {
        let id: Int64
        let name: String
        let entries: [Entry]
        var scrambleType: Int64?
    }

    let sessions: [Session]

    enum Failure: LocalizedError {
        case invalidBackup
        case invalidResult
        case noResults

        var telemetryReason: FailureReason {
            switch self {
            case .invalidBackup: .invalidBackup
            case .invalidResult: .invalidResult
            case .noResults: .emptyBackup
            }
        }

        var errorDescription: String? {
            let language = AppLanguage.saved
            switch self {
            case .invalidBackup: return language.text("无法读取这份备份。请重新选择 DCTimer 的 spdcube.sqlite。", "Couldn’t read this backup. Select spdcube.sqlite from DCTimer and try again.")
            case .invalidResult: return language.text("有些成绩读不出来。请检查 DCTimer 的备份文件。", "Some results could not be read. Check your DCTimer backup.")
            case .noResults: return language.text("这份备份没有成绩。", "This backup has no results.")
            }
        }
    }

    static func read(_ url: URL, timeZone: TimeZone = .current) throws -> Self {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        // DCTimer or the file provider may still own the selected file.
        var coordinationError: NSError?
        var result: Result<Self, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readableURL in
            result = Result { try readDatabase(readableURL, timeZone: timeZone) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw Failure.invalidBackup }
        return try result.get()
    }

    private static func readDatabase(_ url: URL, timeZone: TimeZone) throws -> Self {
        var connection: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(connection) }
        guard status == SQLITE_OK, let connection else { throw Failure.invalidBackup }
        try query(connection, "PRAGMA trusted_schema = OFF") { _ in }

        // DCTimer-iOS DCTData stores session zero separately from sessiontb.
        var names: [Int64: String] = [:]
        try query(connection, "SELECT rowid, name FROM sessiontb") {
            names[sqlite3_column_int64($0, 0)] = string($0, 1) ?? ""
        }

        var types: [Int64: Int64] = [:]
        var hasTypeTable = false
        try query(connection, "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'scrtypetb'") { _ in
            hasTypeTable = true
        }
        if hasTypeTable {
            try query(connection, "SELECT sesid, type FROM scrtypetb ORDER BY rowid") { row in
                if sqlite3_column_type(row, 0) == SQLITE_INTEGER, sqlite3_column_type(row, 1) == SQLITE_INTEGER {
                    types[sqlite3_column_int64(row, 0)] = sqlite3_column_int64(row, 1)
                }
            }
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        var sessions: [Int64: [Entry]] = [:]
        try query(connection, "SELECT sesid, rest, resp, scr, date, id FROM resulttb ORDER BY id") { row in
            guard sqlite3_column_type(row, 0) == SQLITE_INTEGER,
                  sqlite3_column_type(row, 1) == SQLITE_INTEGER,
                  sqlite3_column_type(row, 2) == SQLITE_INTEGER,
                  sqlite3_column_type(row, 5) == SQLITE_INTEGER,
                  let timestamp = string(row, 4), let date = formatter.date(from: timestamp) else {
                throw Failure.invalidResult
            }
            let milliseconds = sqlite3_column_int64(row, 1)
            guard milliseconds >= 0 else { throw Failure.invalidResult }
            let penalty: SolvePenalty?
            switch sqlite3_column_int64(row, 2) {
            case 0: penalty = nil
            case 1: penalty = .plusTwo
            case 2: penalty = .dnf
            default: throw Failure.invalidResult
            }
            let sessionID = sqlite3_column_int64(row, 0)
            let rowID = sqlite3_column_int64(row, 5)
            let scramble = string(row, 3) ?? ""
            let id = solveID(session: sessionID, row: rowID, milliseconds: milliseconds, timestamp: timestamp, scramble: scramble)
            let entry = Entry(id: id, milliseconds: milliseconds, penalty: penalty, scramble: scramble, date: date)
            sessions[sessionID, default: []].append(entry)
        }
        let sessionIDs = Set(names.keys).union(sessions.keys).sorted()
        return Self(sessions: sessionIDs.map { id in
            Session(id: id, name: names[id] ?? "", entries: sessions[id] ?? [], scrambleType: types[id])
        })
    }

    private static func solveID(session: Int64, row: Int64, milliseconds: Int64, timestamp: String, scramble: String) -> UUID {
        // Use the source wall time and raw scramble so retries in a new time zone or import mode keep the same ID.
        let key = "dctimer-ios:\(session):\(row):\(milliseconds):\(timestamp):\(scramble)"
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func query(_ connection: OpaquePointer, _ sql: String, _ row: (OpaquePointer) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.invalidBackup
        }
        defer { sqlite3_finalize(statement) }
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            try row(statement)
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw Failure.invalidBackup }
    }

    private static func string(_ statement: OpaquePointer, _ column: Int32) -> String? {
        guard let bytes = sqlite3_column_text(statement, column) else { return nil }
        return String(decoding: UnsafeBufferPointer(start: bytes, count: Int(sqlite3_column_bytes(statement, column))), as: UTF8.self)
    }
}

struct DCTimerImportPlan: Identifiable, Sendable {
    struct ValidationFailure: Error {}

    struct Session: Identifiable, Sendable {
        let source: DCTimerBackup.Session
        var id: Int64 { source.id }
        var name: String { source.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        private(set) var event: String?
        var solves: [Solve] { event.flatMap { cache[$0]?.solves } ?? [] }
        var skipped: Int { source.entries.count - solves.count }
        var converted: Int { event.flatMap { cache[$0]?.converted } ?? 0 }

        private struct Validation: Sendable {
            var solves: [Solve] = []
            var converted = 0
        }
        private var cache: [String: Validation] = [:]

        init(source: DCTimerBackup.Session) {
            self.source = source
        }

        mutating func select(_ choice: String, validate: (String, String) throws -> Bool) throws {
            if cache[choice] == nil {
                var result = Validation()
                for entry in source.entries {
                    try Task.checkCancellation()
                    let trimmed = entry.scramble.trimmingCharacters(in: .whitespacesAndNewlines)
                    let scramble = choice == "clock" ? DCTimerImportPlan.normalizeClock(trimmed) : trimmed
                    guard !scramble.isEmpty else { continue }
                    do {
                        guard try validate(choice, scramble) else { continue }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        throw ValidationFailure()
                    }
                    if scramble != trimmed { result.converted += 1 }
                    result.solves.append(Solve(id: entry.id, seconds: Double(entry.milliseconds) / 1000,
                                               event: choice, scramble: scramble, date: entry.date, penalty: entry.penalty))
                }
                cache[choice] = result
            }
            event = choice
        }
    }

    let id = UUID()
    var sessions: [Session]

    var compatibilityFailure: FailureReason? {
        sessions.contains { !$0.solves.isEmpty } ? nil : .incompatibleBackup
    }

    // WCA IDs follow DCTimer-Android's Scrambler table. Positive IDs below
    // follow the categories and subsets in DCTimer-iOS's Scrambler table.
    private static let events: [Int64: String] = [
        -32: "333", -31: "444", -30: "555", -29: "222", -28: "333bld", -27: "333oh",
        -24: "minx", -23: "pyram", -22: "sq1", -21: "clock", -20: "skewb", -19: "666",
        -18: "777", -17: "444bld", -16: "555bld",
        0: "222", 32: "333", 35: "333.ll", 64: "444", 96: "555", 128: "666", 160: "777",
        192: "minx", 224: "pyram", 256: "sq1", 288: "clock", 320: "skewb", 517: "fto",
    ]

    init(backup: DCTimerBackup, validate: (String, String) throws -> Bool) throws {
        guard backup.sessions.contains(where: { !$0.entries.isEmpty }) else { throw DCTimerBackup.Failure.noResults }
        sessions = try backup.sessions.filter { !$0.entries.isEmpty }.map { source in
            var session = Session(source: source)
            if session.name != "2-7", let event = source.scrambleType.flatMap({ Self.events[$0] }) {
                try session.select(event, validate: validate)
            }
            return session
        }
    }

    private static func normalizeClock(_ scramble: String) -> String {
        var tokens = scramble.split(whereSeparator: \.isWhitespace)
        let pins: Set<Substring> = ["UR", "UL", "DR", "DL"]
        let count = tokens.count
        while let last = tokens.last, pins.contains(last) { tokens.removeLast() }
        return tokens.count == count ? scramble : tokens.joined(separator: " ")
    }
}

enum DCTimerImportDestination: String, CaseIterable {
    case originalSessions
    case defaultGroups

    func title(in language: AppLanguage) -> String {
        switch self {
        case .originalSessions: language.text("保留原分组", "Keep original groups")
        case .defaultGroups: language.text("合并到默认组", "Merge into default groups")
        }
    }
}

struct ResultsImportView: View {
    let model: TimerModel
    @Environment(\.locale) private var locale
    @State private var isPicking = false
    @State private var isReading = false
    @State private var plan: DCTimerImportPlan?
    @State private var notice: String?
    @State private var noticeIcon = "exclamationmark.circle"
    @State private var importedCount: Int?
    @State private var confirmUndo = false

    private var language: AppLanguage { locale.appLanguage }
    private var localFilesLocation: String {
        UIDevice.current.userInterfaceIdiom == .pad
            ? language.text("我的 iPad", "On My iPad")
            : language.text("我的 iPhone", "On My iPhone")
    }

    var body: some View {
        Form {
            CardSection {
                VStack(alignment: .leading, spacing: 8) {
                    Text(language.text(
                        "点「浏览」。如果已在其他文件夹，点左上角返回，直到看到「位置」。",
                        "Tap Browse. If another folder is open, go back until you see Locations."
                    ))
                    .accessibilityIdentifier("settings.import.dctimerBrowseHelp")
                    Text(language.text(
                        "打开「\(localFilesLocation)」下的 DCTimer²，选择 spdcube.sqlite。",
                        "Open DCTimer² under \(localFilesLocation) and select spdcube.sqlite."
                    ))
                    .accessibilityIdentifier("settings.import.dctimerBackupPath")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 12)

                cardRowButton {
                    chooseBackup()
                } label: {
                    HStack {
                        Text(language.text("从 DCTimer 导入", "Import from DCTimer"))
                        Spacer()
                        if isReading { ProgressView() }
                    }
                }
                .accessibilityIdentifier("settings.results.importDCTimer")
                .disabled(isReading || model.started != nil)
            }
            if model.lastImportCount > 0 {
                CardSection {
                    cardRowButton(role: .destructive) {
                        confirmUndo = true
                    } label: {
                        Text(language.text("撤回上次导入", "Undo last import"))
                    }
                    .accessibilityIdentifier("settings.import.undo")
                    .disabled(isReading || model.started != nil)
                } footer: {
                    if let date = model.lastImportDate {
                        Text("DCTimer · " + date.formatted(.dateTime.year().month().day().hour().minute().locale(locale)))
                            .accessibilityIdentifier("settings.import.lastImportDetails")
                    } else {
                        Text("DCTimer")
                    }
                }
            }
        }
        .navigationTitle(language.text("导入", "Import"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.item]) { selection in
            switch selection {
            case .success(let url): read(url)
            case .failure(let error):
                guard (error as NSError).domain != NSCocoaErrorDomain
                    || (error as NSError).code != NSUserCancelledError else { return }
                AppTelemetry.record(.importDCTimer, .openFailed)
                noticeIcon = "exclamationmark.circle"
                notice = language.text("无法打开文件，请重试。", "Couldn’t open the file. Try again.")
            }
        }
        .sheet(item: $plan, onDismiss: {
            if let count = importedCount {
                noticeIcon = "checkmark.circle.fill"
                notice = language.text("已导入 \(count.formatted()) 条成绩。",
                                       count == 1 ? "Imported 1 result." : "Imported \(count.formatted()) results.")
                importedCount = nil
            }
        }) { plan in
            DCTimerImportPreview(plan: plan, model: model, language: language) { importedCount = $0 }
        }
        .alert(language.text("撤回上次导入？", "Undo last import?"), isPresented: $confirmUndo) {
            Button(language.text("取消", "Cancel"), role: .cancel) {}
            Button(language.text("撤回", "Undo"), role: .destructive) {
                if let count = model.undoLastImport() {
                    noticeIcon = "checkmark.circle.fill"
                    notice = language.text("已移除 \(count.formatted()) 条成绩。",
                                           count == 1 ? "Removed 1 result." : "Removed \(count.formatted()) results.")
                } else {
                    noticeIcon = "exclamationmark.circle"
                    notice = model.error ?? language.text("无法撤回导入。", "Couldn’t undo the import.")
                }
            }
            .accessibilityIdentifier("settings.import.confirmUndo")
        } message: {
            let count = model.lastImportCount
            Text(language.text("将移除上次导入的 \(count.formatted()) 条成绩。",
                               count == 1 ? "This will remove 1 result from the last import."
                                   : "This will remove \(count.formatted()) results from the last import."))
        }
        .overlay(alignment: .bottom) {
            if let notice {
                Label(notice, systemImage: noticeIcon)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.black, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.24)))
                    .padding()
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("import.notice")
                    .onAppear {
                        AccessibilityNotification.Announcement(notice).post()
                    }
            }
        }
        .task(id: notice) {
            guard notice != nil else { return }
            do {
                try await Task.sleep(for: .seconds(4))
                notice = nil
            } catch {}
        }
    }

    private func chooseBackup() {
#if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let session = environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil,
           let fixture = environment["CUBEGIN_UI_TEST_DCTIMER_BACKUP"],
           let data = Data(base64Encoded: fixture) {
            let url = FileManager.default.temporaryDirectory.appending(path: "dctimer-\(session).sqlite")
            do {
                try data.write(to: url, options: .atomic)
                read(url, removeAfterRead: true)
            } catch {
                noticeIcon = "exclamationmark.circle"
                notice = error.localizedDescription
            }
            return
        }
#endif
        isPicking = true
    }

    private func read(_ url: URL, removeAfterRead: Bool = false) {
        AppTelemetry.record(.dctimerImportStarted)
        notice = nil
        noticeIcon = "exclamationmark.circle"
        isReading = true
        Task {
            defer { isReading = false }
            do {
                let loadedPlan = try await Task.detached(priority: .userInitiated) {
                    defer { if removeAfterRead { try? FileManager.default.removeItem(at: url) } }
                    return try DCTimerImportPlan(backup: DCTimerBackup.read(url), validate: Engine.acceptsImportedScramble)
                }.value
                guard !Task.isCancelled else { return }
                if let reason = loadedPlan.compatibilityFailure {
                    AppTelemetry.record(.importDCTimer, reason)
                }
                plan = loadedPlan
            } catch let error as DCTimerBackup.Failure {
                guard !Task.isCancelled else { return }
                AppTelemetry.record(.importDCTimer, error.telemetryReason)
                notice = error.localizedDescription
            } catch is DCTimerImportPlan.ValidationFailure {
                guard !Task.isCancelled else { return }
                AppTelemetry.record(.importDCTimer, .validationFailed)
                notice = language.text("无法校验备份中的打乱，请重试。", "Couldn’t validate scrambles in the backup. Try again.")
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                AppTelemetry.record(.importDCTimer, .readFailed)
                notice = language.text("无法读取备份，请重新选择文件。", "Couldn’t read the backup. Select the file again.")
            }
        }
    }
}

private struct DCTimerSkipSummary: View {
    struct Reason: Identifiable {
        let id: String
        let count: Int
        let title: String
        let detail: String
    }

    let language: AppLanguage
    let reasons: [Reason]
    @State private var showingDetails = false
    @State private var expanded = false

    var body: some View {
        let title = language.text("本次不导入", "Not included")
        let total = reasons.reduce(0) { $0 + $1.count }.formatted()
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(title)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                Button { showingDetails = true } label: {
                    Image(systemName: "info.circle")
                        .font(.subheadline)
                        .padding(.leading, 6)
                        .frame(width: 44, height: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(language.text("查看跳过原因", "Show skip reasons"))
                .accessibilityIdentifier("dctimer.preview.skipInfo")
                .popover(isPresented: $showingDetails) {
                    ViewThatFits(in: .vertical) {
                        details.fixedSize(horizontal: false, vertical: true)
                        ScrollView { details }
                    }
                    .frame(idealWidth: 300, maxWidth: 320)
                    .presentationCompactAdaptation(.popover)
                }
                Spacer(minLength: 4)
                HStack(spacing: 8) {
                    Text(total).monospacedDigit()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .frame(minHeight: 48)
            .background {
                Button {
                    // Animating the Form row height briefly shifts the whole summary card.
                    expanded.toggle()
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(total + ", " + (expanded ? language.text("已展开", "Expanded") : language.text("已收起", "Collapsed")))
                .accessibilityIdentifier("dctimer.preview.skipToggle")
            }
            if expanded {
                VStack(spacing: 7) {
                    ForEach(reasons) { reason in
                        LabeledContent(reason.title, value: reason.count.formatted())
                            .accessibilityIdentifier("dctimer.preview.\(reason.id)")
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.bottom, 16)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(reasons) { reason in
                VStack(alignment: .leading, spacing: 4) {
                    Text(reason.title).font(.subheadline.weight(.semibold))
                    Text(reason.detail).font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityIdentifier("dctimer.reason.\(reason.id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }
}

private struct DCTimerImportPreview: View {
    @State var plan: DCTimerImportPlan
    let model: TimerModel
    let language: AppLanguage
    let onImport: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var destination: DCTimerImportDestination?
    @State private var destinationPrompt: UUID?
    @State private var highlightingDestination = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showError = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var workers: [Int64: Task<DCTimerImportPlan.Session, Error>] = [:]
    @State private var choosingEventFor: Int64?
    @State private var validationFailed = false
    @State private var excludedSessions: Set<Int64> = []

    var body: some View {
        ScrollViewReader { scroll in
            preview(scroll)
        }
    }

    private var destinationHint: String {
        language.text("请选择导入位置", "Choose an import destination.")
    }

    private func preview(_ scroll: ScrollViewProxy) -> some View {
        let existingIDs = model.blockedDCTimerIDs
        let matched = plan.sessions.filter { $0.event != nil }
        let unmatchedCount = plan.sessions.filter { $0.event == nil }.reduce(0) { $0 + $1.skipped }
        let incompatible = matched.reduce(0) { $0 + $1.skipped }
        let converted = matched.reduce(0) { $0 + $1.converted }
        let newCounts = Dictionary(uniqueKeysWithValues: matched.map { session in
            (session.id, session.solves.count { !existingIDs.contains($0.id) })
        })
        let visibleSessions = plan.sessions.filter { session in
            session.source.entries.contains { !existingIDs.contains($0.id) }
        }
        let duplicates = matched.reduce(0) { $0 + $1.solves.count - newCounts[$1.id, default: 0] }
        let excludedCount = matched.filter { excludedSessions.contains($0.id) }
            .reduce(0) { $0 + newCounts[$1.id, default: 0] }
        let importCount = newCounts.values.reduce(0, +) - excludedCount

        let reasons: [DCTimerSkipSummary.Reason] = [
            .init(id: "excluded", count: excludedCount, title: language.text("未勾选分组", "Unselected groups"),
                  detail: language.text("勾选下方的分组即可导入这些成绩。",
                                        "Select the groups below to import these results.")),
            .init(id: "unmatched", count: unmatchedCount, title: language.text("未选择项目", "No event selected"),
                  detail: language.text("点分组右侧的「选择项目」，再选择对应的常规或训练项目。",
                                        "Tap Choose event next to the group and select a Standard or Training event.")),
            .init(id: "incompatible", count: incompatible, title: language.text("打乱与项目不符", "Incompatible scrambles"),
                  detail: language.text("打乱为空或不符合所选项目的规则。切换项目后会重新检查。",
                                        "Scrambles are missing or invalid for this event. Change the event to check again.")),
            .init(id: "duplicates", count: duplicates, title: language.text("已导入过", "Already imported"),
                  detail: language.text("已导入的成绩不会重复添加，已同步删除的成绩也不会自动恢复。",
                                        "Existing results won’t be duplicated. Synced deletions won’t be restored automatically."))
        ]

        return NavigationStack {
            Form {
                CardSection {
                    LabeledContent(language.text("可导入", "Ready to import")) {
                        Text(importCount.formatted())
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                    }
                    .accessibilityIdentifier("dctimer.preview.total")
                    DCTimerSkipSummary(language: language, reasons: reasons)
                } header: {
                    Text(language.text("成绩概览", "Results summary"))
                } footer: {
                    if converted > 0 {
                        Text(language.text("已适配 \(converted.formatted()) 条魔表打乱。",
                                           "Updated \(converted.formatted()) Clock scrambles for import."))
                    }
                }
                CardSection {
                    Picker(language.text("分组", "Groups"), selection: $destination) {
                        Text(language.text("请选择", "Choose"))
                            .tag(DCTimerImportDestination?.none)
                            .disabled(true)
                        ForEach(DCTimerImportDestination.allCases, id: \.self) { option in
                            Text(option.title(in: language)).tag(Optional(option))
                        }
                    }
                    .accessibilityIdentifier("dctimer.destination")
                    .paddedCardRow()
                    .overlay {
                        RoundedRectangle(cornerRadius: 24)
                            .strokeBorder(Color.red, lineWidth: 1.5)
                            .opacity(highlightingDestination ? 1 : 0)
                            .allowsHitTesting(false)
                    }
                } header: {
                    Text(language.text("导入位置", "Destination"))
                        .accessibilityIdentifier("dctimer.destination.header")
                } footer: {
                    if destinationPrompt != nil {
                        Text(destinationHint)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding(.top, -6)
                            .accessibilityIdentifier("dctimer.destination.hint")
                    }
                    if duplicates > 0 {
                        Text(language.text("仅对新增成绩生效。",
                                           "Applies to new results only."))
                    }
                }
                .id("dctimer.destination.section")
                if !visibleSessions.isEmpty {
                    CardSection(language.text("选择要导入的分组", "Select groups to import")) {
                        ForEach(visibleSessions) { session in
                            sessionRow(session, count: newCounts[session.id, default: 0])
                        }
                    }
                }
            }
            .navigationTitle(language.text("导入预览", "Import preview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("取消", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("导入", "Import")) {
                        guard let destination else {
                            destinationPrompt = UUID()
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                                scroll.scrollTo("dctimer.destination.section", anchor: .center)
                                highlightingDestination = true
                            }
                            AccessibilityNotification.Announcement(destinationHint).post()
                            return
                        }
                        do {
                            onImport(try model.importDCTimer(plan, destination: destination, language: language,
                                                           excluding: excludedSessions))
                            dismiss()
                        } catch {
                            showError = true
                        }
                    }
                    .accessibilityIdentifier("dctimer.confirmImport")
                    .disabled(destinationPrompt != nil || !workers.isEmpty || importCount == 0 || model.started != nil)
                }
            }
            .onDisappear {
                for worker in workers.values { worker.cancel() }
            }
            .task(id: destinationPrompt) {
                guard destinationPrompt != nil else { return }
                do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) {
                    highlightingDestination = false
                }
            }
            .onChange(of: destination) {
                destinationPrompt = nil
                highlightingDestination = false
            }
            .alert(language.text("项目切换失败", "Couldn’t change event"), isPresented: $validationFailed) {
                Button(language.text("好", "OK"), role: .cancel) {}
            } message: {
                Text(language.text("无法校验打乱，已保留原项目。请重试。", "Couldn’t validate scrambles. The previous event was kept. Try again."))
            }
            .alert(language.text("导入失败", "Import failed"), isPresented: $showError) {
                Button(language.text("好", "OK"), role: .cancel) {}
            } message: {
                Text(model.error ?? "")
            }
        }
    }

    private func sessionRow(_ session: DCTimerImportPlan.Session, count: Int) -> some View {
        let selected = !excludedSessions.contains(session.id)
        let busy = workers[session.id] != nil
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                if selected { excludedSessions.insert(session.id) }
                else { excludedSessions.remove(session.id) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: selected && count > 0 ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(count > 0 ? Color.accentColor : .secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name(for: session))
                        Group {
                            if busy {
                                ProgressView().controlSize(.small)
                            } else if session.event == nil {
                                Text(language.text("未匹配", "Unmatched"))
                            } else {
                                Text(language.text("\(count.formatted()) 条", count == 1 ? "1 result" : "\(count.formatted()) results"))
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || busy)
            .accessibilityAddTraits(selected && count > 0 ? .isSelected : [])
            .accessibilityIdentifier("dctimer.preview.group.\(session.id)")
            eventButton(for: session)
                .disabled(busy)
        }
    }

    private func eventButton(for session: DCTimerImportPlan.Session) -> some View {
        let title = session.event.map { ScrambleCatalog.title($0, in: language) } ?? language.text("选择项目", "Choose event")
        let training = ScrambleCatalog.training.first { $0.id == session.event }
        return Button {
            choosingEventFor = session.id
        } label: {
            HStack(spacing: 6) {
                if let training {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(training.group(in: language))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(training.title(in: language))
                    }
                    .multilineTextAlignment(.trailing)
                } else {
                    Text(title)
                }
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(language.text("\(name(for: session)) 的项目", "Event for \(name(for: session))"))
        .accessibilityValue(title)
        .accessibilityIdentifier("dctimer.preview.event.\(session.id)")
        .popover(isPresented: Binding(
            get: { choosingEventFor == session.id },
            set: { if !$0 && choosingEventFor == session.id { choosingEventFor = nil } }
        )) {
            EventSelectionPanel(selectedEvent: session.event, language: language,
                                standardTitle: language.text("常规", "Standard")) { _, event in
                choosingEventFor = nil
                changeEvent(event, for: session)
            }
        }
    }

    private func changeEvent(_ event: String, for session: DCTimerImportPlan.Session) {
        guard !event.isEmpty, event != session.event, workers[session.id] == nil else { return }
        let worker = Task.detached(priority: .userInitiated) {
            var updated = session
            try updated.select(event, validate: Engine.acceptsImportedScramble)
            return updated
        }
        workers[session.id] = worker
        Task {
            defer { workers[session.id] = nil }
            do {
                let updated = try await worker.value
                guard !worker.isCancelled, let index = plan.sessions.firstIndex(where: { $0.id == session.id }) else { return }
                plan.sessions[index] = updated
            } catch is CancellationError {
                return
            } catch {
                AppTelemetry.record(.importDCTimer, .validationFailed)
                validationFailed = true
            }
        }
    }

    private func name(for session: DCTimerImportPlan.Session) -> String {
        if !session.name.isEmpty { return session.name }
        return session.id == 0 ? language.text("默认分组", "Default session")
            : language.text("分组 \(session.id)", "Session \(session.id)")
    }
}
