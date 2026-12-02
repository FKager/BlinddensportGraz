import SwiftUI

/// One row of Vereinsbudget › "PRAE nach Veranstaltung": name, date and
/// type, PRAE cost. Stacks from `.xxLarge` text like `TrainingRow`.
struct PraeEventRow: View {
    let row: BudgetSummary.PraeEventCost

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var isStacked: Bool { dynamicTypeSize >= .xxLarge }

    private var rowLayout: AnyLayout {
        isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.m))
    }

    var body: some View {
        rowLayout {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(row.title)
                Text("\(row.date, format: .dateTime.day().month().year()) · \(row.typeName)")
                    .font(.caption)
                    .foregroundStyle(Theme.Palette.secondary)
            }
            if !isStacked { Spacer() }
            Text(row.amount, format: .currency(code: "EUR"))
                .foregroundStyle(Theme.Palette.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
