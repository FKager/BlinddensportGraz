import SwiftUI

/// "Gesamt" row under a Vereinsbudget section, label and amount in bold.
/// Stacks from `.xxLarge` text like `TrainingRow` / `PraeEventRow`.
struct BudgetTotalRow: View {
    let amount: Double

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var isStacked: Bool { dynamicTypeSize >= .xxLarge }

    private var rowLayout: AnyLayout {
        isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.m))
    }

    var body: some View {
        rowLayout {
            Text("Gesamt").bold()
            if !isStacked { Spacer() }
            Text(amount, format: .currency(code: "EUR")).bold()
        }
        .accessibilityElement(children: .combine)
    }
}
