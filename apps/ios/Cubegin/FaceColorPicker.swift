import SwiftUI

extension Color {
    init(faceRGB rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

enum FaceColors {
    // Six standard cube colors, then the remaining Megaminx colors and black.
    private static let presets = [
        0xffffff, 0xffff00, 0xff8000, 0xff0000, 0x00ff00, 0x0000ff,
        0xffffb3, 0xffcc00, 0xff8433, 0xdd0000, 0x71e600, 0x006600,
        0xff99ff, 0x8a1aff, 0x88ddff, 0x0000b3, 0x999999, 0x000000
    ]

    static func presets(for family: PuzzleFamily) -> [Int] {
        guard family == .fto else { return presets }
        let colors = PuzzlePalette(family).colors
        return presets.map { value in
            switch value {
            case 0x8a1aff: colors["L"] ?? value
            case 0x999999: colors["BR"] ?? value
            default: value
            }
        }
    }

    static let grid: [Int] = (0..<120).map { index in
        let column = index % 12
        if index < 12 { return Int((Double(11 - column) * 255 / 11).rounded()) * 0x010101 }
        return spectrum(x: Double(column) / 12, y: Double(10 - index / 12) / 10)
    }

    // The middle row is fully saturated. Blend toward white above it and black below it.
    static func spectrum(x: Double, y: Double) -> Int {
        let hue = min(1, max(0, x)) * 6
        let lightness = min(1, max(0, 1 - y))
        let chroma = 1 - abs(2 * lightness - 1)
        func channel(_ offset: Double) -> Int {
            let phase = (hue + offset).truncatingRemainder(dividingBy: 6)
            let pure = min(1, max(0, abs(phase - 3) - 1))
            return Int(((lightness + (pure - 0.5) * chroma) * 255).rounded())
        }
        return channel(0) << 16 | channel(4) << 8 | channel(2)
    }

    static func foreground(for rgb: Int) -> Color {
        let brightness = 299 * (rgb >> 16) + 587 * ((rgb >> 8) & 255) + 114 * (rgb & 255)
        return brightness > 135000 ? .black : .white
    }

    static func components(_ rgb: Int) -> [String] {
        [String(rgb >> 16), String((rgb >> 8) & 255), String(rgb & 255)]
    }

    static func rgb(_ components: [String]) -> Int? {
        guard components.count == 3, let red = UInt8(components[0]),
              let green = UInt8(components[1]), let blue = UInt8(components[2]) else { return nil }
        return Int(red) << 16 | Int(green) << 8 | Int(blue)
    }
}

struct FaceColorPicker: View {
    private enum Mode { case presets, grid, custom }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var mode = Mode.presets
    @State private var rgb: Int
    @State private var components: [String]
    @State private var point: CGPoint?
    @FocusState private var focused: Int?
    @State private var selections = [TextSelection?](repeating: nil, count: 3)
    let face: String
    private let presets: [Int]
    private let occupied: [Int: String]
    let save: (Int) -> Void
    private var language: AppLanguage { locale.appLanguage }

    init(face: String, palette: PuzzlePalette, save: @escaping (Int) -> Void) {
        let initial = palette.colors[face] ?? 0
        presets = FaceColors.presets(for: palette.family)
        occupied = palette.occupiedColors(excluding: face)
        self.face = face
        self.save = save
        _rgb = State(initialValue: initial)
        _components = State(initialValue: FaceColors.components(initial))
    }

    private func usedBy(_ owner: String) -> String {
        language.text("%@ 面已使用", "Used by %@", owner)
    }

    var body: some View {
        let owner = FaceColors.rgb(components).flatMap { occupied[$0] }
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker(language.text("颜色", "Color"), selection: $mode) {
                        Text(language.text("预设", "Presets")).tag(Mode.presets)
                        Text(language.text("网格", "Grid")).tag(Mode.grid)
                        Text(language.text("自定义", "Custom")).tag(Mode.custom)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("faceColor.mode")
                    .onChange(of: mode) {
                        focused = nil
                        components = FaceColors.components(rgb)
                    }
                    switch mode {
                    case .presets:
                        swatches(presets, columns: 6, gap: 10)
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    case .grid:
                        swatches(FaceColors.grid, columns: 12, gap: 0)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .frame(maxWidth: 348)
                    case .custom:
                        spectrum
                        channels
                    }
                }
                .frame(maxWidth: 384)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background { AppBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("取消", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(faceRGB: rgb))
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                            .frame(width: 24, height: 24)
                        if let owner {
                            Text(usedBy(owner)).font(.subheadline).foregroundStyle(.red)
                                .accessibilityIdentifier("faceColor.occupied")
                        } else {
                            Text(face).font(.headline)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(String(format: "#%06X", rgb))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("完成", "Done")) {
                        save(rgb)
                        dismiss()
                    }
                    .disabled(FaceColors.rgb(components) == nil || owner != nil)
                    .accessibilityIdentifier("faceColor.done")
                }
            }
        }
    }

