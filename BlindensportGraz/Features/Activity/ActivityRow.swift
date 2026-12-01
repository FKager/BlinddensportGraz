import SwiftUI

/// One row of Verein › "Aktivitäten": name, date · type, attendees, note.
/// One VoiceOver element, read in that order.
struct ActivityRow: View {
    let row: ActivityOverview.Row

    private var dateText: String {
        let start = row.startDate.formatted(.dateTime.day().month().year())
        guard row.endDate > row.startDate, !Calendar.current.isDate(row.endDate, inSameDayAs: row.startDate) else {
            return start
        }
        return "\(start) bis \(row.endDate.formatted(.dateTime.day().month().year()))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(row.title)
                .font(.headline)
            Text("\(dateText) · \(row.typeName)")
                .font(.subheadline)
                .foregroundStyle(Theme.Palette.secondary)
            Text(row.attendees.isEmpty
                 ? "Keine Teilnehmer:innen eingetragen"
                 : "Teilnehmer:innen (\(row.attendees.count)): \(row.attendees.joined(separator: ", "))")
                .font(.subheadline)
            if !row.notes.isEmpty {
                Text("Notiz: \(row.notes)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Palette.secondary)
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}
