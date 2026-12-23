import SwiftUI

/// Dense order row used on the queue: thumbnail, identity, bay, window,
/// service, checklist progress and status. Masters see the card without money.
struct JobCard: View {
    @Environment(AppStore.self) private var store
    let job: Job
    var showsPrice: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VehicleThumbnail(
                    assetName: job.assetName,
                    width: 92,
                    height: 118,
                    cornerRadius: 12,
                    photoURL: (job.photos.filter { $0.stage == .after }.max { $0.capturedAt < $1.capturedAt }
                        ?? job.photos.max { $0.capturedAt < $1.capturedAt }).map { store.photoURL($0) }
                )

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(job.vehicle)
                                .font(.app(size: 17, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text("\(job.customerName) · \(job.plate)")
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        StatusBadge(status: job.status, compact: true)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        metaRow(symbol: "building.columns", text: store.placeLabel(job))
                        metaRow(symbol: "clock", text: job.timeRangeText)
                        metaRow(symbol: "wrench.and.screwdriver", text: job.service)
                    }

                    HStack(spacing: 8) {
                        BrandProgressBar(
                            value: job.progress,
                            tint: job.status == .done ? Theme.success : Theme.accent
                        )
                        Text("\(Int(job.progress * 100))%")
                            .font(.app(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                    .padding(.top, 2)
                }
            }

            Divider()
                .background(Theme.divider)
                .padding(.vertical, 10)

            HStack(spacing: 8) {
                Image(systemName: job.progress >= 1 ? "checkmark.circle.fill" : "circle")
                    .font(.app(size: 15))
                    .foregroundStyle(job.progress >= 1 ? Theme.accent : Theme.textTertiary)
                Text(L10n.t("Baigta etapų: \(job.completedStepCount)/\(job.steps.count)", "\(job.completedStepCount)/\(job.steps.count) steps done", "\(job.completedStepCount)/\(job.steps.count) этапов завершено"))
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if showsPrice {
                    Text(Formatters.money(job.total))
                        .font(.app(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                Image(systemName: "chevron.right")
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .brandCard()
    }

    private func metaRow(symbol: String, text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.app(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 14)
            Text(text)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
    }
}
