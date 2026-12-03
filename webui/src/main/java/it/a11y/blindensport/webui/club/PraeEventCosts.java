package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.Attendance;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;

import java.math.BigDecimal;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

import static it.a11y.blindensport.webui.members.Dates.CLUB_ZONE;

/**
 * Vereinsbudget "PRAE nach Veranstaltung": the events, trainings and
 * tournaments of a year with PRAE entered, each with its PRAE total, by
 * date. Port of the app's BudgetSummary.praeEvents (an event counts in the
 * year it starts).
 */
public final class PraeEventCosts {
    public record Row(ClubEvent event, BigDecimal amount) {
    }

    private PraeEventCosts() {
    }

    /** The events of {@code year}, the ones whose attendances are to be read. */
    public static List<ClubEvent> eventsOf(int year, List<ClubEvent> events) {
        return events.stream().filter(e -> e.startDate().atZone(CLUB_ZONE).getYear() == year).toList();
    }

    public static List<Row> rows(int year, List<ClubEvent> events, List<Attendance> attendances) {
        Map<String, ClubEvent> byId = eventsOf(year, events).stream()
                .collect(Collectors.toMap(ClubEvent::id, Function.identity()));
        Map<String, BigDecimal> totals = new LinkedHashMap<>();
        for (Attendance a : attendances) {
            if (a.attended() && a.praeAmount() != null && byId.containsKey(a.eventId())) {
                totals.merge(a.eventId(), a.praeAmount(), BigDecimal::add);
            }
        }
        return totals.entrySet().stream()
                .map(t -> new Row(byId.get(t.getKey()), t.getValue()))
                .sorted(Comparator.comparing((Row r) -> r.event().startDate()).thenComparing(r -> r.event().title()))
                .toList();
    }

    public static BigDecimal total(List<Row> rows) {
        return rows.stream().map(Row::amount).reduce(BigDecimal.ZERO, BigDecimal::add);
    }
}
