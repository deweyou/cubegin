import SwiftUI
import UIKit
import CloudKit

@main
struct CubeginApp: App {
    @UIApplicationDelegateAdaptor(CubeginAppDelegate.self) private var delegate
    @AppStorage(AppLanguage.preferenceKey) private var languageOverride = AppLanguage.systemPreference
    @State private var hasFinishedLaunch = false
#if DEBUG && targetEnvironment(simulator)
    @State private var previewsScoreShare = ProcessInfo.processInfo.arguments.contains("-cubegin-preview-score-share")
        || ProcessInfo.processInfo.arguments.contains("-cubegin-preview-score-share-longest")
        || ProcessInfo.processInfo.arguments.contains("-cubegin-preview-score-share-megaminx")
#endif

    var body: some Scene {
        WindowGroup {
            rootView
                .modifier(PuzzleColorPreferences())
                .modifier(AppColorPreferences())
                .environment(\.locale, AppLanguage.resolve(languageOverride).locale)
                .dynamicTypeSize(.large)
                .scrollIndicators(.hidden)
                .task { SettingsSync.refresh() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    SettingsSync.refresh()
                    AppTelemetry.refreshCloudIdentity()
                }
                .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in
                    AppTelemetry.cloudIdentityDidChange()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) {
                    SettingsSync.receive($0)
                }
                .background {
                    AppWindowReader()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
    }

    private var rootView: some View {
        LaunchRootView(hasFinishedLaunch: $hasFinishedLaunch)
#if DEBUG && targetEnvironment(simulator)
            .sheet(isPresented: $previewsScoreShare) {
                let solve = sharePreviewSolve
                SolveShareView(solve: solve, isPersonalBest: true, showsScramble: !solve.scramble.isEmpty)
            }
#endif
    }

#if DEBUG && targetEnvironment(simulator)
    private var sharePreviewSolve: Solve {
        if ProcessInfo.processInfo.arguments.contains("-cubegin-preview-score-share-megaminx") {
            return Solve(seconds: 78.764, event: "minx", scramble: """
                R++ D++ R-- D-- R-- D++ R++ D-- R-- D-- U'
                R-- D-- R++ D++ R-- D++ R-- D-- R-- D++ U
                R-- D-- R-- D++ R++ D++ R-- D++ R++ D++ U
                R++ D++ R-- D++ R++ D++ R-- D++ R++ D++ U
                R++ D-- R-- D++ R++ D++ R++ D-- R-- D-- U'
                R++ D++ R++ D-- R-- D-- R++ D-- R-- D-- U'
                R++ D++ R-- D++ R++ D++ R++ D-- R++ D-- U'
                """)
        }
        if ProcessInfo.processInfo.arguments.contains("-cubegin-preview-score-share-longest") {
            let language = AppLanguage.resolve(languageOverride)
            let font = AppTypography.preferredFont(for: .subheadline)
            let longest = (ScrambleCatalog.standard + ScrambleCatalog.training).max { lhs, rhs in
                let lhsTitle = ScrambleCatalog.title(lhs.id, in: language)
                let rhsTitle = ScrambleCatalog.title(rhs.id, in: language)
                return lhsTitle.size(withAttributes: [.font: font]).width < rhsTitle.size(withAttributes: [.font: font]).width
            }
            return Solve(seconds: 8.764, event: longest?.id ?? "333", scramble: "")
        }
        return Solve(seconds: 8.764, event: "333",
                     scramble: "D2 L2 R2 F D2 U2 F2 R2 B' L2 U B' D' R' U2 L U2 B F2 D2 R2")
    }
#endif
}

enum AppTypography {
    static func preferredFont(for style: UIFont.TextStyle) -> UIFont {
        UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
    }

    static func scrambleFontSize(for algorithm: String, preferredSize: CGFloat, width: CGFloat) -> CGFloat {
        let font = UIFont.monospacedSystemFont(ofSize: preferredSize, weight: .regular)
        let widestLine = algorithm.components(separatedBy: .newlines).map { line in
            (line as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 0
        return widestLine > width - 2 ? preferredSize * max(1, width - 2) / widestLine : preferredSize
    }
}

final class CubeginAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if let window, let match = MatchOrientation.active, match.viewIfLoaded?.window === window {
            return .portrait
        }
        return window?.traitCollection.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FeatureNotices.shared.prepare()
        AppTelemetry.startFromPreferences()
        return true
    }
}

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private var language: AppLanguage { locale.appLanguage }

