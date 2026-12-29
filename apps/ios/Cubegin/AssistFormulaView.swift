import SwiftUI

struct AssistScramble: Identifiable {
    enum Placement { case sheet, windowPanel, foldedPanel }

    let event: String
    let groupID: String
    let algorithm: String
    let placement: Placement

    var id: String { algorithm }
}

struct AssistPreferences {
    let event: String
    let groupID: String
    var defaults: UserDefaults = .standard

    private var prefix: String { "assist.\(event)/\(groupID)" }

    static func isPreferenceKey(_ key: String) -> Bool {
        key.hasPrefix("assist.") && (key.hasSuffix(".method") || isOrderKey(key))
    }

    static func isOrderKey(_ key: String) -> Bool { key.contains(".order.") }

    func selectedMethod(from methods: [AssistMethod]) -> AssistMethod? {
        let saved = defaults.string(forKey: prefix + ".method")
        return methods.first { $0.rawValue == saved } ?? methods.first
    }

    @discardableResult
    func saveMethod(_ method: AssistMethod) -> String {
        let key = prefix + ".method"
        defaults.set(method.rawValue, forKey: key)
        return key
    }

    func ordered(_ solutions: [AssistSolution], for method: AssistMethod) -> [AssistSolution] {
        guard !method.isStaged else { return solutions }
        let targets = defaults.stringArray(forKey: orderKey(for: method)) ?? []
        let ordered = targets.compactMap { target in solutions.first { $0.id == target } }
        let restored = Set(ordered.map(\.id))
        return ordered + solutions.filter { !restored.contains($0.id) }
    }

    @discardableResult
    func saveOrder(_ solutions: [AssistSolution], for method: AssistMethod) -> String {
        let key = orderKey(for: method)
        defaults.set(solutions.map(\.id), forKey: key)
        return key
    }

    private func orderKey(for method: AssistMethod) -> String {
        prefix + ".order." + method.rawValue
    }
}

