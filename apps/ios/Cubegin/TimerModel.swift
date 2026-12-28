import AVFoundation
import SwiftUI

enum SolvePenalty: String, Codable, Sendable { case plusTwo, dnf }

struct Solve: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    let seconds: Double
    let event: String
    var scramble: String
    var date = Date()
    var penalty: SolvePenalty?
    var groupID: String?

    var allowsPenaltyChange: Bool { event != MultiBlind.event && (penalty != .dnf || seconds != 0) }

    var resultSeconds: Double? {
        if let multiBlind { return penalty == .dnf ? nil : multiBlind.adjusted(seconds) }
        return switch penalty {
        case .plusTwo: seconds + 2
        case .dnf: nil
        case nil: seconds
        }
    }

    static func newestFirst(_ lhs: Solve, _ rhs: Solve) -> Bool {
        lhs.date == rhs.date ? lhs.id.uuidString < rhs.id.uuidString : lhs.date > rhs.date
    }

    @MainActor var resultText: String {
        if let multiBlind {
            return (penalty == .dnf ? "DNF " : "") + multiBlind.ratio + " " + MultiBlind.time(multiBlind.adjusted(seconds))
        }
        return switch penalty {
        case .plusTwo: TimerModel.format(seconds + 2) + "+"
        case .dnf: "DNF"
        case nil: TimerModel.format(seconds)
        }
    }
}
struct SolveGroup: Codable, Identifiable, Equatable, Sendable {
    static let maximumNameLength = 16
    static let cloudPlaceholderName = "iCloud"

    static func isValidName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= maximumNameLength && trimmed.rangeOfCharacter(from: .newlines) == nil
    }

    var id: String
    let event: String
    var name: String
    var isDefault: Bool

    static func initialID(for event: String) -> String { "default:" + event }
}

extension AppLanguage {
    func groupName(_ group: SolveGroup?) -> String {
        guard let group, !group.name.isEmpty else { return text("默认", "Default") }
        return group.name
    }
}

enum TimerInput { case touch, keyboard }

enum InspectionVoice: String, CaseIterable {
    case off, male, female

    static let voiceKey = "timer.announcementVoice"
    static let inspectionEnabledKey = "timer.inspectionVoiceEnabled"
    static let multiBlindEnabledKey = "timer.multiBlindVoiceEnabled"

    @MainActor static func migrate(in defaults: UserDefaults) {
        let inspection = defaults.string(forKey: TimerModel.inspectionVoiceKey).flatMap(Self.init(rawValue:))
        let multi = defaults.string(forKey: MultiBlind.voiceKey).flatMap(Self.init(rawValue:))
        if let inspection, defaults.object(forKey: inspectionEnabledKey) == nil {
            defaults.set(inspection != .off, forKey: inspectionEnabledKey)
        }
        if let multi, defaults.object(forKey: multiBlindEnabledKey) == nil {
            defaults.set(multi != .off, forKey: multiBlindEnabledKey)
        }
        if defaults.object(forKey: voiceKey) == nil,
           let preferred = [inspection, multi].compactMap({ $0 }).first(where: { $0 != .off }) {
            defaults.set(preferred.rawValue, forKey: voiceKey)
        }
    }

    static func selected(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: voiceKey) == Self.male.rawValue ? .male : .female
    }

    func inspectionClip(seconds: Int, language: AppLanguage) -> String {
        let prefix = language.audioPrefix
        return "\(prefix)-\(rawValue)-\(seconds)"
    }

    func title(in language: AppLanguage) -> String {
        switch self {
        case .off: language.text("关", "Off")
        case .male: language.text("男声", "Male")
        case .female: language.text("女声", "Female")
        }
    }
}

enum TimerDisplay: String, CaseIterable {
    case realtime, seconds, observation
    static let limitSeconds = 10 * 3600
    static let maximumMilliseconds = limitSeconds * 1000 - 1

    func title(in language: AppLanguage) -> String {
        switch self {
        case .realtime: language.text("实时", "Real time")
        case .seconds: language.text("到秒", "Whole seconds")
        case .observation: language.text("仅观察", "Observation only")
        }
    }

    static func wholeSeconds(_ duration: Duration) -> String {
        let seconds = max(0, duration.components.seconds)
        let minutes = seconds / 60
        return minutes == 0 ? String(seconds) : String(format: "%lld:%02lld", minutes, seconds % 60)
    }
}

enum SolveEntryMethod: String, CaseIterable {
    case timer, manual

    func title(in language: AppLanguage) -> String {
        switch self {
        case .timer: language.text("计时器", "Timer")
        case .manual: language.text("手动", "Manual")
        }
    }
}

enum TimerTouchMovement {
    case press, cancelZone, swipe, committedSwipe, failed

    func next(translation: CGSize, isReady: Bool, canSwipe: Bool, keepsTimerPress: Bool) -> Self {
        let horizontal = abs(translation.width)
        let vertical = abs(translation.height)
        guard self == .press || (self == .swipe && keepsTimerPress),
              hypot(horizontal, vertical) > 10 else { return self }
        // A quick swipe may cross the hold deadline before the finger lifts.
        if canSwipe, TimerSwipeDirection(translation: translation) != nil { return .committedSwipe }
        if isReady, !canSwipe, -translation.height > horizontal { return .cancelZone }
        guard self == .press else { return self }
        if canSwipe { return .swipe }
        return isReady ? self : .failed
    }
}

// The original Boolean preference maps to 0 (auto) and 1 (ask).
enum SolveConfirmationMode: Int {
    case auto = 0, ask = 1, clean = 2

    func title(in language: AppLanguage) -> String {
        switch self {
        case .auto: language.text("自动保存", "Auto-save")
        case .ask: language.text("弹窗确认", "Ask to save")
        case .clean: language.text("纯净模式", "Minimal")
        }
    }
}

enum TimerSwipeDirection: String, CaseIterable {
    case left, right, up, down

    var preferenceKey: String { "timer.swipe.\(rawValue)" }

    var defaultAction: TimerSwipeAction { .none }

    func action(in defaults: UserDefaults = .standard) -> TimerSwipeAction {
        TimerSwipeAction(rawValue: defaults.string(forKey: preferenceKey) ?? "") ?? defaultAction
    }

    func title(in language: AppLanguage) -> String {
        switch self {
        case .left: language.text("向左轻扫", "Swipe left")
        case .right: language.text("向右轻扫", "Swipe right")
        case .up: language.text("向上轻扫", "Swipe up")
        case .down: language.text("向下轻扫", "Swipe down")
        }
    }

    init?(translation: CGSize) {
        let horizontal = abs(translation.width)
        let vertical = abs(translation.height)
        if horizontal >= 44, horizontal > 1.5 * vertical {
            self = translation.width < 0 ? .left : .right
        } else if vertical >= 44, vertical > 1.5 * horizontal {
            self = translation.height < 0 ? .up : .down
        } else {
            return nil
        }
    }
}

enum TimerSwipeAction: String, CaseIterable {
    case none, resultPanel, deleteLastSolve, newScramble, manualEntry

    func title(in language: AppLanguage) -> String {
        switch self {
        case .none: language.text("无", "None")
        case .resultPanel: language.text("打开成绩面板", "Open result panel")
        case .deleteLastSolve: language.text("删除上一次成绩", "Delete last result")
        case .newScramble: language.text("生成新打乱", "Generate new scramble")
        case .manualEntry: language.text("手动输入成绩", "Enter result manually")
        }
    }
}

struct ManualSolveContext: Identifiable {
    let id = UUID()
    let event: String
    let scramble: String
    let groupID: String?
    var relayID: UUID?
}

private final class InspectionAudioDelegate: NSObject, AVAudioPlayerDelegate {
    let inspectionID = UUID()
    private let onDecodeError: @MainActor @Sendable (UUID) -> Void

    init(onDecodeError: @escaping @MainActor @Sendable (UUID) -> Void) {
        self.onDecodeError = onDecodeError
    }

    func audioPlayerDecodeErrorDidOccur(_: AVAudioPlayer, error _: Error?) {
        Task { @MainActor [onDecodeError, inspectionID] in onDecodeError(inspectionID) }
    }
}

@MainActor @Observable final class TimerModel {
    static let startDelayKey = "timer.startDelayTenths"
    static let defaultStartDelayTenths = 0
    static let keepTimerScreenOnKey = "timer.keepScreenOn"
    static let displayKey = "timer.display"
    static let entryMethodKey = "timer.entryMethod"
    static let confirmationKey = "timer.confirmSolve"
    static let hapticsKey = "timer.haptics"
    static let inspectionKey = "timer.wcaInspection"
    static let trainingInspectionKey = "timer.trainingInspection"
    static let inspectionVoiceKey = "timer.inspectionVoice"

    private var asksToSave: Bool {
        defaults.integer(forKey: Self.confirmationKey) == SolveConfirmationMode.ask.rawValue
    }
    private var usesManualEntry: Bool { defaults.string(forKey: Self.entryMethodKey) == SolveEntryMethod.manual.rawValue }

    var usesInspection: Bool {
        guard !usesManualEntry, defaults.bool(forKey: Self.inspectionKey) else { return false }
        let inspectedEvent: String
        let training: Bool
        switch selectedRelay {
        case .interval: return true
        case let .repeated(id, _):
            inspectedEvent = id
            training = ScrambleCatalog.training.contains { $0.id == id }
        case nil:
            inspectedEvent = event
            training = mode == .training
        }
        return !ScrambleCatalog.blindfoldedEvents.contains(inspectedEvent)
            && (!training || defaults.bool(forKey: Self.trainingInspectionKey))
    }

    private(set) var inspectionStarted: ContinuousClock.Instant?
    private var inspectionPenalty: SolvePenalty?
    @ObservationIgnored private let inspectionSession = VoicePlaybackSession()
    @ObservationIgnored private var inspectionPlayers: [AVAudioPlayer] = []
    @ObservationIgnored private var reportedInspectionAudioFailure = false
    @ObservationIgnored private var inspectionAudioDelegate: InspectionAudioDelegate?

    static func penalty(forInspection duration: Duration) -> SolvePenalty? {
        if duration >= .seconds(17) { return .dnf }
        if duration >= .seconds(15) { return .plusTwo }
        return nil
    }

    private func beginInspection(at instant: ContinuousClock.Instant) {
        inspectionStarted = instant
        reportedInspectionAudioFailure = false
        let voice: InspectionVoice = defaults.bool(forKey: InspectionVoice.inspectionEnabledKey)
            ? .selected(in: defaults) : .off
        recordProductEvent(.wcaInspectionStarted(voice))
        guard voice != .off else { return }
        inspectionAudioDelegate = InspectionAudioDelegate { [weak self] id in
            guard let self, self.inspectionAudioDelegate?.inspectionID == id else { return }
            self.reportInspectionAudioFailure(.audioDecodeFailed)
        }
        var firstFailure: FailureReason?
        for seconds in [8, 12] {
            let name = voice.inspectionClip(seconds: seconds, language: .saved)
            if let failure = scheduleInspectionPrompt(name, at: instant.advanced(by: .seconds(seconds))),
               firstFailure == nil || failure.needsDiagnostic(for: .playInspectionAudio) {
                firstFailure = failure
            }
        }
        if inspectionPlayers.isEmpty { inspectionSession.end() }
        if let firstFailure { reportInspectionAudioFailure(firstFailure) }
    }

