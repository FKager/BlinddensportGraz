package it.a11y.blindensport.webui.ui;

import com.vaadin.flow.component.grid.ColumnTextAlign;
import com.vaadin.flow.component.grid.Grid;
import com.vaadin.flow.component.grid.GridVariant;
import com.vaadin.flow.component.html.Anchor;
import com.vaadin.flow.component.html.Paragraph;
import com.vaadin.flow.component.orderedlayout.FlexComponent;
import com.vaadin.flow.component.orderedlayout.HorizontalLayout;
import com.vaadin.flow.component.select.Select;
import com.vaadin.flow.router.PageTitle;
import com.vaadin.flow.router.Route;
import com.vaadin.flow.server.streams.DownloadHandler;
import com.vaadin.flow.server.streams.DownloadResponse;
import it.a11y.blindensport.webui.auth.AdminSession;
import it.a11y.blindensport.webui.auth.AdminSessions;
import it.a11y.blindensport.webui.auth.Permission;
import it.a11y.blindensport.webui.club.ActivityOverview;
import it.a11y.blindensport.webui.club.ActivityOverviewXlsx;
import it.a11y.blindensport.webui.club.ClubModels.ClubEvent;
import it.a11y.blindensport.webui.club.ClubStore;
import it.a11y.blindensport.webui.members.MemberStore;
import jakarta.inject.Inject;

import java.io.ByteArrayInputStream;
import java.math.BigDecimal;
import java.text.NumberFormat;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.stream.Stream;

import static it.a11y.blindensport.webui.members.Dates.CLUB_ZONE;

/**
 * Verein › "Aktivitäten" (app: ActivityOverviewView): the club's events and
 * tournaments of the selected year with date, name, type, attendees, cost
 * and note, and the same list as an Excel file.
 */
@Route(value = "aktivitaeten", layout = MainLayout.class)
@PageTitle("Aktivitäten – Blindensport Graz")
@RequiresPermission(Permission.CLUB_MANAGE)
public class ActivityView extends AdminView {
    private static final NumberFormat EURO = NumberFormat.getCurrencyInstance(GermanUi.LOCALE);
    private final Select<Integer> year = new Select<>();
    private final Grid<ActivityOverview.Row> grid = GermanUi.grid();
    private final Paragraph count = new Paragraph();
    private final Anchor download;
    /** The year on screen, for the download handler (it runs outside the UI lock, like ReportsView's request). */
    private volatile Integer shownYear;
    private final AdminSessions sessions;

    @Inject
    public ActivityView(AdminSessions sessions) {
        super(sessions, "Aktivitäten");
        this.sessions = sessions;
        year.setLabel("Jahr");
        year.addValueChangeListener(e -> attempt("Laden", this::showYear));
        download = new Anchor(DownloadHandler.fromInputStream(event -> {
            AdminSession admin = UiSession.current(sessions).orElse(null);
            Integer y = shownYear;
            if (admin == null || y == null || !admin.can(Permission.CLUB_MANAGE)) {
                return DownloadResponse.error(403);
            }
            byte[] file = ActivityOverviewXlsx.of(y, ActivityOverview.load(y, store(admin), new MemberStore(admin.db())));
            return new DownloadResponse(new ByteArrayInputStream(file), ActivityOverviewXlsx.fileName(y),
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", file.length);
        }), "Als Excel herunterladen");
        download.getElement().setAttribute("download", true);
        HorizontalLayout toolbar = new HorizontalLayout(year, download);
        toolbar.setDefaultVerticalComponentAlignment(FlexComponent.Alignment.BASELINE);
        count.getElement().setAttribute("role", "status");

        grid.addColumn(r -> dates(r.event())).setHeader("Datum").setAutoWidth(true).setFlexGrow(0)
                .setSortable(true).setComparator(r -> r.event().startDate());
        grid.addColumn(r -> r.event().title()).setHeader("Name").setFlexGrow(1).setRowHeader(true);
        grid.addColumn(ActivityOverview.Row::typeName).setHeader("Art").setAutoWidth(true);
        grid.addColumn(r -> r.attendees().isEmpty() ? "–"
                : r.attendees().size() + ": " + r.attendeesText()).setHeader("Teilnehmer").setFlexGrow(2);
        grid.addColumn(r -> r.cost() == null ? "–" : EURO.format(r.cost())).setHeader("Kosten")
                .setAutoWidth(true).setFlexGrow(0).setTextAlign(ColumnTextAlign.END)
                .setSortable(true).setComparator(r -> r.cost() == null ? BigDecimal.ZERO : r.cost());
        grid.addColumn(r -> r.notes().isEmpty() ? "–" : r.notes()).setHeader("Notiz").setFlexGrow(2);
        grid.addThemeVariants(GridVariant.LUMO_WRAP_CELL_CONTENT);
        grid.setEmptyStateText("In diesem Jahr sind keine Veranstaltungen oder Turniere eingetragen.");
        grid.getElement().setAttribute("aria-label", "Veranstaltungen und Turniere");
        grid.setAllRowsVisible(true);
        add(toolbar, count, grid);
    }

    @Override
    protected void refresh() {
        int current = LocalDate.now(CLUB_ZONE).getYear();
        List<Integer> years = Stream.concat(Stream.of(current),
                        store(session()).events().stream()
                                .filter(e -> "event".equals(e.kind()) || "tournament".equals(e.kind()))
                                .map(e -> e.startDate().atZone(CLUB_ZONE).getYear()))
                .distinct().sorted(Comparator.reverseOrder()).toList();
        Integer selected = year.getValue();
        year.setItems(years);
        // Setting the same value fires no change event: show it explicitly.
        int wanted = selected != null && years.contains(selected) ? selected : current;
        if (Integer.valueOf(wanted).equals(year.getValue())) {
            showYear();
        } else {
            year.setValue(wanted);
        }
    }

    private void showYear() {
        Integer y = year.getValue();
        if (y == null) {
            return;
        }
        AdminSession admin = session();
        List<ActivityOverview.Row> rows = ActivityOverview.load(y, store(admin), new MemberStore(admin.db()));
        grid.setItems(rows);
        shownYear = y;
        count.setText(rows.size() == 1 ? "1 Aktivität in " + y : rows.size() + " Aktivitäten in " + y);
        GermanUi.label(download, "Aktivitäten " + y + " als Excel herunterladen");
    }

    private static ClubStore store(AdminSession admin) {
        return new ClubStore(admin.db(), admin.userId());
    }

    private static String dates(ClubEvent e) {
        LocalDate start = LocalDate.ofInstant(e.startDate(), CLUB_ZONE);
        LocalDate end = LocalDate.ofInstant(e.endDate(), CLUB_ZONE);
        String from = GermanUi.DAY.format(start);
        return end.isAfter(start) ? from + " bis " + GermanUi.DAY.format(end) : from;
    }
}
