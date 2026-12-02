package it.a11y.blindensport.webui.club;

import it.a11y.blindensport.webui.club.ClubModels.Attendance;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;
import it.a11y.blindensport.webui.club.ClubModels.EventMember;
import it.a11y.blindensport.webui.club.ClubModels.Membership;
import it.a11y.blindensport.webui.members.MemberRecord;
import it.a11y.blindensport.webui.members.MemberStore;
import it.a11y.blindensport.webui.prae.PraeCalculator.AccountName;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;

import static it.a11y.blindensport.webui.members.Dates.CLUB_ZONE;

/**
 * Verein › "Aktivitäten": the club's events and tournaments of one year (no
 * trainings), by date, with who took part and the note. Port of the app's
 * ActivityOverview: tournaments list everyone marked present (as on the
 * Teilnehmerliste), plain events the people picked for them plus anyone
 * marked present; each person once, by last name.
 */
public final class ActivityOverview {
    /** {@code typeName} is never empty ("Veranstaltung" for a plain event without a type). */
    public record Row(ClubEvent event, String typeName, List<String> attendees, String notes) {
    }

    private record Person(String lastName, String firstName, String name) {
    }

    private ActivityOverview() {
    }

    /** Reads what the year needs as the signed-in user (RLS applies) and builds the rows. */
    public static List<Row> load(int year, ClubStore club, MemberStore roster) {
        List<ClubEvent> events = eventsOf(year, club.events());
        if (events.isEmpty()) {
            return List.of();
        }
        List<String> ids = events.stream().map(ClubEvent::id).toList();
        List<String> plainIds = events.stream().filter(e -> "event".equals(e.kind())).map(ClubEvent::id).toList();
        Map<String, MemberRecord> members = new HashMap<>();
        roster.all(false).forEach(m -> members.put(m.id().toLowerCase(Locale.ROOT), m));
        return rows(year, events, club.attendances(ids), club.memberships(),
                plainIds.isEmpty() ? List.of() : club.eventMembers(plainIds), members, club.accounts());
    }

    /** Events and tournaments starting in {@code year}. */
    public static List<ClubEvent> eventsOf(int year, List<ClubEvent> events) {
        return events.stream()
                .filter(e -> "event".equals(e.kind()) || "tournament".equals(e.kind()))
                .filter(e -> e.startDate().atZone(CLUB_ZONE).getYear() == year)
                .toList();
    }

    public static List<Row> rows(int year, List<ClubEvent> events, List<Attendance> attendances,
                                 List<Membership> memberships, List<EventMember> eventMembers,
                                 Map<String, MemberRecord> members, Map<String, AccountName> accounts) {
        Map<String, Membership> membershipsById = new HashMap<>();
        memberships.forEach(m -> membershipsById.put(m.id(), m));
        return eventsOf(year, events).stream()
                .map(e -> new Row(e, e.typeName().isBlank() ? "Veranstaltung" : e.typeName(),
                        attendees(e, attendances, membershipsById, eventMembers, members, accounts),
                        e.notes() == null ? "" : e.notes().strip()))
                .sorted(Comparator.comparing((Row r) -> r.event().startDate()).thenComparing(r -> r.event().title()))
                .toList();
    }

    private static List<String> attendees(ClubEvent event, List<Attendance> attendances,
                                          Map<String, Membership> memberships, List<EventMember> eventMembers,
                                          Map<String, MemberRecord> members, Map<String, AccountName> accounts) {
        Set<String> seen = new HashSet<>();
        List<Person> people = new ArrayList<>();
        if ("event".equals(event.kind())) {
            for (EventMember d : eventMembers) {
                if (event.id().equals(d.eventId()) && seen.add(key(d.userId(), d.memberId(), d.id()))) {
                    people.add(person(d.userId(), d.memberId(), members, accounts));
                }
            }
        }
        // First attendance row by id decides, like the Teilnehmerliste.
        List<Attendance> present = attendances.stream()
                .filter(a -> a.attended() && event.id().equals(a.eventId()))
                .sorted(Comparator.comparing(Attendance::id)).toList();
        for (Attendance a : present) {
            Membership m = memberships.get(a.membershipId());
            if (m != null && seen.add(key(m.userId(), m.memberId(), m.id()))) {
                people.add(person(m.userId(), m.memberId(), members, accounts));
            }
        }
        return people.stream()
                .sorted(Comparator.comparing(Person::lastName).thenComparing(Person::firstName)
                        .thenComparing(Person::name))
                .map(Person::name).toList();
    }

    private static String key(String userId, String memberId, String id) {
        return userId != null ? userId : memberId != null ? memberId : id;
    }

    private static Person person(String userId, String memberId, Map<String, MemberRecord> members,
                                 Map<String, AccountName> accounts) {
        if (userId != null && accounts.containsKey(userId)) {
            AccountName a = accounts.get(userId);
            String first = Objects.toString(a.firstName(), "");
            String last = Objects.toString(a.lastName(), "");
            String name = (first + " " + last).trim();
            return new Person(last, first, name.isEmpty() ? "?" : name);
        }
        MemberRecord m = memberId == null ? null : members.get(memberId);
        if (m != null) {
            String first = Objects.toString(m.firstName(), "");
            String last = Objects.toString(m.lastName(), "");
            String name = (first + " " + last).trim();
            return new Person(last, first, name.isEmpty() ? "?" : name);
        }
        return new Person("", "", "?");
    }
}
