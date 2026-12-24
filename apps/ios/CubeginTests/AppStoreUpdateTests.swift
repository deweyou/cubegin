import Foundation
import Testing
@testable import CubeginApp

struct AppStoreUpdateTests {
    @Test
    func displaysTheInstalledVersionAndBuildTogether() throws {
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let build = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #expect(AppStoreUpdate.installedVersionDisplay == "\(version)(\(build))")
    }

    @Test
    func comparesNumericVersionAndPreservesOptionalNotes() throws {
        let update = try AppStoreUpdate.evaluate(lookup(), installedVersion: "0.9.0", osVersion: "26.0.0")
        guard case .available(let release) = update else {
            Issue.record("Expected an available update")
            return
        }
        #expect(release.version == "0.10.0")
        #expect(release.releaseNotes == nil)
        #expect(release.trackViewUrl.host == "apps.apple.com")
    }

    @Test
    func distinguishesCurrentVersionAndOSRequirement() throws {
        let current = try AppStoreUpdate.evaluate(lookup(), installedVersion: "0.10", osVersion: "26.0")
        #expect(current == .upToDate)
        let ahead = try AppStoreUpdate.evaluate(lookup(), installedVersion: "1.0", osVersion: "26.0")
        #expect(ahead == .upToDate)
        let update = try AppStoreUpdate.evaluate(lookup(minimumOS: "26.2"), installedVersion: "0.9", osVersion: "26.1")
        guard case .requiresNewerOS(let release) = update else {
            Issue.record("Expected an OS requirement")
            return
        }
        #expect(release.minimumOsVersion == "26.2")
    }

    @Test
    func rejectsUnrelatedListingsAndInvalidVersions() throws {
        let unrelated = try AppStoreUpdate.evaluate(
            lookup(bundleID: "other.app"), installedVersion: "0.9", osVersion: "26"
        )
        #expect(unrelated == .unavailable)
        let invalid = try AppStoreUpdate.evaluate(lookup(version: "invalid"), installedVersion: "0.9", osVersion: "26")
        #expect(invalid == .failed)
    }

    @Test(arguments: [("CHN", "CN"), ("USA", "US"), ("GBR", "GB"), ("HKG", "HK")])
    func mapsStorefrontCountry(storefront: String, lookup: String) {
        #expect(AppStoreUpdate.lookupCountry(storefront) == lookup)
    }

    private func lookup(
        bundleID: String = "io.github.deweyou.cubegin",
        version: String = "0.10.0",
        minimumOS: String = "26.0"
    ) -> Data {
        Data("""
        {"results": [{
            "bundleId": "\(bundleID)",
            "version": "\(version)",
            "minimumOsVersion": "\(minimumOS)",
            "trackViewUrl": "https://apps.apple.com/us/app/cubegin/id123"
        }]}
        """.utf8)
    }
}

@MainActor
struct FeatureNoticeTests {
    private let first = FeatureNotice(id: "first", introducedIn: "1.1.0", destination: .settings, sync: .iCloud)
    private let second = FeatureNotice(id: "second", introducedIn: "1.2.0", destination: .settings, sync: .local)
    private let future = FeatureNotice(id: "future", introducedIn: "1.10.0", destination: .tools, sync: .local)

    private func storage() -> UserDefaults {
        UserDefaults(suiteName: "FeatureNoticeTests.\(UUID().uuidString)")!
    }

    @Test func versionRangeIsOpenAtPreviousAndClosedAtCurrent() {
        #expect(first.introduced(after: "1.0.0", through: "1.1"))
        #expect(first.introduced(after: "1.0.0", through: "1.2.0"))
        #expect(!first.introduced(after: "1.1", through: "1.2.0"))
        #expect(!future.introduced(after: "1.0", through: "1.9.9"))
        #expect(future.introduced(after: "1.9", through: "1.10.0"))
        #expect(!first.introduced(after: "invalid", through: "1.2"))
        #expect(Set(FeatureNotice.catalog.map(\.id)).count == FeatureNotice.catalog.count)
    }