    private func scheduleInspectionPrompt(_ name: String, at instant: ContinuousClock.Instant) -> FailureReason? {
        let player: AVAudioPlayer
        do {
            guard let loaded = try loadInspectionPlayer(name) else { return .audioResourceMissing }
            player = loaded
        } catch {
            return .audioDecodeFailed
        }
        do {
            try inspectionSession.activate()
        } catch {
            return .audioPrepareFailed
        }
        player.delegate = inspectionAudioDelegate
        guard player.prepareToPlay() else { return .audioPrepareFailed }
        let remaining = now().duration(to: instant).components
        let delay = Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18
        let session = AVAudioSession.sharedInstance()
        // Account for the small preroll left in the clips and the current audio route.
        let lead = 0.03 + session.outputLatency + session.ioBufferDuration
        guard player.play(atTime: player.deviceCurrentTime + max(0, delay - lead)) else { return .audioScheduleFailed }
        inspectionPlayers.append(player)
        return nil
    }

    private func reportInspectionAudioFailure(_ reason: FailureReason) {
        guard inspectionStarted != nil, !reportedInspectionAudioFailure else { return }
        reportedInspectionAudioFailure = true
        onInspectionAudioFailure(reason)
    }

    static func bundledInspectionPlayer(_ name: String) throws -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "InspectionAudio") else {
            return nil
        }
        return try AVAudioPlayer(contentsOf: url)
    }

    func endInspection() {
        inspectionStarted = nil
        stopVoicePrompts()
    }

    func stopVoicePrompts() {
        if isMultiBlind { reminders.cancel() }
        inspectionAudioDelegate = nil
        for player in inspectionPlayers { player.stop() }
        inspectionPlayers.removeAll()
        inspectionSession.end()
    }
    private static let projectModeKey = "scramble.mode"
    private static let standardEventKey = "scramble.standard"
    private static let trainingEventKey = "scramble.training"
    private static let editedPreferenceKeysKey = "icloud.editedPreferenceKeys"

    var mode: ScrambleMode {
        didSet { storeProjectPreference(mode.rawValue, key: Self.projectModeKey) }
    }
    var standardEvent: String {
        didSet { storeProjectPreference(standardEvent, key: Self.standardEventKey) }
    }
    var trainingEvent: String {
        didSet { storeProjectPreference(trainingEvent, key: Self.trainingEventKey) }
    }
    private(set) var relayScrambles: RelayScrambles?
    private(set) var selectedRelay: RelayProject? {
        didSet {
            relayScrambles?.cancel()
            nextRelay?.cancel()
            nextRelay = nil
            relayScrambles = selectedRelay.map(makeRelayBatch)
        }
    }
    var isMultiBlind: Bool { event == MultiBlind.event }
    private(set) var attempts: Int
    private(set) var draft: MultiBlindDraft?
    private var batchProject: RelayProject? { isMultiBlind ? .repeated("333bld", attempts) : selectedRelay }
    @ObservationIgnored private var deadline: Task<Void, Never>?
    private let reminders: MultiBlindVoice
    @ObservationIgnored private var announcedMinutes = 0
    @ObservationIgnored private var sceneIsActive = true

    func resizeBatch(_ count: Int) {
        guard isMultiBlind, allowsIdleActions, MultiBlind.counts.contains(count), count != attempts,
              let batch = relayScrambles else { return }
        attempts = count
        defaults.set(count, forKey: MultiBlind.countKey)
        nextRelay?.cancel()
        nextRelay = nil
        batch.resize(count)
    }

    private func scheduleTimerDeadline() {
        guard let start = started else { return }
        if !isMultiBlind {
            let limit = start.advanced(by: .seconds(TimerDisplay.limitSeconds))
            if now() >= limit {
                stop()
                return
            }
            deadline = Task { [weak self] in
                try? await ContinuousClock().sleep(until: limit)
                guard !Task.isCancelled, self?.started == start else { return }
                self?.stop()
            }
            return
        }
        let nextMinute = announcedMinutes + 10
        deadline = Task { [weak self] in
            for minute in stride(from: nextMinute, through: 60, by: 10) {
                try? await ContinuousClock().sleep(until: start.advanced(by: .seconds(minute * 60)))
                guard !Task.isCancelled, self?.started == start else { return }
                self?.checkMultiBlindTime()
            }
        }
    }

    func checkMultiBlindTime(resuming: Bool = false) {
        guard sceneIsActive, isMultiBlind, let started else { return }
        let minutes = min(60, Int(started.duration(to: now()).components.seconds) / 600 * 10)
        guard minutes > announcedMinutes else { return }
        announcedMinutes = minutes
        // Skip stale reminders on return, but always finish an expired attempt.
        if minutes == 60 {
            stop()
        } else if resuming {
            return
        }
        guard defaults.object(forKey: InspectionVoice.multiBlindEnabledKey) as? Bool != false else { return }
        reminders.announce(MultiBlindVoice.clip(minutes: minutes, voice: .selected(in: defaults), language: .saved))
    }

    func discardDraft() {
        guard draft != nil else { return }
        draft = nil
        busy = false
    }

    func saveDraft(solved: Int, penalties: Int = 0) -> Bool {
        guard let draft, MultiBlind.penaltyRange(for: draft.attempted).contains(penalties), (0...draft.attempted).contains(solved) else { return false }
        let result = MultiBlind(solved: solved, attempted: draft.attempted, penalties: penalties)
        self.draft = nil
        queueRelay(seconds: draft.seconds, penalty: result.penalty, method: draft.method, header: result.header)
        return true
    }

    func editMultiBlind(_ id: Solve.ID, solved: Int, penalties: Int) -> Bool {
        withLatestResults {
            guard started == nil, let index = solves.firstIndex(where: { $0.id == id }),
                  let original = solves[index].multiBlind, MultiBlind.penaltyRange(for: original.attempted).contains(penalties),
                  (0...original.attempted).contains(solved) else { return false }
            let result = MultiBlind(solved: solved, attempted: original.attempted, penalties: penalties)
            var updated = solves
            updated[index].scramble = result.header + solves[index].batchText
            updated[index].penalty = result.penalty
            guard save(updated, operation: .editPenalty) else { return false }
            solves = updated
            return true
        }
    }

    private var nextRelay: RelayScrambles?
    private let generateRelayAlgorithm: @Sendable (String) async throws -> String
    private(set) var unconfirmedSolve: Solve?
    private(set) var pendingRelay: Solve?
    private var pendingEntryMethod: SolveEntryMethod = .timer
    private(set) var relaySaveError: String?
    private var hasPendingResult: Bool { draft != nil || unconfirmedSolve != nil || pendingRelay != nil }
    private var canStart: Bool { !busy && (scramble != nil || relayScrambles != nil) }

    private func makeRelayBatch(_ project: RelayProject) -> RelayScrambles {
        let batch = RelayScrambles(project: project, generate: generateRelayAlgorithm)
        batch.preload()
        return batch
    }

    var event: String { selectedRelay?.eventID ?? (mode == .standard ? standardEvent : trainingEvent) }

    func selectRelay(_ project: RelayProject?) {
        guard !hasPendingResult, started == nil, project != selectedRelay else { return }
        selectedRelay = project
        if project != nil { refresh() }
    }

    var eventSelection: String {
        get { event }
        set {
            guard !hasPendingResult else { return }
            selectedRelay = nil
            if mode == .standard { standardEvent = newValue } else { trainingEvent = newValue }
        }
    }
    private(set) var scramble: Scramble?
    private(set) var nextScramble: Scramble?
    private(set) var busy = false
    @ObservationIgnored private var generationTask: Task<Void, Never>?
    @ObservationIgnored private var prefetchTask: Task<Scramble, Error>?
    var error: String?
    private(set) var started: ContinuousClock.Instant?
    private(set) var isReady = false
    private(set) var hasSettledPress = false
    private var heldInput: TimerInput?
    var isPressing: Bool { heldInput != nil }
    var isTouchReady: Bool { isReady && heldInput == .touch }
    var allowsIdleActions: Bool {
        started == nil && inspectionStarted == nil && heldInput == nil && !busy
    }
    @ObservationIgnored private var readyAt: ContinuousClock.Instant?
    @ObservationIgnored private var readinessTask: Task<Void, Never>?
    private(set) var solves: [Solve] = [] {
        didSet { updateLastSolveCelebration() }
    }
    private(set) var groups: [SolveGroup] = []
    private var lastImportedSolveIDs: Set<Solve.ID> = []
    var lastImportCount: Int { lastImportedSolveIDs.count }
    private(set) var lastImportDate: Date?
    private(set) var selectedGroupID: String?
    private var selectionEvent: String?
    var eventGroups: [SolveGroup] { groups.filter { $0.event == event } }
    var currentGroup: SolveGroup? {
        eventGroups.first { $0.id == selectedGroupID } ?? eventGroups.first { $0.isDefault }
    }
    var groupSolves: [Solve] {
        guard let currentGroup else { return [] }
        return solves.filter {
            $0.event == event && ($0.groupID ?? SolveGroup.initialID(for: $0.event)) == currentGroup.id
        }
    }
    var hasSolvesInCurrentGroup: Bool {
        guard let group = currentGroup else { return false }
        let key = ResultsGroupKey(event: group.event, id: group.id)
        return solves.contains { ResultsGroupKey($0) == key }
    }

    private(set) var lastSavedTimedSolveID: Solve.ID?
    private(set) var lastSolveID: Solve.ID? {
        didSet {
            if lastSolveID != oldValue { lastSolveCelebration = nil }
        }
    }
    var lastSolve: Solve? {
        guard let lastSolveID else { return nil }
        return solves.first { $0.id == lastSolveID }
    }

    var latestGroupSolve: Solve? {
        groupSolves.min(by: Solve.newestFirst)
    }

    func canPerformPostSolveAction(for solveID: Solve.ID) -> Bool {
        guard started == nil, inspectionStarted == nil, lastSolve?.id == solveID else { return false }
        // The button can receive the release before the timer's gesture callback.
        guard heldInput == .touch, let readyAt else { return true }
        return now() < readyAt
    }

    private var lastSolveWasSaved = false
    private var celebratedSolveID: Solve.ID?
    private(set) var lastSolveCelebration: SolveCelebration?
    var celebratedLastSolve: SolveCelebration? {
        guard let lastSolveCelebration, lastSolveCelebration.solveID == celebratedSolveID else { return nil }
        return lastSolveCelebration
    }

    func takeAutomaticCelebration() -> SolveCelebration? {
        guard let celebration = lastSolveCelebration, celebration.solveID != celebratedSolveID else {
            return nil
        }
        celebratedSolveID = celebration.solveID
        return celebration
    }

    private func updateLastSolveCelebration() {
        guard lastSolveWasSaved, let solve = lastSolve,
              solve.event == event, (solve.groupID ?? SolveGroup.initialID(for: solve.event)) == currentGroup?.id else {
            lastSolveCelebration = nil
            return
        }
        let history = groupSolves.filter { $0.id != solve.id }.sorted(by: Solve.newestFirst)
        // A DNF can still complete a record average. Keep the confirmation flow quiet in that case.
        if solve.penalty == .dnf, asksToSave {
            lastSolveCelebration = nil
            return
        }
        lastSolveCelebration = SolveCelebration(solve: solve, history: history)
    }
    private var storageReadFailed = false
    private var persisted = ResultsDatabase.Snapshot(store: ResultsStore(), revision: nil)
    var resultsRevision: Int64? { persisted.revision }
    private var persistedSolves: [Solve] { persisted.store.solves }
    let resultsPersistence: ResultsPersistence
    private let defaults: UserDefaults
    private let now: () -> ContinuousClock.Instant
    private let loadInspectionPlayer: @MainActor (String) throws -> AVAudioPlayer?
    private let onInspectionAudioFailure: @MainActor (FailureReason) -> Void
    private let generateScramble: @Sendable (String) async throws -> Scramble
    private let recordProductEvent: @MainActor (ProductEvent) -> Void

    private static let lastCloudSyncKey = "results.lastSuccessfulCloudSync"
    private(set) var lastSuccessfulCloudSync: Date?
    private(set) var cloudSyncEnabled = false
    private(set) var cloudSyncStatus: CloudSyncStatus = .idle
    enum CloudSyncStatus {
        case idle, syncing, uploading(completed: Int, total: Int), synced, failed(CloudSyncFailure)
    }
    @ObservationIgnored private let matchHistory: MatchHistoryStore
    @ObservationIgnored private let matchTransport: (any ResultsCloudTransport)?
    @ObservationIgnored private let syncWorker: ResultsSyncWorker?
    var supportsResultsSync: Bool { syncWorker != nil }
    var supportsCloudSync: Bool { supportsResultsSync || SettingsSync.isAvailable }
    private var cloudState: ResultsSyncReplica.State? { persisted.store.cloudState }
    @ObservationIgnored private var cloudTask: Task<Void, Never>?
    @ObservationIgnored private var needsCloudSync = false
    @ObservationIgnored private var foregroundCloudTask: Task<Void, Never>?
    @ObservationIgnored private var cloudForegroundActive = false
    @ObservationIgnored private var deferredCloudApply = false

    private func storeProjectPreference(_ value: String, key: String) {
        guard defaults.string(forKey: key) != value else { return }
        defaults.set(value, forKey: key)
    }

    func preferenceDidChange(_ key: String) {
        guard supportsResultsSync, AssistPreferences.isPreferenceKey(key) else { return }
        var edited = editedPreferenceKeys
        edited.insert(key)
        defaults.set(edited.sorted(), forKey: Self.editedPreferenceKeysKey)
        requestCloudSync()
    }

    private var editedPreferenceKeys: Set<String> {
        Set(defaults.stringArray(forKey: Self.editedPreferenceKeysKey) ?? [])
    }

    private var syncedPreferences: [String: [String]] {
        defaults.dictionaryRepresentation().reduce(into: [:]) { values, entry in
            guard AssistPreferences.isPreferenceKey(entry.key) else { return }
            if let selection = entry.value as? String { values[entry.key] = [selection] }
            if let order = entry.value as? [String] { values[entry.key] = order }
        }
    }

    private func restoreAssistPreferences(_ metadata: [SyncedMetadata], comparedTo previous: [String: [String]]) {
        let current = syncedPreferences
        for entry in metadata {
            guard case .preference(let key, let values) = entry, AssistPreferences.isPreferenceKey(key),
                  current[key] == previous[key], current[key] != values else { continue }
            if AssistPreferences.isOrderKey(key) {
                defaults.set(values, forKey: key)
            } else if let selection = values.first, values.count == 1 {
                defaults.set(selection, forKey: key)
            }
        }
    }

    private var cloudSyncPhase: TimerPerformanceMetric.CloudSyncPhase {
        lastSuccessfulCloudSync == nil ? .initial : .subsequent
    }

    func setCloudSyncEnabled(_ enabled: Bool) {
        guard supportsCloudSync, enabled != cloudSyncEnabled else { return }
        cloudSyncEnabled = enabled
        defaults.set(enabled, forKey: ICloudSyncPreference.key)
        if enabled {
            SettingsSync.refresh()
            requestCloudSync()
        } else {
            cloudTask?.cancel()
            needsCloudSync = false
            deferredCloudApply = false
            cloudSyncStatus = .idle
        }
        updateForegroundCloudSync()
        AppTelemetry.cloudIdentityDidChange()
    }

    func setCloudForegroundActive(_ active: Bool) {
        cloudForegroundActive = active
        if active { requestCloudSync() }
        updateForegroundCloudSync()
    }

    private func updateForegroundCloudSync() {
        guard cloudForegroundActive, cloudSyncEnabled, supportsResultsSync else {
            foregroundCloudTask?.cancel()
            foregroundCloudTask = nil
            return
        }
        guard foregroundCloudTask == nil else { return }
        #if DEBUG
        let interval: Duration = ProcessInfo.processInfo.arguments.contains("--preview-icloud-late-results") ? .seconds(5) : .seconds(20)
        #else
        let interval: Duration = .seconds(20)
        #endif
        foregroundCloudTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: interval) }
                catch { return }
                guard let self else { return }
                if self.cloudTask == nil { self.requestCloudSync() }
            }
        }
    }

    func requestCloudSync() {
        guard cloudSyncEnabled, supportsResultsSync else { return }
        guard !storageReadFailed else {
            let syncStart = AppTelemetry.performanceStart()
            cloudSyncStatus = .failed(.localStorage)
            AppTelemetry.record(.cloudSync(.init(
                phase: cloudSyncPhase, network: AppTelemetry.performanceNetworkType,
                localSolveCount: nil, remoteRecordCount: nil, failure: .localStorage
            )), since: syncStart)
            return
        }
        needsCloudSync = true
        guard cloudTask == nil else { return }
        cloudSyncStatus = .syncing
        cloudTask = Task { [weak self] in await self?.syncResults() }
    }

    private func syncResults() async {
        defer {
            cloudTask = nil
            if needsCloudSync { requestCloudSync() }
        }
        guard cloudSyncEnabled, !Task.isCancelled, let syncWorker else { return }
        let syncStart = AppTelemetry.performanceStart()
        let phase = cloudSyncPhase
        let network = AppTelemetry.performanceNetworkType
        let localSolveCount = persistedSolves.count
        var remoteRecordCount: Int?
        needsCloudSync = false
        defer {
            if let syncStart, !Task.isCancelled {
                switch cloudSyncStatus {
                case .synced, .failed:
                    let failure: CloudSyncFailure? = if case .failed(let reason) = cloudSyncStatus {
                        reason
                    } else {
                        nil
                    }
                    AppTelemetry.record(.cloudSync(.init(
                        phase: phase, network: network, localSolveCount: localSolveCount,
                        remoteRecordCount: remoteRecordCount, failure: failure
                    )), since: syncStart)
                case .idle, .syncing, .uploading:
                    break
                }
            }
        }
        let preferences = syncedPreferences
        let editedKeys = editedPreferenceKeys
        do {
            let prepared = try await syncWorker.synchronize(groups: groups, preferences: preferences,
                                                            editedKeys: editedKeys) { [weak self] completed, total in
                guard !Task.isCancelled, let self, cloudSyncEnabled else { return }
                cloudSyncStatus = .uploading(completed: completed, total: total)
            }
            remoteRecordCount = prepared.recordCount
            cloudSyncStatus = .syncing
            guard started == nil, inspectionStarted == nil, heldInput == nil, unconfirmedSolve == nil else {
                deferredCloudApply = true
                cloudSyncStatus = .idle
                return
            }
            let applied = try await syncWorker.apply(prepared, groups: groups)
            try Task.checkCancellation()
            guard cloudSyncEnabled else { return }
            if applied.hasRepairsToUpload { needsCloudSync = true }
            guard started == nil, inspectionStarted == nil, heldInput == nil, unconfirmedSolve == nil else {
                deferredCloudApply = true
                cloudSyncStatus = .idle
                return
            }
            deferredCloudApply = false
            adoptCommittedResults(resultsPersistence.current)
            let currentPreferences = syncedPreferences
            let processed = editedKeys.filter { currentPreferences[$0] == preferences[$0] }
            defaults.set(editedPreferenceKeys.subtracting(processed).sorted(), forKey: Self.editedPreferenceKeysKey)
            restoreAssistPreferences(applied.preferences, comparedTo: preferences)
            if let matchTransport {
                try await matchHistory.synchronize(with: matchTransport, account: prepared.account)
                try Task.checkCancellation()
                guard cloudSyncEnabled else { return }
            }
            let completedAt = Date()
            defaults.set(completedAt, forKey: Self.lastCloudSyncKey)
            lastSuccessfulCloudSync = completedAt
            cloudSyncStatus = .synced
        } catch ResultsDatabase.Failure.staleSnapshot {
            if !Task.isCancelled && cloudSyncEnabled { needsCloudSync = true }
        } catch {
            if !Task.isCancelled { cloudSyncStatus = .failed(CloudSyncFailure.classify(error)) }
        }
    }

