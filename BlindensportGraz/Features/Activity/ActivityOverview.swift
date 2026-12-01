import Foundation

/// Verein › "Aktivitäten": the club's events and tournaments of one year
/// (no trainings), by date, with who took part and the note.
enum ActivityOverview {
    struct Row: Identifiable, Equatable {
        let id: UUID
        let startDate: Date
        let endDate: Date
        let title: String
        let typeName: String
        /// Names, by last name.
        let attendees: [String]
        let notes: String
    }

    /// The club's calendar (Graz): years and days are counted in Vienna time,
    /// as in the web UI and MCP, whatever time zone the phone is in.
    static let clubCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        return calendar
    }()

    private static func isListed(_ event: SportEvent) -> Bool {
        event.kind == "event" || event.kind == "tournament"
    }

    /// The years to offer: every year with an event or tournament, and the current one, newest first.
    static func years(events: [SportEvent], now: Date = .now, calendar: Calendar = clubCalendar) -> [Int] {
        var years = Set(events.filter(isListed).map { calendar.component(.year, from: $0.startDate) })
        years.insert(calendar.component(.year, from: now))
        return years.sorted(by: >)
    }

    static func rows(year: Int, events: [SportEvent], calendar: Calendar = clubCalendar) -> [Row] {
        let shown = events.filter { event in
            isListed(event) && calendar.component(.year, from: event.startDate) == year
        }
        let rows: [Row] = shown.map { event in
            Row(id: event.id, startDate: event.startDate, endDate: event.endDate, title: event.title,
                typeName: event.typeName.isEmpty ? "Veranstaltung" : event.typeName, attendees: attendees(of: event),
                notes: event.notes.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return rows.sorted { ($0.startDate, $0.title) < ($1.startDate, $1.title) }
    }

    /// Tournaments: everyone marked present (as on the Teilnehmerliste).
    /// Club events: the people picked for the event, plus anyone marked
    /// present there. Each person once.
    static func attendees(of event: SportEvent) -> [String] {
        var seen = Set<UUID>()
        var people: [(last: String, first: String, name: String)] = []
        func add(id: UUID, last: String, first: String, name: String) {
            if seen.insert(id).inserted { people.append((last, first, name)) }
        }
        if event.kind == "event" {
            for direct in event.directMembers {
                add(id: direct.user?.id ?? direct.member?.id ?? direct.id,
                    last: direct.lastName, first: direct.firstName, name: direct.displayName)
            }
        }
        for membership in TeilnehmerlisteExporter.attendedMemberships(of: event) {
            add(id: membership.user?.id ?? membership.member?.id ?? membership.id,
                last: membership.lastName, first: membership.firstName, name: membership.displayName)
        }
        return people
            .sorted { ($0.last, $0.first, $0.name) < ($1.last, $1.first, $1.name) }
            .map(\.name)
    }
}