    @Test func freshInstallAndUpgradeAcrossSeveralReleases() async {
        let local = storage()
        let features = [first, second, future]
        func launch(_ version: String) async -> FeatureNotices {
            let notices = FeatureNotices(defaults: local, version: version, catalog: features, cloud: { nil })
            notices.prepare()
            await notices.setActive(true)
            return notices
        }
        let fresh = await launch("1.0.0")
        #expect(!fresh.showsNotice(in: .settings))
        let upgraded = await launch("1.2.0")
        #expect(upgraded.shows(first))
        #expect(upgraded.shows(second))
        #expect(!upgraded.showsNotice(in: .tools))
        upgraded.markOpened(first)
        #expect(upgraded.showsNotice(in: .settings))
        let relaunched = await launch("1.2.1")
        #expect(!relaunched.shows(first))
        #expect(relaunched.shows(second))
        relaunched.markOpened(second)
        #expect(!relaunched.showsNotice(in: .settings))
        let later = await launch("1.10")
        #expect(!later.showsNotice(in: .settings))
        #expect(later.showsNotice(in: .tools))
    }

    @Test func freshInstallDoesNotReclassifyAfterSavingResults() async {
        let local = storage()
        for legacy in [nil, "1.0"] {
            let notices = FeatureNotices(defaults: local, version: "1.2", legacyVersion: legacy,
                                         catalog: [first, second], cloud: { nil })
            notices.prepare()
            await notices.setActive(true)
            #expect(!notices.showsNotice(in: .settings))
        }
    }

    @Test func hiddenUntilAvailableThenExpiresAcrossLaunches() async {
        let local = storage()
        var date = Date()
        local.set(SolveEntryMethod.manual.rawValue, forKey: TimerModel.entryMethodKey)
        let hidden = FeatureNotice.solveConfirmation
        func launch(_ version: String) async -> FeatureNotices {
            let notices = FeatureNotices(defaults: local, version: version, legacyVersion: "1.0",
                                         catalog: [hidden], cloud: { nil }, now: { date })
            notices.prepare()
            await notices.setActive(true)
            return notices
        }
        let initial = await launch("1.2")
        #expect(!initial.shows(hidden))
        date.addTimeInterval(4 * 86_400)
        local.set(SolveEntryMethod.timer.rawValue, forKey: TimerModel.entryMethodKey)
        let updated = await launch("1.2.1")
        #expect(updated.shows(hidden))
        local.set(SolveEntryMethod.manual.rawValue, forKey: TimerModel.entryMethodKey)
        updated.refresh()
        #expect(!updated.shows(hidden))
        date.addTimeInterval(72 * 3600 - 1)
        local.set(SolveEntryMethod.timer.rawValue, forKey: TimerModel.entryMethodKey)
        updated.refresh()
        #expect(updated.shows(hidden))
        date.addTimeInterval(1)
        let expired = await launch("1.3")
        #expect(!expired.shows(hidden))
    }

    @Test func newDeviceUsesCloudVersionOnlyForSyncedFeatures() async {
        let remote = storage()
        let original = FeatureNotices(defaults: storage(), version: "1.0", catalog: [first, second], cloud: { remote })
        original.prepare()
        await original.setActive(true)
        let pad = FeatureNotices(defaults: storage(), version: "1.2", catalog: [first, second], cloud: { remote })
        pad.prepare()
        await pad.setActive(true)
        #expect(pad.shows(first))
        #expect(!pad.shows(second))
        pad.markOpened(first)
        let phone = FeatureNotices(defaults: storage(), version: "1.2", legacyVersion: "1.0",
                                   catalog: [first, second], cloud: { remote })
        phone.prepare()
        await phone.setActive(true)
        #expect(!phone.shows(first))
        #expect(phone.shows(second))
    }

    @Test func cloudMergesEarliestStartAndReadWithoutSharingLocalFeatures() async {
        let remote = storage()
        var sync = false
        var date = Date()
        let phone = FeatureNotices(defaults: storage(), version: "1.2", legacyVersion: "1.0",
                                   catalog: [first, second], cloud: { sync ? remote : nil }, now: { date })
        phone.prepare()
        await phone.setActive(true)
        #expect(phone.shows(first) && phone.shows(second))
        #expect(remote.object(forKey: "app.lastRunVersion") == nil)
        date.addTimeInterval(3600)
        let pad = FeatureNotices(defaults: storage(), version: "1.2", legacyVersion: "1.0",
                                 catalog: [first, second], cloud: { remote }, now: { date })
        pad.prepare()
        await pad.setActive(true)
        sync = true
        phone.refresh()
        date.addTimeInterval(71 * 3600)
        pad.refresh()
        #expect(!pad.shows(first))
        #expect(pad.shows(second))
        phone.markOpened(first)
        let reinstall = FeatureNotices(defaults: storage(), version: "1.2", catalog: [first, second], cloud: { remote })
        reinstall.prepare()
        await reinstall.setActive(true)
        #expect(!reinstall.shows(first))
        #expect(!reinstall.shows(second))
    }
}
