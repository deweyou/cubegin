import Photos
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct SolveSharePresentation: View {
    let solve: Solve
    let resultsPersistence: ResultsPersistence
    @State private var isPersonalBest: Bool?

    var body: some View {
        if let isPersonalBest {
            SolveShareView(solve: solve, isPersonalBest: isPersonalBest)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task {
                    let reader = resultsPersistence.reader(for: ResultsGroupKey(solve))
                    do {
                        let page = try await reader.page(offset: 0, limit: 0, includesDNF: false)
                        guard !Task.isCancelled else { return }
                        isPersonalBest = page.bestID == solve.id
                    } catch {
                        guard !Task.isCancelled else { return }
                        AppTelemetry.record(.loadResults, .readFailed, impact: .degraded)
                        isPersonalBest = false
                    }
                }
        }
    }
}

struct AverageSharePresentation: View {
    let average: AverageSolveDetails
    let resultsPersistence: ResultsPersistence
    @State private var isPersonalBest: Bool?

    var body: some View {
        if let isPersonalBest {
            SolveShareView(average: average, isPersonalBest: isPersonalBest)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task {
                    guard average.summary.mean != nil else {
                        isPersonalBest = false
                        return
                    }
                    let reader = resultsPersistence.reader(for: ResultsGroupKey(average.solves[0]))
                    do {
                        let scores = try await reader.averageTimesWithIDs()
                        let extremes = await average.kind.rollingExtremes(scores.map(\.time), includesDNF: false)
                        try Task.checkCancellation()
                        guard let best = extremes.best, scores[best].id == average.id else {
                            isPersonalBest = false
                            return
                        }
                        isPersonalBest = zip(average.solves, scores[best...]).allSatisfy { solve, score in
                            solve.id == score.id && solve.resultSeconds == score.time
                        }
                    } catch is CancellationError {
                        return
                    } catch {
                        guard !Task.isCancelled else { return }
                        AppTelemetry.record(.loadResults, .readFailed, impact: .degraded)
                        isPersonalBest = false
                    }
                }
        }
    }
}

struct StatisticsShareRequest: Identifiable {
    let id = UUID()
    let event: String
    let group: String
    let solves: [Solve]
    let filters: ResultsChartFilters
}

struct StatisticsSharePresentation: View {
    let request: StatisticsShareRequest
    let hasCoverStatusColumn: Bool
    @State private var report: StatisticsShareReport?

    var body: some View {
        if let report {
            SolveShareView(statistics: report, hasCoverStatusColumn: hasCoverStatusColumn)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task {
                    guard let latestSolve = request.solves.first else { return }
                    if request.event == MultiBlind.event {
                        let stats = MultiBlindStatistics(valid: request.solves.compactMap(MultiBlind.Entry.init),
                                                         total: request.solves.count)
                        report = StatisticsShareReport(event: request.event, group: request.group,
                                                       latestSolveDate: latestSolve.date, content: .multiBlind(stats))
                        return
                    }
                    let summary = ResultsStatisticsSummary(solves: request.solves)
                    async let charts = ResultsCharts.shareCharts(solves: request.solves, filters: request.filters)
                    guard let best = try? await summary.bestScores(solves: request.solves) else { return }
                    let preparedCharts = await charts
                    guard !Task.isCancelled else { return }
                    report = StatisticsShareReport(
                        event: request.event, group: request.group,
                        latestSolveDate: latestSolve.date,
                        content: .timed(.init(
                            count: "\(summary.validCount) / \(request.solves.count)",
                            mean: summary.mean, fastest: summary.fastest, slowest: summary.slowest,
                            averages: summary.kinds.map { kind in
                                .init(kind: kind, current: ResultsStatisticsSummary.averageText(kind, window: request.solves.prefix(kind.count)),
                                      best: best[kind] ?? "DNF")
                            },
                            charts: preparedCharts
                        ))
                    )
                }
        }
    }
}

struct StatisticsShareReport {
    struct Average {
        let kind: SolveAverage
        let current: String
        let best: String
    }

    let event: String
    let group: String
    let latestSolveDate: Date
    let content: Content

    enum Content {
        case timed(Timed)
        case multiBlind(MultiBlindStatistics)
    }

