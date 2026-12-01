package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.Attendance;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;
import it.a11y.blindensport.webui.club.ClubModels.EventMember;
import it.a11y.blindensport.webui.club.ClubModels.Membership;
import it.a11y.blindensport.webui.members.MemberRecord;
import it.a11y.blindensport.webui.prae.PraeCalculator.AccountName;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import javax.xml.parsers.DocumentBuilderFactory;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Same scenarios as the app's ActivityOverviewTests. */
class ActivityOverviewTest {
    private static ClubEvent event(String id, String kind, String title, String start, String end, String notes,
                                   String eventType) {
        return new ClubEvent(id, kind, title, "Torball", "Graz", "", "", "", "", Instant.parse(start),
                Instant.parse(end), notes, "", null, null, null, List.of(), "", eventType);
    }

    private static MemberRecord member(String id, String first, String last) {
        return new MemberRecord(id, first, last, "", "", "", "", "", "", "", null, "", "", "", "", "", true, null);
    }

    @Test
    void listsEventsAndTournamentsOfTheYearByDateButNoTrainings() {
        List<ClubEvent> events = List.of(
                event("party", "event", "Weihnachtsfeier", "2026-12-12T17:00:00Z", "2026-12-12T21:00:00Z", "  Mit Buffet \n", ""),
                event("cup", "tournament", "Torball-Cup", "2026-03-07T08:00:00Z", "2026-03-08T16:00:00Z", "", ""),
                event("training", "training", "Torballtraining", "2026-02-01T17:00:00Z", "2026-02-01T19:00:00Z", "", ""),
                event("old", "tournament", "Alt", "2025-12-31T08:00:00Z", "2025-12-31T16:00:00Z", "", ""));

        List<ActivityOverview.Row> rows = ActivityOverview.rows(2026, events, List.of(), List.of(), List.of(),
                Map.of(), Map.of());

        assertEquals(List.of("Torball-Cup", "Weihnachtsfeier"), rows.stream().map(r -> r.event().title()).toList());
        assertEquals("Turnier", rows.get(0).typeName());
        assertEquals("Mit Buffet", rows.get(1).notes(), "note trimmed");
        assertEquals("Torball", rows.get(1).typeName(), "older plain events fall back to the sport, like typeName");
    }

    @Test
    void anEventWithoutTypeOrSportIsAVeranstaltung() {
        ClubEvent party = new ClubEvent("p", "event", "Feier", "", "Graz", "", "", "", "",
                Instant.parse("2026-06-01T10:00:00Z"), Instant.parse("2026-06-01T12:00:00Z"), "", "", null, null, null,
                List.of(), "", "");
        assertEquals("Veranstaltung", ActivityOverview.rows(2026, List.of(party), List.of(), List.of(), List.of(),
                Map.of(), Map.of()).get(0).typeName());
    }

    @Test
    void tournamentAttendeesAreThosePresentEventAttendeesThosePicked() {
        ClubEvent cup = event("cup", "tournament", "Cup", "2026-03-07T08:00:00Z", "2026-03-07T16:00:00Z", "", "");
        ClubEvent party = event("party", "event", "Feier", "2026-06-01T10:00:00Z", "2026-06-01T12:00:00Z", "", "");
        Map<String, MemberRecord> members = new HashMap<>();
        members.put("zoe", member("zoe", "Zoe", "Auer"));
        members.put("max", member("max", "Max", "Berger"));
        members.put("ida", member("ida", "Ida", "Cerny"));
        Map<String, AccountName> accounts = Map.of("acc", new AccountName("Uli", "Dorn"));
        List<Membership> memberships = List.of(
                new Membership("m-zoe", "t", "zoe", null, "player", null),
                new Membership("m-max", "t", "max", null, "coach", null),
                new Membership("m-ida", "t", "ida", null, "player", null),
                new Membership("m-acc", "t", null, "acc", "player", null));
        List<Attendance> attendances = List.of(
                new Attendance("a1", "cup", "m-max", true, null),
                new Attendance("a2", "cup", "m-zoe", true, null),
                new Attendance("a3", "cup", "m-ida", false, null),
                new Attendance("a4", "cup", "m-acc", true, null),
                new Attendance("a5", "party", "m-max", true, null)); // same person once
        List<EventMember> picked = List.of(
                new EventMember("e1", "party", "max", null),
                new EventMember("e2", "party", "ida", null),
                new EventMember("e3", "cup", "zoe", null)); // only plain events use picks

        List<ActivityOverview.Row> rows = ActivityOverview.rows(2026, List.of(cup, party), attendances, memberships,
                picked, members, accounts);

        assertEquals(List.of("Zoe Auer", "Max Berger", "Uli Dorn"), rows.get(0).attendees());
        assertEquals(List.of("Max Berger", "Ida Cerny"), rows.get(1).attendees());
    }

