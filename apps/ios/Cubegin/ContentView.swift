import SwiftUI
import WebKit

enum TimerTypography {
    static let phoneSize: CGFloat = 76

    static func padSize(frame: CGSize, contentWidth: CGFloat) -> CGFloat {
        let limit: CGFloat = frame.width > frame.height ? 140 : 120
        let widthSize = max(phoneSize, contentWidth * 0.16)
        return max(1, min(limit, widthSize, frame.height * 0.18))
    }
}

struct ContentView: View {
    @Environment(\.appSecondary) private var appSecondary
    @Environment(\.timerPressColors) private var pressColors
    @Environment(\.timerDigits) private var timerDigits
    @Bindable var model: TimerModel
    let isTimerSelected: Bool
    @Binding var screenshotSolveID: Solve.ID?
    @Environment(\.scenePhase) private var scenePhase
    private var isTimerActive: Bool { isTimerSelected && scenePhase == .active }
    var leadingNavigationWidth: CGFloat = 0
    var trailingNavigationWidth: CGFloat = 0
    var navigationInset: CGFloat = 0
    var navigationOnLeft = false
    var isDuoInnerDisplay = false
    var isDuoOuterDisplay = false
    var landscapeContentInsets: LandscapeContentInsets?
    @AppStorage(TimerModel.startDelayKey) private var startDelayTenths = TimerModel.defaultStartDelayTenths
    @AppStorage(TimerModel.displayKey) private var displayDuringSolve = TimerDisplay.realtime
    @AppStorage(TimerModel.entryMethodKey) private var entryMethod = SolveEntryMethod.timer
    @AppStorage(TimerModel.confirmationKey) private var confirmationMode = SolveConfirmationMode.auto
    @AppStorage(TimerModel.hapticsKey) private var usesTimerHaptics = true
    @FocusState private var hasTimerKeyboardFocus: Bool
    @State private var idlePageFrame: CGRect?
    @State private var scrambleFrame: CGRect = .null
    @State private var postSolveControlsFrame: CGRect = .null
    @State private var padProjectAnchor: CGRect?
    private var isTiming: Bool { model.started != nil }
    @State private var isInTimerCancelZone = false
    let timerReadinessChanged: (Bool) -> Void
    private static let cancelZoneHeight: CGFloat = 88
    private var showsTimingLayout: Bool {
        isTiming || model.inspectionStarted != nil
    }
    private var showsCancelHint: Bool {
        (model.hasSettledPress && model.isTouchReady) || isInTimerCancelZone
    }
    private var timerPressColor: Color? {
        if isInTimerCancelZone { return pressColors.holding }
        return Self.pressColor(for: model, delayTenths: startDelayTenths, colors: pressColors)
    }

    static func pressColor(for model: TimerModel, delayTenths: Int, colors: TimerPressColors) -> Color? {
        if model.isReady { return colors.ready }
        return model.isPressing && delayTenths > 0 ? colors.holding : nil
    }
    @State private var showsProjectList = false
    @State private var assistScramble: AssistScramble?
    @State private var timerTouchResumesAt: ContinuousClock.Instant?
    @State private var panelSolve: Solve?
    @State private var solveToDelete: Solve?
    @State private var solveToShare: Solve?
    @State private var manualContext: ManualSolveContext?
    @State private var showsRelayScrambles = false
    @State private var showsGenerating = false
    @State private var diagramResult: SVGView.RenderResult?
    private var isScrambleReady: Bool {
        if model.relayScrambles != nil { return !model.busy }
        guard let id = model.scramble?.id else { return false }
        return !model.busy && diagramResult?.requestID == id
    }
    private var isPreparingScramble: Bool {
        model.draft == nil && model.unconfirmedSolve == nil && (model.busy || (model.scramble != nil && !isScrambleReady))
    }
    @State private var confettiBurst: (record: SolveCelebration, effect: TimerConfetti)?
    @State private var showsCelebrationToast = false
    @State private var celebrationScoreMotion = CelebrationScoreMotion.rest
    @Environment(\.locale) private var locale
    private var language: AppLanguage { locale.appLanguage }
    private let controlIconSize: CGFloat = 20
    private let controlRowHeight: CGFloat = 44
    private let headerControlTargetWidth: CGFloat = 64
    private let padToolbarMargin: CGFloat = 20
    private var controlIconInset: CGFloat { (controlRowHeight - controlIconSize) / 2 }
    private var padProjectToolbarInset: CGFloat { padToolbarMargin + controlIconInset }
    private let compactControlSize: CGFloat = 32
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var standardMegaminxFontSize: CGFloat = 14
    private let celebrationPillPadding: CGFloat = 7
    @ScaledMetric(relativeTo: .title3) private var scrambleFontSize: CGFloat = 20
    static let landscapeBottomInset: CGFloat = 8

    // The native iPad TabView uses the top bar in regular-width layouts.
    private var usesTopNavigation: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }
    private var canUseTimerInput: Bool { isTimerActive && !hasTimerOverlay }
    private var hasTimerOverlay: Bool {
        showsProjectList || showsRelayScrambles || assistScramble != nil || solveToDelete != nil || panelSolve != nil
            || manualContext != nil || solveToShare != nil || model.unconfirmedSolve != nil
    }
    private var canUseTimerTouch: Bool {
        canUseTimerInput && (timerTouchResumesAt.map { ContinuousClock.now >= $0 } ?? true)
    }
    // The system screenshot editor can interrupt input while the same result remains selected.
    private var shareableTimedSolve: Solve? {
        guard !showsTimingLayout, let solve = model.lastSolve, model.lastSavedTimedSolveID == solve.id,
              solve.event == model.event, ResultsGroupKey(solve).id == model.currentGroup?.id else { return nil }
        return solve
    }
    private var showsScreenshotShare: Bool {
        screenshotSolveID != nil && screenshotSolveID == shareableTimedSolve?.id
    }

    private var presentedCelebration: SolveCelebration? {
        canUseTimerInput && !showsTimingLayout && !model.isPressing ? model.lastSolveCelebration : nil
    }

    private var scoreCelebration: ScoreCelebration? {
        guard !showsTimingLayout, let record = model.celebratedLastSolve else { return nil }
        let motion = showsCelebrationToast && !reduceMotion ? celebrationScoreMotion : .rest
        return ScoreCelebration(record: record, motion: motion)
    }

    private var stopFeedbackID: Solve.ID? {
        model.unconfirmedSolve?.id ?? model.pendingRelay?.id ?? model.lastSolveID
    }

    private var timerNavigation: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                NavigationStack {
                    page
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar(showsTimingLayout ? .hidden : .visible, for: .navigationBar)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                if usesTopNavigation {
                                    padProjectToolbarAnchor
                                } else {
                                    HStack(spacing: 0) { projectMenu }
                                        .fixedSize(horizontal: true, vertical: false)
                                        .disabled(model.busy || isTiming)
                                }
                            }
                            .sharedBackgroundVisibility(.hidden)
                            ToolbarItem(placement: .topBarTrailing) {
                                trailingControls
                                    .padding(.trailing, usesTopNavigation ? padToolbarMargin : 0)
                                    .disabled(model.busy || isTiming)
                            }
                            .sharedBackgroundVisibility(.hidden)
                        }
                }
                .overlay {
                    if usesTopNavigation && !showsTimingLayout {
                        padProjectToolbarButton
                    }
                }
            } else {
                page
            }
        }
        .appBackground()
    }

    private var interactiveTimer: some View {
        timerNavigation
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.hasSettledPress) { _, isShowing in
            isShowing && entryMethod == .timer && usesTimerHaptics && isTimerActive && !model.isTouchReady
                && !model.usesInspection && model.inspectionStarted == nil
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: stopFeedbackID) { _, solveID in
            solveID != nil && entryMethod == .timer && usesTimerHaptics && isTimerActive
        }
        .focusable(isTimerActive && assistScramble == nil && manualContext == nil && solveToShare == nil)
        .focusEffectDisabled()
        .focused($hasTimerKeyboardFocus)
        .onKeyPress(.space, phases: [.down, .up, .repeat]) { press in
            guard canUseTimerInput else { return .ignored }
            if press.phase == .down, !isTiming, !isScrambleReady { return .ignored }
            if entryMethod == .manual, !isTiming {
                if press.phase == .up { openManualEntry() }
                return .handled
            }
            switch press.phase {
            case .down: model.press(.keyboard, delayTenths: startDelayTenths)
            case .up: model.release(.keyboard)
            default: break
            }
            return .handled
        }
        .onChange(of: isTimerActive, initial: true) { _, active in
            hasTimerKeyboardFocus = active && assistScramble == nil
            if !active {
                if assistScramble?.placement == .foldedPanel { closeFoldedAssist() }
                model.cancelTimerPreparation()
                isInTimerCancelZone = false
            }
        }
        .onChange(of: isTimerActive && isScrambleReady, initial: true) { _, ready in
            if ready { AppTelemetry.recordTimerReady() }
        }
        .onChange(of: canUseTimerInput && isScrambleReady, initial: true) { _, ready in
            timerReadinessChanged(ready)
        }
        .onChange(of: presentedCelebration) { _, celebration in
            if let confettiBurst, confettiBurst.record != celebration { stopCelebration() }
        }
        .task(id: presentedCelebration) { [presentedCelebration] in
            guard let presentedCelebration else { return }
            do { try await Task.sleep(for: .milliseconds(200)) }
            catch { return }
            guard !Task.isCancelled, self.presentedCelebration == presentedCelebration,
                  let record = model.takeAutomaticCelebration() else { return }
            playCelebration(record)
        }
        .onChange(of: showsProjectList) { _, isShowing in
            model.cancelPress()
            if !isShowing {
                // The tap dismissing the popover can also reach the page beneath it.
                timerTouchResumesAt = .now.advanced(by: .milliseconds(250))
                if isTimerActive { hasTimerKeyboardFocus = true }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            guard isTimerSelected, scenePhase != .background, !hasTimerOverlay, !model.isPressing,
                  model.error == nil, let solve = shareableTimedSolve else { return }
            screenshotSolveID = solve.id
        }
        .onChange(of: shareableTimedSolve?.id) { _, solveID in
            if screenshotSolveID != solveID { screenshotSolveID = nil }
        }
    }

    var body: some View {
        interactiveTimer
        .sheet(isPresented: $showsRelayScrambles, onDismiss: resumeTimerInput) {
            if let batch = model.relayScrambles {
                let attempts = model.isMultiBlind ? Binding(
                    get: { model.attempts },
                    set: { model.resizeBatch($0) }
                ) : nil
                RelayScrambleSheet(batch: batch, attempts: attempts)
            }
        }
        .fullScreenCover(item: $panelSolve, onDismiss: resumeTimerInput) { solve in
            SolveConfirmation(model: model, solve: solve, language: language, closeSaved: { panelSolve = nil })
                .presentationBackground(.clear)
        }
        .sheet(item: $solveToShare, onDismiss: resumeTimerInput) { solve in
            SolveSharePresentation(solve: solve, resultsPersistence: model.resultsPersistence)
        }
        .sheet(item: assistPresentation(for: .sheet), onDismiss: resumeTimerInput) { scramble in
            if UIDevice.current.userInterfaceIdiom == .pad {
                AssistFormulaView(scramble: scramble, onPreferencesChanged: model.preferenceDidChange)
                    .presentationSizing(.form)
            } else {
                AssistFormulaView(scramble: scramble, onPreferencesChanged: model.preferenceDidChange)
            }
        }
        .fullScreenCover(item: assistPresentation(for: .windowPanel), onDismiss: resumeTimerInput) { scramble in
            AssistFormulaModal(scramble: scramble, onPreferencesChanged: model.preferenceDidChange)
                .presentationBackground(.clear)
        }
        .sheet(item: manualPresentation(edgeToEdge: false), onDismiss: resumeTimerInput) { context in
            manualEntryForm(context)
                .presentationSizing(.form)
                .presentationBackground(Color(uiColor: .systemBackground))
        }
        .fullScreenCover(item: manualPresentation(edgeToEdge: true), onDismiss: resumeTimerInput) { context in
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.22)
                    .ignoresSafeArea()
                    .onTapGesture { setManualContext(nil) }
                    .accessibilityHidden(true)
                manualEntryForm(context, close: { setManualContext(nil) })
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                    .background(Color(uiColor: .systemBackground))
                    .clipShape(.rect(topLeadingRadius: 28, topTrailingRadius: 28))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
            .presentationBackground(.clear)
        }
        .onChange(of: entryMethod) { _, method in
            if method == .manual {
                if !isTiming { model.cancelTimerPreparation() }
                isInTimerCancelZone = false
            } else {
                setManualContext(nil)
            }
        }
        .alert(language.text("确定删除这条成绩吗？", "Delete this solve?"), isPresented: Binding(
            get: { solveToDelete != nil },
            set: { if !$0 { solveToDelete = nil } }
        ), presenting: solveToDelete) { solve in
            Button(language.text("取消", "Cancel"), role: .cancel) {}
            Button(language.text("删除", "Delete"), role: .destructive) {
                model.deleteTimerSolve(solve.id)
            }
        }
        .task(id: isPreparingScramble) {
            showsGenerating = false
            guard isPreparingScramble else { return }
            do { try await Task.sleep(for: .milliseconds(250)) }
            catch { return }
            if isPreparingScramble { showsGenerating = true }
        }
        .onChange(of: hasTimerKeyboardFocus) { _, focused in
            if !focused { model.cancelPress(.keyboard) }
        }
        .onChange(of: solveToDelete?.id) { _, id in
            // The system alert consumes the dismissal touch.
            if id == nil, isTimerActive { hasTimerKeyboardFocus = true }
        }
