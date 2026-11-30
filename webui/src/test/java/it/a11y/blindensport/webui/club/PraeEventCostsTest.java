package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.Attendance;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** Same scenario as the app's BudgetSummaryTests.testPraeEventsListsEachEventOnceWithItsTotalSortedByDate. */
class PraeEventCostsTest {
    private static ClubEvent training(String id, String title, String start) {
        Instant at = Instant.parse(start);
        return new ClubEvent(id, "training", title, "Torball", "Graz", "", "", "", "", at, at, "", "", null, null,
                null, List.of(), "");
    }

    private static Attendance prae(String event, String amount) {
        return new Attendance(event + amount, event, "m", true, amount == null ? null : new BigDecimal(amount));
    }

    @Test
    void eachEventOnceWithItsTotalSortedByDate() {
        List<ClubEvent> events = List.of(
                training("june", "Juni-Training", "2026-06-01T16:00:00Z"),
                training("march", "März-Training", "2026-03-01T17:00:00Z"),
                training("none", "Ohne PRAE", "2026-04-01T16:00:00Z"),
                training("old", "Vorjahr", "2025-05-01T16:00:00Z"));
        List<Attendance> attendances = List.of(prae("june", "40"), prae("june", "20"), prae("march", "30"),
                prae("none", null), prae("old", "99"));

        List<PraeEventCosts.Row> rows = PraeEventCosts.rows(2026, events, attendances);

        assertEquals(List.of("März-Training", "Juni-Training"), rows.stream().map(r -> r.event().title()).toList());
        assertEquals(List.of(new BigDecimal("30"), new BigDecimal("60")), rows.stream().map(PraeEventCosts.Row::amount).toList());
        assertEquals(new BigDecimal("90"), PraeEventCosts.total(rows));
        assertEquals("Training", rows.get(0).event().typeName());
    }

    @Test
    void anEventStartingOnNewYearsEveInGrazCountsForTheOldYear() {
        // 23:30 UTC on 31 December is already 1 January in Graz.
        List<ClubEvent> events = List.of(training("ny", "Silvester", "2026-12-31T23:30:00Z"));
        List<PraeEventCosts.Row> rows = PraeEventCosts.rows(2027, events, List.of(prae("ny", "10")));
        assertEquals(1, rows.size(), "the year follows the club's time zone, like the budget entries");
    }
}
