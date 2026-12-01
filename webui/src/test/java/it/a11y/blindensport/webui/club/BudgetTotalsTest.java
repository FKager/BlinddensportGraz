package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.BudgetEntry;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** The app's BudgetSummaryTests, for the web UI's Vereinsbudget figures. */
class BudgetTotalsTest {
    private static BudgetEntry entry(String category, String amount) {
        return new BudgetEntry(category + amount, category, new BigDecimal(amount), Instant.parse("2026-03-01T12:00:00Z"),
                "", null, "");
    }

    @Test
    void praeIsAnEventCostAndAnExpense() {
        BudgetTotals t = BudgetTotals.of(List.of(entry("fixedSubsidy", "1200"), entry("donation", "200"),
                entry("eventCost", "240.50"), entry("otherExpense", "35")), new BigDecimal("90"));

        assertEquals(new BigDecimal("1200"), t.fixedSubsidy());
        assertEquals(new BigDecimal("200"), t.donation());
        assertEquals(new BigDecimal("1400"), t.income());
        assertEquals(new BigDecimal("330.50"), t.eventCost(), "event-cost entries + PRAE");
        assertEquals(new BigDecimal("365.50"), t.expenses(), "logged expenses + PRAE");
        assertEquals(new BigDecimal("1034.50"), t.balance());
    }

    @Test
    void unknownCategoryCountsAsExpense() {
        BudgetTotals t = BudgetTotals.of(List.of(entry("somethingNew", "150")), BigDecimal.ZERO);
        assertEquals(BigDecimal.ZERO, t.income());
        assertEquals(new BigDecimal("150"), t.expenses());
    }
}