    private var paragraphs: [String] {
        guard let url = Bundle.main.url(forResource: "privacy-policy", withExtension: "md"),
              let markdown = try? String(contentsOf: url, encoding: .utf8) else {
            return [language.text("暂时无法读取隐私政策。", "The privacy policy couldn’t be loaded.")]
        }
        let sections = markdown.components(separatedBy: "\n<!-- English -->\n")
        let section = language.usesChineseResources ? sections.first : sections.last
        return (section ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n\n")
            .filter { !$0.hasPrefix("# ") }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        if paragraph.hasPrefix("## ") {
                            Text(paragraph.dropFirst(3))
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                        } else {
                            Text((try? AttributedString(markdown: paragraph)) ?? AttributedString(paragraph))
                        }
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding()
            }
            .navigationTitle(language.text("隐私政策", "Privacy Policy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("完成", "Done")) { dismiss() }
                }
            }
        }
    }
}

private struct AppWindowReader: UIViewRepresentable {
    func makeUIView(context: Context) -> WindowObserver {
        WindowObserver(frame: .zero)
    }

    func updateUIView(_ uiView: WindowObserver, context: Context) {}

    final class WindowObserver: UIView {
        private var fold: UILayout.Fold = .unknown

        override init(frame: CGRect) {
            super.init(frame: frame)
#if compiler(>=6.4)
            if #available(iOS 27.1, *), UIDevice.current.userInterfaceIdiom == .phone {
                addInteraction(UIHingeInteraction { [weak self] _, update in
                    switch update.hinge?.status {
                    case .closed: self?.fold = .closed
                    case .partiallyOpen: self?.fold = .partiallyOpen
                    case .fullyOpen: self?.fold = .fullyOpen
                    default: self?.fold = .unknown
                    }
                })
            }
#endif
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                AppTelemetry.windowLayout = { [weak self] in self?.currentLayout }
            }
            guard UIDevice.current.userInterfaceIdiom == .pad,
                  let restrictions = window?.windowScene?.sizeRestrictions else { return }

