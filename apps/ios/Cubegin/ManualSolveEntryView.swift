import SwiftUI

struct ManualSolveTime {
    static let digitCount = 8
    static let maximumMilliseconds = TimerDisplay.maximumMilliseconds

    private(set) var digits: [Character?]

    init(_ input: String = "") {
        digits = Array(repeating: nil, count: Self.digitCount)
        insert(input, at: 1)
    }

    var displayedDigits: String { String(digits.map { $0 ?? "0" }) }

    var milliseconds: Int? {
        guard let value = Int(displayedDigits) else { return nil }
        let seconds = value / 1_000 % 100
        let minutes = value / 100_000 % 100
        let hours = value / 10_000_000
        guard seconds < 60, minutes < 60 else { return nil }
        return (hours * 3_600 + minutes * 60 + seconds) * 1_000 + value % 1_000
    }

    @discardableResult
    mutating func insert(_ input: String, at position: Int) -> Int {
        // Start at minutes for the usual seven digits, or at hours for a full pasted time.
        let count = input.filter(\.isNumber).count
        var index = position == 1 && count == Self.digitCount ? 0 : position
        guard count <= digits.count - index else { return position }
        for character in input {
            guard index < digits.count else { break }
            guard let value = character.wholeNumberValue, (0...9).contains(value) else { continue }
            digits[index] = Character(String(value))
            index += 1
        }
        return index
    }

    mutating func clearDigit(at index: Int) {
        digits[index] = nil
    }
}

struct ManualSolveEntryView: View {
    let save: (Int?, SolvePenalty?) -> String?
    let close: (() -> Void)?
    var isMultiBlind = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var time = ManualSolveTime()
    @State private var activeIndex = 1
    @State private var focusRequest = 0
    @State private var penalty: SolvePenalty?
    @State private var saveError: String?
    private var language: AppLanguage { locale.appLanguage }
    private var canSave: Bool {
        guard let milliseconds = time.milliseconds else { return false }
        return penalty == .dnf || milliseconds > 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    timeInput
                    if !isMultiBlind {
                        HStack {
                            penaltyButton("+2", .plusTwo)
                            penaltyButton("DNF", .dnf)
                        }
                    }
                    if time.milliseconds == nil {
                        Text(language.text("分钟和秒必须在 00 到 59 之间。", "Minutes and seconds must be between 00 and 59."))
                            .foregroundStyle(.red)
                    }
                    if let saveError {
                        Text(saveError)
                            .foregroundStyle(.red)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(language.text("录入成绩", "Enter result"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.text("取消", "Cancel"), action: closeEntry)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isMultiBlind ? language.text("下一步", "Next") : language.text("保存", "Save")) {
                        saveError = save(time.milliseconds, penalty)
                        if saveError == nil { closeEntry() }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func closeEntry() {
        if let close {
            close()
        } else {
            dismiss()
        }
    }

    private var timeInput: some View {
        HStack(spacing: 4) {
            ForEach(time.digits.indices, id: \.self) { index in
                if index == 1 || index == 3 { Text(":").accessibilityHidden(true) }
                if index == 5 { Text(".").accessibilityHidden(true) }
                let digit = time.digits[index]
                let cell = RoundedRectangle(cornerRadius: 8)
                Button {
                    activeIndex = index
                    focusRequest += 1
                } label: {
                    Text(String(digit ?? "0"))
                        .foregroundStyle(digit == nil ? .appSecondary : .appPrimary)
                        .frame(maxWidth: 40, minHeight: 44)
                        .background(.quaternary, in: cell)
                        .overlay { cell.strokeBorder(index == activeIndex ? Color.accentColor : .clear, lineWidth: 2) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("第 %@ 位", "Digit %@", "\(index + 1)"))
                .accessibilityValue(String(digit ?? "0"))
                .accessibilityAddTraits(index == activeIndex ? .isSelected : [])
                .accessibilityIdentifier(index == 0 ? "manual-result.hour" : "manual-result.digit.\(index - 1)")
            }
        }
        .font(.title2.monospacedDigit())
        .environment(\.layoutDirection, .leftToRight)
        .background {
            ManualSolveKeyboard(
                label: language.text("用时", "Time"),
                displayedDigits: time.displayedDigits,
                focusRequest: focusRequest,
                insert: { activeIndex = time.insert($0, at: activeIndex) },
                delete: {
                    activeIndex = max(0, activeIndex - 1)
                    time.clearDigit(at: activeIndex)
                }
            )
        }
    }

    private func penaltyButton(_ title: String, _ value: SolvePenalty) -> some View {
        Button {
            penalty = penalty == value ? nil : value
        } label: {
            Text(verbatim: title)
                .frame(minWidth: 48)
        }
        .buttonStyle(.bordered)
        .tint(penalty == value ? .accentColor : .secondary)
        .background(penalty == value ? Color.accentColor.opacity(0.16) : .clear, in: Capsule())
        .accessibilityAddTraits(penalty == value ? .isSelected : [])
    }
}

private struct ManualSolveKeyboard: UIViewRepresentable {
    let label: String
    let displayedDigits: String
    let focusRequest: Int
    let insert: (String) -> Void
    let delete: () -> Void

    func makeUIView(context: Context) -> DigitField {
        let field = DigitField()
        field.delegate = field
        // The iPad number pad floats over the leading hour cell.
        field.keyboardType = UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad
        // Keep a backing character for the delete key. The visible cells own the draft.
        field.text = "0"
        field.textColor = .clear
        field.tintColor = .clear
        field.accessibilityIdentifier = "manual-result.time"
        return field
    }

    func updateUIView(_ field: DigitField, context: Context) {
        field.accessibilityLabel = label
        field.accessibilityValue = displayedDigits
        field.insertDigits = insert
        field.removeDigit = delete
        if field.focusRequest != focusRequest {
            field.focusRequest = focusRequest
            field.requestFocus()
        }
    }

    final class DigitField: UITextField, UITextFieldDelegate {
        var focusRequest = 0
        var insertDigits: ((String) -> Void)?
        var removeDigit: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { requestFocus() }
        }

        func requestFocus() {
            // Focus after UIKit installs the field in the presentation's window.
            DispatchQueue.main.async { [weak self] in
                guard let self, window != nil, !isFirstResponder else { return }
                becomeFirstResponder()
            }
        }

        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                       replacementString string: String) -> Bool {
            if string.isEmpty {
                removeDigit?()
            } else {
                insertDigits?(string)
            }
            return false
        }

        override func paste(_ sender: Any?) {
            if let text = UIPasteboard.general.string { insertDigits?(text) }
        }
    }
}
