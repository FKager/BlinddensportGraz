import SwiftUI

/// One row of Verein › "Aktivitäten": name, date · type, attendees, cost, note.
/// One VoiceOver element, read in that order.
struct ActivityRow: View {
    let row: ActivityOverview.Row

    /// Days in the club's time zone, like the Excel file and the web UI.
    private var dateText: String {
        let calendar = ActivityOverview.clubCalendar
        var style = Date.FormatStyle.dateTime.day().month().year()
        style.timeZone = calendar.timeZone
        let start = row.startDate.formatted(style)
        guard row.endDate > row.startDate, !calendar.isDate(row.endDate, inSameDayAs: row.startDate) else {
            return start
        }
        return "\(start) bis \(row.endDate.formatted(style))"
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
                 : "Teilnehmer:innen (\(row.attendees.count)): \(row.attendeesText)")
                .font(.subheadline)
            Text(row.cost.map { "Kosten: \($0.formatted(.currency(code: "EUR")))" } ?? "Keine Kosten eingetragen")
                .font(.subheadline)
            Text(row.notes.isEmpty ? "Keine Notiz" : "Notiz: \(row.notes)")
                .font(.subheadline)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}
