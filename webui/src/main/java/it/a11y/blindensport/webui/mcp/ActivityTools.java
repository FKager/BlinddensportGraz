package it.a11y.blindensport.webui.mcp;

import io.quarkiverse.mcp.server.Tool;
import io.quarkiverse.mcp.server.ToolArg;
import it.a11y.blindensport.webui.auth.Permission;
import it.a11y.blindensport.webui.club.ActivityOverview;
import it.a11y.blindensport.webui.club.ActivityOverviewXlsx;
import jakarta.inject.Inject;

import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static it.a11y.blindensport.webui.mcp.McpToolSupport.requirePermission;
import static it.a11y.blindensport.webui.members.Dates.CLUB_ZONE;

/**
 * MCP tools for Verein › "Aktivitäten": a year's events and tournaments with
 * attendees, note and cost, as data or as the Excel file (one-time link). Same
 * rules as every MCP tool (see {@link McpToolSupport}); needs club.manage,
 * like the screen in the app and the web UI.
 */
public class ActivityTools {
    private static final String XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    @Inject
    McpToolRunner runner;

    @Inject
    McpFiles files;

    @Inject
    McpConfig config;

    @Tool(description = "The club's events and tournaments of a year (no trainings), by date, each with type, "
            + "attendees (tournaments: marked present; events: the people picked plus anyone marked present; "
            + "athletes = team role player or picked directly, staff = every other role; attendees = athletes then staff), note and "
            + "cost in euro (PRAE plus budget 'eventCost' entries of the event; null if none, budget part needs budget.manage). "
            + "Needs club.manage.",
            annotations = @Tool.Annotations(title = "List activities", readOnlyHint = true, destructiveHint = false, idempotentHint = true))
    String list_activities(@ToolArg(description = "Year; default the current year", required = false) Integer year) {
        return runner.run("list_activities", user -> {
            requirePermission(user, Permission.CLUB_MANAGE);
            int y = year(year);
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("year", y);
            result.put("activities", ActivityOverview.load(y, user.club(), user.roster()).stream()
                    .map(ActivityTools::row).toList());
            return result;
        });
    }

    @Tool(description = "The same overview as list_activities as an Excel file (Datum, Bis, Name, Art, Teilnehmer, Kosten, Notiz). "
            + "Returns the number of rows and a one-time download_url, valid for 10 minutes; save it with "
            + "`curl -o <file> <download_url>`. Needs club.manage.",
            annotations = @Tool.Annotations(title = "Create activity overview", readOnlyHint = false, destructiveHint = false, idempotentHint = false))
    String create_activity_overview(@ToolArg(description = "Year; default the current year", required = false) Integer year) {
        return runner.run("create_activity_overview", user -> {
            requirePermission(user, Permission.CLUB_MANAGE);
            int y = year(year);
            List<ActivityOverview.Row> rows = ActivityOverview.load(y, user.club(), user.roster());
            String name = ActivityOverviewXlsx.fileName(y);
            String token = files.put(name, XLSX, ActivityOverviewXlsx.of(y, rows));
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("year", y);
            result.put("file_name", name);
            result.put("rows", rows.size());
            result.put("download_url", config.publicUrl() + "/mcp-files/" + token);
            result.put("expires_in_minutes", McpFiles.LIFETIME.toMinutes());
            return result;
        });
    }

    private static int year(Integer year) {
        if (year == null) {
            return LocalDate.now(CLUB_ZONE).getYear();
        }
        if (year < 2000 || year > 2100) {
            throw new IllegalArgumentException("Jahr muss zwischen 2000 und 2100 liegen.");
        }
        return year;
    }

    private static Map<String, Object> row(ActivityOverview.Row r) {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("event_id", r.event().id());
        row.put("kind", r.event().kind());
        row.put("date", LocalDate.ofInstant(r.event().startDate(), CLUB_ZONE).toString());
        LocalDate end = LocalDate.ofInstant(r.event().endDate(), CLUB_ZONE);
        if (end.isAfter(LocalDate.ofInstant(r.event().startDate(), CLUB_ZONE))) {
            row.put("end_date", end.toString());
        }
        row.put("title", r.event().title());
        row.put("type", r.typeName());
        row.put("attendees", r.attendees());
        row.put("athletes", r.athletes());
        row.put("staff", r.staff());
        row.put("notes", r.notes());
        row.put("cost", r.cost());
        return row;
    }
}