#if DEBUG
    private static let isLongSolveUITest: Bool = {
        let environment = ProcessInfo.processInfo.environment
        guard let session = environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil else {
            return false
        }
        return environment["CUBEGIN_UI_TEST_LONG_SOLVE"] == "1"
    }()

    private static let usesCelebrationUITestHistory: Bool = {
        let environment = ProcessInfo.processInfo.environment
        guard let session = environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil else {
            return false
        }
        return environment["CUBEGIN_UI_TEST_CELEBRATION_HISTORY"] == "1"
    }()
#endif

    init(
        storage: URL = URL.documentsDirectory.appending(path: "solves.sqlite"),
        defaults: UserDefaults = .standard,
        cloudTransport: (any ResultsCloudTransport)? = nil,
        matchTransport: (any ResultsCloudTransport)? = nil,
        matchHistory: MatchHistoryStore = .shared,
        now: @escaping () -> ContinuousClock.Instant = { .now },
        reminders: MultiBlindVoice = MultiBlindVoice(),
        loadInspectionPlayer: @escaping @MainActor (String) throws -> AVAudioPlayer? = TimerModel.bundledInspectionPlayer,
        onInspectionAudioFailure: @escaping @MainActor (FailureReason) -> Void = {
            AppTelemetry.record(.playInspectionAudio, $0, impact: .degraded)
        },
        recordProductEvent: @escaping @MainActor (ProductEvent) -> Void = { AppTelemetry.record($0) },
        generateRelayAlgorithm: @escaping @Sendable (String) async throws -> String = Engine.algorithm,
        generateScramble: @escaping @Sendable (String) async throws -> Scramble = Engine.scramble
    ) {
        let persistence = ResultsPersistence(url: storage)
        self.resultsPersistence = persistence
        self.matchHistory = matchHistory
        self.matchTransport = matchTransport
        self.syncWorker = cloudTransport.map { ResultsSyncWorker(persistence: persistence, transport: $0) }
        self.defaults = defaults
        InspectionVoice.migrate(in: defaults)
        let count = defaults.integer(forKey: MultiBlind.countKey)
        attempts = MultiBlind.counts.contains(count) ? count : 5
        if cloudTransport != nil || SettingsSync.isAvailable {
            cloudSyncEnabled = ICloudSyncPreference.isEnabled(in: defaults)
        }
        if cloudTransport != nil {
            lastSuccessfulCloudSync = defaults.object(forKey: Self.lastCloudSyncKey) as? Date
        }
        self.now = now
        self.reminders = reminders
        self.loadInspectionPlayer = loadInspectionPlayer
        self.onInspectionAudioFailure = onInspectionAudioFailure
        self.generateRelayAlgorithm = generateRelayAlgorithm
        self.generateScramble = generateScramble
        self.recordProductEvent = recordProductEvent
        self.standardEvent = ScrambleCatalog.restored(Self.standardEventKey, training: false, defaults: defaults)
        self.trainingEvent = ScrambleCatalog.restored(Self.trainingEventKey, training: true, defaults: defaults)
        self.mode = defaults.string(forKey: Self.projectModeKey).flatMap(ScrambleMode.init(rawValue:)) ?? .standard
        do {
            persisted = try resultsPersistence.load()
            let store = persisted.store
            solves = store.solves
            groups = store.groups
            lastImportedSolveIDs = store.lastImportedSolveIDs ?? []
            lastImportDate = store.lastImportDate
        } catch {
            storageReadFailed = true
            AppTelemetry.record(.loadResults, error is DecodingError ? .decodeFailed : .readFailed)
            self.error = AppLanguage.saved.text("成绩读取失败：", "Could not load results: ") + error.localizedDescription
        }
#if DEBUG
        if Self.isLongSolveUITest, solves.isEmpty {
            solves = (0..<12).reversed().map { index in
                Solve(seconds: 35_998, event: "333", scramble: "R U",
                      date: Date(timeIntervalSinceReferenceDate: Double(index)), penalty: .plusTwo)
            }
        }
        if solves.isEmpty, Self.usesCelebrationUITestHistory {
            let groupName = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_STATISTICS_GROUP"]
            let historyRelay = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_HISTORY_RELAY"].flatMap(RelayProject.parse)
            let historyEvent = historyRelay?.eventID ?? (groupName == nil ? "333" : event)
            if let groupName {
                groups.append(SolveGroup(id: SolveGroup.initialID(for: historyEvent), event: historyEvent, name: groupName, isDefault: true))
            }
            solves = (0..<12).reversed().map { index in
                Solve(seconds: 24.82 - Double(index) * 0.53, event: historyEvent, scramble: "R U",
                      date: Date(timeIntervalSinceReferenceDate: Double(index)))
            }
        }
        if Self.usesCelebrationUITestHistory, isMultiBlind {
            let items = [(8,10,2731,2),(9,10,3212,0),(7,8,2411,0),(4,10,3155,0),(6,6,1912,1),(8,9,2777,0),
                         (6,8,2502,0),(5,6,1804,0),(4,5,1513,0),(3,5,1788,0),(4,4,1245,0),(3,3,956,0),
                         (7,8,2409,1),(5,5,1610,0),(1,2,750,0),(2,4,1662,0)]
            let now = Date()
            solves = items.enumerated().map { index, item in
                let result = MultiBlind(solved: item.0, attempted: item.1, penalties: item.3)
                let batch = Array(repeating: "R U", count: item.1).joined(separator: "\n\n")
                return Solve(seconds: Double(item.2) + 0.35, event: MultiBlind.event, scramble: result.header + batch,
                             date: now.addingTimeInterval(-Double(index) * 3840), penalty: result.penalty)
            }
        }
#endif
        let events = Set((ScrambleCatalog.standard + ScrambleCatalog.training).map(\.id) + solves.map(\.event))
        for event in events.sorted() where !groups.contains(where: { $0.event == event }) {
            groups.append(SolveGroup(id: SolveGroup.initialID(for: event), event: event, name: "", isDefault: true))
        }
#if DEBUG
        if !storageReadFailed, persisted.store.solves.isEmpty, !solves.isEmpty,
           Self.isLongSolveUITest || Self.usesCelebrationUITestHistory {
            var fixture = persisted.store
            fixture.solves = solves
            fixture.groups = groups
            do {
                persisted = try resultsPersistence.save(fixture, replacing: persisted, origin: .local)
            } catch {
                self.error = error.localizedDescription
            }
        }
        let environment = ProcessInfo.processInfo.environment
        if environment["CUBEGIN_UI_TEST_SESSION"].flatMap(UUID.init(uuidString:)) != nil,
           let relay = environment["CUBEGIN_UI_TEST_SELECTED_RELAY"].flatMap(RelayProject.parse) {
            selectRelay(relay)
        }
#endif
    }

    private func adoptCommittedResults(_ snapshot: ResultsDatabase.Snapshot) {
        guard snapshot.revision != persisted.revision else { return }
        let previous = persisted.store
        let current = snapshot.store
        persisted = snapshot
        lastImportedSolveIDs = current.lastImportedSolveIDs ?? []
        lastImportDate = current.lastImportDate
        if previous.solves != current.solves {
            if solves.count == previous.solves.count {
                solves = current.solves
            } else {
                let knownIDs = Set(previous.solves.lazy.map(\.id)).union(current.solves.lazy.map(\.id))
                let unsaved = solves.filter { !knownIDs.contains($0.id) }
                solves = (unsaved + current.solves).sorted(by: Solve.newestFirst)
            }
            if lastSolveWasSaved, let lastSolveID, !current.solves.contains(where: { $0.id == lastSolveID }) {
                self.lastSolveID = nil
            }
        }
        if previous.groups != current.groups {
            let previousDefault = groups.first { $0.event == event && $0.isDefault }?.id
            groups = current.groups
            ensureRelayGroup()
            if selectedGroupID == previousDefault || !eventGroups.contains(where: { $0.id == selectedGroupID }) {
                selectedGroupID = eventGroups.first(where: \.isDefault)?.id
            }
        }
    }

    private func withLatestResults<T>(_ edit: () throws -> T) rethrows -> T {
        try resultsPersistence.withExclusiveWrite {
            adoptCommittedResults(resultsPersistence.current)
            return try edit()
        }
    }

    private func ensureRelayGroup() {
        guard selectedRelay != nil, eventGroups.isEmpty else { return }
        groups.append(SolveGroup(id: SolveGroup.initialID(for: event), event: event, name: "", isDefault: true))
    }

    func selectGroup(_ id: String) {
        guard !hasPendingResult, started == nil, eventGroups.contains(where: { $0.id == id }) else { return }
        cancelPress()
        selectedGroupID = id
        if let selectedRelay { defaults.set(id, forKey: "relay.lastGroup." + selectedRelay.key) }
        lastSolveID = nil
    }

    @discardableResult
    func saveGroup(id: String? = nil, name: String?, isDefault: Bool, selectNewGroup: Bool = true) -> Bool {
        withLatestResults {
            // 只修改默认分组时保留现有名称，避免把界面上的本地化占位文字写入存储。
            let name = name?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard started == nil, name.map(SolveGroup.isValidName) ?? true else { return false }
            var updated = groups
            let groupID = id ?? UUID().uuidString
            if isDefault {
                for index in updated.indices where updated[index].event == event {
                    updated[index].isDefault = false
                }
            }
            if let index = updated.firstIndex(where: { $0.id == groupID && $0.event == event }) {
                // An existing default remains the default until another group replaces it.
                let wasDefault = groups[index].isDefault
                if let name { updated[index].name = name }
                updated[index].isDefault = isDefault || wasDefault
            } else {
                guard let name else { return false }
                updated.append(SolveGroup(id: groupID, event: event, name: name, isDefault: isDefault))
            }
            guard save(solves, operation: .saveGroup, groups: updated) else { return false }
            groups = updated
            if id == nil {
                recordProductEvent(.featureUsed(.groupCreated))
                if selectNewGroup { selectGroup(groupID) }
            }
            return true
        }
    }

    @discardableResult
    func moveSolves(_ ids: Set<Solve.ID>, toGroup targetID: String) -> Bool {
        withLatestResults {
            guard started == nil, !ids.isEmpty, let source = currentGroup,
                  let target = eventGroups.first(where: { $0.id == targetID }),
                  target.id != source.id,
                  ids.isSubset(of: Set(groupSolves.map(\.id))) else { return false }
            return moveStoredSolves(ids, toGroup: target.id)
        }
    }

    @discardableResult
    func moveSolve(_ id: Solve.ID, toGroup targetID: String) -> Bool {
        withLatestResults {
            guard started == nil, let solve = solves.first(where: { $0.id == id }),
                  let target = groups.first(where: { $0.id == targetID && $0.event == solve.event }),
                  target.id != (solve.groupID ?? SolveGroup.initialID(for: solve.event)) else { return false }
            return moveStoredSolves([id], toGroup: target.id)
        }
    }

    private func moveStoredSolves(_ ids: Set<Solve.ID>, toGroup targetID: String) -> Bool {
        var updated = solves
        for index in updated.indices where ids.contains(updated[index].id) {
            updated[index].groupID = targetID
        }
        guard save(updated, operation: .moveSolves) else { return false }
        solves = updated
        if let lastSolveID, ids.contains(lastSolveID) { self.lastSolveID = nil }
        recordProductEvent(.featureUsed(.resultsMoved(ids.count == 1 ? .single : .batch)))
        return true
    }

    @discardableResult
    func moveGroup(_ id: String, to targetID: String) -> Bool {
        withLatestResults {
            guard started == nil,
                  let source = eventGroups.firstIndex(where: { $0.id == id }),
                  let target = eventGroups.firstIndex(where: { $0.id == targetID }),
                  source != target else { return false }
            var reordered = eventGroups
            reordered.move(fromOffsets: IndexSet(integer: source), toOffset: source < target ? target + 1 : target)
            return reorderGroups(reordered.map(\.id))
        }
    }

    @discardableResult
    func reorderGroups(_ ids: [String]) -> Bool {
        withLatestResults {
            let previousOrder = eventGroups.map(\.id)
            guard started == nil, ids.count == previousOrder.count, Set(ids) == Set(previousOrder) else { return false }
            let reordered = ids.compactMap { id in eventGroups.first(where: { $0.id == id }) }
            var updated = groups
            let positions = groups.indices.filter { groups[$0].event == event }
            for (position, group) in zip(positions, reordered) { updated[position] = group }
            guard save(solves, operation: .reorderGroups, groups: updated) else { return false }
            groups = updated
            if ids != previousOrder { recordProductEvent(.featureUsed(.groupReordered)) }
            return true
        }
    }

    @discardableResult
    func deleteGroup(_ id: String) -> Bool {
        withLatestResults {
            guard started == nil,
                  let group = eventGroups.first(where: { $0.id == id }),
                  !group.isDefault else { return false }
            let updatedGroups = groups.filter { $0.id != id }
            let updatedSolves = solves.filter {
                $0.event != event || ($0.groupID ?? SolveGroup.initialID(for: $0.event)) != id
            }
            guard save(updatedSolves, operation: .deleteGroup, groups: updatedGroups) else { return false }
            groups = updatedGroups
            solves = updatedSolves
            if selectedGroupID == id { selectedGroupID = eventGroups.first(where: { $0.isDefault })?.id }
            if !solves.contains(where: { $0.id == lastSolveID }) { lastSolveID = nil }
            return true
        }
    }

    func refresh(_ trigger: ScrambleRefreshTrigger = .projectChange) {
        guard started == nil, !hasPendingResult else { return }
        if deferredCloudApply { requestCloudSync() }
        let start = AppTelemetry.performanceStart()
        let event = self.event
        let projectChanged = selectionEvent.map { $0 != event } ?? false
        let trigger = selectionEvent == nil && trigger == .projectChange ? .initial : trigger
        if selectionEvent != event {
            ensureRelayGroup()
            let remembered = selectedRelay.flatMap { defaults.string(forKey: "relay.lastGroup." + $0.key) }
            selectedGroupID = eventGroups.first { $0.id == remembered }?.id ?? eventGroups.first(where: \.isDefault)?.id
            selectionEvent = event
        }
        if let lastSolve, lastSolve.event != event {
            lastSolveID = nil
        }
        cancelPress()
        endInspection()
        generationTask?.cancel()
        if let selectedRelay = batchProject {
            if trigger.usesPrefetch || relayScrambles?.project != selectedRelay {
                relayScrambles?.cancel()
                relayScrambles = nextRelay ?? makeRelayBatch(selectedRelay)
                nextRelay = nil
            }
            prefetchTask?.cancel()
            prefetchTask = nil
            nextScramble = nil
            scramble = nil
            busy = false
            return
        }
        if relayScrambles != nil { selectedRelay = nil }
        let prefetched = trigger.usesPrefetch ? prefetchTask : nil
        if !trigger.usesPrefetch { prefetchTask?.cancel() }
        prefetchTask = nil

        if trigger.usesPrefetch, let nextScramble {
            scramble = nextScramble
            self.nextScramble = nil
            busy = false
            AppTelemetry.record(.scramblePreparation(
                trigger: trigger, path: .prefetchReady, project: event, projectChanged: projectChanged
            ), since: start)
            prefetchNextScramble()
            return
        }

        nextScramble = nil
        scramble = nil
        busy = true
        generationTask = Task { [weak self, generateScramble] in
            do {
                let generated: Scramble
                let path: TimerPerformanceMetric.PreparationPath
                if let prefetched, let result = try? await prefetched.value {
                    generated = result
                    path = .prefetchPending
                } else {
                    try Task.checkCancellation()
                    generated = try await generateScramble(event)
                    path = prefetched == nil ? .onDemand : .prefetchFallback
                }
                guard !Task.isCancelled, let self, self.event == event else { return }
                self.scramble = generated
                self.nextScramble = nil
                self.busy = false
                AppTelemetry.record(.scramblePreparation(
                    trigger: trigger, path: path, project: event, projectChanged: projectChanged
                ), since: start)
                self.prefetchNextScramble()
            } catch {
                guard !Task.isCancelled, let self, self.event == event else { return }
                if !(error is CancellationError) { AppTelemetry.record(.generateScramble, .engineFailed) }
                self.error = error.localizedDescription
                self.busy = false
            }
        }
    }

    private func start(at instant: ContinuousClock.Instant) {
        lastSolveID = nil
        if let selectedRelay = batchProject, nextRelay == nil { nextRelay = makeRelayBatch(selectedRelay) }
        inspectionPenalty = inspectionStarted.map { Self.penalty(forInspection: $0.duration(to: instant)) } ?? nil
        endInspection()
#if DEBUG
        started = Self.isLongSolveUITest ? instant.advanced(by: .seconds(3 - TimerDisplay.limitSeconds)) : instant
        let environment = ProcessInfo.processInfo.environment
        if isMultiBlind, UUID(uuidString: environment["CUBEGIN_UI_TEST_SESSION"] ?? "") != nil,
           let elapsed = Int(environment["CUBEGIN_UI_TEST_MULTI_SECONDS"] ?? ""), (0...3600).contains(elapsed) {
            started = instant.advanced(by: .seconds(-elapsed))
        }
#else
        started = instant
#endif
        announcedMinutes = 0
        scheduleTimerDeadline()
    }

    private func prefetchNextScramble() {
        guard prefetchTask == nil else { return }
        let event = self.event
        prefetchTask = Task { [weak self, generateScramble] in
            let generated = try await generateScramble(event)
            try Task.checkCancellation()
            if let self, self.event == event, !self.busy {
                self.nextScramble = generated
            }
            return generated
        }
    }

    func press(_ input: TimerInput, delayTenths: Int, minimumHold: Duration = .zero,
               onHoldSettled: (() -> Void)? = nil) {
        guard sceneIsActive else { return }
        if started != nil {
            stop()
            return
        }
        guard !usesManualEntry, heldInput == nil, canStart else { return }
        heldInput = input
        let bypassesHoldDelay = usesInspection || inspectionStarted != nil
        let configuredDelay = bypassesHoldDelay ? .zero : Duration.milliseconds(min(20, max(0, delayTenths)) * 100)
        let delay = max(configuredDelay, minimumHold)
        let deadline = now().advanced(by: delay)
        readyAt = deadline
        if delay == .zero { isReady = true }
        readinessTask = Task { [weak self] in
            do {
                if delay != .zero {
                    try await ContinuousClock().sleep(until: deadline)
                    try Task.checkCancellation()
                    self?.isReady = true
                }
                // Give quick swipes time to claim the touch before locking in a hold or vibrating.
                try await Task.sleep(for: .milliseconds(150))
                try Task.checkCancellation()
                guard let self else { return }
                self.hasSettledPress = true
                if !bypassesHoldDelay { onHoldSettled?() }
            } catch { return }
        }
    }

    func release(_ input: TimerInput) {
        guard heldInput == input else { return }
        let deadline = readyAt
        let instant = now()
        cancelPress()
        guard !usesManualEntry, canStart else { return }
        guard let deadline, instant >= deadline else { return }
        if usesInspection, inspectionStarted == nil {
            beginInspection(at: instant)
        } else {
            start(at: instant)
        }
    }

    func cancelPress(_ input: TimerInput? = nil) {
        guard input == nil || heldInput == input else { return }
        readinessTask?.cancel()
        readinessTask = nil
        heldInput = nil
        readyAt = nil
        isReady = false
        hasSettledPress = false
    }

    func cancelTimerPreparation() {
        cancelPress()
        endInspection()
    }

    func setTimerSceneActive(_ active: Bool) {
        guard sceneIsActive != active else { return }
        sceneIsActive = active
        if !active {
            cancelTimerPreparation()
            deadline?.cancel()
            deadline = nil
        } else if started != nil {
            // Keep the original ContinuousClock instant, including time spent suspended.
            checkMultiBlindTime(resuming: true)
            scheduleTimerDeadline()
        }
    }

    func activateAccessibleTimer() {
        guard sceneIsActive else { return }
        if started != nil {
            stop()
        } else if !usesManualEntry, canStart {
            cancelPress()
            let instant = now()
            if usesInspection, inspectionStarted == nil {
                beginInspection(at: instant)
            } else {
                start(at: instant)
            }
        }
    }

    private func stop() {
        guard let start = started else { return }
        let duration = start.duration(to: now())
        let elapsed = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        let seconds = min(elapsed, Double(TimerDisplay.maximumMilliseconds) / 1000)
        deadline?.cancel()
        deadline = nil
        started = nil
        if isMultiBlind {
            reminders.cancel()
            busy = true
            let milliseconds = min(MultiBlind.limit * 1000, Self.displayMilliseconds(seconds))
            draft = MultiBlindDraft(seconds: Double(milliseconds) / 1000, attempted: attempts, method: .timer)
            return
        }
        let solve = Solve(seconds: seconds, event: event, scramble: relayScrambles == nil ? scramble?.algorithm ?? "" : "",
                          penalty: inspectionPenalty, groupID: currentGroup?.id)
        if asksToSave {
            busy = true
            unconfirmedSolve = solve
        } else {
            saveTimedSolve(solve)
        }
    }

    func confirmSolve(penalty: SolvePenalty?) {
        guard var solve = unconfirmedSolve else { return }
        solve.penalty = penalty
        saveTimedSolve(solve)
    }

    func discardUnconfirmedSolve() {
        guard unconfirmedSolve != nil else { return }
        unconfirmedSolve = nil
        showPreviousSolve()
        refresh(.afterSolve)
    }

    private func saveTimedSolve(_ solve: Solve) {
        if relayScrambles != nil {
            unconfirmedSolve = nil
            queueRelay(solve, method: .timer)
            return
        }
        withLatestResults {
            let saved = save([solve] + solves, operation: .saveSolve)
            guard saved || unconfirmedSolve == nil else { return }
            unconfirmedSolve = nil
            if saved { lastSavedTimedSolveID = solve.id }
            finishSolve(solve, saved: saved, entryMethod: .timer)
        }
    }

    func manualSolveContext() -> ManualSolveContext? {
        guard allowsIdleActions, canStart else { return nil }
        return ManualSolveContext(event: event, scramble: scramble?.algorithm ?? "", groupID: currentGroup?.id,
                                  relayID: relayScrambles?.id)
    }

    func saveManualSolve(milliseconds: Int?, penalty: SolvePenalty?, context: ManualSolveContext) -> String? {
        withLatestResults {
            let language = AppLanguage.saved
            guard let current = manualSolveContext(),
                  context.relayID == current.relayID, context.event == current.event, context.scramble == current.scramble, context.groupID == current.groupID else {
                return language.text("当前打乱或分组已变更，请重新打开录入窗口。",
                                     "The scramble or group changed. Reopen the entry form.")
            }
            guard let milliseconds = milliseconds ?? (penalty == .dnf ? 0 : nil),
                  penalty == .dnf || milliseconds > 0,
                  (0...ManualSolveTime.maximumMilliseconds).contains(milliseconds) else {
                return language.text("请输入有效用时。", "Enter a valid time.")
            }
            if isMultiBlind {
                guard penalty == nil, milliseconds <= MultiBlind.limit * 1000 else {
                    return language.text("多盲用时不能超过 60 分钟。", "Multi-Blind is limited to 60 minutes.")
                }
                busy = true
                draft = MultiBlindDraft(seconds: Double(milliseconds) / 1000, attempted: attempts, method: .manual)
                return nil
            }
            if relayScrambles != nil {
                queueRelay(seconds: Double(milliseconds) / 1_000, penalty: penalty, method: .manual)
                return nil
            }
            let solve = Solve(seconds: Double(milliseconds) / 1_000, event: context.event, scramble: context.scramble,
                              penalty: penalty, groupID: context.groupID)
            let previousError = error
            if !save([solve] + solves, operation: .saveSolve) {
                let message = error
                error = previousError
                return message ?? language.text("成绩保存失败。", "Could not save the result.")
            }
            finishSolve(solve, saved: true, entryMethod: .manual)
            return nil
        }
    }

    private func queueRelay(seconds: Double, penalty: SolvePenalty?, method: SolveEntryMethod, header: String = "") {
        queueRelay(Solve(seconds: seconds, event: event, scramble: header, penalty: penalty, groupID: currentGroup?.id), method: method)
    }

    private func queueRelay(_ solve: Solve, method: SolveEntryMethod) {
        pendingRelay = solve
        pendingEntryMethod = method
        busy = true
        retryRelaySave()
    }

    func retryRelaySave() {
        guard let batch = relayScrambles, let pendingRelay else { return }
        let isRetry = relaySaveError != nil
        relaySaveError = nil
        if let text = batch.savedText {
            persistRelay(pendingRelay, text: text)
            return
        }
        generationTask = Task { [weak self] in
            let text = await batch.complete(retryFailures: isRetry)
            guard let self, self.pendingRelay?.id == pendingRelay.id else { return }
            guard let text else {
                self.relaySaveError = AppLanguage.saved.text("部分打乱生成失败，成绩尚未保存。", "Some scrambles failed. Result not saved yet.")
                return
            }
            self.persistRelay(pendingRelay, text: text)
        }
    }

    private func persistRelay(_ pending: Solve, text: String) {
        let solve = Solve(id: pending.id, seconds: pending.seconds, event: pending.event, scramble: pending.scramble + text,
                          date: pending.date, penalty: pending.penalty, groupID: pending.groupID)
        withLatestResults {
            guard save([solve] + solves, operation: .saveSolve) else {
                relaySaveError = error ?? AppLanguage.saved.text("保存失败", "Save failed")
                error = nil
                return
            }
            pendingRelay = nil
            if pendingEntryMethod == .timer { lastSavedTimedSolveID = solve.id }
            finishSolve(solve, saved: true, entryMethod: pendingEntryMethod)
        }
    }

    func discardPendingRelay() {
        guard relaySaveError != nil else { return }
        relaySaveError = nil
        pendingRelay = nil
        busy = false
    }

    private func finishSolve(_ solve: Solve, saved: Bool, entryMethod: SolveEntryMethod) {
        if saved { recordProductEvent(.solveSaved(project: solve.event, entryMethod: entryMethod)) }
        lastSolveID = solve.id
        lastSolveWasSaved = saved
        solves.insert(solve, at: 0)
        refresh(.afterSolve)
    }

    func deleteTimerSolve(_ id: Solve.ID) {
        guard deleteSolve(id) else { return }
        showPreviousSolve()
    }

    private func showPreviousSolve() {
        // Browsing earlier results must not replay a record celebration.
        lastSolveID = latestGroupSolve?.id
        lastSolveWasSaved = lastSolveID != nil
        celebratedSolveID = lastSolveID
        lastSavedTimedSolveID = nil
    }

    func togglePenalty(_ penalty: SolvePenalty) {
        guard let solve = lastSolve else { return }
        togglePenalty(penalty, for: solve.id)
    }

    @discardableResult
    func togglePenalty(_ penalty: SolvePenalty, for id: Solve.ID) -> Bool {
        withLatestResults {
            guard let solve = solves.first(where: { $0.id == id }) else { return false }
            return setPenalty(solve.penalty == penalty ? nil : penalty, for: id)
        }
    }

    @discardableResult
    func setPenalty(_ penalty: SolvePenalty?, for id: Solve.ID) -> Bool {
        withLatestResults {
            guard started == nil, let index = solves.firstIndex(where: { $0.id == id }),
                  solves[index].event != MultiBlind.event, solves[index].allowsPenaltyChange || penalty == .dnf else { return false }
            cancelPress()
            var updated = solves
            updated[index].penalty = penalty
            guard save(updated, operation: .editPenalty) else { return false }
            if id == lastSolveID { lastSolveWasSaved = true }
            solves = updated
            return true
        }
    }

    @discardableResult
    func deleteSolve(_ id: Solve.ID) -> Bool {
        deleteSolves([id])
    }

    @discardableResult
    func deleteSolves(_ ids: Set<Solve.ID>, operation: FailedOperation = .deleteSolves) -> Bool {
        withLatestResults {
            guard started == nil, !ids.isEmpty, solves.contains(where: { ids.contains($0.id) }) else { return false }
            cancelPress()
            let updated = solves.filter { !ids.contains($0.id) }
            guard save(updated, operation: operation) else { return false }
            solves = updated
            if let lastSolveID, ids.contains(lastSolveID) { self.lastSolveID = nil }
            return true
        }
    }

    var solveIDsByGroup: [String: Set<Solve.ID>] {
        solves.reduce(into: [:]) { groups, solve in
            groups[solve.groupID ?? SolveGroup.initialID(for: solve.event), default: []].insert(solve.id)
        }
    }

    var blockedDCTimerIDs: Set<Solve.ID> {
        var ids = Set(solves.map(\.id))
        if let cloudState {
            ids.formUnion(cloudState.records.values.lazy.filter(\.isPermanentSolveDeletion).map(\.id))
        }
        return ids
    }

    func importDCTimer(_ plan: DCTimerImportPlan, destination: DCTimerImportDestination,
                      language: AppLanguage, importedAt: Date = Date(), excluding excludedSessions: Set<Int64> = []) throws -> Int {
        try withLatestResults {
            guard started == nil else {
                error = language.text("请先结束计时。", "Stop the timer before importing.")
                throw CocoaError(.fileWriteUnknown)
            }
            guard !storageReadFailed else {
                error = language.text("无法读取已有成绩。", "Existing results could not be read.")
                throw CocoaError(.fileWriteUnknown)
            }
            var knownIDs = blockedDCTimerIDs
            var updatedGroups = groups
            var imported: [Solve] = []

            for session in plan.sessions where !excludedSessions.contains(session.id) {
                guard let event = session.event else { continue }
                let newSolves = session.solves.filter { knownIDs.insert($0.id).inserted }
                guard !newSolves.isEmpty else { continue }

                let groupID: String
                switch destination {
                case .defaultGroups:
                    groupID = updatedGroups.first { $0.event == event && $0.isDefault }?.id ?? SolveGroup.initialID(for: event)
                    if !updatedGroups.contains(where: { $0.id == groupID }) {
                        updatedGroups.append(SolveGroup(id: groupID, event: event, name: "", isDefault: true))
                    }
                case .originalSessions:
                    groupID = "dctimer:\(event):\(session.id):\(session.name)"
                    let sourceName = session.name.split(whereSeparator: \.isNewline).joined(separator: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let fallback = session.id == 0 ? "DCTimer" : "DCTimer \(session.id)"
                    let name = String((sourceName.isEmpty ? fallback : sourceName).prefix(SolveGroup.maximumNameLength))
                    if let index = updatedGroups.firstIndex(where: { $0.id == groupID }) {
                        if cloudState?.isInferredGroup(updatedGroups[index]) == true {
                            updatedGroups[index].name = name
                        }
                    } else {
                        updatedGroups.append(SolveGroup(id: groupID, event: event, name: name, isDefault: false))
                    }
                }
                imported += newSolves.map {
                    var solve = $0
                    solve.groupID = groupID
                    return solve
                }
            }

            guard !imported.isEmpty else { return 0 }
            let updated = (solves + imported).sorted(by: Solve.newestFirst)
            guard save(updated, operation: .importDCTimer, groups: updatedGroups,
                       importedIDs: Set(imported.map(\.id)), importedAt: importedAt) else {
                throw CocoaError(.fileWriteUnknown)
            }
            solves = updated
            groups = updatedGroups
            recordProductEvent(.dctimerImportCompleted)
            return imported.count
        }
    }

    func undoLastImport() -> Int? {
        withLatestResults {
            let count = lastImportCount
            guard deleteSolves(lastImportedSolveIDs, operation: .undoImport) else { return nil }
            recordProductEvent(.featureUsed(.dctimerImportUndone))
            return count
        }
    }

    private func save(_ results: [Solve], operation: FailedOperation?, groups: [SolveGroup]? = nil,
                      importedIDs: Set<Solve.ID>? = nil, importedAt: Date? = nil) -> Bool {
        guard !storageReadFailed else {
            error = AppLanguage.saved.text(
                "无法读取已有成绩。请恢复成绩文件后重新打开 Cubegin。",
                "Existing results could not be read. Restore the results file and reopen Cubegin."
            )
            return false
        }
        let batch = importedIDs ?? lastImportedSolveIDs
        let remaining = batch.isEmpty ? batch : batch.intersection(results.lazy.map(\.id))
        var nextCloudState = cloudState
        let nextCloudAccount = persisted.store.cloudAccount
        var failureReason = FailureReason.encodeFailed
        do {
            if cloudState != nil || (cloudSyncEnabled && supportsResultsSync) {
                var replica = ResultsSyncReplica(state: cloudState ?? .init(replicaID: UUID()))
                try replica.importSolves(persistedSolves)
                let change: ResultsSyncReplica.LocalChange = switch operation {
                case .undoImport: .undoImport
                case .importDCTimer: .importDCTimer
                default: .regular
                }
                try replica.recordLocalChanges(from: persistedSolves, to: results, change: change)
                if let groups {
                    replica.recordGroupChanges(from: self.groups, to: groups, importing: operation == .importDCTimer)
                }
                nextCloudState = replica.state
            }
            let store = ResultsStore(
                solves: results, groups: groups ?? self.groups,
                lastImportedSolveIDs: remaining.isEmpty ? nil : remaining,
                lastImportDate: remaining.isEmpty ? nil : (importedAt ?? lastImportDate),
                cloudState: nextCloudState, cloudAccount: nextCloudAccount
            )
            failureReason = .writeFailed
            persisted = try resultsPersistence.save(store, replacing: persisted, origin: .local)
            lastImportedSolveIDs = remaining
            lastImportDate = store.lastImportDate
            requestCloudSync()
            return true
        } catch {
            if failureReason == .writeFailed { failureReason = .writingResults(error) }
            if let operation { AppTelemetry.record(operation, failureReason) }
            self.error = AppLanguage.saved.text("成绩保存失败：", "Could not save results: ") + error.localizedDescription
            return false
        }
    }

    static func format(_ time: Double) -> String {
        displayParts(time).joined()
    }

    static func displayParts(_ time: Double) -> [String] {
        displayParts(milliseconds: displayMilliseconds(time))
    }

    static func displayParts(milliseconds: Int) -> [String] {
        let wholeSeconds = milliseconds / 1_000
        let hours = wholeSeconds / 3_600
        let minutes = wholeSeconds / 60 % 60
        var parts: [String] = []
        if hours > 0 {
            parts.append("\(hours):")
            parts.append(String(format: "%02d:", minutes))
        } else if minutes > 0 {
            parts.append("\(minutes):")
        }
        let seconds = wholeSeconds % 60
        parts.append(wholeSeconds < 60 ? "\(seconds)." : String(format: "%02d.", seconds))
        parts.append(String(format: "%03d", milliseconds % 1_000))
        return parts
    }

    static func displayMilliseconds(_ time: Double) -> Int {
        Int(min(Double(TimerDisplay.maximumMilliseconds), (max(0, time) * 1_000).nextUp))
    }
}

