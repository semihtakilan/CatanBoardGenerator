import Foundation

/// What a member reports about another member's words: enough to see what was said and
/// by whom, and nothing more. Photos never go along.
struct PartyReport: Equatable {
    enum Kind {
        case comment
        case memory
    }

    let kind: Kind
    /// The member who wrote it, as the party knows them.
    let member: String?
    /// The name they go by in the party.
    let name: String
    let date: Date
    let text: String

    /// Where reports go: the developer's address, which the support page also gives.
    /// A report names a person and quotes them, so it goes by mail and never to a
    /// public page. (A page as contact would get the report on the clipboard instead.)
    static let contact = URL(string: "mailto:semihtakilan.dev@gmail.com")!

    /// The contact as a person would read it.
    static var contactWords: String {
        contact.scheme == "mailto" ? String(contact.absoluteString.dropFirst("mailto:".count)) : contact.absoluteString
    }

    static let subject = "Board Night report"

    /// The report as it is handed over. It is in English whatever the phone speaks:
    /// the developer reads it.
    var words: String {
        let day = date.formatted(.iso8601.year().month().day())
        return """
        \(PartyReport.subject)
        Reported: \(kind == .comment ? "a comment" : "a memory")
        Written by: \(name.isEmpty ? "(no name)" : name)
        Date: \(day)
        Text:
        \(text)
        """
    }
}

/// What a member is about to do about another member's words, while they are asked.
enum Moderation: Identifiable, Equatable {
    case report(PartyReport)
    case hide(member: String, name: String)

    var id: String {
        switch self {
        case .report(let report): return "report-\(report.kind)-\(report.date.timeIntervalSince1970)"
        case .hide(let member, _): return "hide-\(member)"
        }
    }
}