    struct Timed {
        let count: String
        let mean: String
        let fastest: String
        let slowest: String
        let averages: [Average]
        let charts: StatisticsShareCharts
    }
}

struct SolveShareView: View {
    @Environment(\.buttonColors) private var colors
    @Environment(\.appSecondary) private var appSecondary
    private enum Result {
        case single(Solve, isPersonalBest: Bool)
        case average(AverageSolveDetails, isPersonalBest: Bool)
        case statistics(StatisticsShareReport)
    }
    private let result: Result

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.locale) private var locale
    @State private var showsScramble = false
    @State private var showsSolveList = true
    @State private var showsTrend = true
    @State private var showsDistribution = true
    @Environment(\.puzzlePalettes) private var palettes
    private var palette: PuzzlePalette? { singleSolve.flatMap { palettes.palette(for: $0.event) } }
    @State private var diagramSVG: String?
    @State private var diagram: UIImage?
    @State private var export: Export?
    @State private var failed = false
    @State private var attempt = 0
    @State private var exportID = UUID()
    @State private var isSaving = false
    @State private var saveMessage: String?

    init(solve: Solve, isPersonalBest: Bool, showsScramble: Bool = false) {
        result = .single(solve, isPersonalBest: isPersonalBest)
        _showsScramble = State(initialValue: showsScramble)
    }

    init(average: AverageSolveDetails, isPersonalBest: Bool) {
        result = .average(average, isPersonalBest: isPersonalBest)
    }

    private var hasCoverStatusColumn = false

    init(statistics: StatisticsShareReport, hasCoverStatusColumn: Bool) {
        self.hasCoverStatusColumn = hasCoverStatusColumn
        result = .statistics(statistics)
    }

    private var language: AppLanguage { locale.appLanguage }
    private func recordedAt(_ date: Date) -> String {
        shareRecordedAt(date, locale: locale)
    }

    private var previewLabel: String {
        switch result {
        case let .single(solve, _): solve.resultText
        case let .average(details, _): details.resultText
        case .statistics: language.text("练习统计", "Practice statistics")
        }
    }

    private var singleSolve: Solve? {
        if case let .single(solve, _) = result { return solve }
        return nil
    }

    private var supportsSolveList: Bool {
        if case let .average(details, _) = result { return details.kind.count <= SolveAverage.ao50.count }
        return false
    }

    private var isStatistics: Bool {
        if case .statistics = result { return true }
        return false
    }

    private var supportsCharts: Bool {
        if case let .statistics(report) = result, case .timed = report.content { return true }
        return false
    }

    private var previewDescription: String {
        switch result {
        case let .single(solve, isPersonalBest):
            return ([ScrambleCatalog.title(solve.event, in: language), recordedAt(solve.date)]
                + (isPersonalBest ? [language.text("个人最佳", "Personal Best")] : [])).joined(separator: ", ")
        case let .average(details, isPersonalBest):
            let scores = renderRequest.includesSolveList ? details.solves.map(\.resultText) : []
            return ([details.kind.title] + scores + (isPersonalBest ? [language.text("个人最佳", "Personal Best")] : []))
                .joined(separator: ", ")
        case let .statistics(report):
            let title = [ScrambleCatalog.title(report.event, in: language), report.group]
            let date = recordedAt(report.latestSolveDate)
            switch report.content {
            case let .multiBlind(stats):
                let rows = stats.leaders.map { "\($0.rank). \($0.resultText), \($0.score.points)" }
                return (title + [stats.count, stats.score] + rows + [date]).joined(separator: ", ")
            case let .timed(stats):
                let metrics = [stats.count, stats.mean, stats.fastest, stats.slowest, date]
                let charts = [
                    showsTrend ? ResultsChartMode.trend.title(language) : nil,
                    showsDistribution ? ResultsChartMode.distribution.title(language) : nil
                ].compactMap { $0 }
                return (title + metrics + charts).joined(separator: ", ")
            }
        }
    }
    private var exportFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(exportID.uuidString, isDirectory: true)
    }
    private var renderRequest: RenderRequest {
        RenderRequest(includesScramble: showsScramble, hasDiagram: showsScramble && diagram != nil,
                      includesSolveList: supportsSolveList && showsSolveList,
                      includesTrend: supportsCharts && showsTrend, includesDistribution: supportsCharts && showsDistribution,
                      attempt: attempt, colorScheme: colorScheme)
    }
    private var shareSource: ShareSource {
        switch result {
        case .single: .single
        case .average: .average
        case .statistics: .statistics
        }
    }

    private var currentExport: Export? { export?.request == renderRequest ? export : nil }

    var body: some View {
        let alignsToSheet = isStatistics && (UIDevice.current.userInterfaceIdiom == .pad || DuoDisplay.matchesDeviceModel)
        NavigationStack {
            Group {
                if hasCoverStatusColumn {
                    preview
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottomTrailing) {
                            controls
                                // Fit the 56pt large controls to the 52pt rail, including their icons.
                                .scaleEffect(52.0 / 56, anchor: .bottom)
                                // The sheet starts 8pt inside the screen edge. Center the rail 48pt in.
                                .frame(width: 2 * (48 - 8))
                                .padding(.bottom, ContentView.landscapeBottomInset)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .ignoresSafeArea(.container, edges: .trailing)
                        }
                } else {
                    VStack(spacing: 8) {
                        preview.frame(maxWidth: 360)
                        controls
                    }
                    .frame(maxWidth: alignsToSheet ? .infinity : 360)
                    .padding(.horizontal, alignsToSheet ? 12 : 20)
                    .padding(.top, 8)
                    .padding(.bottom, alignsToSheet ? 14 : 8)
                    .ignoresSafeArea(.container, edges: alignsToSheet ? .bottom : [])
                }
            }
            .frame(maxWidth: .infinity)
            .appBackground()
            .navigationTitle(hasCoverStatusColumn ? "" : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if hasCoverStatusColumn {
                    ToolbarItem(placement: .principal) {
                        Text(title).font(.headline)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("关闭", "Close")) { dismiss() }
                }
            }
            .alert(saveMessage ?? "", isPresented: Binding(
                get: { saveMessage != nil },
                set: { if !$0 { saveMessage = nil } }
            )) {
                Button(language.text("好", "OK"), role: .cancel) { saveMessage = nil }
            }
        }
        .background(alignment: .topLeading) {
            if showsScramble, diagram == nil, let diagramSVG {
                ShareDiagramSnapshot(svg: diagramSVG) { result in
                    guard showsScramble else { return }
                    if let result {
                        diagram = result
                    } else {
                        failed = true
                    }
                }
                .id(attempt)
                .frame(width: ShareDiagramSnapshot.width, height: ShareDiagramSnapshot.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .task(id: attempt) {
                    guard (try? await Task.sleep(for: .seconds(8))) != nil, diagram == nil else { return }
                    failed = true
                }
            }
        }
        .onChange(of: palette) {
            diagramSVG = nil
            diagram = nil
            export = nil
            attempt += 1
        }
        .task(id: renderRequest) {
            if let solve = singleSolve, showsScramble, diagram == nil {
                guard diagramSVG == nil else { return }
                failed = false
                do {
                    let svg = try await Engine.diagram(event: solve.event, algorithm: solve.scramble)
                    try Task.checkCancellation()
                    diagramSVG = palette?.applying(to: svg) ?? svg
                } catch is CancellationError {
                    return
                } catch {
                    failed = true
                }
            } else {
                guard !Task.isCancelled else { return }
                render()
            }
        }
        .onDisappear { try? FileManager.default.removeItem(at: exportFolder) }
    }

    private var preview: some View {
        GeometryReader { geometry in
            Group {
                if failed {
                    VStack(spacing: 8) {
                        Text(language.text("没能生成图片", "Could not generate image"))
                            .foregroundStyle(.appSecondary)
                        Button(language.text("重试", "Retry")) {
                            failed = false
                            attempt += 1
                        }
                    }
                } else if let currentExport, geometry.size.width > 0, geometry.size.height > 0 {
                    let size = currentExport.image.size
                    let fit = min(geometry.size.width / size.width, geometry.size.height / size.height)
                    Image(uiImage: currentExport.image)
                        .resizable()
                        .frame(width: size.width * fit, height: size.height * fit)
                        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                        .accessibilityLabel(previewLabel)
                        .accessibilityValue(previewDescription)
                        .accessibilityIdentifier("solve-share.preview")
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var title: String {
        isStatistics ? language.text("分享统计", "Share statistics") : language.text("分享成绩", "Share result")
    }

    private var actionSize: ControlSize {
        !hasCoverStatusColumn && verticalSizeClass == .compact ? .regular : .large
    }

    private var controls: some View {
        let layout = hasCoverStatusColumn ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if let solve = singleSolve, solve.multiBlind == nil, RelayProject.from(eventID: solve.event) == nil, !solve.scramble.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                visibilityButton(language.text("显示打乱", "Show scramble"), icon: NavigationIcons.shareScramble, isOn: $showsScramble)
                    .accessibilityIdentifier("solve-share.scramble")
            } else if supportsSolveList {
                visibilityButton(language.text("显示成绩列表", "Show solve list"), icon: NavigationIcons.shareSolveList, isOn: $showsSolveList)
                    .accessibilityIdentifier("solve-share.solve-list")
            } else if supportsCharts {
                visibilityButton(language.text("显示趋势", "Show trend"),
                                 icon: NavigationIcons.shareTrend, isOn: $showsTrend)
                    .accessibilityIdentifier("statistics-share.trend")
                visibilityButton(language.text("显示时间分布", "Show time distribution"),
                                 icon: NavigationIcons.shareDistribution, isOn: $showsDistribution)
                    .accessibilityIdentifier("statistics-share.distribution")
            }
            if !hasCoverStatusColumn { Spacer(minLength: 0) }

            Button {
                guard let currentExport, !isSaving else { return }
                isSaving = true
                Task { await saveImage(currentExport) }
            } label: {
                actionIcon(NavigationIcons.saveShareImage, verticalOffset: -1)
            }
            .buttonStyle(.glass)
            .disabled(currentExport == nil || isSaving)
            .accessibilityLabel(language.text("保存图片", "Save image"))
            .accessibilityIdentifier("solve-share.save")

            Group {
                if let currentExport {
                    ShareLink(item: currentExport.url) { shareIcon }
                        .simultaneousGesture(TapGesture().onEnded {
                            AppTelemetry.record(.featureUsed(.shareRequested(shareSource)))
                        })
                } else {
                    Button(action: {}) { shareIcon }
                        .disabled(true)
                }
            }
            .buttonStyle(.glassProminent)
            .tint(colors.fill)
            .foregroundStyle(colors.label)
            .accessibilityLabel(language.text("分享图片", "Share image"))
            .accessibilityIdentifier("solve-share.export")
        }
        .buttonBorderShape(.circle)
        .controlSize(actionSize)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func visibilityButton(_ title: String, icon: UIImage, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            actionIcon(icon)
        }
        .buttonStyle(.glass)
        .tint(isOn.wrappedValue ? Color.accentColor : appSecondary)
        .accessibilityLabel(title)
        .accessibilityValue(isOn.wrappedValue ? language.text("开", "On") : language.text("关", "Off"))
    }

    private var shareIcon: some View {
        actionIcon(NavigationIcons.solveDetailShare, verticalOffset: -2)
    }

    private func actionIcon(_ image: UIImage, verticalOffset: CGFloat = 0) -> some View {
        let side: CGFloat = actionSize == .large ? 26 : 20
        return Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .offset(y: verticalOffset * side / max(1, image.size.width))
    }

    private func saveImage(_ export: Export) async {
        defer { isSaving = false }
        let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard authorization == .authorized else {
            saveMessage = language.text("请在系统设置中允许 Cubegin 添加照片", "Allow Cubegin to add photos in Settings")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable [png = export.png] in
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = UTType.png.identifier
                request.addResource(with: .photo, data: png, options: options)
            }
            AppTelemetry.record(.featureUsed(.imageSaved(shareSource)))
            saveMessage = language.text("已保存到照片", "Saved to Photos")
        } catch {
            saveMessage = language.text("没能保存图片，请重试", "Could not save image. Try again.")
        }
    }

    @ViewBuilder private func card(for request: RenderRequest) -> some View {
        switch result {
        case let .single(solve, isPersonalBest):
            SolveShareCard(solve: solve, language: language, isPersonalBest: isPersonalBest,
                           recordedAt: recordedAt(solve.date), diagram: request.includesScramble ? diagram : nil)
        case let .average(details, isPersonalBest):
            AverageShareCard(details: details, language: language, isPersonalBest: isPersonalBest,
                             recordedAt: recordedAt(details.solves[0].date),
                             showsSolveList: request.includesSolveList)
        case let .statistics(report):
            StatisticsShareCard(report: report, language: language, recordedAt: recordedAt(report.latestSolveDate),
                                showsTrend: request.includesTrend, showsDistribution: request.includesDistribution)
        }
    }

    private func render() {
        let request = renderRequest
        let renderer = ImageRenderer(content: card(for: request)
            .environment(\.colorScheme, request.colorScheme)
            .environment(\.locale, locale))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage, let png = image.pngData() else {
            failed = true
            return
        }
        do {
            try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
            let url = exportFolder.appendingPathComponent(exportFilename)
            try png.write(to: url, options: .atomic)
            export = Export(image: image, url: url, png: png, request: request)
            failed = false
        } catch {
            failed = true
        }
    }

    private var exportFilename: String {
        switch result {
        case .single:
            return showsScramble ? "Cubegin result with scramble.png" : "Cubegin result.png"
        case let .average(details, _):
            return "Cubegin \(details.kind.title).png"
        case .statistics:
            return "Cubegin statistics.png"
        }
    }

    private struct RenderRequest: Equatable {
        let includesScramble: Bool
        let hasDiagram: Bool
        let includesSolveList: Bool
        let includesTrend: Bool
        let includesDistribution: Bool
        let attempt: Int
        let colorScheme: ColorScheme
    }

    private struct Export {
        let image: UIImage
        let url: URL
        let png: Data
        let request: RenderRequest
    }
}

