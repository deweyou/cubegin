import SwiftUI

enum PuzzleFamily: String, CaseIterable, Identifiable {
    case cube, pyram, skewb, sq1, minx, fto

    var id: String { rawValue }
    var key: String {
#if DEBUG
        if let session = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil {
            return "puzzleColors.\(session).\(rawValue)"
        }
#endif
        return "puzzleColors." + rawValue
    }

    static func family(for event: String) -> Self? {
        let base = String(event.prefix { $0 != "." })
        switch base {
        case "222", "333", "444", "555", "666", "777", "333oh", "333fm",
             "333bld", "444bld", "555bld", "333mbld", MultiBlind.event: return .cube
        default: return Self(rawValue: base)
        }
    }

    func title(_ language: AppLanguage) -> String {
        self == .cube ? language.text("N 阶魔方", "NxNxN") : ScrambleCatalog.title(rawValue, in: language)
    }

    // Face IDs and source fills from TNoodle's default_color_scheme_entries.
    var faces: [(id: String, rgb: Int)] {
        switch self {
        case .cube:
            [("U", 0xffffff), ("L", 0xff8000), ("F", 0x00ff00), ("R", 0xff0000), ("B", 0x0000ff), ("D", 0xffff00)]
        case .pyram:
            [("L", 0xff0000), ("F", 0x00ff00), ("R", 0x0000ff), ("D", 0xffff00)]
        case .skewb:
            [("U", 0xffffff), ("L", 0x00ff00), ("F", 0xff0000), ("R", 0x0000ff), ("B", 0xff8000), ("D", 0xffff00)]
        case .sq1:
            [("U", 0xffff00), ("L", 0x0000ff), ("F", 0xff0000), ("R", 0x00ff00), ("B", 0xff8000), ("D", 0xffffff)]
        case .fto:
            [("U", 0xffffff), ("R", 0xff0000), ("F", 0x00ff00), ("L", 0x7c029e),
             ("B", 0x0000ff), ("BL", 0xff8000), ("D", 0xffff00), ("BR", 0x808080)]
        case .minx:
            [("U", 0xffffff), ("BL", 0xffcc00), ("BR", 0x0000b3), ("R", 0xdd0000), ("F", 0x006600), ("L", 0x8a1aff),
             ("D", 0x999999), ("DR", 0xffffb3), ("DBR", 0xff99ff), ("B", 0x71e600), ("DBL", 0xff8433), ("DL", 0x88ddff)]
        }
    }
}

