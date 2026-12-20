import Foundation
import SwiftData
import BoardCore

/// Someone in the group. The roster grows from the "Kim kazandı?" list.
@Model
final class Player {
    var name: String
    var createdAt: Date

    init(name: String, createdAt: Date = Date()) {
        self.name = name
        self.createdAt = createdAt
    }
}

/// One game night: who won, a photo, the story and the island it was played on.
@Model
final class GameMemory {
    /// The day of the game (start of day).
    var date: Date
    var winner: String
    var title: String
    var note: String
    @Attribute(.externalStorage) var photo: Data?
    /// The island's `IslandConfig`, encoded. The island is rebuilt from it on demand.
    var boardData: Data?
    var createdAt: Date

    init(date: Date, winner: String, title: String = "", note: String = "", photo: Data? = nil, board: IslandConfig? = nil) {
        self.date = date
        self.winner = winner
        self.title = title
        self.note = note
        self.photo = photo
        self.boardData = board.flatMap { try? JSONEncoder().encode($0) }
        self.createdAt = Date()
    }

    var board: IslandConfig? {
        get { boardData.flatMap { try? JSONDecoder().decode(IslandConfig.self, from: $0) } }
        set { boardData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// The title, or "Deniz kazandı" when none was given.
    var displayTitle: String { title.isEmpty ? "\(winner) kazandı" : title }
}
