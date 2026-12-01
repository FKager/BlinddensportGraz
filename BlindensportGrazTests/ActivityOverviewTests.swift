import XCTest
import SwiftData
import ZIPFoundation
@testable import BlindensportGraz

/// Verein › "Aktivitäten": which events are listed, who counts as attendee,
/// and the Excel file.
@MainActor
final class ActivityOverviewTests: XCTestCase {
    private var context: ModelContext!
    private var calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return cal
    }()

    override func setUpWithError() throws {
        let config = ModelConfiguration(schema: AppModelSchema.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        context = ModelContext(try ModelContainer(for: AppModelSchema.schema, configurations: [config]))
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testListsEventsAndTournamentsOfTheYearByDateButNoTrainings() throws {
        let team = Team(name: "A", sport: "Torball")
        context.insert(team)
        let party = SportEvent(title: "Weihnachtsfeier", sport: "", location: "Graz",
                               startDate: date(2026, 12, 12), endDate: date(2026, 12, 12, hour: 22), notes: "  Mit Buffet \n")
        party.kind = "event"
        let cup = Tournament(title: "Torball-Cup", sport: "Torball", location: "Wien",
                             startDate: date(2026, 3, 7), endDate: date(2026, 3, 8))
        let training = Training(title: "Torballtraining", sport: "Torball", location: "Graz",
                                startDate: date(2026, 2, 1), teams: [team])
        let lastYear = Tournament(title: "Alt", sport: "Torball", location: "Graz",
                                  startDate: date(2025, 12, 31), endDate: date(2025, 12, 31))
        context.insert(party)
        context.insert(cup)
        context.insert(training)
        context.insert(lastYear)
        try context.save()

        let rows = ActivityOverview.rows(year: 2026, events: try context.fetch(FetchDescriptor<SportEvent>()), calendar: calendar)

        XCTAssertEqual(rows.map(\.title), ["Torball-Cup", "Weihnachtsfeier"])
        XCTAssertEqual(rows.last?.notes, "Mit Buffet", "note trimmed")
        XCTAssertEqual(rows.first?.typeName, cup.typeName)
        XCTAssertEqual(rows.last?.typeName, party.typeName.isEmpty ? "Veranstaltung" : party.typeName,
                       "an event without a type still names one")
        XCTAssertFalse(rows.contains { $0.typeName.isEmpty })
    }

    func testTournamentAttendeesAreThosePresentEventAttendeesThosePicked() throws {
        let team = Team(name: "A", sport: "Torball")
        let zoe = Member(firstName: "Zoe", lastName: "Auer")
        let max = Member(firstName: "Max", lastName: "Berger")
        let absent = Member(firstName: "Ida", lastName: "Cerny")
        context.insert(team)
        [zoe, max, absent].forEach { context.insert($0) }
        let zoeIn = TeamMembership(member: zoe, team: team)
        let maxIn = TeamMembership(member: max, team: team)
        let absentIn = TeamMembership(member: absent, team: team)
        [zoeIn, maxIn, absentIn].forEach { context.insert($0) }

        let cup = Tournament(title: "Cup", sport: "Torball", location: "Wien",
                             startDate: date(2026, 3, 7), endDate: date(2026, 3, 7), teams: [team])
        context.insert(cup)
        context.insert(Attendance(event: cup, membership: maxIn, attended: true))
        context.insert(Attendance(event: cup, membership: zoeIn, attended: true))
        context.insert(Attendance(event: cup, membership: absentIn, attended: false))

        let party = SportEvent(title: "Feier", sport: "", location: "Graz",
                               startDate: date(2026, 6, 1), endDate: date(2026, 6, 1))
        party.kind = "event"
        context.insert(party)
        context.insert(EventMembership(member: max, event: party))
        context.insert(EventMembership(member: absent, event: party))
        context.insert(Attendance(event: party, membership: maxIn, attended: true)) // same person once
        try context.save()

        XCTAssertEqual(ActivityOverview.attendees(of: cup), [zoeIn.displayName, maxIn.displayName])
        XCTAssertEqual(ActivityOverview.attendees(of: party), [maxIn.displayName, absentIn.displayName])
    }

    func testYearsOfferEveryYearWithAnEventOrTournamentAndTheCurrentOne() throws {
        let team = Team(name: "A", sport: "Torball")
        context.insert(team)
        let old = Tournament(title: "Alt", sport: "Torball", location: "Graz",
                             startDate: date(2018, 5, 1), endDate: date(2018, 5, 1))
        let training = Training(title: "T", sport: "Torball", location: "Graz", startDate: date(2015, 2, 1), teams: [team])
        context.insert(old)
        context.insert(training)
        try context.save()

        let years = ActivityOverview.years(events: try context.fetch(FetchDescriptor<SportEvent>()),
                                           now: date(2026, 12, 1), calendar: calendar)

        XCTAssertEqual(years, [2026, 2018], "trainings don't add a year")
    }

    func testTheClubCalendarIsVienna() {
        XCTAssertEqual(ActivityOverview.clubCalendar.timeZone.identifier, "Europe/Vienna")
    }

    func testExcelSerialIsTheLocalCalendarDay() {
        XCTAssertEqual(ActivityOverviewExporter.excelSerial(date(2026, 1, 1, hour: 0), calendar: calendar), 46023)
        XCTAssertEqual(ActivityOverviewExporter.excelSerial(date(2026, 1, 8, hour: 23), calendar: calendar), 46030)
    }

    func testExportWritesAWorkbookWithHeaderAndEscapedRows() throws {
        let rows = [
            ActivityOverview.Row(id: UUID(), startDate: date(2026, 3, 7), endDate: date(2026, 3, 8),
                                 title: "Cup <A&B>", typeName: "Turnier", attendees: ["Zoe Auer", "Max Berger"], notes: ""),
            ActivityOverview.Row(id: UUID(), startDate: date(2026, 6, 1), endDate: date(2026, 6, 1, hour: 22),
                                 title: "Feier", typeName: "Vereinsveranstaltung", attendees: [], notes: "Mit Buffet"),
        ]

        let url = try ActivityOverviewExporter.export(year: 2026, rows: rows, calendar: calendar)
        XCTAssertEqual(url.lastPathComponent, "Vereinsaktivitäten 2026.xlsx")

        let archive = try Archive(url: url, accessMode: .read)
        XCTAssertEqual(Set(archive.map(\.path)), ["[Content_Types].xml", "_rels/.rels", "xl/workbook.xml",
                                                  "xl/_rels/workbook.xml.rels", "xl/styles.xml", "xl/worksheets/sheet1.xml"])
        var data = Data()
        _ = try archive.extract(try XCTUnwrap(archive["xl/worksheets/sheet1.xml"])) { data.append($0) }
        let sheet = try XCTUnwrap(String(data: data, encoding: .utf8))

        for header in ActivityOverviewExporter.headers { XCTAssertTrue(sheet.contains(">\(header)</t>"), header) }
        XCTAssertTrue(sheet.contains("Cup &lt;A&amp;B&gt;"))
        XCTAssertTrue(sheet.contains("Zoe Auer, Max Berger"))
        XCTAssertTrue(sheet.contains("<c r=\"A2\" s=\"2\"><v>46088</v></c><c r=\"B2\" s=\"2\"><v>46089</v></c>"),
                      "multi-day tournament gets an end date")
        XCTAssertFalse(sheet.contains("r=\"B3\""), "one-day event: no end date")
        XCTAssertTrue(sheet.contains("Mit Buffet"))
        XCTAssertTrue(sheet.contains("<autoFilter ref=\"A1:F3\"/>"))
        var workbook = Data()
        _ = try archive.extract(try XCTUnwrap(archive["xl/workbook.xml"])) { workbook.append($0) }
        XCTAssertTrue(String(decoding: workbook, as: UTF8.self).contains("'Aktivitäten 2026'!$A$1:$F$3</definedName>"),
                      "hidden filter range matches the autoFilter")
        for part in archive where part.path.hasSuffix(".xml") || part.path.hasSuffix(".rels") {
            var xml = Data()
            _ = try archive.extract(part) { xml.append($0) }
            XCTAssertTrue(XMLParser(data: xml).parse(), "\(part.path) is well-formed XML")
        }
    }
}
