import SwiftUI

/// Full-screen look at one documentation photo.
struct PhotoPreviewSheet: View {
    let url: URL
    let stage: PhotoStage
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    ProgressView().tint(Theme.textSecondary)
                }
                .padding(.horizontal, 12)
            }
            .navigationTitle(stage.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityLabel(L10n.t("Pašalinti nuotrauką", "Delete photo", "Удалить фото"))
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
    }
}
