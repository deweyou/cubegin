import SwiftUI

struct MatchReport: View {
    @Environment(\.appText) private var appText
    @Environment(\.appPalette) private var palette
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spacious = false
    @State private var confetti: TimerConfetti?
    @State private var saveFailed = false
    @State private var saveAttempt = 0
    let record: MatchRecord

    let settings: MatchSettings
    let rounds: [[MatchTimer]]
    let standings: [MatchStanding]
    let finish: () -> Void
    let replay: (() -> Void)?

    init(record: MatchRecord, nicknames: [Int: String] = [:], finish: @escaping () -> Void, replay: (() -> Void)? = nil) {
        self.record = record
        settings = MatchSettings(players: record.players, rounds: record.rounds.count, format: record.format,
                                 event: record.event, nicknames: nicknames)
        rounds = record.timers
        standings = MatchStanding.standings(rounds: rounds, format: record.format)
        self.finish = finish
        self.replay = replay
    }

    private var language: AppLanguage { locale.appLanguage }
    private var event: String {
        MatchSettings.events.first { $0.id == settings.event }?.title(in: language) ?? settings.event
    }

    private var subtitle: String {
        let count = language.text("%@ 轮", rounds.count == 1 ? "%@ round" : "%@ rounds", String(rounds.count))
        return settings.format.title(in: language) + "  ·  " + count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: spacious ? 20 : 12) {
                        ranking(large: spacious)
                        details(rounds.indices, spacious: spacious)
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 20)
                    .padding(.vertical, spacious ? 22 : 8)
                    .frame(maxWidth: .infinity)
                }
                if let replay {
                    Button(action: replay) {
                        Label(language.text("再来一局", "Play again"), systemImage: "arrow.clockwise")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .primaryButton()
                    .frame(maxWidth: 600)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("match.replay")
                }
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 720 && $0.size.height >= 1000 } action: {
                spacious = $0
            }
            .background(alignment: .top) {
                if standings.contains(where: { $0.rank == 1 }) {
                    MatchHeaderDecoration().offset(y: -140)
                }
            }
            .appBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    reportTitle
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(language.text("关闭", "Close"), systemImage: "xmark", action: finish)
                        .accessibilityIdentifier("match.finish")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(items: sharePages, preview: { page in
                        SharePreview("Cubegin", image: page.preview)
                    }) {
                        NavigationIcons.circularShareLabel
                    }
                    .accessibilityLabel(language.text("分享成绩", "Share results"))
                    .simultaneousGesture(TapGesture().onEnded {
                        AppTelemetry.record(.featureUsed(.shareRequested(replay == nil ? .matchHistory : .match)))
                    })
                    .accessibilityIdentifier("match.share")
                }
            }
        }
        .task(id: saveAttempt) {
            guard replay != nil else { return }
            do {
                try await MatchHistoryStore.shared.save(record)
            } catch {
                AppTelemetry.record(.saveMatch, error is EncodingError ? .encodeFailed : .writingResults(error))
                saveFailed = true
            }
        }
        .alert(language.text("PK 记录保存失败", "Could not save match"), isPresented: $saveFailed) {
            Button(language.text("重试", "Retry")) { saveAttempt += 1 }
            Button(language.text("取消", "Cancel"), role: .cancel) {}
        }
        .task {
            guard replay != nil, !reduceMotion, standings.first?.rank == 1 else { return }
            do {
                try await Task.sleep(for: .milliseconds(520))
                confetti = TimerConfetti()
                try await Task.sleep(for: .seconds(TimerConfetti.duration))
            } catch {}
            confetti = nil
        }
        .overlay {
            if let confetti {
                confetti.view(reduceMotion: false).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    private var reportTitle: some View {
        VStack(spacing: 2) {
            Text(event)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(scheme == .light && palette == .blue ? Color(red: 0.17, green: 0.24, blue: 0.46) : appText)
                .tracking(0.6)
                .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.08, d: 1, tx: 1.2, ty: 0))
            Text(subtitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.appSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    var sharePages: [MatchSharePage] {
        let pages = MatchSharePage.ranges(for: rounds.count)
        let date = shareRecordedAt(record.finishedAt, locale: locale)
        return pages.enumerated().map { index, range in
            let footer = pages.count > 1 ? "\(date)  ·  \(index + 1)/\(pages.count)" : date
            let content = ShareReportLayout(event: settings.event, kind: subtitle, language: language,
                                            title: language.text("多人 PK", "Multiplayer"), recordedAt: footer) {
                shareSection(language.text("总排名", "Standings")) {
                    rankingRows(large: false, sharing: true)
                }
                // Lay out every row for ImageRenderer, including those outside the screen.
                shareSection(language.text("每轮成绩", "Round results")) {
                    roundRows(range, spacious: false, sharing: true)
                }
            }
            .environment(\.colorScheme, scheme)
            .environment(\.locale, locale)

            return MatchSharePage { thumbnail in
                let renderer = ImageRenderer(content: content)
                renderer.scale = thumbnail ? 0.5 : (range.count > 20 ? 2 : 3)
                renderer.isOpaque = true
                return renderer.uiImage
            }
        }
    }

    private func shareSection<Content: View>(_ title: String, @ViewBuilder rows: () -> Content) -> some View {
        ShareReportPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.subheadline.weight(.semibold))
                VStack(spacing: 0, content: rows)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
        }
    }

    @ViewBuilder
    private func rankingRows(large: Bool, sharing: Bool = false) -> some View {
        rankingRow(nil, large: large, sharing: sharing)
            .font(sharing ? .caption2 : .caption.weight(.medium))
            .foregroundStyle(.appSecondary)
            .frame(minHeight: sharing ? 24 : (large ? 42 : 34))
        ForEach(standings, id: \.player) { entry in
            Divider()
            rankingRow(entry, large: large, sharing: sharing)
                .font(sharing ? .caption : (large ? .body : .subheadline))
                .frame(minHeight: sharing ? 30 : (large ? 56 : 44))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("match.standing.\(entry.player)")
        }
    }

    private func ranking(large: Bool) -> some View {
        StatisticsCardSection(title: language.text("总排名", "Standings")) {
            VStack(spacing: 0) {
                rankingRows(large: large)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
    }

    private func rankingRow(_ entry: MatchStanding?, large: Bool, sharing: Bool) -> some View {
        let byWins = settings.format == .wins
        let named = !sharing && !large && !settings.nicknames.isEmpty
        let labelFont: Font = sharing ? .caption2 : .caption.weight(.medium)
        let valueFont: Font = entry == nil ? labelFont : (sharing ? .caption.monospacedDigit() : .solveResult)
        let scoreFont = entry == nil ? valueFont : valueFont.weight(.semibold)
        let mean = Text(entry.map { time($0.average) } ?? language.text("平均成绩", "Average"))
            .font(byWins ? valueFont : scoreFont)
            .foregroundStyle(entry?.average == nil ? .appSecondary : .appPrimary)
            .frame(maxWidth: .infinity)
        let wins = Text(entry.map { String($0.wins) } ?? language.text("胜场", "Wins"))
            .font(byWins ? scoreFont : valueFont)
            .frame(width: large ? 70 : 42)
        return HStack(spacing: 4) {
            HStack(spacing: 6) {
                if let entry {
                    Group {
                        if entry.rank == 1 {
                            Image(systemName: "crown.fill")
                                .font(sharing ? .caption : .subheadline)
                                .foregroundStyle(.blue)
                                .accessibilityLabel("#1")
                        } else {
                            Text(entry.rank.map { "#\($0)" } ?? "–")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.appSecondary)
                        }
                    }
                    .frame(width: named ? 18 : (large ? 35 : 25), alignment: .leading)
                    player(entry.player, sharing: sharing)
                } else {
                    Text(language.text("排名", "Rank"))
                }
            }
            .frame(minWidth: named ? 118 : nil, maxWidth: .infinity, alignment: .leading)
            if byWins {
                wins
                mean
            } else {
                mean
            }
            Text(entry.map { time($0.best) } ?? language.text("最快单次", "Best"))
                .font(valueFont)
                .foregroundStyle(entry?.best == nil ? .appSecondary : .appPrimary)
                .frame(maxWidth: .infinity)
            if !byWins { wins }
        }
        .monospacedDigit()
    }

    private func player(_ number: Int, sharing: Bool) -> some View {
        HStack(spacing: 5) {
            Circle().fill(MatchSettings.playerColor(number)).frame(width: 7, height: 7)
            Text(sharing ? language.text("玩家 %@", "Player %@", String(number)) : settings.playerName(number, in: language))
                .fontWeight(.medium)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .allowsTightening(true)
                .minimumScaleFactor(0.5)
        }
    }

    private func time(_ milliseconds: Int?) -> String {
        milliseconds.map { TimerModel.displayParts(milliseconds: $0).joined() } ?? "DNF"
    }

    private func details(_ indices: Range<Int>, spacious: Bool) -> some View {
        StatisticsCardSection(title: language.text("每轮成绩", "Round results")) {
            LazyVStack(spacing: 0) {
                roundRows(indices, spacious: spacious)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.35)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
        }
    }

    @ViewBuilder
    private func roundRows(_ indices: Range<Int>, spacious: Bool, sharing: Bool = false) -> some View {
        let compact: Font = .system(.subheadline, design: .monospaced).weight(.medium)
        let timerFont: Font = settings.players == 4 && !spacious ? compact : .solveResult
        HStack(spacing: 7) {
            Text(language.text("轮次", "Round")).frame(width: 28)
            ForEach(1...settings.players, id: \.self) { number in
                player(number, sharing: sharing)
                    .frame(maxWidth: .infinity)
            }
        }
        .font(sharing ? .caption2 : .caption.weight(.medium))
        .foregroundStyle(.appSecondary)
        .frame(minHeight: sharing ? 24 : (spacious ? 42 : 34))
        ForEach(indices, id: \.self) { index in
            Divider()
            let timers = rounds[index]
            let winners = MatchTimer.fastestPlayers(in: timers)
            HStack(spacing: 7) {
                Text("#\(index + 1)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.appSecondary).frame(width: 28)
                ForEach(timers.indices, id: \.self) { player in
                    let timer = timers[player]
                    let won = winners.contains(player + 1)
                    let value = time(timer.resultMilliseconds(at: .now))
                    Group {
                        if timer.penalty == .dnf {
                            VStack(spacing: 1) {
                                Text("DNF").foregroundStyle(.appSecondary)
                                Text(value).font(.caption2.monospacedDigit()).foregroundStyle(.appSecondary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("DNF (\(value))")
                        } else {
                            Text(value + (timer.penalty == .plusTwo ? "+" : ""))
                                .fontWeight(won ? .semibold : .medium)
                                .foregroundStyle(won ? resultBestColor(for: scheme) : (sharing ? Color.primary : appText))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("match.round.\(index + 1).player.\(player + 1)")
                }
            }
            .font(sharing ? .caption.monospacedDigit() : timerFont)
            .frame(minHeight: sharing ? 30 : (spacious ? 56 : 44))
        }
    }
}

private struct MatchHeaderDecoration: View {
    private let left = Color.blue
    private let right = Color.indigo
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: [left, right], startPoint: .leading, endPoint: .trailing)
                .opacity(scheme == .dark ? 0.27 : 0.22)
                .mask {
                    LinearGradient(colors: [.clear, .white, .white.opacity(0.55), .clear],
                                   startPoint: .top, endPoint: .bottom)
                }
            Canvas { context, size in
                let mid = size.width / 2
                let span = min(mid, 310)

                func face(_ x: CGFloat, _ y: CGFloat, _ angle: Double, _ side: CGFloat, _ color: Color) {
                    var face = context
                    face.translateBy(x: mid + x * span, y: y)
                    face.rotate(by: .degrees(angle))
                    for row in -1...1 {
                        for column in -1...1 {
                            let tile = CGRect(x: CGFloat(column) * (side + 2) - side / 2,
                                              y: CGFloat(row) * (side + 2) - side / 2, width: side, height: side)
                            let opacity = (row == column || column == 0 && row == -1) ? 0.29 : 0.14
                            face.fill(Path(roundedRect: tile, cornerRadius: 2), with: .color(color.opacity(opacity)))
                        }
                    }
                }
                face(-0.52, 91, -18, 9, left)
                face(0.53, 124, 18, 11, right)

                func sprinkle(_ x: CGFloat, _ y: CGFloat, _ angle: Double, _ color: Color) {
                    var piece = context
                    piece.translateBy(x: mid + x * span, y: y)
                    piece.rotate(by: .degrees(angle))
                    piece.fill(Path(roundedRect: CGRect(x: -2, y: -5, width: 4, height: 10), cornerRadius: 2),
                               with: .color(color.opacity(0.42)))
                }
                sprinkle(-0.71, 80, 32, left)
                sprinkle(-0.64, 123, -31, .teal)
                sprinkle(-0.38, 131, 39, left)
                sprinkle(-0.29, 79, -27, .indigo)
                sprinkle(0.32, 140, -27, .teal)
                sprinkle(0.39, 75, 41, right)
                sprinkle(0.62, 82, -32, .indigo)
                sprinkle(0.73, 149, 37, right)
            }
        }
        .frame(height: 260)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Render only the requested PNG, so an unlimited match doesn't keep every page in memory.
struct MatchSharePage: Transferable {
    let render: @MainActor @Sendable (_ thumbnail: Bool) -> UIImage?

    @MainActor var preview: Image {
        render(true).map { Image(uiImage: $0) } ?? Image("CubeginWordmark")
    }

    @MainActor private func png() throws -> Data {
        guard let data = render(false)?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    static func ranges(for count: Int) -> [Range<Int>] {
        let pageSize = 50
        return stride(from: 0, to: count, by: pageSize).map { $0..<min($0 + pageSize, count) }
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { page in
            try await page.png()
        }
    }
}
