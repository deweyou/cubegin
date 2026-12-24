import Foundation
import StoreKit

struct FeatureNotice {
    enum Sync { case local, iCloud }

    let id: String
    let introducedIn: String
    let destination: AppTabsView.Destination
    let sync: Sync
    var isAvailable: @MainActor (UserDefaults) -> Bool = { _ in true }

    static let solveConfirmation = FeatureNotice(
        id: "confirmation", introducedIn: "1.2.0", destination: .settings, sync: .iCloud,
        isAvailable: { $0.string(forKey: TimerModel.entryMethodKey) != SolveEntryMethod.manual.rawValue }
    )
    static let catalog: [FeatureNotice] = [.solveConfirmation]

    func introduced(after previous: String, through current: String) -> Bool {
        AppStoreUpdate.compareVersions(previous, introducedIn) == .orderedAscending && exists(in: current)
    }

    func exists(in version: String) -> Bool {
        switch AppStoreUpdate.compareVersions(introducedIn, version) {
        case .orderedAscending, .orderedSame: true
        default: false
        }
    }
}

protocol NoticeStorage: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: NoticeStorage {}
extension NSUbiquitousKeyValueStore: NoticeStorage {}

private struct NoticeState {
    var eligible: Bool
    var startedAt: Date?
    var opened: Bool

    init(_ feature: FeatureNotice, in store: NoticeStorage) {
        let prefix = "notice.\(feature.id)."
        eligible = store.object(forKey: prefix + "upgrade") as? Bool == true
        startedAt = store.object(forKey: prefix + "startedAt") as? Date
        opened = store.object(forKey: prefix + "opened") as? Bool == true
    }

    mutating func merge(_ other: Self) {
        eligible = eligible || other.eligible
        opened = opened || other.opened
        if let date = other.startedAt { startedAt = min(date, startedAt ?? date) }
    }

    func persist(_ feature: FeatureNotice, in store: NoticeStorage) {
        let existing = Self(feature, in: store)
        let prefix = "notice.\(feature.id)."
        if eligible && !existing.eligible { store.set(true, forKey: prefix + "upgrade") }
        if opened && !existing.opened { store.set(true, forKey: prefix + "opened") }
        if let startedAt, startedAt != existing.startedAt { store.set(startedAt, forKey: prefix + "startedAt") }
    }

    mutating func deadline(available: Bool, now: Date) -> Date? {
        guard available, !opened, eligible || startedAt != nil else { return nil }
        let start = startedAt ?? now
        startedAt = start
        let expiry = start.addingTimeInterval(72 * 3600)
        return now < expiry ? expiry : nil
    }
}

@MainActor @Observable final class FeatureNotices {
    static let shared: FeatureNotices = {
#if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let session = env["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil,
           let local = UserDefaults(suiteName: "notice.\(session)") {
            return FeatureNotices(defaults: local, version: env["CUBEGIN_UI_TEST_VERSION"] ?? AppStoreUpdate.installedVersion,
                                  legacyVersion: env["CUBEGIN_UI_TEST_PREVIOUS_VERSION"],
                                  preferences: .standard, cloud: { nil })
        }
#endif
        // Snapshot legacy installations before loading or syncing results creates a local database.
        let hasDatabase = FileManager.default.fileExists(atPath: URL.documentsDirectory.appending(path: "solves.sqlite").path)
        return FeatureNotices(defaults: .standard, version: AppStoreUpdate.installedVersion,
                              legacyVersion: hasDatabase ? legacyBaseline : nil,
                              cloud: { SettingsSync.isEnabled ? NSUbiquitousKeyValueStore.default : nil })
    }()

    // 1.1.0 (18) was the last release without a saved launch version.
    static let legacyBaseline = "1.1.0"
    private let versionKey = "app.lastRunVersion"
    private let defaults: UserDefaults
    private let preferences: UserDefaults
    private let version: String?
    private let legacyVersion: String?
    private let catalog: [FeatureNotice]
    private let cloud: () -> NoticeStorage?
    private let now: () -> Date
    private var active = false
    private var visibleIDs: Set<String> = []
    private var expiryTask: Task<Void, Never>?