// Compare colors in OKLab so the warning tracks visible differences across hues.
private func perceptualColor(_ rgb: Int) -> SIMD3<Double> {
    func linear(_ byte: Int) -> Double {
        let value = Double(byte & 255) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    let red = linear(rgb >> 16), green = linear(rgb >> 8), blue = linear(rgb)
    let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
    let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
    let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
    return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
}

struct PuzzlePalette: Equatable {
    enum Conflict: Equatable {
        case duplicate(String, String)
        case similar(String, String)

        var blocksSave: Bool {
            if case .duplicate = self { return true }
            return false
        }

        func message(_ language: AppLanguage) -> String {
            switch self {
            case let .duplicate(first, second):
                language.text("%@ 面和 %@ 面颜色相同", "Faces %@ and %@ have the same color", first, second)
            case let .similar(first, second):
                language.text("%@ 面和 %@ 面颜色过于接近", "Faces %@ and %@ have similar colors", first, second)
            }
        }
    }

    func occupiedColors(excluding face: String) -> [Int: String] {
        var owners: [Int: String] = [:]
        for (id, rgb) in colors where id != face { owners[rgb] = id }
        return owners
    }

    var conflict: Conflict? {
        let faces = family.faces
        var closest: Conflict?
        var thresholdSquared = 0.05 * 0.05
        let points = colors.mapValues(perceptualColor)
        for (index, face) in faces.enumerated() {
            guard let first = points[face.id] else { continue }
            for other in faces.dropFirst(index + 1) {
                guard let second = points[other.id] else { continue }
                if colors[face.id] == colors[other.id] { return .duplicate(face.id, other.id) }
                let delta = first - second
                let distanceSquared = (delta * delta).sum()
                if distanceSquared < thresholdSquared {
                    closest = .similar(face.id, other.id)
                    thresholdSquared = distanceSquared
                }
            }
        }
        return closest
    }

    let family: PuzzleFamily
    var colors: [String: Int]

    init(_ family: PuzzleFamily) {
        self.family = family
        colors = Dictionary(uniqueKeysWithValues: family.faces.map { ($0.id, $0.rgb) })
    }

    init?(_ family: PuzzleFamily, saved: String) {
        guard let decoded = try? JSONDecoder().decode([String: Int].self, from: Data(saved.utf8)),
              Set(decoded.values).count == decoded.count,
              decoded.count == family.faces.count, family.faces.allSatisfy({ decoded[$0.id] != nil }),
              decoded.values.allSatisfy({ (0...0xffffff).contains($0) }) else { return nil }
        self.family = family
        colors = decoded
    }

    var encoded: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(colors) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func color(_ face: String) -> Color {
        Color(faceRGB: colors[face] ?? 0)
    }

    func applying(to svg: String) -> String {
        // Match original sticker fills once so swaps cannot cascade. Keep outlines and labels untouched.
        var replacements: [String: String] = [:]
        for face in family.faces {
            if let rgb = colors[face.id], rgb != face.rgb {
                replacements[String(format: "fill=\"#%06x\"", face.rgb)] = String(format: "fill=\"#%06x\"", rgb)
            }
        }
        guard !replacements.isEmpty else { return svg }
        // TNoodle draws a white backing before each FTO face's nine stickers.
        var fillIndex = 0
        return svg.replacing(#/fill="#[a-f0-9]{6}"/#) { match in
            let fill = String(match.output)
            if family == .fto {
                defer { fillIndex += 1 }
                if fillIndex.isMultiple(of: 10) { return fill }
            }
            return replacements[fill] ?? fill
        }
    }
}

struct PuzzlePalettes: Equatable {
    var custom: [PuzzleFamily: PuzzlePalette] = [:]

    func palette(for event: String) -> PuzzlePalette? {
        PuzzleFamily.family(for: event).flatMap { custom[$0] }
    }

    func faceColor(_ face: String, event: String) -> Color {
        let family = PuzzleFamily.family(for: event) ?? .cube
        return (custom[family] ?? PuzzlePalette(family)).color(face)
    }
}

extension EnvironmentValues {
    @Entry var puzzlePalettes = PuzzlePalettes()
}

struct PuzzleColorPreferences: ViewModifier {
    @AppStorage(PuzzleFamily.cube.key) private var cube = ""
    @AppStorage(PuzzleFamily.pyram.key) private var pyram = ""
    @AppStorage(PuzzleFamily.skewb.key) private var skewb = ""
    @AppStorage(PuzzleFamily.sq1.key) private var sq1 = ""
    @AppStorage(PuzzleFamily.minx.key) private var minx = ""
    @AppStorage(PuzzleFamily.fto.key) private var fto = ""

    func body(content: Content) -> some View {
        var palettes = PuzzlePalettes()
        for (family, saved) in [PuzzleFamily.cube: cube, .pyram: pyram, .skewb: skewb, .sq1: sq1, .minx: minx, .fto: fto] {
            if !saved.isEmpty, let palette = PuzzlePalette(family, saved: saved), palette != PuzzlePalette(family) {
                palettes.custom[family] = palette
            }
        }
        return content.environment(\.puzzlePalettes, palettes)
    }
}

struct PuzzleColorSettings: View {
    @Environment(\.locale) private var locale
    @Environment(\.puzzlePalettes) private var palettes
    @State private var editing: PuzzleFamily?

    var body: some View {
        Form {
            CardSection {
                ForEach(PuzzleFamily.allCases) { family in
                    cardRowButton {
                        editing = family
                    } label: {
                        settingsLinkLabel(family.title(locale.appLanguage))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("palette." + family.id)
                }
            }
        }
        .contentMargins(.top, 12, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(locale.appLanguage.text("魔方配色", "Puzzle colors"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { family in
            PuzzleColorEditor(draft: palettes.custom[family] ?? PuzzlePalette(family))
        }
    }
}

private struct PuzzleColorEditor: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PuzzlePalette
    @State private var original: PuzzlePalette

    init(draft: PuzzlePalette) {
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    @Namespace private var netSpace
    private struct FaceDrag {
        let source: String
        let start: CGPoint
        var location: CGPoint
    }
    @State private var drag: FaceDrag?
    @State private var facePaths: [String: Path] = [:]
    private struct SelectedFace: Identifiable { let id: String }
    @State private var picking: SelectedFace?
    private var language: AppLanguage { locale.appLanguage }

    var body: some View {
        let conflict = draft.conflict
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    net
                        .coordinateSpace(name: netSpace)
                        .overlay { liftedFace.allowsHitTesting(false).accessibilityHidden(true) }
                        .overlay {
                            FaceSwapGesture(update: updateDrag) { point in
                                if let id = face(at: point) { picking = SelectedFace(id: id) }
                            }
                            .accessibilityHidden(true)
                        }
                        .sensoryFeedback(.impact(weight: .light), trigger: drag?.source) { _, source in source != nil }
                        .padding(16)
                        .background { cardSurface(RoundedRectangle(cornerRadius: 24)) }
                    if let conflict {
                        Label(conflict.message(language), systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(conflict.blocksSave ? Color.red : .primary)
                            .accessibilityIdentifier("palette.conflict")
                    }
                    Button(language.text("恢复默认配色", "Restore default colors")) {
                        draft = PuzzlePalette(draft.family)
                    }
                    .disabled(draft == PuzzlePalette(draft.family))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .accessibilityIdentifier("palette.reset")
                    .background { cardSurface(RoundedRectangle(cornerRadius: 24)) }
                }
                .frame(maxWidth: 420)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background { AppBackground() }
            .navigationTitle(draft.family.title(language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("取消", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("完成", "Done")) {
                        if draft != original { SettingsSync.savePalette(draft) }
                        dismiss()
                    }
                    .disabled(conflict?.blocksSave == true)
                    .accessibilityIdentifier("palette.done")
                }
            }
            .sheet(item: $picking) { face in
                FaceColorPicker(face: face.id, palette: draft) { rgb in
                    draft.colors[face.id] = rgb
                }
                .presentationDetents([.height(440), .large])
            }
        }
    }

    @ViewBuilder private var net: some View {
        switch draft.family {
        case .fto:
            HStack(spacing: 16) {
                octahedronHalf(top: "U", right: "R", bottom: "F", left: "L")
                octahedronHalf(top: "B", right: "BL", bottom: "D", left: "BR")
            }
        case .minx:
            // The two hemispheres follow the orientation of the scramble diagram.
            VStack(spacing: 10) {
                hemisphere(["U", "BL", "BR", "R", "F", "L"], inverted: false)
                hemisphere(["D", "DR", "DBR", "B", "DBL", "DL"], inverted: true)
            }
            .frame(maxWidth: .infinity)
        case .pyram:
            GeometryReader { geo in
                let radius = geo.size.width / 3.7
                let step = radius * 0.92
                faceButton("L", inverted: true).frame(width: radius * 2, height: radius * 2)
                    .position(x: geo.size.width / 2 - step, y: radius * 0.5)
                faceButton("R", inverted: true).frame(width: radius * 2, height: radius * 2)
                    .position(x: geo.size.width / 2 + step, y: radius * 0.5)
                faceButton("F").frame(width: radius * 2, height: radius * 2)
                    .position(x: geo.size.width / 2, y: radius * 1.04)
                faceButton("D", inverted: true).frame(width: radius * 2, height: radius * 2)
                    .position(x: geo.size.width / 2, y: radius * 2.13)
            }
            .aspectRatio(1.17, contentMode: .fit)
        default:
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    faceButton("U")
                }
                GridRow {
                    ForEach(["L", "F", "R", "B"], id: \.self) { faceButton($0) }
                }
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    faceButton("D")
                }
            }
        }
    }

    private func octahedronHalf(top: String, right: String, bottom: String, left: String) -> some View {
        GeometryReader { geo in
            let side = max(0, geo.size.width - 6)
            let center = geo.size.width / 2
            ZStack {
                faceButton(top, edge: .top).frame(width: side, height: side / 2)
                    .position(x: center, y: side / 4)
                faceButton(right, edge: .trailing).frame(width: side / 2, height: side)
                    .position(x: geo.size.width - side / 4, y: center)
                faceButton(bottom, edge: .bottom).frame(width: side, height: side / 2)
                    .position(x: center, y: geo.size.width - side / 4)
                faceButton(left, edge: .leading).frame(width: side / 2, height: side)
                    .position(x: side / 4, y: center)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func hemisphere(_ faces: [String], inverted: Bool) -> some View {
        GeometryReader { geo in
            let unit = geo.size.width / 3
            ForEach(faces.indices, id: \.self) { index in
                let angle = Double(index) * 2 * Double.pi / 5 + (inverted ? .pi * 0.3 : .pi * 0.9)
                let radius = index == 0 ? 0 : unit
                faceButton(faces[index], inverted: (index == 0) == inverted)
                    .frame(width: unit * 1.08, height: unit * 1.08)
                    .position(x: geo.size.width / 2 + radius * cos(angle),
                              y: geo.size.height / 2 + radius * sin(angle) + (inverted ? 0.12 : -0.12) * unit)
            }
        }
        .aspectRatio(1.05, contentMode: .fit)
        .frame(maxWidth: 224)
    }

    // Polygon bounds overlap, so resolve the drop using the actual drawn paths.
    private func face(at point: CGPoint) -> String? {
        facePaths.first { $0.value.contains(point) }?.key
    }

    private func updateDrag(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began:
            guard let source = face(at: point) else { return }
            drag = FaceDrag(source: source, start: point, location: point)
        case .changed:
            drag?.location = point
        case .ended:
            defer { drag = nil }
            guard let drag, let target = face(at: point) else { return }
            swap(drag.source, target)
        default:
            drag = nil
        }
    }

    @ViewBuilder private var liftedFace: some View {
        if let drag, let path = facePaths[drag.source], let rgb = draft.colors[drag.source] {
            let bounds = path.boundingRect
            ZStack(alignment: .topLeading) {
                path.fill(Color(faceRGB: rgb))
                faceLabel(drag.source, rgb: rgb)
                    .position(x: bounds.midX, y: bounds.midY)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.24), radius: 8, y: 5)
            .offset(x: drag.location.x - drag.start.x, y: drag.location.y - drag.start.y - 32)
        }
    }

    private func faceLabel(_ face: String, rgb: Int) -> some View {
        Text(face).font(.system(.body, design: .rounded).weight(.semibold))
            .foregroundStyle(FaceColors.foreground(for: rgb))
    }

    private func swap(_ source: String, _ target: String) {
        guard source != target, let first = draft.colors[source], let second = draft.colors[target] else { return }
        withAnimation(.snappy) {
            draft.colors[source] = second
            draft.colors[target] = first
        }
    }

    private func faceButton(_ face: String, inverted: Bool = false, edge: Edge? = nil) -> some View {
        let color = draft.color(face)
        let rgb = draft.colors[face] ?? 0
        let targeted = drag.map { $0.source != face && self.face(at: $0.location) == face } ?? false
        let shape = FaceTile(family: draft.family, inverted: inverted, edge: edge)
        return Button {
            picking = SelectedFace(id: face)
        } label: {
            shape.fill(color)
                .overlay { shape.stroke(.primary.opacity(0.2)) }
                .overlay { faceLabel(face, rgb: rgb) }
                .scaleEffect(targeted ? 0.94 : 1)
                .shadow(color: .black.opacity(targeted ? 0.18 : 0), radius: 4, y: 2)
                .animation(.easeOut(duration: 0.14), value: targeted)
                .aspectRatio(shape.ratio, contentMode: .fit)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .opacity(drag?.source == face ? 0.32 : 1)
        .onGeometryChange(for: CGRect.self) { [netSpace] proxy in
            proxy.frame(in: .named(netSpace))
        } action: { frame in
            facePaths[face] = shape.path(in: frame)
        }
        .accessibilityLabel(face)
        .accessibilityValue(String(format: "#%06X", rgb))
        .accessibilityActions {
            ForEach(draft.family.faces.map(\.id).filter { $0 != face }, id: \.self) { target in
                Button(language.text("与 %@ 面交换颜色", "Swap colors with %@", target)) {
                    swap(face, target)
                }
            }
        }
        .accessibilityIdentifier("palette.face." + face)
    }
}

// Keep the swap local to the net, without starting a system copy session.
private struct FaceSwapGesture: UIViewRepresentable {
    let update: (UIGestureRecognizer.State, CGPoint) -> Void
    let tap: (CGPoint) -> Void

    func makeUIView(context: Context) -> TouchView { TouchView() }

    func updateUIView(_ view: TouchView, context: Context) {
        view.gesture = self
    }

    final class TouchView: UIView {
        var gesture: FaceSwapGesture?

        override init(frame: CGRect) {
            super.init(frame: frame)
            let press = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            press.minimumPressDuration = 0.35
            let tap = UITapGestureRecognizer(target: self, action: #selector(selectFace(_:)))
            tap.require(toFail: press)
            addGestureRecognizer(press)
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { nil }

        @objc private func selectFace(_ tap: UITapGestureRecognizer) {
            gesture?.tap(tap.location(in: self))
        }

        @objc private func handle(_ press: UILongPressGestureRecognizer) {
            gesture?.update(press.state, press.location(in: self))
        }
    }
}

private struct FaceTile: Shape {
    let family: PuzzleFamily
    let inverted: Bool
    let edge: Edge?

    var ratio: CGFloat {
        switch edge {
        case .top, .bottom: 2
        case .leading, .trailing: 0.5
        case nil: 1
        }
    }

    func path(in rect: CGRect) -> Path {
        if let edge {
            let topLeft = CGPoint(x: rect.minX, y: rect.minY)
            let topRight = CGPoint(x: rect.maxX, y: rect.minY)
            let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)
            let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
            let points: [CGPoint] = switch edge {
            case .top: [topLeft, topRight, CGPoint(x: rect.midX, y: rect.maxY)]
            case .bottom: [bottomLeft, bottomRight, CGPoint(x: rect.midX, y: rect.minY)]
            case .leading: [topLeft, bottomLeft, CGPoint(x: rect.maxX, y: rect.midY)]
            case .trailing: [topRight, bottomRight, CGPoint(x: rect.minX, y: rect.midY)]
            }
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        guard family == .pyram || family == .minx else {
            return RoundedRectangle(cornerRadius: 12).path(in: rect)
        }
        let sides = family == .pyram ? 3 : 5
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<sides {
            let angle = 2 * Double.pi * Double(index) / Double(sides) + (inverted ? .pi / 2 : -.pi / 2)
            let point = CGPoint(x: rect.midX + radius * cos(angle), y: rect.midY + radius * sin(angle))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