#if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("--measure-picker") {
                measurePickerWidths()
            }
        }
#endif
    }

    private func assistPresentation(for placement: AssistScramble.Placement) -> Binding<AssistScramble?> {
        Binding(
            get: { assistScramble?.placement == placement ? assistScramble : nil },
            set: { if $0 == nil, assistScramble?.placement == placement { assistScramble = nil } }
        )
    }

    private func closeFoldedAssist() {
        assistScramble = nil
        resumeTimerInput()
    }

    private func resumeTimerInput() {
        timerTouchResumesAt = .now.advanced(by: .milliseconds(250))
        if isTimerActive { hasTimerKeyboardFocus = true }
    }

    private var screenshotShareToast: some View {
        HStack(spacing: 0) {
            Button {
                guard let solve = shareableTimedSolve, screenshotSolveID == solve.id else { return }
                screenshotSolveID = nil
                solveToShare = solve
            } label: {
                Label(language.text("分享这条成绩", "Share this solve"), systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("timer.screenshot-share")
            Divider().frame(height: 16)
            Button {
                screenshotSolveID = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.appSecondary)
                    .padding(.leading, 10)
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(language.text("关闭分享提示", "Dismiss share prompt"))
            .accessibilityIdentifier("timer.screenshot-share.dismiss")
            // Keep the 44 pt hit target while trimming the capsule's trailing space.
            .padding(.trailing, -6)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: .capsule)
        .transition(.opacity)
    }

    private func cancelHint(atLowerDisplay: Bool) -> some View {
        Text(isInTimerCancelZone ? language.text("松开取消", "Release to cancel")
             : language.text("上滑到这里取消", "Slide here to cancel"))
            .font(.headline)
            .foregroundStyle(isInTimerCancelZone ? Color.red : appSecondary)
            .padding(.top, isDuoOuterDisplay ? 32 : 20)
            .frame(maxWidth: .infinity)
            .frame(minHeight: Self.cancelZoneHeight, alignment: .top)
            .background(alignment: .top) {
                LinearGradient(
                    colors: [Color.primary.opacity(0.16), .clear],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: Self.cancelZoneHeight + 16)
                .ignoresSafeArea(edges: atLowerDisplay ? .horizontal : [.top, .horizontal])
            }
            .allowsHitTesting(false)
    }

    private var page: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            // The Duo outer display reserves horizontal space for its side rail.
            let hasSideRail = UIDevice.current.userInterfaceIdiom == .phone
                && geometry.size.height > geometry.size.width
                && max(insets.leading, insets.trailing) > 24
            let diagramBottomPadding = hasSideRail ? 18 - insets.bottom : 12
            let frame = geometry.frame(in: .global)
            let isPhone = UIDevice.current.userInterfaceIdiom == .phone
            let isLandscape = frame.width > frame.height
            let timerFrame = if showsTimingLayout, let idlePageFrame,
                                !isPhone || (idlePageFrame.width > idlePageFrame.height) == isLandscape {
                idlePageFrame
            } else {
                frame
            }
            let fold = isPhone && !isLandscape ? horizontalFold(in: geometry) : nil
            let usesDuoWideLayout = isLandscape && isDuoInnerDisplay
            Group {
                if let fold {
                    foldedPortraitPage(frame: frame, timerFrame: timerFrame, fold: fold)
                } else if usesDuoWideLayout {
                    page(frame: frame.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: trailingNavigationWidth)),
                         timerFrame: timerFrame.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: trailingNavigationWidth)),
                         diagramBottomPadding: diagramBottomPadding, usesDuoWideLayout: true)
                        .padding(.trailing, trailingNavigationWidth)
                } else if isPhone && isLandscape {
                    let screenCenter = CGPoint(
                        x: frame.midX + (insets.trailing - insets.leading) / 2,
                        y: frame.midY + (insets.bottom - insets.top) / 2
                    )
                    landscapePage(frame: frame, timerFrame: timerFrame, screenCenter: screenCenter)
                } else {
                    page(frame: frame, timerFrame: timerFrame, diagramBottomPadding: diagramBottomPadding)
                }
            }
            .overlay(alignment: .top) {
                if fold == nil, showsCancelHint {
                    cancelHint(atLowerDisplay: false)
                }
            }
            .overlay {
                if fold == nil {
                    celebrationConfetti
                        .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { measuredFrame in
                if !showsTimingLayout { idlePageFrame = measuredFrame }
            }
            .onChange(of: fold != nil) { _, _ in
                if assistScramble?.placement == .foldedPanel {
                    closeFoldedAssist()
                } else {
                    assistScramble = nil
                }
            }
        }
        .task(id: confettiBurst?.effect.start) {
            guard confettiBurst != nil else { return }
            do {
                if !reduceMotion { try await Task.sleep(for: .milliseconds(150)) }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                    showsCelebrationToast = true
                }
                if !reduceMotion {
                    for (motion, milliseconds) in CelebrationScoreMotion.steps {
                        withAnimation(.easeInOut(duration: Double(milliseconds) / 1000)) {
                            celebrationScoreMotion = motion
                        }
                        try await Task.sleep(for: .milliseconds(milliseconds))
                    }
                }
                try await Task.sleep(for: celebrationToastHoldDuration)
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.34)) {
                    showsCelebrationToast = false
                }
                if !reduceMotion { try await Task.sleep(for: .milliseconds(340)) }
                stopCelebration()
            } catch { return }
        }
    }

    private var celebrationToastHoldDuration: Duration {
        let milliseconds = reduceMotion ? 1500 : 580
#if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["CUBEGIN_UI_TEST_EXTENDED_CELEBRATION"] == "1",
           let session = environment["CUBEGIN_UI_TEST_SESSION"], UUID(uuidString: session) != nil {
            return .milliseconds(milliseconds + 5000)
        }
#endif
        return .milliseconds(milliseconds)
    }

    private func horizontalFold(in geometry: GeometryProxy) -> CGRect? {
        // The iOS 26 SDK does not declare SwiftUI's reserved region API.
#if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return Self.horizontalFold(in: geometry.reservedRegions(kind: .division).map(\.frame),
                                       pageHeight: geometry.size.height)
        }
