import SwiftUI

enum RelayProject: Hashable {
    case interval(Int, Int)
    case repeated(String, Int)

    static let repetitionRange = 2...100

    static var storageKey: String {
        #if DEBUG
        if let session = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_SESSION"] {
            return "relay.projects.\(session)"
        }
        #endif
        return "relay.projects"
    }

    var eventID: String { "relay:" + key }

    static func from(eventID: String) -> Self? {
        guard eventID.hasPrefix("relay:") else { return nil }
        return parse(String(eventID.dropFirst("relay:".count)))
    }

    var key: String {
        switch self {
        case let .interval(start, end): "range:\(start):\(end)"
        case let .repeated(event, count): "repeat:\(event):\(count)"
        }
    }

    static func parse(_ key: String) -> Self? {
        let fields = key.components(separatedBy: ":")
        guard fields.count == 3, let value = Int(fields[2]) else { return nil }
        switch fields[0] {
        case "range":
            guard let start = Int(fields[1]), start >= 2, value <= 7, start < value else { return nil }
            return .interval(start, value)
        case "repeat":
            // 保留设置次数上限前已保存的项目。
            guard fields[1] != MultiBlind.event, value >= repetitionRange.lowerBound, (ScrambleCatalog.standard + ScrambleCatalog.training).contains(where: { $0.id == fields[1] })
            else { return nil }
            return .repeated(fields[1], value)
        default:
            return nil
        }
    }

    var badgeCount: Int? {
        guard case let .repeated(_, count) = self, count < 1000 else { return nil }
        return count
    }

    static func eventTitle(_ event: String, in language: AppLanguage, showsIcon: Bool) -> String {
        guard let training = ScrambleCatalog.trainingSelectionTitle(event, in: language) else {
            return ScrambleCatalog.title(event, in: language)
        }
        if showsIcon { return training }
        let base = String(event.prefix { $0 != "." })
        let puzzle = ScrambleCatalog.title(base, in: base.allSatisfy(\.isNumber) ? .english : language)
        return training.hasPrefix(puzzle + " ") ? training : "\(puzzle) · \(training)"
    }

    func title(in language: AppLanguage, includeCount: Bool) -> String {
        switch self {
        case let .interval(start, end):
            language.text("%@–%@ 阶", "%1$@×%1$@ – %2$@×%2$@", "\(start)", "\(end)")
        case let .repeated(event, count):
            Self.eventTitle(event, in: language, showsIcon: true) + (includeCount ? " × \(count)" : "")
        }
    }

    func accessibilityTitle(in language: AppLanguage) -> String {
        guard case let .repeated(event, count) = self else { return title(in: language, includeCount: false) }
        return "\(ScrambleCatalog.title(event, in: language)) × \(count)"
    }
}

private enum RelayKind: String, Identifiable {
    case range, single

    var id: Self { self }

    func label(_ language: AppLanguage) -> String {
        switch self {
        case .range: language.text("正阶连拧", "NxN")
        case .single: language.text("单项连拧", "Single Event")
        }
    }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .range: language.text("添加正阶连拧", "Add NxN Relay")
        case .single: language.text("添加单项连拧", "Add Single Event Relay")
        }
    }
}

struct RelayProjectList: View {
    nonisolated private static let iconSize: CGFloat = 24
    nonisolated private static let labelSpacing: CGFloat = 10

    let language: AppLanguage
    let selected: RelayProject?
    let onSelect: (RelayProject?) -> Void
    @State private var pendingSelection: RelayProject?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(RelayProject.storageKey) private var saved = ""
    @State private var adding: RelayKind?

