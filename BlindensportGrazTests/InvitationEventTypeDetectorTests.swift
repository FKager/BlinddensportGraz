import XCTest
@testable import BlindensportGraz

/// A shared invitation is recognised as a tournament or as another event.
@MainActor
final class InvitationEventTypeDetectorTests: XCTestCase {
    private let types = EventType.defaults

    private func detect(title: String, text: String = "") -> InvitationEventTypeDetector.Result {
        InvitationEventTypeDetector.detect(title: title, text: title + "\n" + text, types: types)
    }

    func testTournamentWordInTitle() {
        XCTAssertEqual(detect(title: "20. Grazer Torballturnier"), .init(typeName: "Turnier", behavior: .tournament))
        XCTAssertEqual(detect(title: "Goalball Cup Wien"), .init(typeName: "Turnier", behavior: .tournament))
    }

    func testEventTypeNameInTitle() {
        XCTAssertEqual(detect(title: "Generalversammlung 2027"), .init(typeName: "Generalversammlung", behavior: .event))
        XCTAssertEqual(detect(title: "Weihnachtsfeier des Vereins"), .init(typeName: "Weihnachtsfeier", behavior: .event))
    }

    func testLongestTypeNameWins() {
        XCTAssertEqual(detect(title: "Langlaufkurs Ramsau").typeName, "Langlaufkurs")
        XCTAssertEqual(detect(title: "Kurs für Anfänger").typeName, "Kurs")
    }

    func testTypeNameMustBeAWholeWord() {
        XCTAssertEqual(detect(title: "Diskurs zum Sport"), .init(typeName: "", behavior: .event))
    }

    func testEventTypeBeatsTournamentWordInTheText() {
        // The title names the type; a tournament mentioned in the body doesn't change it.
        let result = detect(title: "Einladung zur Generalversammlung",
                            text: "Rückblick auf das Torballturnier im Mai.")
        XCTAssertEqual(result, .init(typeName: "Generalversammlung", behavior: .event))
    }

    func testTextDecidesWhenTitleSaysNothing() {
        XCTAssertEqual(detect(title: "Einladung", text: "Wir laden euch zum Turnier in Linz ein.").behavior, .tournament)
        XCTAssertEqual(detect(title: "Einladung", text: "Tandemfahrt rund um Graz").typeName, "Tandemfahrt")
    }

    func testNothingRecognisedIsAPlainEvent() {
        XCTAssertEqual(detect(title: "Sommerfest", text: "Grillen im Garten"), .init(typeName: "", behavior: .event))
    }

    func testTrainingTypesAreNeverSuggested() {
        XCTAssertEqual(detect(title: "Training am Montag").behavior, .event)
    }

    func testTournamentWordsInsideOtherWordsDontCount() {
        // "Liga" in "obligatorisch" is no tournament.
        XCTAssertEqual(detect(title: "Sommerfest", text: "Anmeldung obligatorisch bis 1. Juni"),
                       .init(typeName: "", behavior: .event))
        XCTAssertEqual(detect(title: "Einladung", text: "Ligaspiel und Torballturnier").behavior, .tournament)
    }

    func testMoreTournamentWordsThanTypeNamesInTheText() {
        let result = detect(title: "Goalball Grand Prix Graz 2027",
                            text: "Das Turnier beginnt um 9 Uhr. Turnierleitung: Graz. Am Vortag Schiedsrichter-Kurs.")
        XCTAssertEqual(result, .init(typeName: "Turnier", behavior: .tournament))
    }

    func testWithoutTournamentTypesTheTypeNameInTheTextCounts() {
        // Events tab: only event types are offered.
        let result = InvitationEventTypeDetector.detect(
            title: "Vereinsmeisterschaft", text: "Vereinsmeisterschaft, danach Weihnachtsfeier",
            types: types.filter { $0.behavior == .event })
        XCTAssertEqual(result, .init(typeName: "Weihnachtsfeier", behavior: .event))
    }

    func testAccentsAndCaseAreIgnored() {
        XCTAssertEqual(detect(title: "OSTM NORDISCH 2027").typeName, "ÖSTM Nordisch")
    }
}
