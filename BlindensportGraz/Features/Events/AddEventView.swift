import SwiftUI
import SwiftData

struct AddEventView: View {
    let currentUser: User?
        @Environment(\.modelContext) private var modelContext
        @Environment(\.dismiss) private var dismiss
        @Query(sort: [SortDescriptor(\User.lastName), SortDescriptor(\User.firstName)]) private var allUsers: [User]
        @Query(sort: [SortDescriptor(\Member.lastName), SortDescriptor(\Member.firstName)]) private var allMembers: [Member]
        @Query private var eventTypes: [EventType]

       @State private var title = ""
       @State private var eventType = ""
       @State private var sport = ""
       @State private var location = ""
       @State private var street = ""
       @State private var zip = ""
       @State private var city = ""
       @State private var country = ""
       @State private var startDate = Date()
       @State private var endDate = Date().addingTimeInterval(3600)
       @State private var notes = ""
       // Plain Events aren't Team-scoped (user request 2026-09-12) — people
       // are picked directly instead, via these two id sets.
       @State private var selectedUserIDs: Set<UUID> = []
       @State private var selectedMemberIDs: Set<UUID> = []
       @State private var includesTime = true
       @State private var showDuplicateAlert = false

    /// What's missing before saving; shown above the buttons and read out.
    @State private var formMessage: String?

    /// Set when the form was opened from a shared invitation (see
    /// TournamentInvitationImportView): the draft it started from, and how
    /// to switch to the tournament form when a tournament type is picked
    /// (user request 2026-12-04).
    private let baseDraft: TournamentDraft?
    private let onSwitchToTournament: ((TournamentDraft) -> Void)?

    init(currentUser: User?, draft: TournamentDraft? = nil,
         onSwitchToTournament: ((TournamentDraft) -> Void)? = nil) {
        self.currentUser = currentUser
        baseDraft = draft
        self.onSwitchToTournament = onSwitchToTournament
        guard let draft else { return }
        _title = State(initialValue: draft.title)
        _eventType = State(initialValue: draft.eventType)
        // The draft's sport is only the tournament default unless the
        // invitation named one; events may have none.
        _sport = State(initialValue: draft.sportFound ? draft.sport : "")
        _location = State(initialValue: draft.location)
        _street = State(initialValue: draft.street)
        _zip = State(initialValue: draft.zip)
        _city = State(initialValue: draft.city)
        _country = State(initialValue: draft.country)
        _startDate = State(initialValue: draft.startDate)
        _endDate = State(initialValue: draft.endDate)
        _notes = State(initialValue: draft.notes)
        // Invitations give days, not times (false unless set before switching).
        _includesTime = State(initialValue: draft.includesTime)
        _selectedUserIDs = State(initialValue: draft.userIDs)
        _selectedMemberIDs = State(initialValue: draft.memberIDs)
    }

