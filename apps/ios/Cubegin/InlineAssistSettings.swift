import SwiftUI

struct InlineAssistSelection: Codable, Equatable {
    var methodID: String?
    var order: [String]
    var selected: Set<String>
    var bottomFace: String?
    private var faceColors: Bool?

    var useFaceColors: Bool {
        get { faceColors ?? false }
        set { faceColors = newValue }
    }

    struct Target: Equatable {
        let id: String
        let label: String
    }

    static func key(_ event: String) -> String {
#if DEBUG
        if let session = ProcessInfo.processInfo.environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil {
            return "inlineAssist.\(session).\(event)"
        }
#endif
        return "inlineAssist." + event
    }

    init(event: String, saved: String = "") {
        let faces: [String] = switch event {
        case "pyram": ["D", "L", "R", "F"]
        case "skewb": ["U", "R", "F", "D", "L", "B"]
        case "sq1": []
        default: ["D", "U", "L", "R", "F", "B"]
        }
        order = faces
        selected = Set(faces)
        guard let value = try? JSONDecoder().decode(Self.self, from: Data(saved.utf8)),
              value.order.sorted() == faces.sorted(), value.selected.isSubset(of: faces),
              value.canSave else { return }
        self = value
        methodID = AssistMethod.inlineMethods(for: event)?.first { $0.rawValue == value.methodID }?.rawValue
    }

    var method: AssistMethod? { methodID.flatMap(AssistMethod.init(rawValue:)) }
    var usesBottomFace: Bool { method == .eoline || method == .eofc || method == .rouxFirst }
    var bottom: String { bottomFace.flatMap { order.contains($0) ? $0 : nil } ?? "D" }

    var targets: [Target] {
        guard usesBottomFace else {
            return order.filter(selected.contains).map { Target(id: $0, label: $0) }
        }
        if method == .rouxFirst {
            return [Target(id: "bottom:" + bottom, label: bottom)]
        }
        // Keep the solver's two axes in setup rotation order for each bottom face.
        let axes: [String] = switch bottom {
        case "L", "R": ["FB", "UD"]
        case "F", "B": ["UD", "LR"]
        default: ["FB", "LR"]
        }
        return axes.map { axis in
            let id = method == .eoline
                ? axis.map { bottom + String($0) }.joined(separator: " ")
                : "\(bottom)(\(axis))"
            return Target(id: id, label: axis)
        }
    }

    var canSave: Bool { method == nil || usesBottomFace || order.isEmpty || !selected.isEmpty }

    var encoded: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func summary(_ language: AppLanguage) -> String {
        guard let method else { return language.text("关闭", "Off") }
        let name = method.title(in: language)
        guard !order.isEmpty else { return name }
        if usesBottomFace { return name + " · " + bottom }
        let count = selected.count
        let detail = count == 1 ? targets[0].label : language.text("%@ 向", "%@ faces", String(count))
        return name + " · " + detail
    }
}

struct InlineAssistLayout<Formula: View>: View {
    let event: String
    let scramble: Scramble
    let availableHeight: CGFloat?
    let formula: Formula
    @AppStorage private var saved: String

    init(event: String, scramble: Scramble, availableHeight: CGFloat?, @ViewBuilder formula: () -> Formula) {
        self.event = event
        self.scramble = scramble
        self.availableHeight = availableHeight
        self.formula = formula()
        _saved = AppStorage(wrappedValue: "", InlineAssistSelection.key(event))
    }

    var body: some View {
        let selection = InlineAssistSelection(event: event, saved: saved)
        VStack(spacing: 0) {
            if selection.method != nil, availableHeight != nil {
                // Share spare height with the gap so the scramble stays clear of the toolbar.
                Spacer(minLength: 0)
                    .frame(maxHeight: 16)
                    .layoutPriority(-2)
            }
            formula
            if let method = selection.method {
                // Keep the selectable scramble's accessibility frame clear of the hints in compact layouts.
                let singleColumn = method.usesSingleColumn
                let minimumGap: CGFloat = singleColumn && (availableHeight == nil || method == .rouxFirst) ? 16 : 0
                let maximumGap: CGFloat = availableHeight == nil ? (singleColumn ? 20 : 16) : 52
                Spacer(minLength: minimumGap)
                    .frame(minHeight: minimumGap, maxHeight: maximumGap)
                    .layoutPriority(-1)
                InlineAssistView(scramble: scramble, event: event, method: method,
                                 targets: selection.targets, useFaceColors: selection.useFaceColors && !selection.usesBottomFace,
                                 availableHeight: availableHeight)
                    .id(scramble.id)
            }
        }
    }
}

struct InlineAssistSettings: View {
    @Environment(\.locale) private var locale
    private var language: AppLanguage { locale.appLanguage }

