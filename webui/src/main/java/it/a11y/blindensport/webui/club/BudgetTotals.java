package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.BudgetEntry;

import java.math.BigDecimal;
import java.util.List;
import java.util.function.Predicate;

/**
 * A year's Vereinsbudget figures, as in the app's BudgetSummary: PRAE counts
 * as an event cost and as an expense. Entries of an unknown category count
 * as expenses (BudgetEntry.isIncome).
 */
public record BudgetTotals(BigDecimal fixedSubsidy, BigDecimal donation, BigDecimal loggedEventCost,
                           BigDecimal prae, BigDecimal otherExpense, BigDecimal income, BigDecimal loggedExpense) {

    /** {@code entries} are the year's budget entries, {@code prae} the year's PRAE total. */
    public static BudgetTotals of(List<BudgetEntry> entries, BigDecimal prae) {
        return new BudgetTotals(sum(entries, category("fixedSubsidy")), sum(entries, category("donation")),
                sum(entries, category("eventCost")), prae, sum(entries, category("otherExpense")),
                sum(entries, BudgetEntry::isIncome), sum(entries, b -> !b.isIncome()));
    }

    public BigDecimal eventCost() {
        return loggedEventCost.add(prae);
    }

    public BigDecimal expenses() {
        return loggedExpense.add(prae);
    }

    public BigDecimal balance() {
        return income.subtract(expenses());
    }

    private static Predicate<BudgetEntry> category(String name) {
        return b -> name.equals(b.category());
    }

    private static BigDecimal sum(List<BudgetEntry> entries, Predicate<BudgetEntry> which) {
        return entries.stream().filter(which).map(BudgetEntry::amount).reduce(BigDecimal.ZERO, BigDecimal::add);
    }
}