    var body: some View {
        NavigationStack {
            Form {
                FormTitleHeader(title: "Neues Event")
                if let baseDraft, baseDraft.sourceFileData != nil {
                    Section {
                        Label("Die Einladung „\(baseDraft.sourceFileName)“ wird nur bei Turnieren als Dokument gespeichert.",
                              systemImage: "info.circle")
                    }
                }
                Section(heading: "Event") {
                    StackedField(label: "Titel", text: $title)
                    EventTypePicker(selection: $eventType,
                                    behaviors: onSwitchToTournament == nil ? [.event] : [.event, .tournament])
                    SportPicker(selection: $sport, allowsNone: true)
                    // Relabeled from "Ort" to "Veranstaltungsort" (matches
                    // TournamentsViews' existing wording) so it doesn't
                    // collide with the new address section's "Ort" (city)
                    // field below.
                    StackedField(label: "Veranstaltungsort", text: $location)
                 }
                Section(heading: "Adresse") {
                    StackedField(label: "Straße", text: $street)
                    StackedField(label: "PLZ", text: $zip)
                    StackedField(label: "Ort", text: $city)
                    StackedField(label: "Land", text: $country)
                }
                Section {
                    Toggle("Uhrzeit festlegen", isOn: $includesTime)
                    DatePicker("Start", selection: $startDate,
                               displayedComponents: includesTime ? [.date, .hourAndMinute] : [.date])
                    DatePicker("Ende", selection: $endDate,
                               displayedComponents: includesTime ? [.date, .hourAndMinute] : [.date])
                } header: {
                    SectionHeading("Zeit")
                } footer: {
                    // Same warning as the tournament form.
                    if baseDraft?.datesFound == false {
                        Label("In der Einladung wurde kein Datum gefunden. Bitte Start und Ende eintragen.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.Palette.warning)
                    }
                }
                // Plain Events pick people directly instead of Teams (user
                // request 2026-09-12) — Training/Tournament keep the
                // Team-based flow (AddTrainingView/AddTournamentView).
                if !allUsers.isEmpty || !allMembers.isEmpty {
                    Section(heading: "Mitglieder") {
                        if !allUsers.isEmpty {
                            Section(heading: "Registrierte Benutzer") {
                                ForEach(allUsers) { user in
                                    MemberSelectionRow(name: user.displayName, isSelected: selectedUserIDs.contains(user.id)) {
                                        if selectedUserIDs.contains(user.id) {
                                            selectedUserIDs.remove(user.id)
                                        } else {
                                            selectedUserIDs.insert(user.id)
                                        }
                                    }
                                }
                            }
                        }
                        if !allMembers.isEmpty {
                            Section(heading: "Mitglieder ohne Konto") {
                                ForEach(allMembers) { member in
                                    MemberSelectionRow(name: member.fullName, isSelected: selectedMemberIDs.contains(member.id)) {
                                        if selectedMemberIDs.contains(member.id) {
                                            selectedMemberIDs.remove(member.id)
                                        } else {
                                            selectedMemberIDs.insert(member.id)
                                        }
                                    }
                                }
                            }
                        }
                        Text("Keine Auswahl = für alle sichtbar")
                            .font(.caption)
                            .foregroundStyle(Theme.Palette.secondary)
                    }
                }
                Section(heading: "Notizen") {
                    StackedField(label: "Notizen", text: $notes, axis: .vertical)
                          .lineLimit(3...6)
                  }
                FormActionButtons(primaryTitle: "Speichern", cancelTitle: "Abbrechen", message: formMessage,
                                  onPrimary: attemptSave, onCancel: { dismiss() })
            }
                .alert("Bereits vorhanden", isPresented: $showDuplicateAlert) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Es gibt bereits eine Veranstaltung mit diesem Titel, dieser Sportart und diesem Zeitpunkt.")
                }
                .onChange(of: eventType) { _, newType in
                    guard let onSwitchToTournament,
                          CatalogOptions.behavior(ofType: newType, in: eventTypes) == .tournament else { return }
                    var draft = baseDraft ?? TournamentDraft()
                    draft.title = title
                    if !sport.isEmpty { draft.sport = sport }
                    draft.sportFound = !sport.isEmpty
                    draft.userIDs = selectedUserIDs
                    draft.memberIDs = selectedMemberIDs
                    draft.includesTime = includesTime
                    draft.location = location
                    draft.street = street
                    draft.zip = zip
                    draft.city = city
                    draft.country = country
                    draft.startDate = startDate
                    draft.endDate = endDate
                    draft.notes = notes
                    draft.eventType = newType
                    draft.behavior = .tournament
                    onSwitchToTournament(draft)
                }
           }
        }

    /// Speichern is never greyed out: it says what's missing instead.
    private func attemptSave() {
        if title.trimmingCharacters(in: .whitespaces).isEmpty {
            formMessage = String(localized: "Bitte gib einen Titel ein.")
            AccessibilityNotification.Announcement(formMessage ?? "").post()
            return
        }
        formMessage = nil
        save()
    }

    private func save() {
         // Same name + Sportart + Zeitpunkt as an existing
         // event of any kind → refuse, see SportEvent.duplicate.
         if SportEvent.duplicate(title: title, sport: sport, startDate: startDate, in: modelContext) != nil {
             showDuplicateAlert = true
             return
         }
         let event = SportEvent(
             title: title,
             sport: sport,
             location: location,
             street: street,
             zip: zip,
             city: city,
             country: country,
             startDate: startDate,
             endDate: endDate,
             notes: notes,
             createdBy: currentUser?.id.uuidString ?? ""
             )
         event.eventType = eventType
         modelContext.insert(event)
         SportEventService.save(event, modelContext: modelContext)

         // Directly-picked people (no Team involved) — see the
         // "Mitglieder" section above.
         for user in allUsers where selectedUserIDs.contains(user.id) {
             let membership = EventMembership(user: user, event: event)
             modelContext.insert(membership)
             EventMembershipService.save(membership, modelContext: modelContext)
         }
         for member in allMembers where selectedMemberIDs.contains(member.id) {
             let membership = EventMembership(member: member, event: event)
             modelContext.insert(membership)
             EventMembershipService.save(membership, modelContext: modelContext)
         }
        dismiss()
    }
}