    @Test
    void excelSerialIsTheCalendarDay() {
        assertEquals(46023, ActivityOverviewXlsx.excelSerial(LocalDate.of(2026, 1, 1)));
        assertEquals(46088, ActivityOverviewXlsx.excelSerial(LocalDate.of(2026, 3, 7)));
    }

    @Test
    void theWorkbookHasHeaderRowsAndEscapedText() throws Exception {
        ClubEvent cup = event("cup", "tournament", "Cup <A&B>", "2026-03-07T08:00:00Z", "2026-03-08T16:00:00Z", "", "");
        ClubEvent party = event("party", "event", "Feier", "2026-06-01T10:00:00Z", "2026-06-01T20:00:00Z", "Mit Buffet", "");
        List<ActivityOverview.Row> rows = List.of(
                new ActivityOverview.Row(cup, "Turnier", List.of("Zoe Auer", "Max Berger"), ""),
                new ActivityOverview.Row(party, "Vereinsveranstaltung", List.of(), "Mit Buffet"));

        Map<String, String> parts = unzip(ActivityOverviewXlsx.of(2026, rows));

        assertEquals(java.util.Set.of("[Content_Types].xml", "_rels/.rels", "xl/workbook.xml",
                "xl/_rels/workbook.xml.rels", "xl/styles.xml", "xl/worksheets/sheet1.xml"), parts.keySet());
        for (Map.Entry<String, String> part : parts.entrySet()) {
            DocumentBuilderFactory.newInstance().newDocumentBuilder()
                    .parse(new ByteArrayInputStream(part.getValue().getBytes(StandardCharsets.UTF_8)));
        }
        String sheet = parts.get("xl/worksheets/sheet1.xml");
        ActivityOverviewXlsx.HEADERS.forEach(h -> assertTrue(sheet.contains(">" + h + "</t>"), h));
        assertTrue(sheet.contains("Cup &lt;A&amp;B&gt;"), sheet);
        assertTrue(sheet.contains("Zoe Auer, Max Berger"), sheet);
        assertTrue(sheet.contains("<c r=\"A2\" s=\"2\"><v>46088</v></c><c r=\"B2\" s=\"2\"><v>46089</v></c>"),
                "multi-day tournament gets an end date");
        assertFalse(sheet.contains("r=\"B3\""), "one-day event: no end date");
        assertTrue(sheet.contains("<autoFilter ref=\"A1:F3\"/>"), sheet);
        assertTrue(parts.get("xl/workbook.xml").contains("name=\"Aktivitäten 2026\""));
        assertTrue(parts.get("xl/workbook.xml").contains("'Aktivitäten 2026'!$A$1:$F$3</definedName>"),
                "hidden filter range matches the autoFilter");
        assertEquals("Vereinsaktivitäten 2026.xlsx", ActivityOverviewXlsx.fileName(2026));
    }

    private static Map<String, String> unzip(byte[] zip) throws IOException {
        Map<String, String> parts = new HashMap<>();
        try (ZipInputStream in = new ZipInputStream(new ByteArrayInputStream(zip))) {
            for (ZipEntry e = in.getNextEntry(); e != null; e = in.getNextEntry()) {
                parts.put(e.getName(), new String(in.readAllBytes(), StandardCharsets.UTF_8));
            }
        }
        return parts;
    }
}