// Display labels reference csTimer zh-cn/en-us scrdata (GPL-3.0); see docs/scramble-names.md.
// Generation rules and stable IDs remain in the installed SDK.
enum ScrambleMode: String, CaseIterable, Identifiable {
    case standard, training
    var id: Self { self }
    func title(in language: AppLanguage) -> String {
        self == .standard ? language.text("标准", "Standard") : language.text("训练", "Training")
    }
}
struct ScrambleChoice: Identifiable {
    let id: String
    let title: String
    let group: String
    let englishTitle: String
    let englishGroup: String

    func title(in language: AppLanguage) -> String { language.text(title, englishTitle) }
    func group(in language: AppLanguage) -> String { language.text(group, englishGroup) }
}
enum ScrambleCatalog {
    static let blindfoldedEvents: Set<String> = ["333bld", "444bld", "555bld", MultiBlind.event]

    static let standard: [ScrambleChoice] = [
        .init(id: "333", title: "三阶速拧", group: "", englishTitle: "3x3x3", englishGroup: ""),
        .init(id: "222", title: "二阶速拧", group: "", englishTitle: "2x2x2", englishGroup: ""),
        .init(id: "444", title: "四阶速拧", group: "", englishTitle: "4x4x4", englishGroup: ""),
        .init(id: "555", title: "五阶速拧", group: "", englishTitle: "5x5x5", englishGroup: ""),
        .init(id: "666", title: "六阶速拧", group: "", englishTitle: "6x6x6", englishGroup: ""),
        .init(id: "777", title: "七阶速拧", group: "", englishTitle: "7x7x7", englishGroup: ""),
        .init(id: "333bld", title: "三阶盲拧", group: "", englishTitle: "3x3 bld", englishGroup: ""),
        .init(id: "333oh", title: "三阶单手", group: "", englishTitle: "3x3 oh", englishGroup: ""),
        .init(id: "clock", title: "魔表", group: "", englishTitle: "Clock", englishGroup: ""),
        .init(id: "minx", title: "五魔方", group: "", englishTitle: "Megaminx", englishGroup: ""),
        .init(id: "pyram", title: "金字塔", group: "", englishTitle: "Pyraminx", englishGroup: ""),
        .init(id: "skewb", title: "斜转", group: "", englishTitle: "Skewb", englishGroup: ""),
        .init(id: "sq1", title: "Square-1", group: "", englishTitle: "Square-1", englishGroup: ""),
        .init(id: "fto", title: "八面体", group: "", englishTitle: "FTO", englishGroup: ""),
        .init(id: "444bld", title: "四阶盲拧", group: "", englishTitle: "4x4 bld", englishGroup: ""),
        .init(id: "555bld", title: "五阶盲拧", group: "", englishTitle: "5x5 bld", englishGroup: ""),
        .init(id: MultiBlind.event, title: "三阶多盲", group: "", englishTitle: "3x3 Multi-Blind", englishGroup: ""),
    ]
    static let training: [ScrambleChoice] = [
        .init(id: "222.cll", title: "CLL", group: "2x2x2", englishTitle: "CLL", englishGroup: "2x2x2"),
        .init(id: "222.eg1", title: "EG1", group: "2x2x2", englishTitle: "EG1", englishGroup: "2x2x2"),
        .init(id: "222.eg2", title: "EG2", group: "2x2x2", englishTitle: "EG2", englishGroup: "2x2x2"),
        .init(id: "222.pbl", title: "PBL", group: "2x2x2", englishTitle: "PBL", englishGroup: "2x2x2"),
        .init(id: "222.tcll_plus", title: "TCLL+", group: "2x2x2", englishTitle: "TCLL+", englishGroup: "2x2x2"),
        .init(id: "222.tcll_minus", title: "TCLL-", group: "2x2x2", englishTitle: "TCLL-", englishGroup: "2x2x2"),
        .init(id: "222.ls", title: "LS", group: "2x2x2", englishTitle: "LS", englishGroup: "2x2x2"),
        .init(id: "222.no_bar", title: "无连色", group: "2x2x2", englishTitle: "No Bar", englishGroup: "2x2x2"),
        .init(id: "222.teg1", title: "TEG-1", group: "2x2x2", englishTitle: "TEG-1", englishGroup: "2x2x2"),
        .init(id: "222.teg2", title: "TEG-2", group: "2x2x2", englishTitle: "TEG-2", englishGroup: "2x2x2"),
        .init(id: "333.edges_only", title: "棱块训练", group: "3x3x3", englishTitle: "edges only", englishGroup: "3x3x3"),
        .init(id: "333.corners_only", title: "角块训练", group: "3x3x3", englishTitle: "corners only", englishGroup: "3x3x3"),
        .init(id: "333.ll", title: "顶层训练", group: "3x3x3 CFOP", englishTitle: "last layer", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.pll", title: "PLL", group: "3x3x3 CFOP", englishTitle: "PLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.oll", title: "OLL", group: "3x3x3 CFOP", englishTitle: "OLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.lsll", title: "F2L单组", group: "3x3x3 CFOP", englishTitle: "last slot + last layer", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.zbll", title: "ZBLL", group: "3x3x3 CFOP", englishTitle: "ZBLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.coll", title: "COLL", group: "3x3x3 CFOP", englishTitle: "COLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.cll", title: "CLL", group: "3x3x3 CFOP", englishTitle: "CLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.ell", title: "ELL", group: "3x3x3 CFOP", englishTitle: "ELL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.2gll", title: "2GLL", group: "3x3x3 CFOP", englishTitle: "2GLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.zzll", title: "ZZLL", group: "3x3x3 CFOP", englishTitle: "ZZLL", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.zbls", title: "ZBLS", group: "3x3x3 CFOP", englishTitle: "ZBLS", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.eols", title: "EOLS", group: "3x3x3 CFOP", englishTitle: "EOLS", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.wvls", title: "WVLS", group: "3x3x3 CFOP", englishTitle: "WVLS", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.vls", title: "VLS", group: "3x3x3 CFOP", englishTitle: "VLS", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.f2l", title: "F2L训练", group: "3x3x3 CFOP", englishTitle: "cross solved", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.easy_cross", title: "简单十字", group: "3x3x3 CFOP", englishTitle: "easy cross", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.easy_xcross", title: "简单XCross", group: "3x3x3 CFOP", englishTitle: "easy xcross", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.eoline", title: "EOLine", group: "3x3x3 CFOP", englishTitle: "EOLine", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.eo_cross", title: "EO Cross", group: "3x3x3 CFOP", englishTitle: "EO Cross", englishGroup: "3x3x3 CFOP"),
        .init(id: "333.edge_permutation", title: "棱块排列", group: "3x3x3 状态训练", englishTitle: "edge permutation", englishGroup: "3x3x3 state training"),
        .init(id: "333.edge_orientation", title: "棱块朝向", group: "3x3x3 状态训练", englishTitle: "edge orientation", englishGroup: "3x3x3 state training"),
        .init(id: "333.corner_permutation", title: "角块排列", group: "3x3x3 状态训练", englishTitle: "corner permutation", englishGroup: "3x3x3 state training"),
        .init(id: "333.corner_orientation", title: "角块朝向", group: "3x3x3 状态训练", englishTitle: "corner orientation", englishGroup: "3x3x3 state training"),
        .init(id: "333.permutation_only", title: "仅排列", group: "3x3x3 状态训练", englishTitle: "permutation only", englishGroup: "3x3x3 state training"),
        .init(id: "333.orientation_only", title: "仅朝向", group: "3x3x3 状态训练", englishTitle: "orientation only", englishGroup: "3x3x3 state training"),
        .init(id: "333.three_edge_cycle", title: "三棱循环", group: "3x3x3 状态训练", englishTitle: "three edge cycle", englishGroup: "3x3x3 state training"),
        .init(id: "333.three_corner_cycle", title: "三角循环", group: "3x3x3 状态训练", englishTitle: "three corner cycle", englishGroup: "3x3x3 state training"),
        .init(id: "333.roux.second_block", title: "2nd Block", group: "3x3x3 Roux", englishTitle: "2nd Block", englishGroup: "3x3x3 Roux"),
        .init(id: "333.roux.cmll", title: "CMLL", group: "3x3x3 Roux", englishTitle: "CMLL", englishGroup: "3x3x3 Roux"),
        .init(id: "333.roux.lse", title: "LSE", group: "3x3x3 Roux", englishTitle: "LSE", englishGroup: "3x3x3 Roux"),
        .init(id: "333.roux.lse_mu", title: "LSE <M, U>", group: "3x3x3 Roux", englishTitle: "LSE <M, U>", englishGroup: "3x3x3 Roux"),
        .init(id: "333.mehta.3qb", title: "3QB", group: "3x3x3 Mehta", englishTitle: "3QB", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.eole", title: "EOLE", group: "3x3x3 Mehta", englishTitle: "EOLE", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.tdr", title: "TDR", group: "3x3x3 Mehta", englishTitle: "TDR", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.6cp", title: "6CP", group: "3x3x3 Mehta", englishTitle: "6CP", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.cdrll", title: "CDRLL", group: "3x3x3 Mehta", englishTitle: "CDRLL", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.l5ep", title: "L5EP", group: "3x3x3 Mehta", englishTitle: "L5EP", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.mehta.ttll", title: "TTLL", group: "3x3x3 Mehta", englishTitle: "TTLL", englishGroup: "3x3x3 Mehta"),
        .init(id: "333.subset.ru", title: "2-generator R,U", group: "3x3x3子集", englishTitle: "2-generator R,U", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.lu", title: "2-generator L,U", group: "3x3x3子集", englishTitle: "2-generator L,U", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.fru", title: "3-generator F,R,U", group: "3x3x3子集", englishTitle: "3-generator F,R,U", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.rul", title: "3-generator R,U,L", group: "3x3x3子集", englishTitle: "3-generator R,U,L", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.rrwu", title: "3-generator R,r,U", group: "3x3x3子集", englishTitle: "3-generator R,r,U", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.mu", title: "Roux-generator M,U", group: "3x3x3子集", englishTitle: "Roux-generator M,U", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.half_turn", title: "half turns only", group: "3x3x3子集", englishTitle: "half turns only", englishGroup: "3x3x3 subsets"),
        .init(id: "333.subset.domino", title: "Domino Subgroup", group: "3x3x3子集", englishTitle: "Domino Subgroup", englishGroup: "3x3x3 subsets"),
        .init(id: "444.edge_pairing", title: "对棱训练", group: "4x4x4", englishTitle: "4x4x4 edges", englishGroup: "4x4x4"),
        .init(id: "444.subset.rruu", title: "R,r,U,u", group: "4x4x4", englishTitle: "R,r,U,u", englishGroup: "4x4x4"),
        .init(id: "444.ll", title: "Last layer", group: "4x4x4", englishTitle: "Last layer", englishGroup: "4x4x4"),
        .init(id: "444.ell", title: "ELL", group: "4x4x4", englishTitle: "ELL", englishGroup: "4x4x4"),
        .init(id: "444.edges_only", title: "Edge only", group: "4x4x4", englishTitle: "Edge only", englishGroup: "4x4x4"),
        .init(id: "444.centers_only", title: "Center only", group: "4x4x4", englishTitle: "Center only", englishGroup: "4x4x4"),
        .init(id: "444.yau.ud_centers", title: "UD center solved", group: "4x4x4 Yau/Hoya", englishTitle: "UD center solved", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.yau.ud_3_edges", title: "UD+3E solved", group: "4x4x4 Yau/Hoya", englishTitle: "UD+3E solved", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.yau.last_8_dedges", title: "Last 8 dedges", group: "4x4x4 Yau/Hoya", englishTitle: "Last 8 dedges", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.hoya.rl_centers", title: "RL center solved", group: "4x4x4 Yau/Hoya", englishTitle: "RL center solved", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.hoya.rldx_centers", title: "RLDX center solved", group: "4x4x4 Yau/Hoya", englishTitle: "RLDX center solved", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.hoya.rldx_cross", title: "RLDX cross solved", group: "4x4x4 Yau/Hoya", englishTitle: "RLDX cross solved", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.poll", title: "POLL", group: "4x4x4 Yau/Hoya", englishTitle: "POLL", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "444.ppll", title: "PPLL", group: "4x4x4 Yau/Hoya", englishTitle: "PPLL", englishGroup: "4x4x4 Yau/Hoya"),
        .init(id: "555.edge_pairing", title: "对棱训练", group: "5x5x5", englishTitle: "5x5x5 edges", englishGroup: "5x5x5"),
        .init(id: "666.edge_pairing", title: "对棱训练", group: "6x6x6", englishTitle: "6x6x6 edges", englishGroup: "6x6x6"),
        .init(id: "777.edge_pairing", title: "对棱训练", group: "7x7x7", englishTitle: "7x7x7 edges", englishGroup: "7x7x7"),
        .init(id: "minx.subset.ru", title: "2-generator R,U", group: "五魔方", englishTitle: "2-generator R,U", englishGroup: "Megaminx"),
        .init(id: "minx.s2l", title: "S2L", group: "五魔方", englishTitle: "S2L", englishGroup: "Megaminx"),
        .init(id: "minx.lsll", title: "last slot + last layer", group: "五魔方", englishTitle: "last slot + last layer", englishGroup: "Megaminx"),
        .init(id: "minx.pll", title: "PLL", group: "五魔方", englishTitle: "PLL", englishGroup: "Megaminx"),
        .init(id: "minx.ll", title: "Last Layer", group: "五魔方", englishTitle: "Last Layer", englishGroup: "Megaminx"),
        .init(id: "pyram.l4e", title: "L4E", group: "金字塔", englishTitle: "L4E", englishGroup: "Pyraminx"),
        .init(id: "pyram.four_tips", title: "4 tips", group: "金字塔", englishTitle: "4 tips", englishGroup: "Pyraminx"),
        .init(id: "pyram.no_bar", title: "No bar", group: "金字塔", englishTitle: "No bar", englishGroup: "Pyraminx"),
        .init(id: "skewb.l2l", title: "顶层训练", group: "Skewb", englishTitle: "last layer", englishGroup: "Skewb"),
        .init(id: "skewb.no_bar", title: "No bar", group: "Skewb", englishTitle: "No bar", englishGroup: "Skewb"),
        .init(id: "sq1.cube_shape", title: "方形状态", group: "Square-1", englishTitle: "Cube shape", englishGroup: "Square-1"),
        .init(id: "sq1.csp", title: "CSP", group: "Square-1", englishTitle: "CSP", englishGroup: "Square-1"),
        .init(id: "sq1.pbl", title: "PBL", group: "Square-1", englishTitle: "PBL", englishGroup: "Square-1"),
        .init(id: "fto.l3t", title: "L3T", group: "FTO", englishTitle: "L3T", englishGroup: "FTO (Face-Turning Octahedron)"),
        .init(id: "fto.l3t_lbt", title: "L3T+LBT", group: "FTO", englishTitle: "L3T+LBT", englishGroup: "FTO (Face-Turning Octahedron)"),
        .init(id: "fto.tcp", title: "TCP", group: "FTO", englishTitle: "TCP", englishGroup: "FTO (Face-Turning Octahedron)"),
        .init(id: "fto.edges_only", title: "edges only", group: "FTO", englishTitle: "edges only", englishGroup: "FTO (Face-Turning Octahedron)"),
        .init(id: "fto.centers_only", title: "centers only", group: "FTO", englishTitle: "centers only", englishGroup: "FTO (Face-Turning Octahedron)"),
        .init(id: "fto.corners_only", title: "corners only", group: "FTO", englishTitle: "corners only", englishGroup: "FTO (Face-Turning Octahedron)"),
    ]
    static func trainingGroups(in language: AppLanguage) -> [String] {
        training.reduce(into: []) { groups, choice in
            let group = choice.group(in: language)
            if !groups.contains(group) { groups.append(group) }
        }
    }
    static func title(_ id: String, in language: AppLanguage) -> String {
        if let relay = RelayProject.from(eventID: id) { return relay.accessibilityTitle(in: language) }
        guard let choice = (standard + training).first(where: { $0.id == id }) else { return id }
        let group = choice.group(in: language)
        let title = choice.title(in: language)
        return group.isEmpty ? title : "\(group) · \(title)"
    }
    static func trainingSelectionTitle(_ id: String, in language: AppLanguage) -> String? {
        training.first(where: { $0.id == id })?.title(in: language)
            .replacingOccurrences(of: "2-generator ", with: "")
            .replacingOccurrences(of: "3-generator ", with: "")
            .replacingOccurrences(of: "Roux-generator ", with: "")
    }
    static func restored(_ key: String, training isTraining: Bool, defaults: UserDefaults) -> String {
        let choices = isTraining ? training : standard
        let saved = defaults.string(forKey: key) ?? ""
        return choices.contains(where: { $0.id == saved }) ? saved : (isTraining ? "333.pll" : "333")
    }
}

struct SolveCelebration: Equatable {
    enum Kind: Hashable {
        case first, single, ao5, ao12
    }