            // At 375 pt wide, allow roughly one extra 14 pt scramble line
            // beyond the measured seven-layer scramble within the 40% height cap.
            var minimumSize = restrictions.minimumSize
            minimumSize.height = max(minimumSize.height, 700)
            if minimumSize != restrictions.minimumSize {
                restrictions.minimumSize = minimumSize
            }
        }

        private var currentLayout: String? {
            guard let window, !window.isHidden, let scene = window.windowScene,
                  scene.activationState == .foregroundActive else { return nil }
            let screen = scene.screen
            let surface: UILayout.Surface
            switch UIDevice.current.userInterfaceIdiom {
            case .pad:
                surface = .iPad
            case .phone:
                let display = DuoDisplay(window: window, screen: screen)
                surface = display != .other || DuoDisplay.matchesDeviceModel || fold != .unknown
                    ? .duo(display, fold) : .iPhone
            default:
                return nil
            }
            let screenSpace = screen.coordinateSpace
            let windowFrame = window.convert(window.bounds, to: screenSpace)
            return UILayout.value(surface: surface, viewport: window.bounds.size,
                                  windowFrame: windowFrame, screenBounds: screenSpace.bounds)
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case chinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case english = "en"
    case japanese = "ja"
    case korean = "ko"

    static let preferenceKey = "app.language"
    static let systemPreference = ""
    static var saved: Self {
        resolve(UserDefaults.standard.string(forKey: preferenceKey))
    }
    static func resolve(_ override: String?, preferredLanguages: [String] = Locale.preferredLanguages) -> Self {
        if let override, let selected = Self(rawValue: override) { return selected }
        for identifier in preferredLanguages {
            let language = Locale(identifier: identifier).language
            switch language.languageCode?.identifier {
            case "zh": return language.script?.identifier == "Hant" ? .traditionalChinese : .chinese
            case "ja": return .japanese
            case "ko": return .korean
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    var id: Self { self }
    var locale: Locale { Locale(identifier: rawValue) }
    var name: String {
        switch self {
        case .chinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .english: "English"
        case .japanese: "日本語"
        case .korean: "한국어"
        }
    }

    var usesChineseResources: Bool { self == .chinese || self == .traditionalChinese }
    var audioPrefix: String { usesChineseResources ? "zh" : "en" }

    // 简体模板也是资源键。按 App 内选择查找译文，缺失时沿用英文。
    func text(_ chinese: String, _ english: String, _ arguments: String...) -> String {
        let template: String
        switch self {
        case .english: template = english
        case .chinese: template = chinese
        case .traditionalChinese, .japanese, .korean:
            template = Bundle.main.localizedString(forKey: chinese, value: english, table: nil, localizations: [locale.language])
        }
        return arguments.isEmpty ? template : String(format: template, arguments: arguments)
    }
}

extension Locale {
    var appLanguage: AppLanguage {
        AppLanguage(rawValue: identifier) ?? .resolve(nil, preferredLanguages: [identifier])
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    static let preferenceKey = "app.theme"
    var id: Self { self }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    func title(in language: AppLanguage) -> String {
        switch self {
        case .system: language.text("跟随系统", "System")
        case .light: language.text("浅色", "Light")
        case .dark: language.text("深色", "Dark")
        }
    }
}

enum ICloudSyncPreference {
    static let key = "app.icloudSync"
    private static let legacyResultsKey = "results.icloudSync"

    static func isEnabled(in defaults: UserDefaults) -> Bool {
        if defaults.object(forKey: key) != nil { return defaults.bool(forKey: key) }
        if defaults.object(forKey: legacyResultsKey) != nil { return defaults.bool(forKey: legacyResultsKey) }
        return true
    }
}

protocol SettingsStorage: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: SettingsStorage {}
extension NSUbiquitousKeyValueStore: SettingsStorage {}

@MainActor
enum SettingsSync {
    private static let keys = [
        AppLanguage.preferenceKey, AppTheme.preferenceKey, AppPalette.key,
        TimerModel.startDelayKey,
        TimerModel.keepTimerScreenOnKey, TimerModel.inspectionKey, TimerModel.trainingInspectionKey,
        TimerModel.inspectionVoiceKey, MultiBlind.voiceKey,
        InspectionVoice.voiceKey, InspectionVoice.inspectionEnabledKey, InspectionVoice.multiBlindEnabledKey,
        TimerModel.confirmationKey, TimerModel.hapticsKey, TimerModel.displayKey, TimerModel.entryMethodKey,
        ResultExtremes.includeDNFPreferenceKey
    ] + TimerSwipeDirection.allCases.map(\.preferenceKey) + PuzzleFamily.allCases.map(\.key)

    static var isAvailable: Bool {
#if targetEnvironment(simulator)
        false
#else
        Bundle.main.bundleIdentifier == "io.github.deweyou.cubegin" || CloudKitResultsTransport.isAvailable
#endif
    }

    static var isEnabled: Bool {
        isAvailable && ICloudSyncPreference.isEnabled(in: .standard)
    }

    static func binding<Value: Equatable>(_ local: Binding<Value>, key: String, encode: @escaping (Value) -> Any) -> Binding<Value> {
        Binding {
            local.wrappedValue
        } set: { value in
            guard local.wrappedValue != value else { return }
            local.wrappedValue = value
            guard isEnabled else { return }
            NSUbiquitousKeyValueStore.default.set(encode(value), forKey: key)
        }
    }

    static func refresh() {
        guard isEnabled, NSUbiquitousKeyValueStore.default.synchronize() else { return }
        apply(keys)
        FeatureNotices.shared.refresh()
    }

    static func receive(_ notification: Notification) {
        guard isEnabled,
              let reason = notification.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int else { return }
        switch reason {
        case NSUbiquitousKeyValueStoreInitialSyncChange, NSUbiquitousKeyValueStoreAccountChange:
            apply(keys)
        case NSUbiquitousKeyValueStoreServerChange:
            let changed = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? keys
            apply(keys.filter { changed.contains($0) })
        default:
            return
        }
        FeatureNotices.shared.refresh(accountChanged: reason == NSUbiquitousKeyValueStoreAccountChange)
    }

    static func savePalette(_ palette: PuzzlePalette, replacing original: PuzzlePalette) {
        guard palette != original, palette.conflict?.blocksSave != true else { return }
        savePalette(palette, defaults: .standard, cloud: isEnabled ? NSUbiquitousKeyValueStore.default : nil)
        AppTelemetry.record(.featureUsed(.puzzlePaletteSaved(palette.family, isDefault: palette == PuzzlePalette(palette.family))))
    }

    static func savePalette(_ palette: PuzzlePalette, defaults: UserDefaults, cloud: SettingsStorage?) {
        guard palette.conflict?.blocksSave != true else { return }
        let key = palette.family.key
        let saved = palette.encoded
        defaults.set(saved, forKey: key)
        cloud?.set(saved, forKey: key)
    }

    static func syncPalette(_ family: PuzzleFamily, defaults: UserDefaults, cloud: SettingsStorage) {
        let key = family.key
        if let remote = cloud.object(forKey: key) {
            guard let saved = remote as? String, PuzzlePalette(family, saved: saved) != nil else { return }
            if saved != defaults.string(forKey: key) { defaults.set(saved, forKey: key) }
        } else if let local = defaults.string(forKey: key), PuzzlePalette(family, saved: local) != nil {
            // Seed an empty cloud store when sync is first enabled after local edits.
            cloud.set(local, forKey: key)
        }
    }

    private static func apply(_ keys: [String]) {
        let cloud = NSUbiquitousKeyValueStore.default
        let defaults = UserDefaults.standard
        for key in keys {
            if let family = PuzzleFamily.allCases.first(where: { $0.key == key }) {
                syncPalette(family, defaults: defaults, cloud: cloud)
            } else if let value = cloud.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
        InspectionVoice.migrate(in: defaults)
    }
}
