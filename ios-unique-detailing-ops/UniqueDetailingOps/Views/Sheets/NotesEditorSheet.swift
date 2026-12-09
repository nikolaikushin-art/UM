import SwiftUI

/// Editor for the job's free-form notes.
struct NotesEditorSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Theme.canvas.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: $text)
                        .focused($isFocused)
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(L10n.t("Kliento pageidavimai, pastabos apie kėbulą, susitarimai…", "Client wishes, body notes, agreements…", "Пожелания клиента, замечания по кузову, договорённости…"))
                                    .font(.system(size: 15))
                                    .foregroundStyle(Theme.textTertiary)
                                    .padding(18)
                                    .allowsHitTesting(false)
                            }
                        }
                        .frame(minHeight: 220)
                }
                .padding(Theme.gutter)
            }
            .navigationTitle(L10n.t("Pastabos", "Notes", "Заметки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Išsaugoti", "Save", "Сохранить")) {
                        store.updateNotes(jobID: jobID, notes: text)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.accent)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .onAppear {
            text = store.job(id: jobID)?.notes ?? ""
            isFocused = true
        }
    }
}
