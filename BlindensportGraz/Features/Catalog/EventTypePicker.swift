import SwiftUI
import SwiftData

/// "Art der Veranstaltung" picker: the club's active event types with the
/// given behaviour (`EventType`), see `CatalogOptions`.
///
/// For trainings and tournaments it only appears when the club has more
/// than one type with that behaviour (e.g. "Training" and "Trainingslager"),
/// preselecting the default type. Hidden, the selection stays empty and the
/// server fills in the default ("Training"/"Turnier").
///
/// With several behaviours (a form opened from a shared invitation) it lists
/// the types of all of them, so the user can turn a tournament into another
/// kind of event and back; the form reacts to the change.
struct EventTypePicker: View {
    @Binding var selection: String
    let behaviors: [EventType.Behavior]

    @Query private var types: [EventType]

    init(selection: Binding<String>, behavior: EventType.Behavior) {
        self.init(selection: selection, behaviors: [behavior])
    }

    init(selection: Binding<String>, behaviors: [EventType.Behavior]) {
        _selection = selection
        self.behaviors = behaviors
    }

    private var behavior: EventType.Behavior { behaviors.first ?? .event }

    private var names: [String] {
        CatalogOptions.including(selection, in: behaviors.flatMap { CatalogOptions.eventTypeNames(from: types, behavior: $0) })
    }

    /// Plain events always pick a type; trainings and tournaments only when
    /// there is a choice.
    private var isShown: Bool {
        behaviors.contains(.event) || names.count > 1
    }

    var body: some View {
        if isShown {
            Picker("Art der Veranstaltung", selection: $selection) {
                ForEach(names, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .onAppear {
                guard selection.isEmpty else { return }
                // Only from the form's own kind: preselecting a type of the
                // other kind would switch the form by itself.
                let own = CatalogOptions.eventTypeNames(from: types, behavior: behavior)
                if let name = behavior.defaultTypeName, own.contains(name) {
                    selection = name
                } else if let first = own.first {
                    selection = first
                }
            }
        }
    }
}