#endif
        return nil
    }

    static func horizontalFold(in divisions: [CGRect], pageHeight: CGFloat) -> CGRect? {
        divisions.first { fold in
            !fold.isEmpty && fold.width > fold.height && fold.minY > 0 && fold.maxY < pageHeight
        }
    }

    private var expandedRelayCount: Int? {
        guard let batch = model.relayScrambles, !model.hasSolvesInCurrentGroup else { return nil }
        return batch.count
    }

    private func foldedPortraitPage(frame: CGRect, timerFrame: CGRect, fold: CGRect) -> some View {
        let padding: CGFloat = 20
        let foldClearance: CGFloat = 8
        let sectionSpacing: CGFloat = 40
        let footerSpacing: CGFloat = 12
        let width = max(1, frame.width - 2 * padding)
        let upperHeight = max(0, fold.minY - 2 * foldClearance)
        let lowerHeight = max(0, frame.height - fold.maxY - foldClearance)
        let lowerTop = frame.minY + fold.maxY + foldClearance
        let footerHeight = min(160, upperHeight * 0.40)
        let formulaHeight = max(0, upperHeight - footerHeight - sectionSpacing)
        let summaryWidth = width * 0.46

        return VStack(spacing: 0) {
            VStack(spacing: sectionSpacing) {
                currentScramble(width: width, availableHeight: formulaHeight)
                    .frame(width: width, height: formulaHeight)

                Group {
                    if let expandedRelayCount {
                        RelayScrambleButton(expandedCount: expandedRelayCount) { showsRelayScrambles = true }
                    } else {
                        HStack(alignment: .bottom, spacing: footerSpacing) {
                            Color.clear
                                .frame(width: summaryWidth, height: footerHeight)
                                .overlay(alignment: .bottomLeading) {
                                    TimerSummary(model: model, height: footerHeight, scoreCelebration: scoreCelebration)
                                        .frame(width: summaryWidth, alignment: .leading)
                                }
                            scrambleDiagram()
                                .frame(width: max(0, width - summaryWidth - footerSpacing), height: footerHeight)
                        }
                    }
                }
                .frame(width: width, height: footerHeight)
            }
            .allowsHitTesting(model.relayScrambles != nil)
            .frame(width: frame.width, height: upperHeight, alignment: .bottom)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.03)) { content in
                content
                    .blur(radius: showsTimingLayout ? 12 : 0)
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: showsTimingLayout ? 28 : 0)
                        }
                    }
            }
            .accessibilityHidden(showsTimingLayout)
            .padding(.top, foldClearance)

            Color.clear.frame(height: fold.height + 2 * foldClearance)
                .accessibilityHidden(true)

            foldedTimerPanel(size: CGSize(width: frame.width, height: lowerHeight),
                             contentHeight: min(lowerHeight, max(0, timerFrame.maxY - lowerTop)),
                             horizontalPadding: padding, cancelZoneTop: lowerTop)
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
    }

    private func foldedTimerPanel(size: CGSize, contentHeight: CGFloat,
                                  horizontalPadding: CGFloat, cancelZoneTop: CGFloat) -> some View {
        let targetHeight: CGFloat = 56
        let toolbarTop: CGFloat = 6
        let toolbarHeight = targetHeight + toolbarTop
        let readoutAreaHeight = max(0, contentHeight - toolbarHeight)
        // Leave room for the popover arrow and margins below the project button.
        let projectPopoverHeight = min(EventPicker.defaultPopoverHeight, max(1, readoutAreaHeight - 24))
        let timerFontSize = max(1, min(106, readoutAreaHeight * 0.34))
        let numberHeight = timerFontSize * 1.2
        let readoutY = readoutAreaHeight * 0.40
        let foldedAssist = assistScramble?.placement == .foldedPanel ? assistScramble : nil

        let timerPanel = VStack(spacing: 0) {
            Group {
                if showsTimingLayout {
                    Color.clear
                } else {
                    phoneControls(targetWidth: 80, height: targetHeight, projectPopoverHeight: projectPopoverHeight,
                                  assistPlacement: .foldedPanel)
                        .padding(.horizontal, horizontalPadding)
                }
            }
            .frame(height: targetHeight)
            .padding(.top, toolbarTop)

            ZStack {
                timerTouchSurface(cancelZoneTop: cancelZoneTop, allowsScrambleSwipes: false)
                timerNumber(fontSize: timerFontSize, height: numberHeight)
                    .position(x: size.width / 2, y: readoutY)
                if showsSolveControls {
                    postSolveControls
                        .position(x: size.width / 2,
                                  y: readoutY + numberHeight / 2 + 8 + compactControlSize / 2)
                }
            }
            .frame(width: size.width, height: max(0, size.height - toolbarHeight))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay(alignment: .top) {
            if showsCancelHint {
                cancelHint(atLowerDisplay: true)
            }
        }

        return Group {
            if let foldedAssist {
                AssistFormulaModal(scramble: foldedAssist, onPreferencesChanged: model.preferenceDidChange,
                                   onClose: closeFoldedAssist)
            } else {
                timerPanel
                    .overlay { celebrationConfetti.clipped() }
                    .overlay(alignment: .bottom) {
                        timerBottomToast
                            .padding(.bottom, 24)
                    }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func landscapePage(frame: CGRect, timerFrame: CGRect, screenCenter: CGPoint) -> some View {
        let edgePadding: CGFloat = 8
        let columnSpacing: CGFloat = 16
        let rowSpacing: CGFloat = 8
        let headerTop = edgePadding + (landscapeContentInsets?.headerTopOffset ?? 0)
        let controlsHeight = headerTop + controlRowHeight
        let columnsTop = controlsHeight + rowSpacing
        let availableWidth = timerFrame.width - leadingNavigationWidth - trailingNavigationWidth
        let layoutWidth = min(availableWidth, 880)
        let centeredInset = (availableWidth - layoutWidth) / 2
        let columnShift = (trailingNavigationWidth - leadingNavigationWidth) / 2
        let headerLeadingInset = (landscapeContentInsets?.leading ?? edgePadding) + centeredInset
        let headerTrailingInset = (landscapeContentInsets?.trailing ?? trailingNavigationWidth + 12) + centeredInset
        let columnsWidth = max(2, layoutWidth - 2 * edgePadding - columnSpacing)
        let scrambleWidth = columnsWidth * (landscapeContentInsets?.scrambleColumnFraction ?? 0.55)
        let timerWidth = columnsWidth - scrambleWidth
        let columnsHeight = max(1, timerFrame.height - columnsTop - Self.landscapeBottomInset - sharePromptClearance)
        let diagramWidth = scrambleWidth * 0.72
        let diagramAspectRatio = model.scramble?.diagramAspectRatio ?? (4.0 / 3)
        let diagramHeight = min(columnsHeight * 0.34, diagramWidth / CGFloat(diagramAspectRatio))
        let summaryHeight: CGFloat = 60
        let belowReadoutHeight = summaryHeight + compactControlSize + 2 * rowSpacing
        let numberHeight = max(1, min(132, columnsHeight - belowReadoutHeight))
        let summaryOffset = max(0, columnsHeight - numberHeight - belowReadoutHeight) / 2
        let touchOverhang = max(0, -navigationInset)
        let columnCenterX = timerFrame.midX + (scrambleWidth + columnSpacing) / 2 - columnShift
        let idleReadoutCenterY = timerFrame.minY + columnsTop + (columnsHeight - belowReadoutHeight) / 2
        let readoutShift = showsTimingLayout
            ? CGSize(width: screenCenter.x - columnCenterX, height: screenCenter.y - idleReadoutCenterY)
            : .zero

        return ZStack(alignment: .top) {
            timerTouchSurface()
                .frame(width: frame.width + touchOverhang,
                       height: frame.height)
                .frame(width: frame.width, alignment: navigationOnLeft ? .trailing : .leading)

            if !showsTimingLayout {
                phoneControls
                    .padding(.top, headerTop)
                    .frame(width: frame.width - headerLeadingInset - headerTrailingInset)
                    .offset(x: (headerLeadingInset - headerTrailingInset) / 2)
            }

            HStack(spacing: columnSpacing) {
                LandscapeScrambleLayout {
                    if !showsTimingLayout && model.relayScrambles == nil {
                        currentScramble(width: scrambleWidth, fontScale: 1.1)
                    }
                    scrambleDiagram(alignment: .center)
                        .frame(width: diagramWidth, height: diagramHeight)
                        .opacity(showsTimingLayout ? 0 : 1)
                        .allowsHitTesting(model.relayScrambles != nil)
                        .accessibilityHidden(showsTimingLayout)
                }
                .frame(width: scrambleWidth, height: columnsHeight)
                .allowsHitTesting(!showsTimingLayout)
                .accessibilityHidden(showsTimingLayout)

                VStack(spacing: rowSpacing) {
                    timerNumber(fontSize: numberHeight / 1.2, height: numberHeight, minimumScale: 0.35)
                        .frame(width: timerWidth, height: numberHeight)
                        .offset(readoutShift)
                    postSolveControls
                    ZStack {
                        // Reserve the summary's height while timing.
                        Color.clear
                            .accessibilityHidden(true)
                        if !showsTimingLayout {
                            TimerSummary(model: model, height: summaryHeight, scoreCelebration: scoreCelebration,
                                         twoColumns: true)
                                .frame(maxWidth: 220)
                        }
                    }
                    .frame(height: summaryHeight)
                    .offset(y: summaryOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(showsTimingLayout)
                }
                .frame(width: timerWidth, height: columnsHeight)
                .zIndex(1)
            }
            .padding(.top, columnsTop)
            .offset(x: timerFrame.midX - frame.midX - columnShift,
                    y: timerFrame.minY - frame.minY)
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
        .overlay(alignment: .bottom) {
            timerBottomToast
                .padding(.bottom, Self.landscapeBottomInset)
                .frame(width: frame.width - headerLeadingInset - headerTrailingInset)
                .offset(x: (headerLeadingInset - headerTrailingInset) / 2)
        }
    }

    private func page(frame: CGRect, timerFrame: CGRect, diagramBottomPadding: CGFloat,
                      usesDuoWideLayout: Bool = false) -> some View {
        let width = frame.width
        let height = frame.height
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let maximumWidth: CGFloat = isPad ? .infinity : 880
        let horizontalPadding: CGFloat = 24
        let contentWidth = max(1, min(width, maximumWidth) - 2 * horizontalPadding)
        let timerWidth = max(1, min(timerFrame.width, maximumWidth) - 2 * horizontalPadding)
        let timerFontSize: CGFloat
        if isPad {
            timerFontSize = TimerTypography.padSize(frame: timerFrame.size, contentWidth: timerWidth)
        } else if usesDuoWideLayout {
            timerFontSize = 90
        } else {
            timerFontSize = timerFrame.width > 600 ? 110 : TimerTypography.phoneSize
        }
        let timerNumberHeight = timerFontSize * 1.2
        let showsControlsInPage = !isPad
        let controlsHeight = showsControlsInPage ? controlRowHeight : 0
        let topClearance: CGFloat = 8
        let controlSpacing: CGFloat = showsControlsInPage ? 8 : 0
        let timerTouchTop = showsTimingLayout ? 0 : topClearance + controlsHeight + controlSpacing
        let compactRecentRowHeight: CGFloat = 26
        let preferredRecentRowHeight: CGFloat = 30
        let recentColumnHalfRows: CGFloat = 3 // Title and five results, centered on the timer.
        let compactRecentHalfHeight = recentColumnHalfRows * compactRecentRowHeight
        let formulaClearance = usesDuoWideLayout ? max(timerNumberHeight / 2, compactRecentHalfHeight) : timerNumberHeight / 2
        let formulaHeight = max(1, min(height * 0.3,
            height / 2 - formulaClearance - controlsHeight - controlSpacing - topClearance - 8))
        let footerSpacing: CGFloat = 12
        let footerWidth = max(0, contentWidth - footerSpacing)
        let summaryWidth = min(144, footerWidth * 0.46)
        let diagramWidth = footerWidth - summaryWidth
        let footerInset = diagramBottomPadding + sharePromptClearance
        let diagramClearance: CGFloat = !showsSolveControls ? 68 : max(68, 14 + compactControlSize + footerInset + 8)
        let diagramHeight = max(0, min(180, height / 2 - timerNumberHeight / 2 - diagramClearance))

        let diagramAspectRatio = CGFloat(model.scramble?.diagramAspectRatio ?? (4.0 / 3))
        let summaryHeight = min(diagramHeight, diagramWidth / diagramAspectRatio)
        let usesLargeSummary = isPad && width > height
        let visibleDiagramWidth = summaryHeight * diagramAspectRatio
        let availableSummaryWidth = max(summaryWidth, footerWidth - visibleDiagramWidth)
        let summaryTextWidth = usesLargeSummary ? min(220, availableSummaryWidth) : summaryWidth
        let longestTimeParts = TimerModel.displayParts(.infinity)
        let longestSingle = longestTimeParts.joined() + "+"
        let recentValueStyle: Font = usesDuoWideLayout ? .subheadline : .body
        let recentValueTextStyle: UIFont.TextStyle = usesDuoWideLayout ? .subheadline : .body
        let recentColumnWidth = ceil((longestSingle as NSString).size(withAttributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: AppTypography.preferredFont(for: recentValueTextStyle).pointSize,
                                                    weight: .regular)
        ]).width)
        let recentColumnGap: CGFloat = 24
        let sideWidth = 2 * (recentColumnWidth + recentColumnGap)
        let timerHorizontalPadding: CGFloat = 12
        let availableRecentHalfHeight = height / 2 - max(
            topClearance + controlsHeight + controlSpacing + formulaHeight,
            diagramHeight + footerInset
        )
        let recentRowHeight = max(compactRecentRowHeight,
                                  min(preferredRecentRowHeight, (availableRecentHalfHeight / recentColumnHalfRows).rounded(.down)))
        // Center the idle digits between the project controls and the scramble button.
        let relayLift = model.relayScrambles != nil && !showsTimingLayout && !isPad && height > width
            ? (RelayScrambleButton.minimumSide + diagramBottomPadding - topClearance - controlsHeight) / 2 : 0
        let fitsRecentResults = (isPad || usesDuoWideLayout)
            && timerWidth - sideWidth >= longestTimerWidth(parts: longestTimeParts, fontSize: timerFontSize)
                + 2 * timerHorizontalPadding
            && availableRecentHalfHeight >= compactRecentHalfHeight

        return ZStack {
            timerTouchSurface()
                .frame(width: width, height: max(0, height - timerTouchTop))
                .frame(width: contentWidth, height: height, alignment: .bottom)

            if !showsTimingLayout {
                VStack(spacing: 0) {
                    if showsControlsInPage {
                        phoneControls
                            .padding(.leading, usesDuoWideLayout ? controlIconInset : 0)
                    }
                    currentScramble(width: contentWidth, availableHeight: formulaHeight)
                        .frame(height: formulaHeight)
                        .padding(.top, controlSpacing)
                }
                .padding(.top, topClearance)
                .frame(height: height, alignment: .top)
            }

            HStack(alignment: model.relayScrambles == nil ? .bottom : .center, spacing: footerSpacing) {
                if let expandedRelayCount {
                    RelayScrambleButton(expandedCount: expandedRelayCount) { showsRelayScrambles = true }
                } else if model.relayScrambles != nil {
                    TimerSummary(model: model, height: summaryHeight, scoreCelebration: scoreCelebration,
                                 textSize: usesLargeSummary ? .large : .compact)
                        .frame(width: summaryWidth, alignment: .leading)
                    RelayScrambleButton(multiBlindCount: model.isMultiBlind ? model.attempts : nil) { showsRelayScrambles = true }
                        .frame(width: diagramWidth, alignment: .trailing)
                } else if !showsTimingLayout && summaryHeight > 0 {
                    Color.clear
                        .frame(width: summaryWidth, height: summaryHeight)
                        .overlay(alignment: .bottomLeading) {
                            TimerSummary(model: model, height: summaryHeight, scoreCelebration: scoreCelebration,
                                         textSize: usesLargeSummary ? .large : .compact)
                                .frame(width: summaryTextWidth)
                                .opacity(usesLargeSummary ? 0.8 : 1)
                        }
                }
                if model.relayScrambles == nil {
                    standardDiagram()
                        .frame(width: diagramWidth, height: diagramHeight)
                }
            }
            .frame(width: contentWidth, alignment: .trailing)
            .padding(.bottom, footerInset)
            .frame(height: height, alignment: .bottom)
            .opacity(showsTimingLayout || diagramHeight == 0 ? 0 : 1)
            .allowsHitTesting(model.relayScrambles != nil)
            .accessibilityHidden(showsTimingLayout || diagramHeight == 0)

            if fitsRecentResults && !showsTimingLayout {
                recentResults(columnWidth: recentColumnWidth, rowHeight: recentRowHeight, valueFont: recentValueStyle)
                    .frame(width: contentWidth)
                    .allowsHitTesting(false)
            }

            timerDisplay(fontSize: timerFontSize, numberHeight: timerNumberHeight)
                .frame(width: fitsRecentResults && !showsTimingLayout ? timerWidth - sideWidth : timerWidth)
                .offset(x: timerFrame.midX - frame.midX, y: timerFrame.midY - frame.midY - relayLift)
        }
        .frame(height: height)
        .overlay(alignment: .bottom) {
            timerBottomToast
                .padding(.bottom, showsScreenshotShare ? 14 : 24)
        }
        .padding(.horizontal, horizontalPadding)
        .frame(maxWidth: maximumWidth)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func recentResults(columnWidth: CGFloat, rowHeight: CGFloat, valueFont: Font) -> some View {
        let average = SolveAverage.ao5
        let recent = Array(model.groupSolves.sorted(by: Solve.newestFirst).prefix(5 + average.count - 1))
        if !recent.isEmpty {
            let singles = recent.prefix(5).map(\.resultText)
            let averages = singles.indices.prefix(max(0, recent.count - average.count + 1)).map { index in
                average.summarize(recent[index..<(index + average.count)]).mean.map(TimerModel.format) ?? "DNF"
            }
            HStack(alignment: .top, spacing: 0) {
                if !model.isMultiBlind {
                    recentResultColumn("ao5", values: averages, rowHeight: rowHeight, valueFont: valueFont, alignment: .leading)
                        .frame(width: columnWidth, alignment: .leading)
                }
                Spacer(minLength: 0)
                recentResultColumn("single", values: singles, rowHeight: rowHeight, valueFont: valueFont, alignment: .trailing)
                    .frame(width: columnWidth, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private func recentResultColumn(
        _ title: String,
        values: [String],
        rowHeight: CGFloat,
        valueFont: Font,
        alignment: HorizontalAlignment
    ) -> some View {
        if !values.isEmpty {
            VStack(alignment: alignment, spacing: 0) {
                Text(verbatim: title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.appSecondary)
                    .frame(height: rowHeight)
                    .offset(y: 4)
                ForEach(values.indices, id: \.self) { index in
                    Text(verbatim: values[index])
                        .font(valueFont.monospacedDigit())
                        .foregroundStyle(index == 0 ? .appPrimary : .appSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(height: rowHeight)
                        .accessibilityIdentifier("timer-recent.\(title).\(index)")
                }
            }
        }
    }

    private func timerDisplay(fontSize: CGFloat, numberHeight: CGFloat) -> some View {
        VStack(spacing: UIDevice.current.userInterfaceIdiom == .phone ? 8 : 14) {
            // Mirror the reserved action row so the digits stay centered.
            Color.clear.frame(height: compactControlSize)
            timerNumber(fontSize: fontSize, height: numberHeight)
            postSolveControls
        }
    }

    private var usesEdgeToEdgeManualEntry: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && verticalSizeClass == .regular
            && !isDuoInnerDisplay && !dynamicTypeSize.isAccessibilitySize
    }

    private func manualPresentation(edgeToEdge: Bool) -> Binding<ManualSolveContext?> {
        Binding(
            get: { usesEdgeToEdgeManualEntry == edgeToEdge ? manualContext : nil },
            set: { if $0 == nil, usesEdgeToEdgeManualEntry == edgeToEdge { setManualContext(nil) } }
        )
    }

    private func setManualContext(_ context: ManualSolveContext?) {
        var transaction = Transaction()
        // Only the keyboard should move the bottom panel. The full-screen backdrop stays in place.
        transaction.disablesAnimations = usesEdgeToEdgeManualEntry
        withTransaction(transaction) { manualContext = context }
    }

    private func manualEntryForm(_ context: ManualSolveContext, close: (() -> Void)? = nil) -> some View {
        ManualSolveEntryView(save: { milliseconds, penalty in
            model.saveManualSolve(milliseconds: milliseconds, penalty: penalty, context: context)
        }, close: close, isMultiBlind: model.isMultiBlind)
    }

    private func openManualEntry() {
        guard canUseTimerTouch, isScrambleReady else { return }
        setManualContext(model.manualSolveContext())
    }

    private func performSwipeAction(_ direction: TimerSwipeDirection) {
        guard canUseTimerTouch, model.allowsIdleActions else { return }
        switch direction.action() {
        case .none: break
        case .resultPanel: panelSolve = model.lastSolve ?? model.latestGroupSolve
        case .deleteLastSolve: solveToDelete = model.lastSolve ?? model.latestGroupSolve
        case .newScramble: model.refresh(.manual)
        case .manualEntry: openManualEntry()
        }
    }

    private func timerTouchSurface(cancelZoneTop: CGFloat? = nil, allowsScrambleSwipes: Bool = true) -> some View {
        TimerTouchSurface(
            isEnabled: canUseTimerInput,
            scrambleFrame: showsTimingLayout || !allowsScrambleSwipes ? .null : scrambleFrame,
            solveControlsFrame: showsSolveControls ? postSolveControlsFrame : .null,
            canHoldOverControls: { canUseTimerTouch && isScrambleReady && entryMethod == .timer },
            onDown: { feedback, minimumHold in
                guard canUseTimerTouch, isTiming || isScrambleReady else { return }
                guard entryMethod == .timer || isTiming else { return }
                if usesTimerHaptics, !model.usesInspection {
                    feedback.prepare()
                }
                model.press(.touch, delayTenths: startDelayTenths, minimumHold: minimumHold) {
                    guard usesTimerHaptics, !isInTimerCancelZone else { return }
                    // Request feedback while the touch is still held.
                    feedback.impactOccurred()
                }
            },
            onUp: {
                if entryMethod == .manual {
                    openManualEntry()
                } else if isInTimerCancelZone {
                    model.cancelPress(.touch)
                } else {
                    model.release(.touch)
                }
                isInTimerCancelZone = false
            },
            onCancel: {
                model.cancelPress(.touch)
                isInTimerCancelZone = false
            },
            canBeginSwipe: { canUseTimerTouch && model.allowsIdleActions },
            onSwipe: performSwipeAction,
            isReady: model.isTouchReady,
            hasSettledPress: model.hasSettledPress,
            cancelZoneHeight: Self.cancelZoneHeight,
            cancelZoneTop: cancelZoneTop,
            onCancelZoneChange: { isInTimerCancelZone = $0 }
        )
        .allowsHitTesting(canUseTimerInput)
        .accessibilityHidden(true)
    }

    private var phoneControls: some View {
        phoneControls(targetWidth: headerControlTargetWidth, height: controlRowHeight)
    }

    private func phoneControls(targetWidth: CGFloat, height: CGFloat,
                               projectPopoverHeight: CGFloat = EventPicker.defaultPopoverHeight,
                               assistPlacement: AssistScramble.Placement? = nil) -> some View {
        HStack(spacing: 0) {
            EventPicker(model: model, isPresented: $showsProjectList,
                        minimumTargetWidth: targetWidth, minimumTargetHeight: height,
                        maximumPopoverHeight: projectPopoverHeight)
            Spacer(minLength: 12)
            trailingControls(targetWidth: targetWidth, height: height, placement: assistPlacement)
        }
        .frame(height: height)
        .disabled(model.busy || isTiming)
    }

    private func currentScramble(width: CGFloat, availableHeight: CGFloat? = nil, fontScale: CGFloat = 1) -> some View {
        Group {
            if isPreparingScramble {
                if showsGenerating {
                    Text(language.text("生成中…", "Generating…"))
                        .foregroundStyle(.appSecondary)
                }
            } else if model.relayScrambles == nil {
                if let scramble = model.scramble, model.mode == .standard,
                   AssistMethod.inlineMethods(for: model.event) != nil {
                    InlineAssistLayout(event: model.event, scramble: scramble, availableHeight: availableHeight) {
                        scrambleFormula(width: width, fontScale: fontScale)
                    }
                    .id(model.event)
                } else {
                    scrambleFormula(width: width, fontScale: fontScale)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { scrambleFrame = $0 }
    }

    @ViewBuilder
    private func scrambleDiagram(alignment: SVGView.ContentAlignment = .bottomTrailing) -> some View {
        if model.relayScrambles != nil {
            RelayScrambleButton(multiBlindCount: model.isMultiBlind ? model.attempts : nil) { showsRelayScrambles = true }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment == .center ? .center : .bottomTrailing)
        } else {
            standardDiagram(alignment: alignment)
        }
    }

    private func standardDiagram(alignment: SVGView.ContentAlignment = .bottomTrailing) -> some View {
        let showsDiagram = isScrambleReady && diagramResult?.isDisplayed == true
        return SVGView(event: model.event, request: model.scramble.map(SVGView.Request.init),
                       nextRequest: model.nextScramble.map(SVGView.Request.init), alignment: alignment,
                       renderResult: $diagramResult)
            .opacity(showsDiagram ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(showsDiagram ? language.text("当前打乱状态图", "Current scramble diagram") : "")
            .accessibilityIdentifier(showsDiagram ? "timer.scramble-diagram" : "")
            .accessibilityHidden(!showsDiagram)
            .onDisappear { diagramResult = nil }
    }

    private func timerNumber(fontSize: CGFloat, height: CGFloat, minimumScale: CGFloat = 0.5) -> some View {
        Group {
            if let inspectionStart = model.inspectionStarted {
                let color = timerPressColor ?? .red
                TimelineView(.animation(minimumInterval: 0.1)) { _ in
                    let elapsed = inspectionStart.duration(to: .now)
                    let readout = switch TimerModel.penalty(forInspection: elapsed) {
                    case .dnf: "DNF"
                    case .plusTwo: "+2"
                    case nil: String(max(0, elapsed.components.seconds))
                    }
                    Text(readout)
                        .font(.system(size: fontSize, weight: .light, design: .rounded).monospacedDigit())
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(minimumScale)
                        .offset(y: readoutCenterAdjustment(fontSize: fontSize, scale: 1, weight: .light))
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .accessibilityLabel(language.text("WCA 观察", "WCA inspection"))
                        .accessibilityValue(readout)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { model.activateAccessibleTimer() }
                        .accessibilityIdentifier("timer.inspection")
                }
                .overlay(alignment: .bottom) {
                    Text(language.text("WCA 观察", "WCA inspection"))
                        .font(.footnote)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.appSecondary)
                        .alignmentGuide(.bottom) { $0[.top] - 6 }
                        .accessibilityHidden(true)
                }
            } else if isTiming, displayDuringSolve == .observation {
                let prompt = language.text("还原中", "Solving")
                timerPrompt(prompt, fontSize: fontSize, height: height, minimumScale: minimumScale)
                    .accessibilityLabel(language.text("停止计时", "Stop timer"))
                    .accessibilityValue(prompt)
                    .accessibilityIdentifier("timer.readout")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.activateAccessibleTimer() }
            } else {
                timerReadoutView(fontSize: fontSize, height: height, minimumScale: minimumScale)
            }
        }
        .allowsHitTesting(false)
    }

    private func timerPrompt(_ prompt: String, fontSize: CGFloat, height: CGFloat,
                             minimumScale: CGFloat) -> some View {
        let scale: CGFloat = 0.45
        return Text(prompt)
            .font(.system(size: fontSize * scale, weight: .regular, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(minimumScale)
            .offset(y: readoutCenterAdjustment(fontSize: fontSize, scale: scale, weight: .regular))
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .transition(.identity)
    }

    private func timerReadoutView(fontSize: CGFloat, height: CGFloat, minimumScale: CGFloat) -> some View {
        let entersManually = entryMethod == .manual && !isTiming
        let actionTitle = if entersManually {
            language.text("录入成绩", "Enter result")
        } else if isTiming {
            language.text("停止计时", "Stop timer")
        } else {
            language.text("开始计时", "Start timer")
        }
        let color = timerPressColor ?? timerDigits
        let crown = !showsTimingLayout && !model.isPressing && model.lastSolve?.resultSeconds != nil
            ? model.lastSolveCelebration?.crownKind : nil
        return TimelineView(.animation(minimumInterval: displayDuringSolve == .seconds ? 0.1 : 0.03,
                                paused: !isTiming)) { _ in
            let readout = timerReadoutContent(fontSize: fontSize)
            let finished = isTiming ? nil : model.lastSolve
            let multiTime = finished.flatMap { solve in
                solve.multiBlind.map { TimerModel.format($0.adjusted(solve.seconds)) }
            }
            let value = multiTime.map { String(readout.characters) + " " + $0 }
                ?? finished?.resultText ?? String(readout.characters)
            Group {
                if let multiTime {
                    VStack(spacing: 2) {
                        timerText(readout, crown: crown)
                        Text(multiTime)
                            .font(.system(size: fontSize * 0.31, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.appSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                } else {
                    timerText(readout, crown: crown)
                }
            }
            .foregroundStyle(color)
            .contentTransition(.identity)
            .lineLimit(1)
            .minimumScaleFactor(minimumScale)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .accessibilityLabel(actionTitle)
            .accessibilityValue(value)
            .accessibilityHint(crown.flatMap { SolveCelebration.toastTitle(for: [$0], in: language) } ?? "")
            .accessibilityIdentifier("timer.readout")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                if entersManually {
                    openManualEntry()
                } else if isTiming || isScrambleReady {
                    model.activateAccessibleTimer()
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func timerText(_ readout: AttributedString, crown: SolveCelebration.Kind?) -> some View {
        if let crown {
            let digits: String? = switch crown {
            case .ao5: "5"
            case .ao12: "12"
            default: nil
            }
            Text(readout)
                .textRenderer(RecordCrownRenderer(digits: digits, hasTrailingPlus: readout.characters.last == "+"))
        } else {
            Text(readout)
        }
    }

    private func timerReadoutContent(fontSize: CGFloat) -> AttributedString {
        let font = Font.system(size: fontSize, design: .rounded)
        if let start = model.started {
            let duration = start.duration(to: .now)
            if displayDuringSolve == .seconds {
                let readout = TimerDisplay.wholeSeconds(duration)
                return AttributedString(readout, attributes: AttributeContainer.font(font.monospacedDigit()))
            }
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            return TimerModel.timerReadout(seconds, fontSize: fontSize, showsPlus: false)
        }
        if let draft = model.draft {
            return TimerModel.timerReadout(draft.seconds, fontSize: fontSize, showsPlus: false)
        }
        return finishedTimerReadout(model.unconfirmedSolve ?? model.lastSolve, fontSize: fontSize,
                                    showsPlus: UIDevice.current.userInterfaceIdiom == .pad)
    }

    private func finishedTimerReadout(_ solve: Solve?, fontSize: CGFloat, showsPlus: Bool) -> AttributedString {
        if let solve, let result = solve.multiBlind {
            let title = (solve.penalty == .dnf ? "DNF " : "") + result.ratio
            return AttributedString(title, attributes: AttributeContainer.font(.system(size: fontSize * 0.64, design: .rounded)))
        }
        if solve?.penalty == .dnf {
            return AttributedString("DNF", attributes: AttributeContainer.font(.system(size: fontSize, design: .rounded)))
        }
        return TimerModel.timerReadout(solve?.resultSeconds ?? 0, fontSize: fontSize,
                                       showsPlus: showsPlus && solve?.penalty == .plusTwo)
    }

    private func readoutCenterAdjustment(fontSize: CGFloat, scale: CGFloat, weight: UIFont.Weight) -> CGFloat {
        func capCenterOffset(size: CGFloat, weight: UIFont.Weight) -> CGFloat {
            let base = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
            let font = UIFont(descriptor: descriptor, size: size)
            return (font.ascender + font.descender - font.capHeight) / 2
        }
        return capCenterOffset(size: fontSize, weight: .regular)
            - capCenterOffset(size: fontSize * scale, weight: weight)
    }

    private var showsSolveControls: Bool {
        !showsTimingLayout && model.lastSolve != nil && (confirmationMode == .auto
            || (confirmationMode == .ask && entryMethod == .manual))
    }

    private var postSolveControls: some View {
        Group {
            if showsSolveControls, let solve = model.lastSolve {
                let celebration = model.lastSolveCelebration
                let offsetStep: CGFloat = layoutDirection == .leftToRight ? 3 : -3
                let leadingOffset = offsetStep * (celebration == nil ? 1 : 1.5)

                HStack(spacing: 0) {
                    if solve.multiBlind == nil {
                        penaltyButton("+2", label: language.text("加两秒", "Add two seconds"),
                                      penalty: .plusTwo, solve: solve, horizontalOffset: leadingOffset)
                        penaltyButton("DNF", label: language.text("标记成绩无效", "Mark as did not finish"),
                                      penalty: .dnf, solve: solve, horizontalOffset: leadingOffset - offsetStep)
                    }
                    Button(role: .destructive) {
                        guard model.canPerformPostSolveAction(for: solve.id) else { return }
                        model.cancelPress()
                        solveToDelete = solve
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16))
                            .foregroundStyle(.appSecondary)
                            .modifier(CompactControlTarget(minimumWidth: compactControlSize,
                                                           horizontalOffset: leadingOffset - 2 * offsetStep, visualScale: 0.82))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text("删除这条成绩", "Delete this solve"))
                    if let celebration {
                        Button {
                            guard model.canPerformPostSolveAction(for: solve.id) else { return }
                            // A replay during the delay also satisfies the first playback.
                            _ = model.takeAutomaticCelebration()
                            playCelebration(celebration)
                            AppTelemetry.record(.featureUsed(.celebrationReplayed))
                        } label: {
                            Image(systemName: "party.popper")
                                .font(.system(size: 16))
                                .foregroundStyle(.appSecondary)
                                .modifier(CompactControlTarget(minimumWidth: compactControlSize,
                                                               horizontalOffset: leadingOffset - 3 * offsetStep, visualScale: 0.74))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(language.text("重播庆祝", "Replay celebration"))
                        .accessibilityIdentifier("timer.celebration-replay")
                    }
                }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { postSolveControlsFrame = $0 }
                .offset(x: layoutDirection == .leftToRight ? 2 : -2)
            } else {
                Color.clear
                    .allowsHitTesting(false)
            }
        }
        // Keep the readout and summary layout tied to the original row height.
        .frame(height: compactControlSize)
    }

    private func penaltyButton(_ title: String, label: String, penalty: SolvePenalty, solve: Solve,
                               horizontalOffset: CGFloat) -> some View {
        Button {
            guard model.canPerformPostSolveAction(for: solve.id) else { return }
            model.togglePenalty(penalty)
        } label: {
            TimerPenaltyLabel(title: title, selected: solve.penalty == penalty,
                              minimumWidth: compactControlSize, horizontalOffset: horizontalOffset)
                .opacity(solve.allowsPenaltyChange || solve.penalty == penalty ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("timer.penalty.\(penalty.rawValue)")
        .accessibilityAddTraits(solve.penalty == penalty ? .isSelected : [])
        .disabled(!solve.allowsPenaltyChange)
    }

    private func longestTimerWidth(parts: [String], fontSize: CGFloat) -> CGFloat {
        let wholeTime = parts.dropLast().joined()
        let fraction = (parts.last ?? "") + "+"
        func width(_ text: String, size: CGFloat, weight: UIFont.Weight) -> CGFloat {
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            let rounded = font.fontDescriptor.withDesign(.rounded) ?? font.fontDescriptor
            return (text as NSString).size(withAttributes: [.font: UIFont(descriptor: rounded, size: size)]).width
        }
        return ceil(width(wholeTime, size: fontSize, weight: .regular)
            + width(fraction, size: fontSize * 0.55, weight: .bold))
    }

    private func scrambleFormula(width: CGFloat, fontScale: CGFloat) -> some View {
        let placeholder = language.text("准备你的下一次挑战", "Ready for your next solve")
        let algorithm = model.scramble?.algorithm ?? placeholder
        let preservesMegaminxRows = model.mode == .standard && model.event == "minx"
        let alignsMegaminxRows = preservesMegaminxRows && model.scramble != nil
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let padWidthProgress = min(1, max(0, (width - 600) / 600))
        let preferredSize = isPad
            ? scrambleFontSize * (1 + 0.6 * padWidthProgress)
            : (preservesMegaminxRows ? standardMegaminxFontSize : scrambleFontSize)
        var fontSize = preferredSize * fontScale
        if alignsMegaminxRows {
            fontSize = AppTypography.scrambleFontSize(for: algorithm, preferredSize: fontSize, width: width)
        }
        let minimumSize = min(fontSize, 1)
        let sizes = Array(stride(from: fontSize, to: minimumSize, by: -0.5)) + [minimumSize]
        return ViewThatFits(in: .vertical) {
            ForEach(sizes, id: \.self) { size in
                Text(algorithm)
                    .font(.system(size: size, design: .monospaced))
                    .multilineTextAlignment(alignsMegaminxRows ? .leading : .center)
                    .lineSpacing((preservesMegaminxRows ? 4 : 7) * size / fontSize)
                    .fixedSize(horizontal: alignsMegaminxRows, vertical: true)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(algorithm)
        .accessibilityIdentifier(model.scramble == nil ? "timer.placeholder" : "timer.scramble")
    }

    private var projectMenu: some View {
        EventPicker(model: model, isPresented: $showsProjectList, minimumTargetWidth: headerControlTargetWidth)
    }

    private var padProjectToolbarAnchor: some View {
        // Let the system make room for the window controls and place the project on the tab row.
        Color.clear
            .frame(width: EventPicker.minimumButtonWidth, height: controlRowHeight)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if frame.minY >= 0 { padProjectAnchor = frame }
            }
            .padding(.leading, padProjectToolbarInset)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private var padProjectToolbarButton: some View {
        GeometryReader { geometry in
            if let anchor = padProjectAnchor {
                let bounds = geometry.frame(in: .global)
                let isRightToLeft = layoutDirection == .rightToLeft
                let leading = isRightToLeft ? bounds.maxX - anchor.maxX : anchor.minX - bounds.minX
                // The three icon-only tabs occupy about 154 pt at the center of the window.
                let tabBarReserve: CGFloat = 96
                let titleSpace = bounds.width / 2 - leading - tabBarReserve - EventPicker.minimumButtonWidth
                EventPicker(model: model, isPresented: $showsProjectList, large: true,
                            titleWidthLimit: titleSpace >= 24 ? titleSpace : 0,
                            minimumTargetWidth: headerControlTargetWidth)
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(model.busy || isTiming)
                    .offset(x: isRightToLeft ? -leading : leading, y: anchor.minY - bounds.minY)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
    }

#if DEBUG
    // Measure each production button without a constrained parent.
    @MainActor
    private func measurePickerWidths() {
        func width<V: View>(_ view: V, language: AppLanguage) -> CGFloat {
            let host = UIHostingController(rootView: view
                .fixedSize(horizontal: true, vertical: true)
                .environment(\.locale, language.locale)
                .dynamicTypeSize(.large))
            return host.sizeThatFits(in: CGSize(width: 2_000, height: 100)).width
        }
        let choices = ScrambleCatalog.standard + ScrambleCatalog.training
        let rows = AppLanguage.allCases.flatMap { language in
            choices.map { choice in
                ["language": language.rawValue, "id": choice.id,
                 "title": ScrambleCatalog.trainingSelectionTitle(choice.id, in: language) ?? choice.title(in: language),
                 "compactPicker": width(EventPicker.projectButton(event: choice.id, language: language, large: false,
                                                                  minimumTargetWidth: headerControlTargetWidth, action: {}),
                                        language: language),
                 "regularPicker": width(EventPicker.projectButton(event: choice.id, language: language, large: true,
                                                                  minimumTargetWidth: headerControlTargetWidth, action: {}),
                                        language: language)] as [String: Any]
            }
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL.documentsDirectory.appending(path: "picker-widths.json"), options: .atomic)
        } catch {
            assertionFailure("Could not save Picker measurements: \(error)")
        }
    }
#endif
    private var trailingControls: some View {
        trailingControls(targetWidth: headerControlTargetWidth, height: controlRowHeight)
    }

    @ViewBuilder
    private func trailingControls(targetWidth: CGFloat, height: CGFloat, placement: AssistScramble.Placement? = nil) -> some View {
        if canShowAssist {
            let assistPlacement = placement ?? (isDuoInnerDisplay || isDuoOuterDisplay ? .windowPanel : .sheet)
            assistButton(targetWidth: targetWidth, height: height, placement: assistPlacement)
        }
    }

    private func playCelebration(_ record: SolveCelebration) {
        showsCelebrationToast = false
        celebrationScoreMotion = .rest
        confettiBurst = (record, TimerConfetti())
    }

    private func stopCelebration() {
        showsCelebrationToast = false
        celebrationScoreMotion = .rest
        confettiBurst = nil
    }

    @ViewBuilder
    private var celebrationConfetti: some View {
        if let confettiBurst, isTimerActive, !showsTimingLayout {
            confettiBurst.effect.view(reduceMotion: reduceMotion)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var sharePromptClearance: CGFloat { showsScreenshotShare ? 44 + 10 : 0 }

    @ViewBuilder
    private var timerBottomToast: some View {
        if showsScreenshotShare {
            screenshotShareToast
        } else {
            celebrationToast
        }
    }

    @ViewBuilder
    private var celebrationToast: some View {
        if let confettiBurst, showsCelebrationToast, isTimerActive, !showsTimingLayout,
           let title = SolveCelebration.toastTitle(for: Set(confettiBurst.record.achievements.map(\.kind)), in: language) {
            celebrationPill(title)
                .padding(.horizontal, 12)
                .allowsHitTesting(false)
                .transition(reduceMotion ? .identity : .opacity)
        }
    }

    private func celebrationPill(_ title: String) -> some View {
        Label {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        } icon: {
            Image(systemName: "trophy.fill")
                .foregroundStyle(.appSecondary)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 11)
        .padding(.vertical, celebrationPillPadding)
        .background(.thickMaterial, in: .capsule)
        .background {
            Capsule()
                .fill(.black.opacity(0.04))
                .blur(radius: 5)
                .offset(y: 3)
        }
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier("timer.celebration-toast")
    }

    private func assistButton(targetWidth: CGFloat, height: CGFloat, placement: AssistScramble.Placement) -> some View {
        Button {
            guard !model.isPressing, let algorithm = model.scramble?.algorithm else { return }
            model.cancelPress()
            isInTimerCancelZone = false
            hasTimerKeyboardFocus = false
            assistScramble = AssistScramble(event: model.event,
                                            groupID: model.currentGroup?.id ?? SolveGroup.initialID(for: model.event),
                                            algorithm: algorithm,
                                            placement: placement)
            AppTelemetry.record(.featureUsed(.assistOpened))
        } label: {
            Image(systemName: "sparkles")
                .resizable()
                .scaledToFit()
                .frame(width: controlIconSize, height: controlIconSize)
                .frame(width: targetWidth, height: height, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(language.text("辅助公式", "Formula hints"))
        .accessibilityIdentifier("timer.formula-hints")
    }

    private var canShowAssist: Bool {
        !AssistMethod.available(for: model.event).isEmpty
            && isScrambleReady && !showsTimingLayout
    }
}

extension SolveCelebration {
    static func toastTitle(for kinds: Set<Kind>, in language: AppLanguage) -> String? {
        switch kinds {
        case [.first]: language.text("首次成绩", "First result")
        case [.single]: language.text("单次新纪录", "Single PB")
        case [.ao5]: language.text("Ao5 新纪录", "Ao5 PB")
        case [.ao12]: language.text("Ao12 新纪录", "Ao12 PB")
        case [.single, .ao5]: language.text("单次、Ao5 新纪录", "Single & Ao5 PBs")
        case [.single, .ao12]: language.text("单次、Ao12 新纪录", "Single & Ao12 PBs")
        case [.ao5, .ao12]: language.text("Ao5、Ao12 新纪录", "Ao5 & Ao12 PBs")
        case [.single, .ao5, .ao12]: language.text("单次、Ao5、Ao12 新纪录", "Single, Ao5 & Ao12 PBs")
        default: nil
        }
    }
}

struct RecordCrownRenderer: TextRenderer {
    let digits: String?
    let hasTrailingPlus: Bool

    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 4) }

    static func gold(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.78, green: 0.65, blue: 0.42)
            : Color(red: 0.56, green: 0.40, blue: 0.16)
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
        guard !layout.isTruncated, let line = layout.last,
              let glyph = line.reversed().lazy.flatMap({ $0.reversed() }).dropFirst(hasTrailingPlus ? 1 : 0).first else {
            return
        }

        let digit = glyph.typographicBounds
        let width = min(24, digit.width * 0.9)
        let height = width * 0.54
        let capTop = digit.origin.y - digit.ascent * 0.79
        let position = CGPoint(x: digit.rect.maxX - width * 0.35, y: capTop - height * 0.65)
        let gold = Self.gold(in: context.environment.colorScheme)

        // Keep the knockout in its own layer so it can only erase the gold.
        context.drawLayer { layer in
            layer.translateBy(x: position.x, y: position.y)
            layer.rotate(by: .degrees(17))
            layer.translateBy(x: -width / 2, y: -height / 2)
            layer.fill(Self.crownPath(width: width, height: height), with: .color(gold))
            if let digits {
                layer.blendMode = .destinationOut
                layer.draw(Text(digits).font(.system(size: height * 0.60, weight: .heavy, design: .rounded)),
                           at: CGPoint(x: width / 2, y: height * 0.70))
            }
        }
    }

    static func crownPath(width: CGFloat, height: CGFloat) -> Path {
        Path { path in
            path.addLines([
                .zero,
                CGPoint(x: width * 0.25, y: height * 0.37),
                CGPoint(x: width * 0.50, y: 0),
                CGPoint(x: width * 0.75, y: height * 0.37),
                CGPoint(x: width, y: 0),
                CGPoint(x: width * 0.94, y: height),
                CGPoint(x: width * 0.06, y: height)
            ])
            path.closeSubpath()
        }
    }
}

struct TimerConfetti {
    static let duration = 1.2
    private static let colors: [Color] = [
        .pink, .orange, .yellow, .green, .cyan, .blue, .purple
    ]

    private struct Particle {
        let side: CGFloat
        let inwardReach: CGFloat
        let riseHeight: CGFloat
        let spin: Double
        let phase: Double
        let width: CGFloat
        let color: Color
    }

    let start = ContinuousClock.now

    private let particles = (0..<64).map { index in
        Particle(
            side: index.isMultiple(of: 2) ? -1 : 1,
            inwardReach: .random(in: 0.22...0.64),
            riseHeight: .random(in: 0.48...0.72),
            spin: .random(in: -12...12),
            phase: .random(in: 0...(2 * .pi)),
            width: .random(in: 4...8),
            color: Self.colors[index % Self.colors.count]
        )
    }

    @ViewBuilder
    func view(reduceMotion: Bool) -> some View {
        if reduceMotion {
            paper(at: 0.40)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60)) { _ in
                paper(at: start.duration(to: .now) / .seconds(1))
            }
        }
    }

    private func paper(at elapsed: Double) -> some View {
        Canvas { context, size in
            guard elapsed < Self.duration else { return }
            let opacity = min(1, max(0, (Self.duration - elapsed) / 0.28))
            let rise = 1 - exp(-7 * elapsed)
            let drift = 1 - exp(-3.5 * elapsed)
            let fallTime = max(0, elapsed - 0.26)
            let fall = 0.30 * fallTime * fallTime
            for particle in particles {
                let inwardTravel = particle.inwardReach * drift
                let x = size.width * (0.5 + particle.side * (0.5 - inwardTravel))
                let y = size.height * (1 - particle.riseHeight * rise + fall)
                let width = particle.width * max(0.22, abs(cos(particle.phase + 11 * elapsed)))
                let shape = CGRect(x: -width / 2, y: -particle.width * 0.75, width: width, height: particle.width * 1.5)
                var piece = context
                piece.opacity = opacity
                piece.translateBy(x: x, y: y)
                piece.rotate(by: .radians(particle.phase + particle.spin * elapsed))
                piece.fill(Path(roundedRect: shape, cornerRadius: 1), with: .color(particle.color))
            }
        }
    }
}

private struct LandscapeScrambleLayout: Layout {
    private let minimumGap: CGFloat = 16
    private let maximumGap: CGFloat = 48

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let diagram = subviews.last else { return }
        let diagramSize = diagram.sizeThatFits(.unspecified)
        let formula = subviews.count > 1 ? subviews.first : nil
        let formulaProposal = ProposedViewSize(width: bounds.width,
                                              height: max(0, bounds.height - diagramSize.height - minimumGap))
        let formulaHeight = formula?.sizeThatFits(formulaProposal).height ?? 0
        let unusedHeight = max(0, bounds.height - formulaHeight - diagramSize.height)
        let gap = formula == nil ? 0 : min(maximumGap, max(minimumGap, unusedHeight / 3))
        let top = bounds.minY + max(0, unusedHeight - gap) / 2
        formula?.place(at: CGPoint(x: bounds.midX, y: top), anchor: .top, proposal: formulaProposal)
        diagram.place(at: CGPoint(x: bounds.midX, y: top + formulaHeight + gap),
                      anchor: .top, proposal: ProposedViewSize(diagramSize))
    }
}

struct TimerPenaltyLabel: View {
    @Environment(\.appSecondary) private var appSecondary
    let title: String
    let selected: Bool
    let minimumWidth: CGFloat
    let horizontalOffset: CGFloat

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(selected ? Color.accentColor : appSecondary)
            .modifier(CompactControlTarget(minimumWidth: minimumWidth, horizontalOffset: horizontalOffset))
    }
}

private struct CompactControlTarget: ViewModifier {
    let minimumWidth: CGFloat
    let horizontalOffset: CGFloat
    var visualScale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(visualScale)
            .offset(x: horizontalOffset)
            .padding(.horizontal, 10)
            .frame(minWidth: minimumWidth)
            .frame(height: 44)
            .contentShape(Rectangle())
    }
}

// Observe timer touches even when a selectable formula or result button is in front of the surface.
private struct TimerTouchSurface: UIViewRepresentable {
    var isEnabled: Bool
    var scrambleFrame: CGRect
    var solveControlsFrame: CGRect
    var canHoldOverControls: () -> Bool
    var onDown: (UIImpactFeedbackGenerator, Duration) -> Void
    var onUp: () -> Void
    var onCancel: () -> Void
    var canBeginSwipe: () -> Bool
    var onSwipe: (TimerSwipeDirection) -> Void
    var isReady: Bool
    var hasSettledPress: Bool
    var cancelZoneHeight: CGFloat
    var cancelZoneTop: CGFloat?
    var onCancelZoneChange: (Bool) -> Void

    func makeCoordinator() -> PressRecognizer { PressRecognizer() }

    func makeUIView(context: Context) -> Surface {
        Surface(recognizer: context.coordinator)
    }

    func updateUIView(_ view: Surface, context: Context) {
        view.update(with: self)
    }

    final class Surface: UIView {
        private let recognizer: PressRecognizer
        private let coveredRecognizer = PressRecognizer()

        init(recognizer: PressRecognizer) {
            self.recognizer = recognizer
            super.init(frame: .zero)
            coveredRecognizer.observesCoveredTouches = true
            let feedback = UIImpactFeedbackGenerator(style: .heavy, view: self)
            for recognizer in [recognizer, coveredRecognizer] {
                recognizer.surface = self
                recognizer.readyFeedback = feedback
            }
            addGestureRecognizer(recognizer)
        }

        required init?(coder: NSCoder) { nil }

        func update(with callbacks: TimerTouchSurface) {
            for recognizer in [recognizer, coveredRecognizer] {
                recognizer.callbacks = callbacks
                if recognizer.isEnabled != callbacks.isEnabled { recognizer.isEnabled = callbacks.isEnabled }
            }
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            if newWindow !== window { window?.removeGestureRecognizer(coveredRecognizer) }
            super.willMove(toWindow: newWindow)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window, coveredRecognizer.view !== window { window.addGestureRecognizer(coveredRecognizer) }
        }
    }

    final class PressRecognizer: UIGestureRecognizer {
        private enum Zone { case timer, scramble, controls }
        private static let controlHold = Duration.milliseconds(250)

        var callbacks: TimerTouchSurface?
        var readyFeedback: UIImpactFeedbackGenerator?
        weak var surface: Surface?
        var observesCoveredTouches = false
        private var initialPoint: CGPoint?
        private var movement = TimerTouchMovement.press
        private var canSwipe = false
        private var zone = Zone.timer
        private var holdTask: Task<Void, Never>?

        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            // A result button starts tracking on touch-down. Let it track until the timer wins the hold.
            if zone == .controls { return false }
            return super.canBePrevented(by: preventingGestureRecognizer)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard initialPoint == nil, touches.count == 1, let touch = touches.first,
                  let readyFeedback, let callbacks, let surface else {
                state = .failed
                return
            }
            let point = touch.location(in: surface.window)
            canSwipe = callbacks.canBeginSwipe()
            let hitsSurface = touch.view === surface || touch.view?.isDescendant(of: surface) == true
            guard hitsSurface != observesCoveredTouches else {
                state = .failed
                return
            }
            if hitsSurface {
                zone = .timer
            } else if callbacks.solveControlsFrame.contains(point), callbacks.canHoldOverControls() {
                zone = .controls
            } else if callbacks.scrambleFrame.contains(point), canSwipe {
                zone = .scramble
                initialPoint = point
                return
            } else {
                state = .failed
                return
            }
            initialPoint = point
            callbacks.onDown(readyFeedback, zone == .controls ? Self.controlHold : .zero)
            if zone == .controls {
                holdTask = Task { [weak self] in
                    do { try await Task.sleep(for: Self.controlHold) }
                    catch { return }
                    guard let self, self.state == .possible, self.movement == .press else { return }
                    // Take over before release so a long hold can't also activate the button.
                    self.state = .began
                }
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let point = touches.first?.location(in: surface?.window) else { return }
            trackMovement(to: point)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let initialPoint, let point = touches.first?.location(in: surface?.window) else { return }
            trackMovement(to: point)
            guard state != .failed else { return }
            let movement = self.movement
            if movement == .press, (zone == .scramble || (zone == .controls && state == .possible)) {
                state = .failed
                return
            }
            self.initialPoint = nil
            state = .recognized
            if movement == .swipe || movement == .committedSwipe {
                let translation = CGSize(width: point.x - initialPoint.x, height: point.y - initialPoint.y)
                if let direction = TimerSwipeDirection(translation: translation) {
                    if zone == .timer { callbacks?.onCancel() }
                    callbacks?.onSwipe(direction)
                } else if zone == .timer {
                    callbacks?.onUp()
                }
            } else {
                callbacks?.onUp()
            }
        }

        private func trackMovement(to point: CGPoint) {
            guard let initialPoint, let callbacks else { return }
            let translation = CGSize(width: point.x - initialPoint.x, height: point.y - initialPoint.y)
            let previousMovement = movement
            movement = movement.next(translation: translation, isReady: callbacks.isReady,
                                     canSwipe: canSwipe && !callbacks.hasSettledPress,
                                     keepsTimerPress: zone == .timer)
            switch movement {
            case .press:
                break
            case .cancelZone:
                updateCancelZone(at: point, callbacks: callbacks)
            case .swipe, .committedSwipe:
                guard previousMovement == .press else { return }
                if zone == .controls { callbacks.onCancel() }
                if zone != .timer, state == .possible { state = .began }
            case .failed:
                state = .failed
            }
        }

        private func updateCancelZone(at point: CGPoint, callbacks: TimerTouchSurface) {
            let top = callbacks.cancelZoneTop ?? surface?.window?.safeAreaInsets.top ?? 0
            let withinUpperBoundary = callbacks.cancelZoneTop == nil || point.y >= top
            callbacks.onCancelZoneChange(withinUpperBoundary && point.y <= top + callbacks.cancelZoneHeight)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            state = .cancelled
        }

        override func reset() {
            holdTask?.cancel()
            holdTask = nil
            if initialPoint != nil, zone != .scramble { callbacks?.onCancel() }
            initialPoint = nil
            movement = .press
            canSwipe = false
            zone = .timer
            super.reset()
        }
    }
}

private struct CelebrationScoreMotion {
    let emphasis: CGFloat
    let sway: CGFloat

    static let rest = Self(emphasis: 0, sway: 0)
    static let steps: [(motion: Self, milliseconds: Int)] = [
        (Self(emphasis: 1, sway: -1), 180),
        (Self(emphasis: 1, sway: 1), 160),
        (Self(emphasis: 1, sway: -0.72), 160),
        (Self(emphasis: 1, sway: 0.56), 160),
        (.rest, 260)
    ]
}

private struct ScoreCelebration {
    let record: SolveCelebration
    let motion: CelebrationScoreMotion

    func motion(for kind: SolveCelebration.Kind) -> CelebrationScoreMotion? {
        record.achievements.contains { $0.kind == kind } ? motion : nil
    }
}

private struct TimerSummary: View {
    @Environment(\.appText) private var appText
    enum TextSize { case compact, large }

    let model: TimerModel
    let height: CGFloat
    let scoreCelebration: ScoreCelebration?
    var twoColumns = false
    var textSize: TextSize = .compact
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var preferredFontSize: CGFloat = 13
    @ScaledMetric(relativeTo: .title3) private var largeFontSize: CGFloat = 20

    private static let averageKinds: [SolveAverage] = [.mo3, .ao5, .ao12]

    var body: some View {
        let solves = model.groupSolves
        if !solves.isEmpty {
            if model.isMultiBlind {
                multiBlindSummary(for: solves)
            } else {
                summary(for: solves)
            }
        }
    }

    private func rowSize(rows: CGFloat) -> (font: CGFloat, height: CGFloat) {
        let preferredSize = textSize == .large ? largeFontSize : preferredFontSize
        let maximumRowHeight = textSize == .compact ? 20 : preferredSize / 0.76
        let rowHeight = min(maximumRowHeight, height / rows)
        let fontSize = min(preferredSize, rowHeight * 0.76)
        return (fontSize, rowHeight)
    }

    private func multiBlindSummary(for solves: [Solve]) -> some View {
        let language = locale.appLanguage
        let valid = solves.compactMap(MultiBlind.Entry.init)
        let best = valid.min { $0.score < $1.score }
        let size = rowSize(rows: 3)
        return VStack(spacing: 0) {
            row(nil, value: "\(valid.count.formatted()) / \(solves.count.formatted())",
                accessibilityName: language.text("有效成绩次数 / 总次数", "Valid solves / Total attempts"),
                id: "count", fontSize: size.font, height: size.height)
            row("best", value: best?.resultText ?? "—", accessibilityName: language.text("最佳成绩", "Best result"),
                id: "best", fontSize: size.font, height: size.height)
            row("score", value: best.map { String($0.score.points) } ?? "—",
                accessibilityName: language.text("最高得分", "Best score"),
                id: "score", fontSize: size.font, height: size.height)
        }
    }

    private func summary(for solves: [Solve]) -> some View {
        let language = locale.appLanguage
        let latestCount = SolveAverage.ao12.count
        var validCount = 0
        var total = 0.0
        var best: Solve?
        var recent: [Solve] = []

        for solve in solves {
            if let seconds = solve.resultSeconds {
                validCount += 1
                total += seconds
                if let fastest = best, let fastestSeconds = fastest.resultSeconds {
                    if seconds < fastestSeconds || (seconds == fastestSeconds && Solve.newestFirst(solve, fastest)) {
                        best = solve
                    }
                } else {
                    best = solve
                }
            }

            if recent.count < latestCount || Solve.newestFirst(solve, recent[latestCount - 1]) {
                let index = recent.firstIndex { Solve.newestFirst(solve, $0) } ?? recent.endIndex
                recent.insert(solve, at: index)
                if recent.count > latestCount { recent.removeLast() }
            }
        }

        let (fontSize, rowHeight) = rowSize(rows: twoColumns ? 3 : 6)
        let overall = VStack(spacing: 0) {
            row(nil, value: "\(validCount.formatted()) / \(solves.count.formatted())",
                accessibilityName: language.text("有效成绩次数 / 总次数", "Valid solves / Total attempts"),
                id: "count", fontSize: fontSize, height: rowHeight)
            if let best {
                row("mean", value: TimerModel.format(total / Double(validCount)),
                    accessibilityName: language.text("总平均", "Overall mean"),
                    id: "mean", fontSize: fontSize, height: rowHeight)
                row("best", value: best.resultText, accessibilityName: language.text("最好单次", "Best single"),
                    id: "best", fontSize: fontSize, height: rowHeight,
                    celebrationMotion: scoreCelebration?.motion(for: .single) ?? scoreCelebration?.motion(for: .first))
            }
        }
        let rolling = VStack(spacing: 0) {
            ForEach(Self.averageKinds.filter { recent.count >= $0.count }, id: \.self) { kind in
                let value = kind.summarize(recent.prefix(kind.count)).mean.map(TimerModel.format) ?? "DNF"
                let motion: CelebrationScoreMotion? = switch kind {
                case .ao5: scoreCelebration?.motion(for: .ao5)
                case .ao12: scoreCelebration?.motion(for: .ao12)
                default: nil
                }
                row(kind.title, value: value, accessibilityName: kind.title,
                    id: kind.title, fontSize: fontSize, height: rowHeight, celebrationMotion: motion)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        return Group {
            if twoColumns {
                HStack(spacing: 12) {
                    overall
                    rolling
                }
            } else {
                VStack(spacing: 0) {
                    overall
                    rolling
                }
            }
        }
    }

    private func row(_ title: String?, value: String, accessibilityName: String,
                     id: String, fontSize: CGFloat, height: CGFloat,
                     celebrationMotion: CelebrationScoreMotion? = nil) -> some View {
        let motion = celebrationMotion ?? .rest
        let color = celebrationMotion == nil ? appText : resultBestColor(for: colorScheme)
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let title {
                Text("\(title):")
                    .foregroundStyle(.appSecondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
            Text(value)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18)) { content in
                    content.foregroundStyle(color)
                }
                .scaleEffect(1 + 0.22 * motion.emphasis, anchor: .leading)
                .offset(x: 2 * motion.sway)
        }
            .font(.system(size: fontSize, weight: .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityName)
            .accessibilityValue(value)
            .accessibilityIdentifier("timer-summary.\(id)")
    }
}

struct SVGView: UIViewRepresentable {
    enum ContentAlignment: String {
        case bottomTrailing = "right bottom"
        case topTrailing = "right top"
        case center
    }

    struct Request: Equatable {
        let id: UUID
        let svg: String
        var palette: PuzzlePalette?

        func using(_ palette: PuzzlePalette?) -> Self {
            var copy = self
            copy.palette = palette
            return copy
        }

        init(id: UUID, svg: String) {
            self.id = id
            self.svg = svg
        }

        init(_ scramble: Scramble) {
            self.init(id: scramble.id, svg: scramble.svg)
        }
    }

    struct RenderResult: Equatable {
        let requestID: UUID
        let isDisplayed: Bool
    }

    @Environment(\.puzzlePalettes) private var palettes
    let event: String
    let request: Request?
    let nextRequest: Request?
    var alignment: ContentAlignment = .bottomTrailing
    var renderResult: Binding<RenderResult?>?
    var source: DiagramSource = .timer
    @Environment(\.scenePhase) private var scenePhase

#if DEBUG
    var stallForTesting = false
#endif

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ view: UIView, context: Context) {
#if DEBUG
        context.coordinator.stallForTesting = stallForTesting
#endif
        context.coordinator.renderResult = renderResult
        context.coordinator.setAlignment(alignment)
        let palette = palettes.palette(for: event)
        context.coordinator.update(in: view, request: request?.using(palette), nextRequest: nextRequest?.using(palette),
                                   isForeground: scenePhase == .active)
    }

    func makeCoordinator() -> Coordinator { Coordinator(source: source) }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        @MainActor private final class Slot {
            let view: WKWebView
            var request: Request?
            var navigation: WKNavigation?
            var isReady = false

            init(in container: UIView, delegate: WKNavigationDelegate) {
                let configuration = WKWebViewConfiguration()
                configuration.defaultWebpagePreferences.allowsContentJavaScript = false
                configuration.ignoresViewportScaleLimits = false
                view = WKWebView(frame: container.bounds, configuration: configuration)
                view.isOpaque = false
                view.backgroundColor = .clear
                view.scrollView.isScrollEnabled = false
                view.scrollView.pinchGestureRecognizer?.isEnabled = false
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.navigationDelegate = delegate
                container.addSubview(view)
            }

            func discard() {
                view.navigationDelegate = nil
                view.stopLoading()
                view.removeFromSuperview()
            }
        }

        private var alignment = ContentAlignment.bottomTrailing
        private var slots: [Slot] = []
        private var visible: Slot?
        private var requested: Request?
        private var failedPrefetchID: UUID?
        private var result: RenderResult?
        private var isForeground = false
        private var firstFailure: (reason: FailureReason, wasForeground: Bool)?
        private var didRetry = false
        private var isExhausted = false
        private var deadline: Task<Void, Never>?
        private let timeout: Duration
        private let loadPage: @MainActor (WKWebView, String) -> WKNavigation?
        private let onFailure: @MainActor (DiagramRenderFailure) -> Void
        private var pendingPerformance: (
            start: AppTelemetry.PerformanceMeasurement,
            path: TimerPerformanceMetric.PreparationPath
        )?
        var renderResult: Binding<RenderResult?>?

#if DEBUG
        fileprivate var stallForTesting = false
        private static let stallsRenderingForUITest: Bool = {
            let environment = ProcessInfo.processInfo.environment
            return environment["CUBEGIN_UI_TEST_DIAGRAM_TIMEOUT"] == "1"
                && environment["CUBEGIN_UI_TEST_SESSION"].flatMap(UUID.init(uuidString:)) != nil
        }()
#endif

        private let source: DiagramSource

        init(source: DiagramSource = .timer, timeout: Duration = .seconds(2),
             loadPage: @escaping @MainActor (WKWebView, String) -> WKNavigation? = {
                 $0.loadHTMLString($1, baseURL: nil)
             },
             onFailure: (@MainActor (DiagramRenderFailure) -> Void)? = nil) {
            self.source = source
            self.timeout = timeout
            self.loadPage = loadPage
            self.onFailure = onFailure ?? { AppTelemetry.record($0, source: source) }
        }

        func setAlignment(_ value: ContentAlignment) {
            guard alignment != value else { return }
            alignment = value
            if let requested, result?.isDisplayed == true { presentFormula(for: requested) }
            discardSlots()
        }

        func update(in container: UIView, request: Request?, nextRequest: Request?, isForeground: Bool) {
            updateForeground(isForeground)
            if request != requested { beginRequest(request) }
            guard isForeground, let request else { return }
            // The timer can clear its binding while SwiftUI keeps this coordinator alive.
            if result?.requestID == request.id { publish(result) }
            guard !isExhausted else { return }
            if visible?.request != request {
                if let loaded = slots.first(where: { $0.request == request && $0.isReady }) {
                    show(loaded, for: request)
                } else {
                    startDeadline(in: container)
                    load(request, in: container)
                    return
                }
            }
            if let nextRequest, nextRequest.id != failedPrefetchID {
                load(nextRequest, in: container)
            }
        }

        func stop() {
            cancelDeadline()
            requested = nil
            result = nil
            renderResult = nil
            pendingPerformance = nil
            discardSlots()
        }

        private func beginRequest(_ request: Request?) {
            cancelDeadline()
            requested = request
            firstFailure = nil
            didRetry = false
            isExhausted = false
            visible?.view.isHidden = true
            publish(nil)
            pendingPerformance = nil
            if let request, renderResult != nil, let start = AppTelemetry.performanceStart() {
                let slot = slots.first { $0.request == request }
                let path: TimerPerformanceMetric.PreparationPath = if slot?.isReady == true {
                    .prefetchReady
                } else if slot?.navigation != nil {
                    .prefetchPending
                } else {
                    .onDemand
                }
                pendingPerformance = (start, path)
            }
        }

        private func updateForeground(_ foreground: Bool) {
            guard isForeground != foreground else { return }
            isForeground = foreground
            if !foreground {
                cancelDeadline()
                pendingPerformance = nil
                didRetry = false
            } else if isExhausted {
                isExhausted = false
                firstFailure = nil
                discardSlots()
            }
        }

        private func isActive(in container: UIView) -> Bool {
            isForeground && (container.window?.windowScene?.activationState ?? .foregroundActive) == .foregroundActive
        }

        private func load(_ request: Request, in container: UIView) {
            guard !slots.contains(where: { $0.request == request }) else { return }
            let slot: Slot
            let spare = slots.first { $0 !== visible }
            if let spare, spare.isReady {
                slot = spare
            } else {
                // An unfinished navigation belongs to its original request.
                if let spare { discard(spare) }
                slot = Slot(in: container, delegate: self)
                slots.append(slot)
            }
            slot.request = request
            slot.navigation = nil
            slot.isReady = false
            slot.view.isHidden = request != requested || visible != nil
#if DEBUG
            if stallForTesting || Self.stallsRenderingForUITest { return }
#endif
            let svg = request.palette?.applying(to: request.svg) ?? request.svg
            let encodedSVG = Data(svg.utf8).base64EncodedString()
            slot.navigation = loadPage(slot.view, """
                <!doctype html>
                <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
                <style>
                  html, body { width: 100%; height: 100%; margin: 0; overflow: hidden; }
                  img { display: block; width: 100%; height: 100%; object-fit: contain; object-position: \(alignment.rawValue); }
                </style>
                <img src="data:image/svg+xml;base64,\(encodedSVG)" alt="">
                """)
            if slot.navigation == nil { fail(slot, reason: .webNavigationFailed) }
        }

        private func show(_ slot: Slot, for request: Request) {
            cancelDeadline()
            visible?.view.isHidden = true
            slot.view.isHidden = false
            visible = slot
            firstFailure = nil
            didRetry = false
            isExhausted = false
            if let measurement = pendingPerformance {
                pendingPerformance = nil
                AppTelemetry.record(.scrambleDiagram(measurement.path, source: source), since: measurement.start)
            }
            publish(.init(requestID: request.id, isDisplayed: true))
        }

        private func discard(_ slot: Slot) {
            slots.removeAll { $0 === slot }
            if visible === slot { visible = nil }
            slot.discard()
        }

        private func discardSlots() {
            let discarded = slots
            slots.removeAll()
            visible = nil
            for slot in discarded { slot.discard() }
        }

        private func fail(_ slot: Slot, reason: FailureReason) {
            let container = slot.view.superview
            discard(slot)
            guard let request = slot.request else { return }
            guard request == requested else {
                failedPrefetchID = request.id
                return
            }
            guard !isExhausted, let container else { return }

            // A process exit can affect both WebViews. Detach spare views before loading again.
            for spare in slots.filter({ $0 !== visible }) { discard(spare) }
            if result?.requestID == request.id { presentFormula(for: request) }
            let foreground = isActive(in: container)
            if firstFailure == nil { firstFailure = (reason, foreground) }
            guard foreground else {
                cancelDeadline()
                return
            }
            if didRetry {
                finishFailure(for: request, reason: reason)
            } else {
                didRetry = true
                startDeadline(in: container)
                load(request, in: container)
            }
        }

        private func startDeadline(in container: UIView) {
            guard deadline == nil else { return }
            deadline = Task { @MainActor [weak self, weak container, timeout] in
                do { try await Task.sleep(for: timeout) }
                catch { return }
                guard !Task.isCancelled, let self else { return }
                self.deadline = nil
                guard let container, self.isActive(in: container), let request = self.requested else { return }
                self.finishFailure(for: request, reason: .webRenderTimedOut)
            }
        }

        private func cancelDeadline() {
            deadline?.cancel()
            deadline = nil
        }

        private func finishFailure(for request: Request, reason: FailureReason) {
            cancelDeadline()
            isExhausted = true
            pendingPerformance = nil
            // A slow navigation can still display the current diagram after timing is available.
            if reason != .webRenderTimedOut { discardSlots() }
            presentFormula(for: request)
            onFailure(.init(reason: reason, firstReason: firstFailure?.reason ?? reason,
                            firstWasForeground: firstFailure?.wasForeground ?? true, didRetry: didRetry))
        }

        private func presentFormula(for request: Request) {
            publish(.init(requestID: request.id, isDisplayed: false))
        }

        private func publish(_ value: RenderResult?) {
            result = value
            guard let renderResult, renderResult.wrappedValue != value else { return }
            // Cached results can be selected during updateUIView. Publish the latest result after that update.
            Task { @MainActor [weak self] in
                guard let self, let binding = self.renderResult, binding.wrappedValue != self.result else { return }
                binding.wrappedValue = self.result
            }
        }

        private func navigationFailed(_ webView: WKWebView, _ navigation: WKNavigation?, error: Error) {
            guard let navigation, let slot = slots.first(where: { $0.view === webView }),
                  slot.navigation === navigation else { return }
            let error = error as NSError
            if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled {
                discard(slot)
                return
            }
            fail(slot, reason: .webNavigationFailed)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let navigation, let slot = slots.first(where: { $0.view === webView }),
                  slot.navigation === navigation else { return }
            slot.navigation = nil
            slot.isReady = true
            if isForeground, let requested, slot.request == requested { show(slot, for: requested) }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            navigationFailed(webView, navigation, error: error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            navigationFailed(webView, navigation, error: error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard let slot = slots.first(where: { $0.view === webView }) else { return }
            fail(slot, reason: .webContentTerminated)
        }
    }
}

struct EventPicker: View {
    static let minimumButtonWidth: CGFloat = 44
    static let defaultPopoverHeight: CGFloat = 400
    @Bindable var model: TimerModel
    @Binding var isPresented: Bool
    var large = false
    var titleWidthLimit: CGFloat?
    var minimumTargetWidth = Self.minimumButtonWidth
    var minimumTargetHeight: CGFloat = 44
    var maximumPopoverHeight = Self.defaultPopoverHeight
    @Environment(\.locale) private var locale
    private var language: AppLanguage { locale.appLanguage }
    var body: some View {
        Self.projectButton(event: model.event, relay: model.selectedRelay, language: language, large: large, titleWidthLimit: titleWidthLimit,
                           minimumTargetWidth: minimumTargetWidth, minimumTargetHeight: minimumTargetHeight) {
            guard !model.isPressing else { return }
            isPresented = true
        }
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            EventSelectionPanel(selectedEvent: model.event, language: language, selectedRelay: model.selectedRelay,
                                maximumPopoverHeight: maximumPopoverHeight, onRelaySelection: { project in
                isPresented = false
                model.selectRelay(project)
            }) { mode, event in
                isPresented = false
                model.mode = mode
                model.eventSelection = event
            }
        }
    }

    static func projectButton(event: String, relay: RelayProject? = nil, language: AppLanguage, large: Bool,
                              titleWidthLimit: CGFloat? = nil, minimumTargetWidth: CGFloat = minimumButtonWidth,
                              minimumTargetHeight: CGFloat = 44, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            projectMenuLabel(event: event, relay: relay, language: language, large: large, titleWidthLimit: titleWidthLimit)
                .frame(minWidth: minimumTargetWidth, minHeight: minimumTargetHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .controlSize(large ? .regular : .small)
        .accessibilityLabel(language.text("打乱项目", "Event"))
        .accessibilityValue(relay?.accessibilityTitle(in: language) ?? ScrambleCatalog.title(event, in: language))
    }

    private static func projectMenuLabel(event: String, relay: RelayProject?, language: AppLanguage, large: Bool, titleWidthLimit: CGFloat?) -> some View {
        let iconID = String(event.prefix { $0 != "." })
        return HStack(spacing: 6) {
            if let relay {
                RelayProjectIcon(project: relay, badge: relay.badgeCount)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            } else {
                Image("Event-\(iconID)")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
            }
            let label = relay?.title(in: language, includeCount: relay?.badgeCount == nil)
                ?? ScrambleCatalog.trainingSelectionTitle(event, in: language)
            if titleWidthLimit != 0, let title = label {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: titleWidthLimit, alignment: .leading)
            }
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
        }
        .font(large ? .body.weight(.medium) : .subheadline.weight(.medium))
        .foregroundStyle(.primary)
    }

}

struct EventSelectionPanel: View {
    let selectedEvent: String?
    let language: AppLanguage
    let maximumPopoverHeight: CGFloat
    let standardTitle: String
    let onSelect: (ScrambleMode, String) -> Void
    private let selectedMode: ScrambleMode
    let selectedRelay: RelayProject?
    let onRelaySelection: ((RelayProject?) -> Void)?
    let modePrefix: String
    @State private var browsingMode: ScrambleMode?
    @State private var expandedTrainingGroups: Set<String>

    init(selectedEvent: String?, language: AppLanguage, standardTitle: String? = nil, selectedRelay: RelayProject? = nil,
         modePrefix: String = "event",
         maximumPopoverHeight: CGFloat = EventPicker.defaultPopoverHeight,
         onRelaySelection: ((RelayProject?) -> Void)? = nil,
         onSelect: @escaping (ScrambleMode, String) -> Void) {
        self.selectedEvent = selectedEvent
        self.selectedRelay = selectedRelay
        self.onRelaySelection = onRelaySelection
        self.modePrefix = modePrefix
        self.standardTitle = standardTitle ?? ScrambleMode.standard.title(in: language)
        self.language = language
        self.maximumPopoverHeight = maximumPopoverHeight
        self.onSelect = onSelect
        let training = ScrambleCatalog.training.first { $0.id == selectedEvent }
        selectedMode = training == nil ? .standard : .training
        _browsingMode = State(initialValue: selectedRelay == nil ? selectedMode : nil)
        _expandedTrainingGroups = State(initialValue: training.map { [$0.group(in: language)] } ?? [])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(ScrambleMode.allCases) { mode in
                    CapsuleSegmentButton(mode == .standard ? standardTitle : mode.title(in: language), isSelected: mode == browsingMode) {
                        browsingMode = mode
                    }
                    .accessibilityIdentifier("\(modePrefix).mode.\(mode.rawValue)")
                }
                if onRelaySelection != nil {
                    CapsuleSegmentButton(language.text("连拧", "Relay"), isSelected: browsingMode == nil) {
                        browsingMode = nil
                    }
                    .accessibilityIdentifier("event.mode.relay")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            if browsingMode == nil, let onRelaySelection {
                RelayProjectList(language: language, selected: selectedRelay, onSelect: onRelaySelection)
            } else {
                ScrollViewReader { scroll in
                    List {
                        if browsingMode == .standard {
                            ForEach(ScrambleCatalog.standard.filter { onRelaySelection != nil || $0.id != MultiBlind.event }) { projectRow($0, mode: .standard) }
                        } else {
                            ForEach(ScrambleCatalog.trainingGroups(in: language), id: \.self) { group in
                                trainingGroupRow(group)
                                if expandedTrainingGroups.contains(group) {
                                    ForEach(ScrambleCatalog.training.filter { $0.group(in: language) == group }) { choice in
                                        projectRow(choice, mode: .training)
                                            .padding(.leading, 16)
                                    }
                                }
                            }
                        }
                    }
                    .id(browsingMode)
                    .listStyle(.plain)
                    .onAppear {
                        if browsingMode == selectedMode, let selectedEvent {
                            scroll.scrollTo(selectedEvent, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(width: 300)
        .frame(idealHeight: maximumPopoverHeight, maxHeight: maximumPopoverHeight)
        .presentationCompactAdaptation(.popover)
    }

    private func trainingGroupRow(_ group: String) -> some View {
        let isExpanded = expandedTrainingGroups.contains(group)
        return Button {
            withAnimation {
                if isExpanded {
                    expandedTrainingGroups.remove(group)
                } else {
                    expandedTrainingGroups.insert(group)
                }
            }
        } label: {
            HStack {
                Text(group)
                Spacer()
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.appSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? language.text("已展开", "Expanded") : language.text("已折叠", "Collapsed"))
    }

    private func projectRow(_ choice: ScrambleChoice, mode: ScrambleMode) -> some View {
        Button {
            onSelect(mode, choice.id)
        } label: {
            HStack {
                Text(choice.title(in: language))
                Spacer()
                if choice.id == selectedEvent {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice.id == selectedEvent ? .isSelected : [])
        .accessibilityIdentifier("event.choice.\(choice.id)")
        .id(choice.id)
    }

}

struct CapsuleSegmentButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    init(_ title: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .appPrimary : .appSecondary)
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .frame(minWidth: 44)
                .background(isSelected ? Color.primary.opacity(0.08) : .clear, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct AppBackground: View {
    @Environment(\.appPalette) private var palette
    var body: some View {
        LinearGradient(
            colors: palette.background,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

extension View {
    func appBackground() -> some View {
        scrollContentBackground(.hidden)
            .background { AppBackground() }
    }
}

extension TimerModel {
    static func timerReadout(_ seconds: Double, fontSize: CGFloat, showsPlus: Bool) -> AttributedString {
        timerReadout(parts: displayParts(seconds), fontSize: fontSize, showsPlus: showsPlus)
    }

    static func timerReadout(parts: [String], fontSize: CGFloat, showsPlus: Bool) -> AttributedString {
        var parts = parts
        if showsPlus {
            parts[parts.count - 1] += "+"
        }
        var readout = AttributedString()
        for (index, part) in parts.enumerated() {
            let isMilliseconds = index == parts.count - 1
            let size = isMilliseconds ? fontSize * 0.55 : fontSize
            var run = AttributedString(part)
            run.font = .system(size: size, weight: isMilliseconds ? .bold : .regular, design: .rounded).monospacedDigit()
            readout.append(run)
        }
        return readout
    }
}