    private var projects: [RelayProject] {
        saved.components(separatedBy: "\n").compactMap(RelayProject.parse)
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(projects, id: \.self) { project in
                    let badge = dynamicTypeSize.isAccessibilitySize ? nil : project.badgeCount
                    Button {
                        onSelect(project)
                    } label: {
                        HStack(spacing: Self.labelSpacing) {
                            RelayProjectIcon(project: project, badge: badge)
                                .frame(width: 28, height: 28)
                                .scaleEffect(Self.iconSize / 28)
                                .frame(width: Self.iconSize, height: Self.iconSize)
                                .accessibilityHidden(true)
                            Text(project.title(in: language, includeCount: badge == nil))
                            Spacer(minLength: 0)
                            if selected == project {
                                Image(systemName: "checkmark")
                                    .font(.footnote.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in Self.iconSize + Self.labelSpacing }
                    .accessibilityAddTraits(selected == project ? .isSelected : [])
                    .accessibilityLabel(project.accessibilityTitle(in: language))
                    .accessibilityIdentifier("relay.project.\(project.key)")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            save(projects.filter { $0 != project })
                            if selected == project { onSelect(nil) }
                        } label: {
                            Image(uiImage: GroupSwipeIcons.standaloneDelete)
                        }
                        .accessibilityLabel(language.text("移除", "Remove"))
                        .tint(.clear)
                    }
                }
            }
            .listStyle(.plain)
            .overlay {
                if projects.isEmpty {
                    ViewThatFits(in: .vertical) {
                        VStack(spacing: 6) {
                            emptyTitle
                            Text(language.text("点击下方按钮新建", "Tap a button below to create one."))
                                .font(.footnote)
                        }
                        emptyTitle
                    }
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                }
            }
            Divider().padding(.horizontal, 16)
            HStack(spacing: 24) {
                addButton(.range)
                addButton(.single)
            }
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
        }
        .sheet(item: $adding, onDismiss: {
            if let pendingSelection {
                self.pendingSelection = nil
                onSelect(pendingSelection)
            }
        }) { kind in
            RelayEditor(language: language, kind: kind, projects: projects) { project in
                if projects.contains(project) {
                    pendingSelection = project
                } else {
                    save(projects + [project])
                }
                adding = nil
            }
        }
    }

    private var emptyTitle: some View {
        Text(language.text("暂无项目", "No relays yet"))
            .font(.subheadline.weight(.medium))
    }

    private func addButton(_ kind: RelayKind) -> some View {
        Button {
            adding = kind
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").accessibilityHidden(true)
                Text(kind.label(language))
            }
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title(language))
        .accessibilityIdentifier("relay.add.\(kind.rawValue)")
    }

    private func save(_ projects: [RelayProject]) {
        saved = projects.map(\.key).joined(separator: "\n")
    }
}

struct RelayProjectIcon: View {
    let project: RelayProject
    let badge: Int?

    var body: some View {
        switch project {
        case let .interval(start, end):
            ZStack {
                Image("Event-\(start * 111)")
                    .resizable().scaledToFit().frame(width: 17, height: 17)
                    .offset(x: -5.5, y: -5.5)
                Image("Event-\(end * 111)")
                    .resizable().scaledToFit().frame(width: 20, height: 20)
                    .background(Rectangle().padding(-1).blendMode(.destinationOut))
                    .offset(x: 4, y: 4)
            }
            .compositingGroup()
        case let .repeated(event, _):
            ZStack(alignment: .bottomTrailing) {
                Image("Event-\(event.prefix { $0 != "." })")
                    .resizable().scaledToFit().frame(width: 21, height: 21)
                    .frame(width: 28, height: 28, alignment: badge == nil ? .center : .topLeading)
                if let badge {
                    Text("×\(String(badge))")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .fixedSize()
                        .background(Capsule().padding(-1).blendMode(.destinationOut))
                }
            }
            .compositingGroup()
        }
    }
}

private struct RelayEditor: View {
    let language: AppLanguage
    let kind: RelayKind
    let projects: [RelayProject]
    let confirm: (RelayProject) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sheetHeight: CGFloat?
    @State private var interval: ClosedRange<Int>?
    @State private var event = "333"
    @State private var count = ""
    @State private var choosingEvent = false

    private var isDuplicate: Bool { candidate.map(projects.contains) ?? false }