private struct SolveShareCard: View {
    let solve: Solve
    let language: AppLanguage
    let isPersonalBest: Bool
    let recordedAt: String
    let diagram: UIImage?

    var body: some View {
        let medalSpacing: CGFloat = isPersonalBest ? 16 : 0
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                ShareCardHeader(event: solve.event, kind: language.text("单次", "Single"), language: language)
                    .padding(.bottom, medalSpacing)

                VStack(spacing: 6) {
                    if let result = solve.multiBlind {
                        ShareCardScore(resultText: result.ratio, isPersonalBest: isPersonalBest)
                        Text(MultiBlind.time(result.adjusted(solve.seconds)) + " · " + (result.penalty == nil
                            ? language.text("得分 %@", "Points: %@", "\(result.points)") : "DNF"))
                            .font(.title3.monospacedDigit())
                    } else {
                        ShareCardScore(resultText: solve.resultText, isPersonalBest: isPersonalBest)
                    }
                    Text(recordedAt)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .frame(minHeight: diagram == nil ? 292 : 92)

                if let diagram {
                    Divider()
                    scrambleText
                    Image(uiImage: diagram)
                        .resizable()
                        .scaledToFit()
                        .frame(width: ShareDiagramSnapshot.width, height: ShareDiagramSnapshot.height)
                }
            }

            Spacer(minLength: 32 - medalSpacing)
            ShareCardFooter()
        }
        .shareCardCanvas()
    }

    @ViewBuilder private var scrambleText: some View {
        let preferredSize: CGFloat = 13
        let formula = Text(solve.scramble)
            .font(.system(size: preferredSize, design: .monospaced))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        let rows = solve.scramble.split(whereSeparator: \.isNewline)
        if solve.event == "minx", rows.count > 1 {
            // Keep the original formula area's height so the exported card retains its proportions.
            formula.hidden().overlay {
                GeometryReader { geometry in
                    let size = AppTypography.scrambleFontSize(
                        for: solve.scramble, preferredSize: preferredSize, width: geometry.size.width
                    )
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows.indices, id: \.self) { index in
                            Text(rows[index])
                                .font(.system(size: size, design: .monospaced))
                                .lineLimit(1)
                                .fixedSize()
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        } else {
            formula
        }
    }

}

private struct ShareCardScore: View {
    let resultText: String
    let isPersonalBest: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            if isPersonalBest {
                personalBestMedal
                    .padding(.bottom, -4)
            }
            score
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    private var personalBestMedal: some View {
        let gold = RecordCrownRenderer.gold(in: colorScheme)
        return VStack(spacing: -3) {
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(gold)
            Circle()
                .fill(.linearGradient(
                    colors: [Color(red: 1, green: 0.84, blue: 0.49), Color(red: 0.91, green: 0.66, blue: 0.26)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .frame(width: 24, height: 24)
                .overlay {
                    RecordCrownRenderer.crownPath(width: 12, height: 6)
                        .fill(Color(red: 0.43, green: 0.28, blue: 0.08))
                        .frame(width: 12, height: 6)
                }
        }
        .scaleEffect(1.1)
        .offset(y: -4)
        .frame(maxWidth: .infinity)
        .background {
            confetti([
                (0.17, 0.73, 21, .cyan), (0.23, 0.43, 36, .purple),
                (0.30, 0.55, -18, .orange), (0.37, 0.23, 56, .green),
                (0.63, 0.19, -25, .cyan), (0.70, 0.51, -32, .orange),
                (0.77, 0.38, 20, .purple), (0.83, 0.70, 18, .green)
            ])
            .frame(height: 54)
        }
    }

    @ViewBuilder private var score: some View {
        if isPersonalBest {
            HStack(spacing: 6) {
                confetti([(0.35, 0.19, -28, .pink), (0.73, 0.46, 30, .orange), (0.28, 0.78, 43, .blue)])
                    .frame(width: 38, height: 64)
                Text(shareReadout(resultText))
                    .frame(maxWidth: .infinity)
                confetti([(0.52, 0.13, 25, .pink), (0.81, 0.47, -35, .blue), (0.33, 0.83, -24, .cyan)])
                    .frame(width: 38, height: 64)
            }
        } else {
            Text(shareReadout(resultText))
        }
    }

    private func confetti(_ pieces: [(x: CGFloat, y: CGFloat, angle: Double, color: Color)]) -> some View {
        Canvas { context, size in
            let paper = Path(roundedRect: CGRect(x: -3, y: -1.5, width: 6, height: 3), cornerRadius: 1)
            for piece in pieces {
                var layer = context
                layer.translateBy(x: size.width * piece.x, y: size.height * piece.y)
                layer.rotate(by: .degrees(piece.angle))
                layer.fill(paper, with: .color(piece.color.opacity(0.85)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct AverageShareCard: View {
    let details: AverageSolveDetails
    let language: AppLanguage
    let isPersonalBest: Bool
    let recordedAt: String
    let showsSolveList: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 16) {
            ShareCardHeader(event: details.solves[0].event, kind: details.kind.title, language: language)
                .padding(.bottom, showsSolveList && isPersonalBest ? 16 : 0)
            if !showsSolveList {
                Spacer(minLength: 8)
            }
            VStack(spacing: 6) {
                ShareCardScore(resultText: details.resultText, isPersonalBest: isPersonalBest)
                Text(recordedAt)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Divider()
            GlassEffectContainer(spacing: 0) {
                HStack(spacing: 8) {
                    summaryTile(language.text("最快单次", "Fastest single"), value: details.fastest?.resultText)
                    summaryTile(language.text("最慢单次", "Slowest single"), value: details.slowest?.resultText)
                    summaryTile(language.text("标准差 σ", "Std. deviation σ"),
                                value: details.summary.standardDeviation.map(TimerModel.format))
                }
            }

            if showsSolveList {
                solveList
            }
            Spacer(minLength: 8)
            ShareCardFooter()
        }
        .shareCardCanvas()
    }

    private func summaryTile(_ title: String, value: String?) -> some View {
        VStack(spacing: 2) {
            Text(value ?? "—")
                .font(AverageSolveTile.valueFont)
                .minimumScaleFactor(0.65)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .minimumScaleFactor(0.8)
        }
        .lineLimit(1)
        .averageResultTileLayout()
        .glassEffect(.regular, in: AverageSolveTile.shape)
    }

    private var solveList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.text("成绩列表", "Solves"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: details.solves.count, by: 3)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<(start + 3), id: \.self) { index in
                            if details.solves.indices.contains(index) {
                                AverageSolveTile(solve: details.solves[index], highlightColor: highlightColor(at: index))
                            } else {
                                Color.clear.frame(height: 44)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func highlightColor(at index: Int) -> Color? {
        if index == details.extremes.best { return resultBestColor(for: colorScheme) }
        if index == details.extremes.worst { return resultWorstColor(for: colorScheme) }
        return nil
    }
}

private struct StatisticsShareCard: View {
    let report: StatisticsShareReport
    let language: AppLanguage
    let recordedAt: String
    let showsTrend: Bool
    let showsDistribution: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ShareReportLayout(event: report.event, kind: report.group, language: language,
                          title: language.text("练习统计", "Practice statistics"), recordedAt: recordedAt) {
            switch report.content {
            case let .multiBlind(stats):
                ShareReportPanel { multiBlindOverview(stats) }
                if !stats.leaders.isEmpty {
                    ShareReportPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(language.text("成绩排行", "Rankings"))
                                .font(.subheadline.weight(.semibold))
                            MultiBlindRankings(entries: stats.leaders, language: language)
                        }
                    }
                }
            case let .timed(report):
                ShareReportPanel { overview(report) }

                if !report.averages.isEmpty {
                    ShareReportPanel { averages(report) }
                }
                if showsTrend {
                    ShareReportPanel {
                        StatisticsSharePlot(charts: report.charts, mode: .trend, language: language)
                    }
                }
                if showsDistribution {
                    ShareReportPanel {
                        StatisticsSharePlot(charts: report.charts, mode: .distribution, language: language)
                    }
                }
            }
        }
    }

    private func multiBlindOverview(_ stats: MultiBlindStatistics) -> some View {
        let green = resultBestColor(for: colorScheme)
        return Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
            GridRow {
                metric(language.text("有效 / 总次数", "Valid / Total"), stats.count)
                metric(language.text("最高得分", "Best score"), stats.score)
            }
            GridRow {
                metric(language.text("最佳成绩 · 还原", "Best result · Solved"), stats.solved, color: green)
                metric(language.text("最佳成绩 · 用时", "Best result · Time"), stats.time, color: green)
            }
        }
    }

    private func overview(_ report: StatisticsShareReport.Timed) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
            GridRow {
                metric(language.text("有效 / 总次数", "Valid / Total"), report.count)
                metric(language.text("总平均", "Overall mean"), report.mean)
            }
            GridRow {
                metric(language.text("单次最快", "Fastest single"), report.fastest, color: resultBestColor(for: colorScheme))
                metric(language.text("单次最慢", "Slowest single"), report.slowest, color: resultWorstColor(for: colorScheme))
            }
        }
    }

    private func metric(_ title: String, _ value: String, color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(.headline, design: .monospaced))
                .foregroundStyle(value == "—" ? Color.secondary : color)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func averages(_ report: StatisticsShareReport.Timed) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 7) {
            GridRow {
                Color.clear.frame(height: 1)
                Text(language.text("当前", "Current"))
                Text(language.text("最佳", "Best"))
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            ForEach(report.averages, id: \.kind) { row in
                GridRow {
                    Text(row.kind.title)
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.current)
                    Text(row.best)
                        .foregroundStyle(row.best == "DNF" ? Color.secondary : resultBestColor(for: colorScheme))
                }
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
        }
    }
}

func shareRecordedAt(_ date: Date, locale: Locale) -> String {
    let day = date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).locale(locale))
    let time = date.formatted(.verbatim(
        "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
        locale: locale, timeZone: .current, calendar: .current
    ))
    return "\(day) \(time)"
}

struct ShareReportLayout<Content: View>: View {
    let event: String
    let kind: String
    let language: AppLanguage
    let title: String
    let recordedAt: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                VStack(spacing: 14) {
                    VStack(spacing: 12) {
                        ShareCardHeader(event: event, kind: kind, language: language, wrapsGroup: true)
                        Text(title).font(.subheadline.weight(.semibold))
                    }
                    content
                }
                Text(recordedAt)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            ShareCardFooter()
        }
        .fixedSize(horizontal: false, vertical: true)
        .shareCardCanvas()
    }
}

