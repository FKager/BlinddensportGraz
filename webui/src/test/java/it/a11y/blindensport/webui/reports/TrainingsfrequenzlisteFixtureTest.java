package it.a11y.blindensport.webui.reports;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import it.a11y.blindensport.webui.club.ClubModels.Attendance;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;
import it.a11y.blindensport.webui.club.ClubModels.Membership;
import it.a11y.blindensport.webui.club.ClubModels.Team;
import it.a11y.blindensport.webui.members.MemberRecord;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.TestFactory;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Stream;

import static it.a11y.blindensport.webui.members.Dates.CLUB_ZONE;
import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * The Trainingsfrequenzliste scenarios in
 * Shared/ReportFixtures/trainingsfrequenzliste.json, which the app's
 * TrainingsfrequenzlisteFixtureTests.swift reads too.
 */
class TrainingsfrequenzlisteFixtureTest {
    private static final Path FIXTURE = Path.of("..", "Shared", "ReportFixtures", "trainingsfrequenzliste.json");

    private static MemberRecord member(JsonNode p) {
        return new MemberRecord(p.path("id").asString(), p.path("first").asString(), p.path("last").asString(), "", "", "",
                "", "", "", "", null, "", p.path("gender").asString(""), "", "", "", true, null);
    }

    @TestFactory
    Stream<DynamicTest> scenarios() throws IOException {
        JsonNode fixture = new JsonMapper().readTree(Files.readString(FIXTURE));
        Map<String, MemberRecord> members = new HashMap<>();
        fixture.path("people").forEach(p -> members.put(p.path("id").asString(), member(p)));
        List<Team> teams = new ArrayList<>();
        fixture.path("teams").forEach(t -> teams.add(new Team(t.path("id").asString(), t.path("name").asString(),
                t.path("sport").asString(), "")));
        List<Membership> memberships = new ArrayList<>();
        fixture.path("memberships").forEach(m -> memberships.add(new Membership(m.path("id").asString(),
                m.path("team").asString(), m.path("person").asString(), null, m.path("role").asString(), null)));

        List<DynamicTest> tests = new ArrayList<>();
        for (JsonNode s : fixture.path("scenarios")) {
            tests.add(DynamicTest.dynamicTest(s.path("name").asString(), () -> {
                int year = s.path("year").asInt();
                List<ClubEvent> events = new ArrayList<>();
                for (JsonNode t : s.path("trainings")) {
                    LocalDateTime begin = LocalDateTime.of(year, t.path("month").asInt(), t.path("day").asInt(),
                            t.path("hour").asInt(), 0);
                    List<String> teamIds = new ArrayList<>();
                    t.path("teams").forEach(id -> teamIds.add(id.asString()));
                    events.add(new ClubEvent(t.path("id").asString(), "training", t.path("title").asString(),
                            t.path("sport").asString(s.path("sport").asString()), t.path("location").asString(), "", "", "",
                            "", begin.atZone(CLUB_ZONE).toInstant(), begin.plusHours(2).atZone(CLUB_ZONE).toInstant(),
                            "", t.path("status").asString("open"), null, null, null, teamIds, ""));
                }
                List<Attendance> attendances = new ArrayList<>();
                int i = 0;
                for (JsonNode a : s.path("attendances")) {
                    attendances.add(new Attendance("a" + i++, a.path("event").asString(), a.path("membership").asString(),
                            a.path("attended").asBoolean(), null));
                }

                Trainingsfrequenzliste list = Trainingsfrequenzliste.of(s.path("sport").asString(), s.path("half").asInt(),
                        year, events, attendances, teams, memberships, members, Map.of());

                JsonNode want = s.path("expected");
                List<LocalDate> dates = new ArrayList<>();
                want.path("dates").forEach(d -> dates.add(LocalDate.parse(d.asString())));
                assertEquals(dates, list.dates());
                assertEquals(want.path("title").asString(), list.title());
                assertEquals(want.path("location").asString(), list.location());
                List<String> teamNames = new ArrayList<>();
                want.path("teams").forEach(t -> teamNames.add(t.asString()));
                assertEquals(teamNames, list.teams());
                List<List<Object>> expectedPeople = new ArrayList<>();
                for (JsonNode p : want.path("people")) {
                    List<LocalDate> attended = new ArrayList<>();
                    p.path("attended").forEach(d -> attended.add(LocalDate.parse(d.asString())));
                    expectedPeople.add(List.of(p.path("last").asString(),
                            p.path("roleSuffix").isNull() ? "-" : p.path("roleSuffix").asString(), attended));
                }
                List<List<Object>> actualPeople = list.people().stream().map(p -> List.<Object>of(p.lastName(),
                        p.roleSuffix() == null ? "-" : p.roleSuffix(),
                        p.attended().stream().sorted().toList())).toList();
                assertEquals(expectedPeople, actualPeople);
            }));
        }
        return tests.stream();
    }
}
