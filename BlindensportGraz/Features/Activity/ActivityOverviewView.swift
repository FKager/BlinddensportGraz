import SwiftUI
import SwiftData

/// Verein › "Aktivitäten" (admin hub): the club's events and tournaments of
/// the selected year with date, name, type, attendees, note and cost, exportable
/// as an Excel file (`ActivityOverviewExporter`).
struct ActivityOverviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SportEvent.startDate) private var events: [SportEvent]
    /// Only synced with budget.manage (RLS); without it the cost is PRAE only.
    @Query private var budgetEntries: [BudgetEntry]
    @State private var year = ActivityOverview.clubCalendar.component(.year, from: .now)
    @State private var exportFile: Result<URL, any Error>?

    private var rows: [ActivityOverview.Row] {
        ActivityOverview.rows(year: year, events: events, budgetEntries: budgetEntries)
    }

    var body: some View {
        let rows = rows
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        List {
            Section(heading: "Jahr") {
                NumberPicker("Jahr", value: $year, values: ActivityOverview.years(events: events))
            }
            Section(heading: "Veranstaltungen und Turniere") {
                if rows.isEmpty {
                    EmptyStateView("Keine Aktivitäten", systemImage: "calendar",
                                   description: "Für \(String(year)) sind keine Veranstaltungen oder Turniere eingetragen.")
                } else {
                    ForEach(rows) { row in
                        if let event = eventsByID[row.id] {
                            NavigationLink(value: route(for: event)) { ActivityRow(row: row) }
                        } else {
                            ActivityRow(row: row)
                        }
                    }
                }
            }
        }
        .navigationTitle("Aktivitäten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ExportShareButton(file: exportFile, label: "Aktivitäten \(String(year)) als Excel exportieren")
            }
        }
        .task(id: ExportKey(year: year, rows: rows)) {
            exportFile = ExportShareButton.prepare("Aktivitäten") {
                try ActivityOverviewExporter.export(year: year, rows: rows)
            }
        }
        .refreshable {
            await SyncOrchestrationService.syncAll(modelContext: modelContext)
        }
    }

    private func route(for event: SportEvent) -> AppRoute {
        if let tournament = event as? Tournament { return .tournament(tournament) }
        return .event(event)
    }

    /// Rebuilds the file when the year or anything listed changes.
    private struct ExportKey: Equatable {
        let year: Int
        let rows: [ActivityOverview.Row]
    }
}