struct ShareReportPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ShareCardHeader: View {
    let event: String
    let kind: String
    let language: AppLanguage
    var wrapsGroup = false

    private var baseEvent: String { String(event.prefix { $0 != "." }) }

    @ViewBuilder private var icon: some View {
        if let relay = RelayProject.from(eventID: event) {
            RelayProjectIcon(project: relay, badge: nil)
                .frame(width: 28, height: 28)
                .scaleEffect(0.5)
                .frame(width: 14, height: 14)
        } else {
            Image("Event-\(baseEvent)")
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
        }
    }

    var body: some View {
        let project = ScrambleCatalog.title(event, in: language)
        let training = ScrambleCatalog.training.first { $0.id == event }?.title(in: language)
        let base = ScrambleCatalog.title(baseEvent, in: language)
        let compactProject = training.map { "\(base) · \($0)" } ?? project

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                icon
                Text("\(project) · \(kind)")
            }
            .fixedSize()
            if wrapsGroup {
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        icon
                        ViewThatFits(in: .horizontal) {
                            Text(project).fixedSize()
                            Text(compactProject)
                        }
                    }
                    Text(kind)
                }
            } else {
                HStack(spacing: 6) {
                    icon
                    ViewThatFits(in: .horizontal) {
                        Text("\(project) · \(kind)")
                            .font(.caption2.weight(.medium))
                            .fixedSize()
                        Text("\(compactProject) · \(kind)")
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.primary.opacity(0.7))
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 18)
    }
}

