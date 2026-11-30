import SwiftUI

struct EditSessionDurationView: View {
    @State var viewModel: EditSessionDurationViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Сейчас") {
                        Text(verbatim: viewModel.currentDurationText)
                    }
                    .accessibilityIdentifier("edit.current")
                }

                SessionDurationFields(
                    input: $viewModel.input,
                    validationMessage: viewModel.validationMessage,
                    identifierPrefix: "edit"
                ) {
                    Text("Новая продолжительность")
                }
            }
            .navigationTitle("Длительность")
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
