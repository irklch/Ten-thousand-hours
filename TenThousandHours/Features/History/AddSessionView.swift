import SwiftUI

struct AddSessionView: View {
    @State var viewModel: AddSessionViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(
                        "Дата",
                        selection: $viewModel.date,
                        in: ...viewModel.latestSelectableDate,
                        displayedComponents: .date
                    )
                    .accessibilityIdentifier("add.date")
                }

                SessionDurationFields(
                    input: $viewModel.input,
                    validationMessage: viewModel.validationMessage,
                    identifierPrefix: "add"
                ) {
                    Text("Продолжительность")
                }
            }
            .navigationTitle("Новая сессия")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        if viewModel.save() {
                            dismiss()
                        }
                    }
                    .disabled(!viewModel.canSave)
                    .accessibilityIdentifier("add.save")
                }
            }
            .alert(
                "Ошибка",
                isPresented: Binding(
                    get: { viewModel.saveErrorMessage != nil },
                    set: { isPresented in
                        if !isPresented { viewModel.dismissSaveError() }
                    }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: viewModel.saveErrorMessage ?? "")
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(viewModel.isSaving)
    }
}