    struct Achievement: Equatable {
        let kind: Kind
        let result: String
    }

    let solveID: Solve.ID
    let achievements: [Achievement]

    var crownKind: Kind? {
        let kinds = achievements.map(\.kind)
        return [Kind.single, .ao5, .ao12].first { kinds.contains($0) }
    }

    @MainActor init?(solve: Solve, history: [Solve]) {
        if solve.event == MultiBlind.event {
            guard solve.penalty == nil else { return nil }
            let best = history.filter { $0.penalty == nil }.min(by: MultiBlind.better)
            if let best, !MultiBlind.better(solve, best) { return nil }
            solveID = solve.id
            achievements = [Achievement(kind: best == nil ? .first : .single, result: solve.resultText)]
            return
        }
        var achievements: [Achievement] = []
        if let time = solve.resultSeconds {
            if let best = history.compactMap(\.resultSeconds).min() {
                if Self.isFaster(time, than: best) {
                    achievements.append(Achievement(kind: .single, result: solve.resultText))
                }
            } else {
                achievements.append(Achievement(kind: .first, result: solve.resultText))
            }
        }

        // Match the timer summary even when a saved result has a later timestamp.
        let latest = ([solve] + history.prefix(SolveAverage.ao12.count)).sorted(by: Solve.newestFirst)
        for (average, kind) in [(SolveAverage.ao5, Kind.ao5), (.ao12, .ao12)] {
            if let mean = Self.recordMean(average, latest: latest, history: history) {
                achievements.append(Achievement(kind: kind, result: TimerModel.format(mean)))
            }
        }
        guard !achievements.isEmpty else { return nil }
        solveID = solve.id
        self.achievements = achievements
    }