struct AssistFormulaModal: View {
    let scramble: AssistScramble
    let onPreferencesChanged: (String) -> Void
    var onClose: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            let margin: CGFloat = 20
            let shape = RoundedRectangle(cornerRadius: 28)
            let width = max(0, min(560, geometry.size.width - 2 * margin))
            let height = max(0, min(640, geometry.size.height - 2 * margin))
            ZStack {
                Color.black.opacity(0.28)
                    .ignoresSafeArea(edges: scramble.placement == .foldedPanel ? [] : .all)
                    .onTapGesture {
                        if let onClose { onClose() } else { dismiss() }
                    }
                    .accessibilityHidden(true)
                AssistFormulaView(scramble: scramble, onPreferencesChanged: onPreferencesChanged, onClose: onClose)
                    .frame(width: width, height: height)
                    .clipShape(shape)
                    .overlay {
                        if colorScheme == .dark {
                            shape.strokeBorder(.white.opacity(0.16))
                                .allowsHitTesting(false)
                        }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct AssistInfoButton: View {
    let method: AssistMethod
    @Environment(\.locale) private var locale
    @State private var showingInfo = false

    var body: some View {
        let language = locale.appLanguage
        let title = method.title(in: language)
        Button { showingInfo = true } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.appSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(language.text("%@ 解法说明", "About %@", title))
        .accessibilityIdentifier("assist.info." + method.rawValue)
        .popover(isPresented: $showingInfo, arrowEdge: .top) {
            let details = VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(method.explanation(in: language))
                    .font(.subheadline)
                    .accessibilityIdentifier("assist.explanation." + method.rawValue)
            }
            .padding(16)
            ViewThatFits(in: .vertical) {
                details.fixedSize(horizontal: false, vertical: true)
                ScrollView { details }
            }
            .frame(idealWidth: 280, maxWidth: 300)
            .presentationCompactAdaptation(.popover)
        }
    }
}

struct AssistFormulaView: View {
    let scramble: AssistScramble
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .caption2) private var metricFontSize = 10.0
    let methods: [AssistMethod]
    private let preferences: AssistPreferences
    private let onPreferencesChanged: (String) -> Void
    private let onClose: (() -> Void)?
    @State private var method: AssistMethod
    @State private var search: Search = .loading
    @State private var choosingMethod = false
    @State private var retryCount = 0
    @State private var viewedMethods: Set<AssistMethod> = []

    private enum Search {
        case loading
        case solutions([AssistSolution])
        case failed
    }

    init(scramble: AssistScramble, onPreferencesChanged: @escaping (String) -> Void, onClose: (() -> Void)? = nil) {
        self.scramble = scramble
        self.onPreferencesChanged = onPreferencesChanged
        self.onClose = onClose
        let methods = AssistMethod.available(for: scramble.event)
        self.methods = methods
        let preferences = AssistPreferences(event: scramble.event, groupID: scramble.groupID)
        self.preferences = preferences
        _method = State(initialValue: preferences.selectedMethod(from: methods) ?? .cross)
    }

    private var language: AppLanguage { locale.appLanguage }

    private var canReorder: Bool {
        guard !method.isStaged, case .solutions(let solutions) = search else { return false }
        return solutions.count > 1
    }

    var body: some View {
        NavigationStack {
            if colorScheme == .dark, scramble.placement != .sheet {
                let surface = Color(white: 0.075)
                formulaList
                    .scrollContentBackground(.hidden)
                    .background(surface)
                    .toolbarBackground(surface, for: .navigationBar)
                    .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            } else {
                formulaList
            }
        }
        .task(id: SearchRequest(method: method, retryCount: retryCount)) { [method] in
            await loadSolutions(method: method)
        }
    }

    private var formulaList: some View {
        List {
            methodSection
            solutionsSection
        }
        .contentMargins(.top, scramble.placement == .foldedPanel ? 8 : nil, for: .scrollContent)
        .listSectionSpacing(scramble.placement == .foldedPanel ? .custom(12) : .default)
        .navigationDestination(isPresented: $choosingMethod) {
            List(methods) { choice in
                methodRow(choice, isChoice: true)
            }
            .navigationTitle(language.text("求解", "Solve"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationTitle(language.text("辅助公式", "Formula hints"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    InlineAssistSettings()
                } label: {
                    Label(language.text("随打乱显示", "With scramble"), systemImage: "gearshape")
                }
                .accessibilityIdentifier("assist.settings")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(language.text("关闭", "Close"), systemImage: "xmark") {
                    if let onClose { onClose() } else { dismiss() }
                }
                .accessibilityIdentifier("assist.close")
            }
        }
    }

    private var methodSection: some View {
        Section {
            methodRow(method, isChoice: false)
        }
    }

    private func selectMethod(_ choice: AssistMethod) {
        if choice != method {
            method = choice
            onPreferencesChanged(preferences.saveMethod(choice))
            search = .loading
            AppTelemetry.record(.featureUsed(.assistMethodSelected(choice)))
        }
        choosingMethod = false
    }

    private func methodRow(_ choice: AssistMethod, isChoice: Bool) -> some View {
        let name = choice.title(in: language)
        return HStack(spacing: 0) {
            if isChoice {
                Button { selectMethod(choice) } label: {
                    Text(name)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == method ? .isSelected : [])
                AssistInfoButton(method: choice)
                HStack {
                    Spacer(minLength: 0)
                    if choice == method {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { selectMethod(choice) }
                .accessibilityHidden(true)
            } else if methods.count > 1 {
                Button { choosingMethod = true } label: {
                    HStack {
                        Text(language.text("求解", "Solve"))
                        Spacer(minLength: 0)
                        Text(name).foregroundStyle(.appSecondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("求解", "Solve"))
                .accessibilityValue(name)
                .accessibilityIdentifier("assist.method")
                AssistInfoButton(method: choice)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .onTapGesture { choosingMethod = true }
                    .accessibilityHidden(true)
            } else {
                Text(name)
                AssistInfoButton(method: choice)
                Spacer(minLength: 0)
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
    }

    private var solutionsSection: some View {
        Section(method.isStaged
                ? language.text("按顺序执行", "Follow in order")
                : "") {
            switch search {
            case .loading:
                ProgressView(language.text("正在求解…", "Finding solutions…"))
            case .solutions(let solutions):
                if solutions.isEmpty {
                    Text(language.text("没有找到解法。", "No solutions found."))
                        .foregroundStyle(.appSecondary)
                }
                ForEach(solutions) { solution in
                    solutionRow(solution)
                        .moveDisabled(!canReorder)
                }
                .onMove(perform: moveSolutions)
            case .failed:
                Text(language.text("无法生成提示，请重试或切换方法。", "Couldn’t find hints. Try again or switch methods."))
                    .foregroundStyle(.appSecondary)
                Button(language.text("重试", "Try again")) {
                    search = .loading
                    retryCount += 1
                }
            }
        }
    }

    private struct SearchRequest: Equatable {
        let method: AssistMethod
        let retryCount: Int
    }

    private func moveSolutions(from source: IndexSet, to destination: Int) {
        guard canReorder, case .solutions(var solutions) = search else { return }
        let previousOrder = solutions.map(\.id)
        solutions.move(fromOffsets: source, toOffset: destination)
        guard solutions.map(\.id) != previousOrder else { return }
        onPreferencesChanged(preferences.saveOrder(solutions, for: method))
        search = .solutions(solutions)
        AppTelemetry.record(.featureUsed(.assistReordered))
    }

    private func moveSolution(_ target: String, offset: Int) {
        guard case .solutions(let solutions) = search,
              let source = solutions.firstIndex(where: { $0.id == target }),
              solutions.indices.contains(source + offset) else { return }
        let destination = offset > 0 ? source + offset + 1 : source + offset
        moveSolutions(from: IndexSet(integer: source), to: destination)
    }

    private func loadSolutions(method: AssistMethod) async {
        do {
            let solutions = try await Engine.assistSolutions(
                event: scramble.event, method: method, algorithm: scramble.algorithm
            )
            try Task.checkCancellation()
            guard self.method == method else { return }
            search = .solutions(preferences.ordered(solutions, for: method))
            if !solutions.isEmpty, viewedMethods.insert(method).inserted {
                AppTelemetry.record(.featureUsed(.assistMethodViewed(method)))
            }
        } catch {
            guard !Task.isCancelled, !(error is CancellationError), self.method == method else { return }
            AppTelemetry.record(.loadAssist, error is DecodingError ? .decodeFailed : .engineFailed, impact: .degraded)
            search = .failed
        }
    }

    private func solutionRow(_ solution: AssistSolution) -> some View {
        let formula = [solution.setupRotation, solution.solution].filter { !$0.isEmpty }.joined(separator: " ")
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 6) {
                    Text(solution.targetLabel.isEmpty ? method.title(in: language) : solution.targetLabel)
                        .font(.subheadline.weight(.semibold))
                    if let metric = solution.metric, method != .shapeFTM, method != .shapeTwist {
                        Text("\(metric.ftm) FTM")
                            .font(.system(size: metricFontSize, weight: .medium).monospacedDigit())
                            .foregroundStyle(colorScheme == .dark ? Color.indigo.mix(with: .white, by: 0.35) : Color.indigo)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.14), in: Capsule())
                            .fixedSize()
                    }
                }
                Text(formula.isEmpty ? language.text("无需转动", "No moves needed") : formula)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if canReorder {
                ListReorderHandle()
                    .frame(width: 32, height: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(language.text("调整解法顺序", "Reorder solution"))
                    .accessibilityValue(solution.targetLabel)
                    .accessibilityIdentifier("assist.reorder." + solution.id)
                    .accessibilityAction(named: language.text("上移", "Move up")) { moveSolution(solution.id, offset: -1) }
                    .accessibilityAction(named: language.text("下移", "Move down")) { moveSolution(solution.id, offset: 1) }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assist.solution.\(solution.target)")
    }
}

extension AssistMethod {
    func explanation(in language: AppLanguage) -> String {
        switch self {
        case .cross:
            language.text("把底面的四个棱块拼成十字，每条棱的侧面颜色也要和中心块一致。",
                          "Solve the four bottom edges to form a cross. Match each side sticker to its center.")
        case .xcross:
            language.text("拼好底十字的同时，把一组角块和棱块配对并放入正确的槽位。",
                          "Solve the bottom cross and insert one matching corner–edge pair into its slot.")
        case .eoline:
            language.text("ZZ 起手。调整全部 12 个棱块的色向（EO），并让底面两条相对的棱归位，连成一条直线。",
                          "Start ZZ by orienting all 12 edges (EO) and solving two opposite bottom edges to form a line.")
        case .eofc:
            language.text("拼好底十字，同时调整中层四个棱块的色向。顶层棱块的色向不作要求。",
                          "Solve the bottom cross and orient the four middle-layer edges. The last-layer edges can face either way.")
        case .rouxFirst:
            language.text("在一侧拼出 1×2×3 的桥式第一块，包含两个角块、三个棱块和一个中心块。",
                          "Build the first 1×2×3 Roux block on one side with two corners, three edges and a center.")
        case .rouxStages:
            language.text("先在左侧拼出 1×2×3 块，再在右侧拼出第二块。两段解法要按顺序执行。",
                          "Build a 1×2×3 block on the left, then a second one on the right. Follow the two steps in order.")
        case .petrusFirst:
            language.text("Petrus 起手。围绕一个角块，把相邻的三个棱块归位，拼成 2×2×2 块。",
                          "Start Petrus by solving a corner and its three adjacent edges to form a 2×2×2 block.")
        case .petrusStages:
            language.text("先拼出一个 2×2×2 块，再沿一个方向扩展成 2×2×3 块。",
                          "Build a 2×2×2 block, then extend it in one direction to make a 2×2×3 block.")
        case .cfopF2L:
            language.text("从底十字开始，把四组角棱对依次放入槽位，还原前两层（F2L）。",
                          "Starting from the bottom cross, insert four corner–edge pairs in order to solve the first two layers (F2L).")
        case .zzF2L:
            language.text("先完成 EOLine，再用左右两侧和顶层的转动拼好两侧区块，还原前两层。",
                          "Solve EOLine, then build both side blocks using only L, R and U turns to finish the first two layers.")
        case .block:
            language.text("在任一角落拼出 2×2×2 块。练习最少步时，可以比较从哪个角起手更省步。",
                          "Build a 2×2×2 block at any corner. For fewest moves, compare how many moves each starting corner takes.")
        case .eoDr:
            language.text("先调整全部棱块的色向（EO），再做多米诺降阶（DR）。之后顶底面可以自由转动，四个侧面只转 180° 就能还原。",
                          "Orient all edges (EO), then reach domino reduction (DR). You can now solve using U and D turns and only half turns on the sides.")
        case .cubeFace:
            language.text("把一面拼成同一种颜色，侧面的颜色可以不对齐。",
                          "Make one face a single color. The side stickers do not need to match.")
        case .cubeLayer:
            language.text("拼好一面，并让这一层每个侧面的两格颜色都相同。",
                          "Solve one face and match the two stickers on each side of that layer.")
        case .shapeFTM:
            language.text("把上下两层恢复成正方形。转动上层、转动下层和切层都计入步数。",
                          "Restore both layers to squares. Top turns, bottom turns and slices all count as moves.")
        case .shapeTwist:
            language.text("把上下两层恢复成正方形，尽量减少切层（/）次数。上下层转动不计步。",
                          "Restore both layers to squares with as few slices (/) as possible. Top and bottom turns do not count.")
        case .pyraminxV:
            language.text("在目标面拼好两条相邻的棱，形成 V 形。小尖角需要另行调整。",
                          "Solve two adjacent edges on the target face to form a V. Adjust the tips separately.")
        case .skewbFace:
            language.text("让目标面的四个角块和中心块同色，并把四个角块按正确顺序排好。",
                          "Match the four corners to the center of the target face and arrange them in the correct order.")
        }
    }

    var usesSingleColumn: Bool {
        self == .cross || self == .xcross || self == .eoline || self == .eofc || self == .rouxFirst
    }

    static func inlineMethods(for event: String) -> [Self]? {
        switch event {
        case "333", "333oh": [.cross, .xcross, .eoline, .eofc, .rouxFirst]
        case "222", "skewb", "pyram", "sq1": available(for: event)
        default: nil
        }
    }
}

struct InlineAssistView: View {
    @Environment(\.puzzlePalettes) private var palettes
    let scramble: Scramble
    let event: String
    let method: AssistMethod
    let targets: [InlineAssistSelection.Target]
    let useFaceColors: Bool
    private var directions: [String] { targets.map(\.id) }
    let availableHeight: CGFloat?
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var solutions: [AssistSolution] = []

    var body: some View {
        VStack(spacing: 0) {
            if let first = solutions.first {
                if targets.isEmpty {
                    shapeFormula(first.solution)
                } else if method.usesSingleColumn {
                    singleColumnGrid
                } else {
                    faceGrid
                }
            }
        }
        .foregroundStyle(colorScheme == .dark
            ? Color(red: 0.65, green: 0.76, blue: 0.90)
            : Color(red: 0.30, green: 0.40, blue: 0.52))
        .accessibilityElement(children: .combine)
        .accessibilityValue(method.title(in: locale.appLanguage))
        .accessibilityIdentifier("timer.inline-assist")
        .task(id: [method.rawValue] + directions) {
            solutions = []
            do {
                let result = try await Engine.assistSolutions(event: event, method: method,
                                                              algorithm: scramble.algorithm, directions: directions)
                guard !Task.isCancelled else { return }
                solutions = result
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                AppTelemetry.record(.loadAssist, error is DecodingError ? .decodeFailed : .engineFailed, impact: .degraded)
            }
        }
    }

    @ViewBuilder
    private func faceMarker(_ label: String, size: CGFloat, trailingSpace: Bool = false) -> some View {
        if useFaceColors {
            RoundedRectangle(cornerRadius: 3)
                .fill(palettes.faceColor(label, event: event))
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.primary.opacity(0.28), lineWidth: 1) }
                .frame(width: size - 2, height: size - 2)
                .padding(.trailing, trailingSpace ? 6 : 0)
                .accessibilityElement()
                .accessibilityLabel(label + ":")
        } else {
            Text(label + (trailingSpace ? ": " : ":")).fontWeight(.semibold)
        }
    }

    private var singleColumnGrid: some View {
        // Reserve three scramble lines and a small gap. Landscape shares its column with the diagram.
        let rowBudget = ((availableHeight ?? 0) - 96) / CGFloat(max(1, solutions.count))
        let size: CGFloat = rowBudget >= 20 ? 14 : (rowBudget >= 17 ? 13 : 12)
        return Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: size - 11) {
            ForEach(solutions) { face in
                GridRow {
                    if solutions.count > 1 {
                        let label = targets.first { $0.id == face.target }?.label ?? face.target
                        faceMarker(label, size: size)
                    }
                    let formula = [face.setupRotation, face.solution.isEmpty ? "✓" : face.solution]
                        .filter { !$0.isEmpty }.joined(separator: " ")
                    Text(formula.replacingOccurrences(of: " ", with: "  "))
                        .tracking(0.4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .accessibilityLabel(formula)
                }
            }
        }
        .font(.system(size: size, weight: .medium, design: .rounded))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var faceGrid: some View {
        let rows = (solutions.count + 1) / 2
        return ViewThatFits(in: .horizontal) {
            ForEach([14.0, 13.5, 13.0, 12.5, 12.0, 11.5], id: \.self) { size in
                Grid(alignment: .leading, horizontalSpacing: size < 14 ? 14 : 18, verticalSpacing: 7) {
                    ForEach(0..<rows, id: \.self) { row in
                        GridRow {
                            ForEach(0..<2, id: \.self) { column in
                                let index = method == .skewbFace ? row + column * rows : row * 2 + column
                                if solutions.indices.contains(index) {
                                    let face = solutions[index]
                                    HStack(spacing: 0) {
                                        if targets.count > 1 {
                                            faceMarker(face.target, size: size, trailingSpace: true)
                                        }
                                        Text(face.solution.isEmpty ? "✓" : face.solution)
                                    }
                                }
                            }
                        }
                    }
                }
                .font(.system(size: size, design: .monospaced))
                .fixedSize()
            }
        }
    }

    private func shapeFormula(_ solution: String) -> some View {
        let formula = solution.isEmpty ? "✓" : solution
        let parts = formula.split(separator: " ")
        let split = parts.indices.filter { $0 > 1 && parts[$0 - 1] == "/" }
            .min { abs($0 * 2 - parts.count) < abs($1 * 2 - parts.count) }
        return ViewThatFits(in: .horizontal) {
            Text(formula).fixedSize()
            if let split {
                Text(parts[..<split].joined(separator: " ") + "\n" + parts[split...].joined(separator: " "))
                    .fixedSize()
            }
            Text(formula.replacingOccurrences(of: " /", with: "\u{00a0}/"))
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .lineSpacing(4)
        .font(.system(size: 15, design: .monospaced))
        .frame(maxWidth: .infinity)
    }
}
