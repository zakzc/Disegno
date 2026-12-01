import Foundation

/// The editors that are open right now, so Claude's edits show up live in them (and undo works there).
@MainActor
final class OpenSessions {
    static let shared = OpenSessions()

    private final class Entry { weak var session: DiagramSession?; init(_ session: DiagramSession) { self.session = session } }
    private var entries: [UUID: Entry] = [:]

    func register(_ session: DiagramSession) {
        entries[session.diagram.id] = Entry(session)
    }

    func unregister(_ session: DiagramSession) {
        if entries[session.diagram.id]?.session === session { entries[session.diagram.id] = nil }
    }

    func session(for id: UUID) -> DiagramSession? {
        entries[id]?.session
    }
}
