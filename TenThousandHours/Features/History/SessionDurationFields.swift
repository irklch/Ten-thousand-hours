import SwiftUI

/// Секция формы с полями «Часы» и «Минуты». Общая для добавления и редактирования сессии.
struct SessionDurationFields<Header: View>: View {
    @Binding var input: SessionDurationInput
    let validationMessage: String?
    let identifierPrefix: String
    @ViewBuilder let header: () -> Header

    var body: some View {
        Section {
            DurationNumberField(title: "Часы", text: $input.hours, identifier: "\(identifierPrefix).hours")
            DurationNumberField(title: "Минуты", text: $input.minutes, identifier: "\(identifierPrefix).minutes")
        } header: {
            header()
        } footer: {
            if let validationMessage {
                Text(verbatim: validationMessage)
                    .accessibilityIdentifier("\(identifierPrefix).validation")
            }
        }
    }
}

/// Числовое поле длительности: ноль показывается placeholder'ом `0` и не мешает вводу,
/// в тексте остаются только цифры без лишних ведущих нулей.
private struct DurationNumberField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    let identifier: String
    @FocusState private var isFocused: Bool

    var body: some View {
        LabeledContent(title) {
            TextField(title, text: $text, prompt: Text(verbatim: "0"))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($isFocused)
                .accessibilityLabel(Text(title))
                .accessibilityIdentifier(identifier)
                .onChange(of: text) { oldValue, newValue in
                    let accepted = SessionDurationInput.acceptedFieldText(newValue, previous: oldValue)
                    if accepted != newValue {
                        text = accepted
                    }
                }
                .onChange(of: isFocused) { _, _ in
                    // И при фокусе, и при его потере нулевое значение становится пустым полем с placeholder'ом.
                    if SessionDurationInput.isZero(text), !text.isEmpty {
                        text = ""
                    }
                }
        }
    }
}