    var body: some View {
        Form {
            CardSection {
                ForEach(ScrambleCatalog.standard) { event in
                    if let methods = AssistMethod.inlineMethods(for: event.id) {
                        InlineEventRow(event: event, methods: methods)
                    }
                }
            } header: {
                EmptyView()
            } footer: {
                Text(language.text("在计时页的打乱公式下方显示辅助公式。", "Show hints below the scramble on the timer screen."))
            }
        }
        .contentMargins(.top, 12, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(language.text("随打乱显示", "With scramble"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct InlineEventRow: View {
    let event: ScrambleChoice
    let methods: [AssistMethod]
    @AppStorage private var saved: String
    @Environment(\.locale) private var locale
    @State private var editing = false

    init(event: ScrambleChoice, methods: [AssistMethod]) {
        self.event = event
        self.methods = methods
        _saved = AppStorage(wrappedValue: "", InlineAssistSelection.key(event.id))
    }

    var body: some View {
        let selection = InlineAssistSelection(event: event.id, saved: saved)
        let language = locale.appLanguage
        Button { editing = true } label: {
            settingsLinkLabel(event.title(in: language), detail: selection.summary(language))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("inline.event." + event.id)
        .sheet(isPresented: $editing) {
            NavigationStack {
                InlineAssistEditor(event: event, methods: methods, draft: selection) {
                    var value = $0
                    if value.selected.isEmpty {
                        value.selected = selection.selected
                    }
                    saved = value.encoded
                }
            }
        }
    }
}

private struct InlineAssistEditor: View {
    @Environment(\.puzzlePalettes) private var palettes
    let event: ScrambleChoice
    let methods: [AssistMethod]
    @State var draft: InlineAssistSelection
    let save: (InlineAssistSelection) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    private var language: AppLanguage { locale.appLanguage }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(language.text("解法", "Method"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.appSecondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                VStack(spacing: 0) {
                    methodRow(nil)
                    ForEach(methods) { method in
                        Divider()
                        methodRow(method)
                    }
                }
                .padding(.horizontal, 16)
                .background(.background, in: RoundedRectangle(cornerRadius: 24))

                if draft.method != nil && !draft.order.isEmpty {
                    HStack {
                        Text(draft.usesBottomFace ? language.text("底色", "Bottom color") : language.text("显示方向", "Faces"))
                            .fontWeight(.semibold)
                            .foregroundStyle(.appSecondary)
                        Spacer()
                        if !draft.usesBottomFace {
                            let all = draft.selected.count == draft.order.count
                            Button(all ? language.text("取消全选", "Deselect All") : language.text("全选", "Select All")) {
                                draft.selected = all ? [] : Set(draft.order)
                            }
                            .accessibilityIdentifier("inline.all")
                        }
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: draft.order.count / 2)
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(draft.order, id: \.self) { face in
                            directionButton(face)
                        }
                    }
                    .padding(.vertical, 3)

                    if !draft.usesBottomFace {
                        Toggle(language.text("用颜色标记方向", "Use face colors"), isOn: $draft.useFaceColors)
                            .frame(minHeight: 52)
                            .padding(.horizontal, 16)
                            .background(.background, in: RoundedRectangle(cornerRadius: 24))
                            .padding(.top, 12)
                            .accessibilityIdentifier("inline.faceColors")
                    }
                }
            }
            .padding(16)
        }
        .background { AppBackground() }
        .navigationTitle(event.title(in: language))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(language.text("取消", "Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(language.text("完成", "Done")) {
                    save(draft)
                    dismiss()
                }
                .disabled(!draft.canSave)
                .accessibilityIdentifier("inline.done")
            }
        }
    }

    private func methodRow(_ method: AssistMethod?) -> some View {
        let active = draft.method == method
        return HStack(spacing: 0) {
            Button { draft.methodID = method?.rawValue } label: {
                Text(method?.title(in: language) ?? language.text("关闭", "Off"))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("inline.method." + (method?.rawValue ?? "off"))
            .accessibilityAddTraits(active ? .isSelected : [])
            if let method { AssistInfoButton(method: method) }
            HStack {
                Spacer()
                if active { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .onTapGesture { draft.methodID = method?.rawValue }
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 2)
    }

    @ViewBuilder private func directionButton(_ face: String) -> some View {
        let selected = draft.usesBottomFace ? draft.bottom == face : draft.selected.contains(face)
        let faceColor = palettes.faceColor(face, event: event.id)
        let isWhite = faceColor == Color(.sRGB, red: 1, green: 1, blue: 1)
        let color = isWhite ? Color(red: 0.72, green: 0.79, blue: 0.90) : faceColor
        let opacity = isWhite ? (selected ? 0.28 : 0.08) : (selected ? 0.36 : 0.10)
        let button = Button {
            if draft.usesBottomFace {
                draft.bottomFace = face
            } else if selected {
                draft.selected.remove(face)
            } else {
                draft.selected.insert(face)
            }
        } label: {
            Text(face)
                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                .foregroundStyle(selected ? .appPrimary : .appSecondary)
                .averageResultTileStyle(highlightColor: color, highlightOpacity: opacity)
                .overlay {
                    if selected {
                        AverageSolveTile.shape.strokeBorder(color.opacity(isWhite ? 0.42 : 0.22), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("inline.face." + face)
        if draft.usesBottomFace {
            button
        } else {
            button
                .accessibilityAction(named: language.text("上移", "Move up")) { move(face, by: -1) }
                .accessibilityAction(named: language.text("下移", "Move down")) { move(face, by: 1) }
                .draggable(face)
                .dropDestination(for: String.self, isEnabled: true) { items, _ in
                    guard let source = items.first, let from = draft.order.firstIndex(of: source),
                          let to = draft.order.firstIndex(of: face), from != to else { return }
                    withAnimation(.snappy) {
                        draft.order.move(fromOffsets: IndexSet(integer: from), toOffset: from < to ? to + 1 : to)
                    }
                }
        }
    }

    // Use the same orientation as each puzzle’s scramble diagram.
    private func move(_ face: String, by offset: Int) {
        guard let index = draft.order.firstIndex(of: face), draft.order.indices.contains(index + offset) else { return }
        draft.order.swapAt(index, index + offset)
    }
}