    private func swatches(_ colors: [Int], columns: Int, gap: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: gap)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
            ForEach(colors, id: \.self) { value in
                let owner = occupied[value]
                let selected = rgb == value && owner == nil
                let hex = String(format: "#%06X", value)
                Button {
                    rgb = value
                    components = FaceColors.components(value)
                    point = nil
                } label: {
                    shape.fill(Color(faceRGB: value))
                        .overlay {
                            if selected && mode == .presets {
                                Image(systemName: "checkmark")
                                    .font(.body.bold())
                                    .foregroundStyle(FaceColors.foreground(for: value))
                            } else if selected {
                                shape.strokeBorder(.black.opacity(0.65), lineWidth: 4)
                                shape.inset(by: 1).strokeBorder(.white, lineWidth: 2)
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(owner != nil)
                .overlay {
                    if let owner {
                        Text(owner)
                            .font(mode == .presets ? .body : .caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(owner.map { hex + ", " + usedBy($0) } ?? hex)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("faceColor." + hex)
            }
        }
    }

    private var spectrum: some View {
        GeometryReader { geo in
            let size = geo.size
            LinearGradient(colors: (0...6).map { Color(faceRGB: FaceColors.spectrum(x: Double($0) / 6, y: 0.5)) },
                           startPoint: .leading, endPoint: .trailing)
                .overlay {
                    LinearGradient(colors: [.white, .clear, .black],
                                   startPoint: .top, endPoint: .bottom)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    if let point {
                        Circle().fill(Color(faceRGB: rgb))
                            .overlay { Circle().stroke(.white, lineWidth: 3) }
                            .shadow(radius: 2)
                            .frame(width: 22, height: 22)
                            .position(x: point.x * size.width, y: point.y * size.height)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    guard size.width > 0, size.height > 0 else { return }
                    focused = nil
                    let x = min(1, max(0, value.location.x / size.width))
                    let y = min(1, max(0, value.location.y / size.height))
                    point = CGPoint(x: x, y: y)
                    rgb = FaceColors.spectrum(x: x, y: y)
                    components = FaceColors.components(rgb)
                })
                .accessibilityElement()
                .accessibilityLabel(language.text("光谱", "Spectrum"))
                .accessibilityIdentifier("faceColor.spectrum")
        }
        .frame(height: 190)
    }

    private var channels: some View {
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { index in
                let name = ["R", "G", "B"][index]
                HStack(spacing: 4) {
                    Text(name).fontWeight(.medium).foregroundStyle(.appSecondary)
                    TextField("0–255", text: Binding(get: { components[index] }, set: { input in
                        let digits = String(input.filter { $0.isASCII && $0.isNumber }.prefix(3))
                        components[index] = Int(digits).map { String(min(255, $0)) } ?? ""
                        if let value = FaceColors.rgb(components) {
                            point = nil
                            rgb = value
                        }
                    }), selection: $selections[index])
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($focused, equals: index)
                    .accessibilityLabel(name)
                    .accessibilityIdentifier("faceColor." + name)
                }
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .onChange(of: focused) { _, channel in
            guard let channel else { return }
            let value = components[channel]
            selections[channel] = TextSelection(range: value.startIndex..<value.endIndex)
        }
    }
}
