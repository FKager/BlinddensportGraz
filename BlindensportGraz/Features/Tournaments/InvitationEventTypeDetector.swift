import Foundation

/// Decides from an invitation's text whether it is for a tournament or for
/// another kind of event, and which of the club's event types fits best
/// (user request 2026-12-04: a shared document must not always become a
/// tournament). Only a starting point: the form opened afterwards lets the
/// user pick another type, and switching to a type of the other kind
/// switches between the tournament and the event form.
///
/// Order, first hit wins:
/// 1. one of the club's type names in the title (longest name first, so
///    "Langlaufkurs" beats "Kurs"),
/// 2. a tournament word in the title ("Turnier", "Cup", "Meisterschaft" …),
/// 3. a type name anywhere in the text,
/// 4. a tournament word anywhere in the text,
/// 5. otherwise a plain event with no type chosen yet.
/// Training types are never suggested: invitations are for tournaments and
/// events.
nonisolated enum InvitationEventTypeDetector {
    struct Result: Equatable, Sendable {
        /// The type name to preselect; empty when nothing matched.
        var typeName: String
        var behavior: EventType.Behavior
    }

    /// Words that mark a tournament even when no type name is in the text.
    /// Matched inside words too, so "Torballturnier" counts.
    static let tournamentWords = ["turnier", "cup", "meisterschaft", "liga", "spieltag", "championship", "tournament"]

    static func detect(title: String, text: String,
                       types: [(name: String, behavior: EventType.Behavior)]) -> Result {
        let candidates = types
            .filter { $0.behavior != .training && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { $0.name.count > $1.name.count }
        let tournament = tournamentResult(types: types)

        if let match = candidates.first(where: { contains(title, word: $0.name) }) {
            return Result(typeName: match.name, behavior: match.behavior)
        }
        if containsTournamentWord(title) { return tournament }
        if let match = candidates.first(where: { contains(text, word: $0.name) }) {
            return Result(typeName: match.name, behavior: match.behavior)
        }
        if containsTournamentWord(text) { return tournament }
        return Result(typeName: "", behavior: .event)
    }

    /// The club's default tournament type ("Turnier"), or its first one.
    private static func tournamentResult(types: [(name: String, behavior: EventType.Behavior)]) -> Result {
        let names = types.filter { $0.behavior == .tournament }.map(\.name)
        let name = EventType.Behavior.tournament.defaultTypeName.flatMap { names.contains($0) ? $0 : nil }
            ?? names.first ?? ""
        return Result(typeName: name, behavior: .tournament)
    }

    private static func containsTournamentWord(_ text: String) -> Bool {
        tournamentWords.contains { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The name as a whole word or phrase (no letter right before or after),
    /// ignoring case and accents, so "Kurs" doesn't match "Diskurs".
    static func contains(_ text: String, word: String) -> Bool {
        let fold = { (s: String) in s.folding(options: [.diacriticInsensitive], locale: nil) }
        let pattern = "(?<!\\p{L})" + NSRegularExpression.escapedPattern(for: fold(word)) + "(?!\\p{L})"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        let folded = fold(text)
        return regex.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) != nil
    }
}