    @MainActor private static func recordMean(_ average: SolveAverage, latest: [Solve], history: [Solve]) -> Double? {
        let count = average.count
        guard history.count >= count, let mean = average.summarize(latest.prefix(count)).mean else { return nil }
        var hasBaseline = false
        for start in 0...(history.count - count) {
            guard let previous = average.summarize(history[start..<(start + count)]).mean else { continue }
            guard isFaster(mean, than: previous) else { return nil }
            hasBaseline = true
        }
        return hasBaseline ? mean : nil
    }

    // Equal displayed millisecond values should never produce a new-record celebration.
    @MainActor private static func isFaster(_ current: Double, than previous: Double) -> Bool {
        TimerModel.displayMilliseconds(current) < TimerModel.displayMilliseconds(previous)
    }
}

struct ResultExtremes: Sendable {
    static let includeDNFPreferenceKey = "results.includeDNFInWorst"
    static let defaultIncludesDNF = true

    let includesDNF: Bool
    private(set) var best: Int?
    private(set) var worst: Int?
    private var bestTime = Double.infinity
    private var worstTime = -Double.infinity

    init(includesDNF: Bool) {
        self.includesDNF = includesDNF
    }

    // Results arrive newest first. For ties, mark the oldest best and newest worst.
    mutating func record(_ time: Double?, at index: Int, tolerance: Double = 0) {
        guard time != nil || includesDNF else { return }
        let time = time ?? .infinity
        if time.isFinite, time <= bestTime + tolerance {
            best = index
            bestTime = min(bestTime, time)
        }
        if time > worstTime + tolerance {
            worst = index
            worstTime = time
        }
    }
}

enum SolveAverage: Int, CaseIterable, Sendable {
    case mo3 = 3, ao5 = 5, ao12 = 12, ao50 = 50, ao100 = 100, ao500 = 500, ao1000 = 1000, ao10000 = 10000