    private var candidate: RelayProject? {
        guard kind == .single else {
            guard let interval, interval.lowerBound != interval.upperBound else { return nil }
            return .interval(interval.lowerBound, interval.upperBound)
        }
        guard let number = Int(count), RelayProject.repetitionRange.contains(number) else { return nil }
        return .repeated(event, number)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if kind == .single {
                        eventPicker
                        LabeledContent(language.text("次数", "Repetitions")) {
                            TextField(language.text("2–100 次", "2–100"), text: $count)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("relay.count")
                        }
                    } else {
                        RelayRangePicker(language: language, selection: $interval)
                            .listRowBackground(Color.clear)
                    }
                } footer: {
                    Group {
                        if isDuplicate {
                            Text(language.text("该连拧已在列表中", "This relay is already in the list."))
                        } else if kind == .range {
                            Text(language.text("点选两个魔方，确定连拧区间", "Tap two cubes to set the range."))
                        } else if !count.isEmpty && candidate == nil {
                            Text(language.text("请输入 2 到 100 之间的整数", "Enter a whole number from 2 to 100."))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: kind == .range ? .center : .leading)
                    .multilineTextAlignment(kind == .range ? .center : .leading)
                }
            }
            .contentMargins(.top, kind == .range ? 0 : nil, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                ceil(geometry.contentSize.height + geometry.contentInsets.top)
            } action: { _, height in
                if height > 0 { sheetHeight = height }
            }
            .navigationTitle(kind.title(language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("取消", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isDuplicate ? language.text("切换", "Switch") : language.text("添加", "Add")) {
                        if let candidate { confirm(candidate) }
                    }
                    .disabled(candidate == nil)
                    .accessibilityIdentifier("relay.save")
                }
            }
        }
        .presentationDetents([.height(sheetHeight ?? (kind == .range ? 180 : 220)), .large])
        .presentationContentInteraction(.scrolls)
        .presentationBackground(.regularMaterial)
    }

    private var eventPicker: some View {
        Button {
            choosingEvent = true
        } label: {
            LabeledContent(language.text("项目", "Event")) {
                HStack(spacing: 6) {
                    Text(RelayProject.eventTitle(event, in: language, showsIcon: false))
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.text("项目", "Event"))
        .accessibilityValue(ScrambleCatalog.title(event, in: language))
        .accessibilityIdentifier("relay.event")
        .popover(isPresented: $choosingEvent) {
            EventSelectionPanel(selectedEvent: event, language: language, modePrefix: "relay.event") { _, id in
                event = id
                choosingEvent = false
            }
        }
    }
}

private struct RelayRangePicker: View {
    let language: AppLanguage
    @Binding var selection: ClosedRange<Int>?
    @AppStorage(TimerModel.hapticsKey) private var haptics = true

    var body: some View {
        HStack(spacing: 0) {
            ForEach(2...7, id: \.self) { size in
                let selected = selection?.contains(size) == true
                Button {
                    select(size)
                } label: {
                    Image("Event-\(size * 111)")
                        .resizable().scaledToFit().frame(width: 28, height: 28)
                        .foregroundStyle(selected ? Color.primary : Color.secondary.opacity(0.7))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("%@ 阶", "%1$@×%1$@", "\(size)"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("relay.size.\(size)")
            }
        }
        .background {
            if let selection {
                GeometryReader { proxy in
                    let width = proxy.size.width / 6
                    Capsule()
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: width * CGFloat(selection.count))
                        .offset(x: width * CGFloat(selection.lowerBound - 2))
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection) { _, _ in haptics }
    }

    private func select(_ size: Int) {
        if let selection, selection.count == 1 {
            let first = selection.lowerBound
            self.selection = min(first, size)...max(first, size)
        } else {
            selection = size...size
        }
    }
}

@MainActor @Observable
final class RelayScrambles {
    private(set) var project: RelayProject

    func resize(_ count: Int) {
        guard case .repeated("333bld", _) = project, MultiBlind.counts.contains(count) else { return }
        project = .repeated("333bld", count)
        algorithms = algorithms.filter { $0.key < count }
        failures = failures.filter { $0 < count }
        requested.removeAll { $0 >= count }
        if let position, position >= count { self.position = count - 1 }
        preload()
    }

    let id = UUID()
    private let generate: @Sendable (String) async throws -> String
    private(set) var algorithms: [Int: String] = [:]
    private(set) var failures: Set<Int> = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var requested: [Int] = []
    var position: Int?

    init(project: RelayProject, generate: @escaping @Sendable (String) async throws -> String = Engine.algorithm) {
        self.project = project
        self.generate = generate
    }

    convenience init?(solve: Solve) {
        guard let project = solve.multiBlind?.project ?? RelayProject.from(eventID: solve.event) else { return nil }
        self.init(project: project)
        let rows = solve.batchText.components(separatedBy: "\n\n")
        guard rows.count == count else { return nil }
        algorithms = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($0.offset, $0.element) })
    }

    var savedText: String? {
        guard algorithms.count == count else { return nil }
        return (0..<count).compactMap { algorithms[$0] }.joined(separator: "\n\n")
    }

    var count: Int {
        switch project {
        case let .interval(start, end): end - start + 1
        case let .repeated(_, count): count
        }
    }

    func event(at index: Int) -> String {
        switch project {
        case let .interval(start, _): String(repeating: String(start + index), count: 3)
        case let .repeated(event, _): event
        }
    }

    // One worker per batch. Visible rows jump ahead of the remaining background work.
    @discardableResult
    func preload() -> Task<Void, Never> {
        if let worker { return worker }
        let task = Task { [weak self] in
            while !Task.isCancelled, let self, let index = self.nextIndex() {
                do {
                    let algorithm = try await self.generate(self.event(at: index))
                    guard !Task.isCancelled else { return }
                    guard index < self.count else { continue }
                    self.algorithms[index] = algorithm
                } catch {
                    guard !Task.isCancelled else { return }
                    if index < self.count { self.failures.insert(index) }
                }
            }
            self?.worker = nil
        }
        worker = task
        return task
    }

    private func nextIndex() -> Int? {
        while !requested.isEmpty {
            let index = requested.removeFirst()
            if algorithms[index] == nil && !failures.contains(index) { return index }
        }
        return (0..<count).first { algorithms[$0] == nil && !failures.contains($0) }
    }

    func prioritize(_ index: Int) {
        guard (0..<count).contains(index), algorithms[index] == nil, !requested.contains(index) else { return }
        requested.append(index)
    }

    func retry(_ index: Int) {
        failures.remove(index)
        prioritize(index)
        preload()
    }

    func complete(retryFailures: Bool) async -> String? {
        if retryFailures { failures.removeAll() }
        await preload().value
        return savedText
    }

    func cancel() {
        worker?.cancel()
    }
}

struct RelayScrambleButton: View {
    static let minimumSide: CGFloat = 82

    @Environment(\.locale) private var locale
    var expandedCount: Int?
    var multiBlindCount: Int?
    let action: () -> Void
    private let colors: [Color] = [.green, .orange, .blue, .red, .white, .yellow, .blue, .green, .red]

    private var cubes: some View {
        ZStack {
            ForEach(0..<3) { layer in
                Grid(horizontalSpacing: 1, verticalSpacing: 1) {
                    ForEach(0..<3) { row in
                        GridRow {
                            ForEach(0..<3) { column in
                                RoundedRectangle(cornerRadius: 1.2)
                                    .fill(colors[row * 3 + column])
                                    .frame(width: 7, height: 7)
                            }
                        }
                    }
                }
                .opacity(layer == 2 ? 1 : 0.5)
                .padding(4)
                .background(.white, in: RoundedRectangle(cornerRadius: 7))
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                .rotationEffect(.degrees(Double(layer - 2) * 9))
                .offset(x: CGFloat(layer - 1) * 6, y: CGFloat(layer - 1) * 3)
            }
        }
        .frame(width: 48, height: 40)
        .accessibilityHidden(true)
    }

    var body: some View {
        let language = locale.appLanguage
        let title = language.text("查看打乱", "Scrambles")
        Button(action: action) {
            Group {
                if let expandedCount {
                    HStack(spacing: 10) {
                        cubes
                        Text(title).font(.body.weight(.medium))
                        Spacer(minLength: 4)
                        Text(language.text("%@ 条", "%@", "\(expandedCount)"))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 70)
                } else {
                    VStack(spacing: 4) {
                        cubes
                        Text(title).font(.footnote.weight(.medium))
                    }
                    .frame(minWidth: Self.minimumSide, minHeight: Self.minimumSide)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 25))
        .accessibilityLabel(title)
        .accessibilityValue((expandedCount ?? multiBlindCount).map { language.text("%@ 条", "%@", "\($0)") } ?? "")
        .accessibilityIdentifier("timer.relay-scrambles")
    }
}

struct RelayScrambleSheet: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    let batch: RelayScrambles
    var attempts: Binding<Int>?
    @ScaledMetric(relativeTo: .body) private var formulaSize: CGFloat = 17
    private var language: AppLanguage { locale.appLanguage }

    var body: some View {
        VStack(spacing: 0) {
            Text(language.text("打乱列表", "Scrambles"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: 60)
                .overlay(alignment: .trailing) {
                    Button(language.text("完成", "Done")) { dismiss() }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .accessibilityIdentifier("relay.scrambles.done")
                        .padding(.trailing, 16)
                }
                .padding(.top, 6)
            if let attempts {
                HStack {
                    Text(language.text("尝试数量", "Cubes attempted"))
                    Spacer()
                    CubeCountControl(count: attempts, range: MultiBlind.counts)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                Divider().padding(.horizontal, 20)
            }
            GeometryReader { geometry in
                let inset: CGFloat = 20
                let width = max(1, geometry.size.width - 2 * inset)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(0..<batch.count, id: \.self) { index in
                                row(index, width: width)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, inset)
                    }
                    .onAppear {
                        if let position = batch.position {
                            proxy.scrollTo(position, anchor: .top)
                        }
                    }
                    .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.4) { visible in
                        guard let first = visible.min() else { return }
                        batch.position = visible.contains(batch.count - 1) ? batch.count - 1 : first
                    }
                }
            }
        }
    }

    struct RowMetrics {
        let horizontal: Bool
        let diagramWidth: CGFloat
        let textWidth: CGFloat
        static let columnSpacing: CGFloat = 20

        init(width: CGFloat, isMegaminx: Bool = false) {
            horizontal = width >= 500
            if horizontal {
                // Reserve space for ten moves and U' at 13 pt before sizing the diagram.
                let minimumTextWidth: CGFloat = isMegaminx ? 344 : 0
                diagramWidth = min(240, width * 0.4, width - Self.columnSpacing - minimumTextWidth)
                textWidth = width - diagramWidth - Self.columnSpacing
            } else {
                // Match the timer footer after its extra 4 pt inset on each side.
                let footer = max(0, width - 20)
                diagramWidth = footer - min(144, footer * 0.46)
                textWidth = width
            }
        }
    }

    private func row(_ index: Int, width: CGFloat) -> some View {
        let isMegaminx = batch.event(at: index) == "minx"
        let metrics = RowMetrics(width: width, isMegaminx: isMegaminx)
        let layout = metrics.horizontal
            ? AnyLayout(HStackLayout(spacing: RowMetrics.columnSpacing))
            : AnyLayout(VStackLayout(spacing: 14))
        let algorithm = batch.algorithms[index]
        return VStack(spacing: 0) {
            layout {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        if case .interval = batch.project {
                            Text(ScrambleCatalog.title(batch.event(at: index), in: language))
                                .font(.subheadline.weight(.semibold))
                                .accessibilityIdentifier("relay.scramble-title.\(index)")
                        }
                        Text("\(index + 1) / \(batch.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if let algorithm {
                        formula(algorithm, width: metrics.textWidth, isMegaminx: isMegaminx)
                            .lineSpacing(3)
                            .fixedSize(horizontal: isMegaminx, vertical: true)
                            .accessibilityIdentifier("relay.scramble.\(index)")
                    } else if batch.failures.contains(index) {
                        Button(language.text("生成失败，点按重试", "Generation failed. Tap to retry.")) {
                            batch.retry(index)
                        }
                    } else {
                        ProgressView()
                    }
                }
                .frame(width: metrics.textWidth, alignment: .leading)
                if let algorithm {
                    RelayScrambleDiagram(event: batch.event(at: index), algorithm: algorithm, index: index)
                        .frame(width: metrics.diagramWidth, height: min(180, metrics.diagramWidth * 0.75))
                }
            }
            .frame(width: width, alignment: .leading)
            .frame(minHeight: metrics.horizontal ? 150 : 210)
            .padding(.vertical, 14)
            if index < batch.count - 1 { Divider() }
        }
        .onAppear { batch.prioritize(index) }
    }

    private func formula(_ algorithm: String, width: CGFloat, isMegaminx: Bool) -> some View {
        let preferredSize = formulaSize * (14.0 / 17)
        let size: CGFloat
        let text: String
        if isMegaminx {
            size = AppTypography.scrambleFontSize(for: algorithm, preferredSize: preferredSize, width: width)
            text = algorithm
        } else {
            size = wrappedFontSize(for: algorithm, width: width)
            let font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
            let advance = ("R" as NSString).size(withAttributes: [.font: font]).width
            text = Self.wrappedFormula(algorithm, columns: max(1, Int((width - 2) / advance)))
        }
        return Text(text)
            .font(.system(size: size, design: .monospaced))
            .accessibilityLabel(algorithm)
    }

    private func wrappedFontSize(for algorithm: String, width: CGFloat) -> CGFloat {
        // Aim for four lines, then let longer formulas grow vertically.
        let font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)
        let length = (algorithm.replacingOccurrences(of: "\n", with: " ") as NSString)
            .size(withAttributes: [.font: font]).width
        return formulaSize * min(1, max(14.0 / 17, 4 * width / max(1, length)))
    }

    // Keep moves like R++ intact while retaining the generator's row breaks.
    static func wrappedFormula(_ algorithm: String, columns: Int) -> String {
        var lines: [String] = []
        for row in algorithm.split(separator: "\n") {
            var line = ""
            for move in row.split(separator: " ") {
                if !line.isEmpty && line.count + 1 + move.count > columns {
                    lines.append(line)
                    line = ""
                }
                if !line.isEmpty { line += " " }
                line += move
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}

private struct RelayScrambleDiagram: View {
    @Environment(\.locale) private var locale
    let event: String
    let algorithm: String
    let index: Int
    @State private var scramble: Scramble?
    @State private var failed = false
    @State private var result: SVGView.RenderResult?
    @State private var attempt = 0

    var body: some View {
        let language = locale.appLanguage
        ZStack {
            if let scramble {
                SVGView(event: event, request: .init(scramble), nextRequest: nil, alignment: .center, renderResult: $result, source: .relay)
                    .id(attempt)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if result?.isDisplayed == true {
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel(language.text("打乱状态图", "Scramble diagram"))
                    .accessibilityIdentifier("relay.diagram.\(index)")
            } else if result == nil && !failed {
                ProgressView()
            } else {
                Button(language.text("打乱图加载失败，点按重试", "Diagram failed to load. Tap to retry.")) {
                    result = nil
                    attempt += 1
                }
            }
        }
        .task(id: attempt) {
            guard scramble == nil else { return }
            failed = false
            do {
                let svg = try await Engine.diagram(event: event, algorithm: algorithm)
                guard !Task.isCancelled else { return }
                scramble = Scramble(algorithm: algorithm, svg: svg)
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
