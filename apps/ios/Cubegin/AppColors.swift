import SwiftUI

enum AppPalette: String, CaseIterable {
    case blue, mint, orange, lavender, pink, mono

    static let key = preferenceKey("app.palette")

    private static func preferenceKey(_ name: String) -> String {
#if DEBUG
        if let session = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil {
            return name + "." + session
        }
#endif
        return name
    }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .blue: language.text("经典蓝", "Classic blue")
        case .mint: language.text("薄荷绿", "Mint")
        case .orange: language.text("暖橙", "Orange")
        case .lavender: language.text("薰衣草紫", "Lavender")
        case .pink: language.text("樱花粉", "Pink")
        case .mono: language.text("黑白", "Mono")
        }
    }

    func rgb(_ scheme: ColorScheme) -> Int {
        let dark = scheme == .dark
        switch self {
        case .blue: return dark ? 0x409cff : 0x007aff
        case .mint: return dark ? 0x53dfbd : 0x006c59
        case .orange: return dark ? 0xffa35e : 0xa44400
        case .lavender: return dark ? 0xc3a4ff : 0x703abb
        case .pink: return dark ? 0xff94bc : 0xb02362
        case .mono: return dark ? 0xffffff : 0x000000
        }
    }

    // Preserve the original system labels for Classic and Mono.
    func text(_ scheme: ColorScheme, secondary: Bool = false) -> Color {
        let colors: (primary: Int, secondary: Int)
        switch (self, scheme) {
        case (.mint, .light): colors = (0x103f36, 0x35574f)
        case (.mint, .dark): colors = (0xd0f7eb, 0x98bbb1)
        case (.orange, .light): colors = (0x562b16, 0x674435)
        case (.orange, .dark): colors = (0xffe4cd, 0xc9ac96)
        case (.lavender, .light): colors = (0x39255e, 0x54456c)
        case (.lavender, .dark): colors = (0xeee3ff, 0xb9a9d2)
        case (.pink, .light): colors = (0x57223b, 0x693e54)
        case (.pink, .dark): colors = (0xffdeec, 0xd0a6b9)
        default:
            guard secondary else { return .primary }
            return Color(faceRGB: scheme == .dark ? 0xb6b6bc : 0x515158)
        }
        return Color(faceRGB: secondary ? colors.secondary : colors.primary)
    }

    // Native picker labels can retain their tint across an appearance change.
    var tint: Color? {
        guard self != .blue else { return nil }
        return Color(uiColor: UIColor { traits in
            let rgb = self.rgb(traits.userInterfaceStyle == .dark ? .dark : .light)
            return UIColor(Color(faceRGB: rgb))
        })
    }

    var background: [Color] {
        let base = Color(uiColor: .systemBackground)
        switch self {
        case .blue: return [.cyan.opacity(0.14), base, .indigo.opacity(0.12)]
        case .mono: return [base, base]
        default: return [Color.accentColor.opacity(0.12), base, Color.accentColor.opacity(0.06)]
        }
    }

    func digits(_ scheme: ColorScheme) -> Color {
        self == .blue || self == .mono ? .primary : Color(faceRGB: rgb(scheme))
    }
}

// Work in linear sRGB for contrast and in OKLab (Cartesian OKLCH) for perceptual distance.
func okLab(linearRed red: Double, green: Double, blue: Double) -> SIMD3<Double> {
    let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
    let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
    let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
    return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
}

struct DisplayColor {
    let luminance: Double
    private let lab: SIMD3<Double>

    init(_ color: Color, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let resolved = color.resolve(in: environment)
        let r = Double(resolved.linearRed)
        let g = Double(resolved.linearGreen)
        let b = Double(resolved.linearBlue)
        luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        lab = okLab(linearRed: r, green: g, blue: b)
    }

    func distance(to other: Self) -> Double {
        let delta = lab - other.lab
        return (delta * delta).sum().squareRoot()
    }

    func contrast(against background: Double) -> Double {
        (max(background, luminance) + 0.05) / (min(background, luminance) + 0.05)
    }

    var label: Color { contrast(against: 0) > contrast(against: 1) ? .black : .white }
}

struct TimerPressColors {
    let holding: Color
    let ready: Color

    init(digits: Color, scheme: ColorScheme) {
        let idle = DisplayColor(digits, scheme: scheme)
        // Allow for the tinted ends of the gradient, including off-centre multiplayer seats.
        let background = scheme == .dark ? 0.025 : 0.80
        func choose(_ candidates: [Color]) -> Color {
            var best = candidates[0]
            var largestDistance = -1.0
            for candidate in candidates {
                let sample = DisplayColor(candidate, scheme: scheme)
                guard sample.contrast(against: background) >= 3 else { continue }
                let distance = sample.distance(to: idle)
                if distance >= 0.18 { return candidate }
                if distance > largestDistance {
                    largestDistance = distance
                    best = candidate
                }
            }
            return best
        }
        holding = choose([.red, Color(faceRGB: 0xff1c00), Color(faceRGB: 0x740016), Color(faceRGB: 0xffa29b)])
        ready = choose([.green, Color(faceRGB: 0x009900), Color(faceRGB: 0x003f19), Color(faceRGB: 0x91ff96)])
    }
}

struct AppButtonColors {
    let fill: Color
    let label: Color

    init(palette: AppPalette, scheme: ColorScheme) {
        fill = Color(faceRGB: palette.rgb(scheme))
        label = DisplayColor(fill, scheme: scheme).label
    }
}

// Native form pickers keep the tint they had when their menu label was created.
struct PalettePickerStyle: ViewModifier {
    @Environment(\.appSecondary) private var secondary