private struct ShareCardFooter: View {
    var body: some View {
        HStack(spacing: 2) {
            CubeginMark()
                .frame(width: 18, height: 18)
            Image("CubeginWordmark")
                .resizable()
                .scaledToFit()
                .frame(width: 54)
        }
        .frame(height: 22)
    }
}

private extension View {
    func shareCardCanvas() -> some View {
        padding(24)
            .frame(width: 360)
            .frame(minHeight: 450)
            .background { AppBackground() }
            .background(Color(.systemBackground))
    }
}

private func shareReadout(_ resultText: String) -> AttributedString {
    let pieces = resultText.split(separator: ".", maxSplits: 1)
    var text = AttributedString(String(pieces[0]))
    text.font = .system(size: 76, design: .rounded).monospacedDigit()
    if let slash = text.range(of: "/"), slash.lowerBound > text.startIndex {
        let previous = text.characters.index(before: slash.lowerBound)
        text[slash].font = .system(size: 54, design: .rounded)
        text[slash].baselineOffset = 8
        text[previous..<slash.upperBound].kern = 4
    }
    if pieces.count == 2 {
        var fraction = AttributedString("." + pieces[1])
        fraction.font = .system(size: 54, weight: .semibold, design: .rounded).monospacedDigit()
        text += fraction
    }
    return text
}