    init(defaults: UserDefaults, version: String?, legacyVersion: String? = nil,
         catalog: [FeatureNotice] = FeatureNotice.catalog, preferences: UserDefaults? = nil,
         cloud: @escaping () -> NoticeStorage?,
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.preferences = preferences ?? defaults
        self.version = version
        self.legacyVersion = legacyVersion
        self.catalog = catalog
        self.cloud = cloud
        self.now = now
    }

    func shows(_ feature: FeatureNotice) -> Bool { visibleIDs.contains(feature.id) }

    func showsNotice(in destination: AppTabsView.Destination) -> Bool {
        catalog.contains { $0.destination == destination && shows($0) }
    }

    func prepare() {
        guard let version, AppStoreUpdate.compareVersions(version, "0") == .orderedDescending else { return }
        recordLaunch(in: defaults, current: version, fallback: legacyVersion)
    }

    private func register(from previous: String, through current: String, in store: NoticeStorage, syncedOnly: Bool) {
        for feature in catalog where feature.introduced(after: previous, through: current) {
            if syncedOnly && feature.sync == .local { continue }
            var state = NoticeState(feature, in: store)
            state.eligible = true
            state.persist(feature, in: store)
        }
    }

    private func recordLaunch(in store: NoticeStorage, current: String, fallback: String? = nil, syncedOnly: Bool = false) {
        let saved = store.object(forKey: versionKey) as? String
        if let saved, AppStoreUpdate.compareVersions(saved, current) != .orderedAscending { return }
        // Persist every crossed feature before advancing the version, including currently hidden entries.
        if let previous = saved ?? fallback {
            register(from: previous, through: current, in: store, syncedOnly: syncedOnly)
        }
        store.set(current, forKey: versionKey)
    }

    func setActive(_ active: Bool) async {
        self.active = active
        refresh()
#if !targetEnvironment(simulator)
        let checkedKey = "notice.checkedLegacyPurchase"
        guard active, let version, defaults === UserDefaults.standard, legacyVersion == nil,
              !defaults.bool(forKey: checkedKey),
              let result = try? await AppTransaction.shared,
              case .verified(let purchase) = result, purchase.environment == .production,
              let build = Int(purchase.originalAppVersion) else { return }
        if (1...18).contains(build) {
            register(from: Self.legacyBaseline, through: version, in: defaults, syncedOnly: false)
            refresh()
        }
        defaults.set(true, forKey: checkedKey)
#endif
    }

    func markOpened(_ feature: FeatureNotice) {
        var state = NoticeState(feature, in: defaults)
        state.opened = true
        state.persist(feature, in: defaults)
        refresh()
    }

    func refresh(accountChanged: Bool = false) {
        guard let version, AppStoreUpdate.compareVersions(version, "0") == .orderedDescending else { return }
        let remote = cloud()
        if let remote, active { recordLaunch(in: remote, current: version, syncedOnly: true) }
        let date = now()
        var next: Date?
        var visible: Set<String> = []
        for feature in catalog where feature.exists(in: version) {
            let store = feature.sync == .iCloud ? remote : nil
            if accountChanged && feature.sync == .iCloud {
                for field in ["upgrade", "startedAt", "opened"] {
                    defaults.removeObject(forKey: "notice.\(feature.id).\(field)")
                }
            }
            var state = NoticeState(feature, in: defaults)
            if let store { state.merge(NoticeState(feature, in: store)) }
            if let expiry = state.deadline(available: active && feature.isAvailable(preferences), now: date) {
                visible.insert(feature.id)
                next = min(next ?? expiry, expiry)
            }
            state.persist(feature, in: defaults)
            if let store { state.persist(feature, in: store) }
        }
        if visibleIDs != visible { visibleIDs = visible }
        expiryTask?.cancel()
        guard let next else { return }
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(next.timeIntervalSince(date))) } catch { return }
            self?.refresh()
        }
    }
}