    func body(content: Content) -> some View {
        content.tint(secondary).id(secondary)
    }
}

private struct PrimaryButton: ViewModifier {
    @Environment(\.buttonColors) private var colors
    func body(content: Content) -> some View {
        content.buttonStyle(.borderedProminent).tint(colors.fill).foregroundStyle(colors.label)
    }
}

extension View {
    func primaryButton() -> some View { modifier(PrimaryButton()) }
}

extension EnvironmentValues {
    @Entry var buttonColors = AppButtonColors(palette: .blue, scheme: .light)
    @Entry var timerPressColors = TimerPressColors(digits: .primary, scheme: .light)
    @Entry var appPalette = AppPalette.blue
    @Entry var appText = Color.primary
    @Entry var appSecondary = Color.secondary
    @Entry var timerDigits = Color.primary
}

enum AppLabelStyle: ShapeStyle {
    case main, muted

    func resolve(in environment: EnvironmentValues) -> Color {
        self == .main ? environment.appText : environment.appSecondary
    }
}

extension ShapeStyle where Self == AppLabelStyle {
    static var appPrimary: Self { AppLabelStyle.main }
    static var appSecondary: Self { AppLabelStyle.muted }
}

struct TimerVisiblePreference: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct AppAppearance: Equatable {
    let theme: AppTheme
    let palette: AppPalette
}

struct AppColorPreferences: ViewModifier {
    @AppStorage(AppTheme.preferenceKey) private var theme = AppTheme.system
    @State private var timerAppearance: AppAppearance?
    @AppStorage(AppPalette.key) private var palette = AppPalette.blue
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let current = AppAppearance(theme: theme, palette: self.palette)
        let appearance = timerAppearance ?? current
        let palette = appearance.palette
        let digits = palette.digits(scheme)
        let primary = palette.text(scheme)
        let secondary = palette.text(scheme, secondary: true)
        content
            .foregroundColor(palette == .blue || palette == .mono ? nil : primary)
            .environment(\.appText, primary)
            .environment(\.appSecondary, secondary)
            .environment(\.appPalette, palette)
            .environment(\.timerDigits, digits)
            .environment(\.timerPressColors, TimerPressColors(digits: digits, scheme: scheme))
            .environment(\.buttonColors, AppButtonColors(palette: palette, scheme: scheme))
            .tint(palette.tint)
            .preferredColorScheme(appearance.theme.colorScheme)
            // Keep syncing storage. Only pin the appearance displayed during this timer visit.
            .onPreferenceChange(TimerVisiblePreference.self) { visible in
                timerAppearance = visible ? current : nil
            }
    }
}

struct PaletteSwatch: View {
    @Environment(\.colorScheme) private var scheme
    let palette: AppPalette
    let diameter: CGFloat
    var selected = false

    var body: some View {
        let rgb = palette.rgb(scheme)
        Circle()
            .fill(Color(faceRGB: rgb))
            .frame(width: diameter, height: diameter)
            .overlay {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.headline.bold())
                        .foregroundStyle(FaceColors.foreground(for: rgb))
                }
            }
            .accessibilityHidden(true)
    }
}

struct AppColorSettings: View {
    @Environment(\.locale) private var locale
    @Environment(\.timerDigits) private var digits
    @AppStorage(AppPalette.key) private var palette = AppPalette.blue

    private var language: AppLanguage { locale.appLanguage }
    private var colors: Binding<AppPalette> {
        trackedSetting(SettingsSync.binding($palette, key: AppPalette.key) { $0.rawValue }, as: FeatureSettingValue.palette)
    }

    let contentInsets: LandscapeContentInsets?

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 460 && proxy.size.width > 600
            let layout = compact ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 24))
            ScrollView {
                layout {
                    preview(compact: compact)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    options
                        .frame(maxWidth: compact ? 320 : 420)
                }
                .padding(.leading, contentInsets?.leading ?? 20)
                .padding(.trailing, contentInsets?.trailing ?? 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .appBackground()
        .navigationTitle(language.text("界面配色", "App colors"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func preview(compact: Bool) -> some View {
        VStack(spacing: compact ? 14 : 28) {
            VStack(spacing: 16) {
                HStack(spacing: 8) {
                    Image("Event-333")
                        .resizable()
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    Text(ScrambleCatalog.title("333", in: language))
                        .font(.headline)
                }
                Text(verbatim: "R2 U' F2 L D2 B2 R' U2\nF' L2 U B R2 D' F2 U")
                    .font(.system(size: compact ? 16 : 19, design: .monospaced))
                    .lineSpacing(6)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Text(TimerModel.timerReadout(12.345, fontSize: compact ? 58 : 76, showsPlus: false))
                .foregroundStyle(digits)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            HStack(spacing: compact ? 16 : 28) {
                average("mo3", "12.681")
                average("ao5", "12.953")
                average("ao12", "13.204")
            }
        }
        .foregroundStyle(.appPrimary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("appearance.preview")
    }

    private func average(_ title: String, _ time: String) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: title).font(.subheadline).foregroundStyle(.appSecondary)
            Text(verbatim: time).font(.body.monospacedDigit().weight(.medium))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private var options: some View {
        HStack(spacing: 0) {
            ForEach(AppPalette.allCases, id: \.self) { option in
                let selected = option == palette
                Button { colors.wrappedValue = option } label: {
                    PaletteSwatch(palette: option, diameter: 36, selected: selected)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title(language))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("appearance." + option.rawValue)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background { cardSurface(RoundedRectangle(cornerRadius: 24)) }
    }
}