private struct ShareDiagramSnapshot: UIViewRepresentable {
    static let width: CGFloat = 144
    static let height: CGFloat = 92

    let svg: String
    let onSnapshot: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSnapshot: onSnapshot) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: Self.width, height: Self.height),
                                configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.navigationDelegate = context.coordinator
        let encodedSVG = Data(svg.utf8).base64EncodedString()
        webView.loadHTMLString("""
            <!doctype html>
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <style>
              html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; background: transparent; }
              img { display: block; width: 100%; height: 100%; object-fit: contain; }
            </style>
            <img src="data:image/svg+xml;base64,\(encodedSVG)" alt="">
            """, baseURL: nil)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        let onSnapshot: (UIImage?) -> Void

        init(onSnapshot: @escaping (UIImage?) -> Void) {
            self.onSnapshot = onSnapshot
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let configuration = WKSnapshotConfiguration()
            configuration.afterScreenUpdates = true
            let scale = webView.traitCollection.displayScale
            configuration.snapshotWidth = NSNumber(value: Double(ShareDiagramSnapshot.width * 3 / max(scale, 1)))
            webView.takeSnapshot(with: configuration) { [weak self] image, _ in
                self?.onSnapshot(image)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onSnapshot(nil)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onSnapshot(nil)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            onSnapshot(nil)
        }
    }
}