    var count: Int { rawValue }
    var title: String { self == .mo3 ? "mo3" : "ao\(count)" }
    static func trimPerSide(count: Int) -> Int {
        count < 5 ? 0 : (count + 19) / 20
    }

    private var trim: Int { Self.trimPerSide(count: count) }

    struct Summary: Sendable {
        let mean: Double?
        let standardDeviation: Double?
        let hasDNF: Bool
    }

    @concurrent func rollingExtremes(_ times: [Double?], includesDNF: Bool) async -> ResultExtremes {
        var extremes = ResultExtremes(includesDNF: includesDNF)
        forEachRollingMean(times) { start, mean in
            extremes.record(mean, at: start, tolerance: 1e-9)
        }
        return Task.isCancelled ? ResultExtremes(includesDNF: includesDNF) : extremes
    }

    // Input is newest first. Each mean belongs to the newest solve in its window.
    nonisolated func forEachRollingMean(_ times: [Double?], _ visit: (Int, Double?) -> Void) {
        guard times.count >= count else { return }

        // Rank the times once, then keep counts and sums in a Fenwick tree as the window moves.
        let ordered = times.indices.sorted { (times[$0] ?? .infinity) < (times[$1] ?? .infinity) }
        var ranks = Array(repeating: 0, count: times.count)
        for (rank, index) in ordered.enumerated() {
            ranks[index] = rank + 1
        }
        var counts = Array(repeating: 0, count: times.count + 1)
        var sums = Array(repeating: 0.0, count: times.count + 1)
        var dnfs = 0
        func update(_ index: Int, by delta: Int) {
            if times[index] == nil { dnfs += delta }
            let change = (times[index] ?? 0) * Double(delta)
            var node = ranks[index]
            while node < counts.count {
                counts[node] += delta
                sums[node] += change
                node += node & -node
            }
        }
        let highestBit = 1 << (Int.bitWidth - 1 - times.count.leadingZeroBitCount)
        func sumOfFastest(_ count: Int) -> Double {
            var rank = 0
            var remaining = count
            var sum = 0.0
            var bit = highestBit
            while bit > 0 {
                let next = rank + bit
                if next < counts.count, counts[next] <= remaining {
                    rank = next
                    remaining -= counts[next]
                    sum += sums[next]
                }
                bit >>= 1
            }
            return sum
        }

        for index in 0..<count { update(index, by: 1) }
        for start in 0...(times.count - count) {
            guard !Task.isCancelled else { return }
            if dnfs > trim {
                visit(start, nil)
            } else {
                let sum = sumOfFastest(count - trim) - sumOfFastest(trim)
                let mean = sum / Double(count - 2 * trim)
                visit(start, mean)
            }
            let next = start + count
            if next < times.count {
                update(start, by: -1)
                update(next, by: 1)
            }
        }
    }

    // The caller supplies a complete rolling window of this size.
    func summarize(_ solves: ArraySlice<Solve>) -> Summary {
        precondition(solves.count == count)
        let sorted = solves.map { $0.resultSeconds ?? .infinity }.sorted()
        let kept = sorted.dropFirst(trim).dropLast(trim)
        let hasDNF = sorted.last == .infinity
        guard kept.last != .infinity else {
            return Summary(mean: nil, standardDeviation: nil, hasDNF: hasDNF)
        }
        let mean = kept.reduce(0, +) / Double(kept.count)
        let variance = kept.reduce(0.0) { sum, time in
            let difference = time - mean
            return sum + difference * difference
        } / Double(kept.count)
        return Summary(mean: mean, standardDeviation: variance.squareRoot(), hasDNF: hasDNF)
    }
}
