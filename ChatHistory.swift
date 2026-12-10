import Foundation

struct ChatMessage: Codable, Equatable {
    let speaker: String
    let text: String
}

final class ChatRecord: Codable {
    let id: UUID
    let createdAt: Date
    var updatedAt: Date
    var messages: [ChatMessage] = []
    var turns: [ChatTurn] = []
    var draft = ""
    var draftImage: Data? = nil { didSet { if oldValue != draftImage { imageChanged = true } } }
    var imageChanged = false
    var pendingQuestion: String?
    private enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, messages, turns, draft, pendingQuestion
    }
    init(id: UUID = UUID()) {
        self.id = id
        createdAt = Date()
        updatedAt = createdAt
    }
    var title: String {
        let text = messages.first(where: { $0.speaker == "Du" })?.text ?? draft
        let line = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        return line.isEmpty ? "Neuer Chat" : String(line.prefix(64))
    }
    var hasContent: Bool {
        messages.contains { $0.speaker == "Du" || $0.speaker == "Antwort" } || !draft.isEmpty || draftImage != nil
    }
}

struct ChatSummary: Codable {
    let id: UUID
    let title: String
    let updatedAt: Date
    let messageCount: Int
}

final class ChatHistoryStore {
    private struct Index: Codable {
        var activeID: UUID?
        var entries: [ChatSummary]
    }
    let directory: URL
    private var index: Index
    var entries: [ChatSummary] { index.entries.sorted { $0.updatedAt > $1.updatedAt } }
    var activeID: UUID? { index.activeID }
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    init(directory: URL) throws {
        self.directory = directory
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let url = directory.appendingPathComponent("index.json")
        index = (try? JSONDecoder().decode(Index.self, from: Data(contentsOf: url))) ?? Index(activeID: nil, entries: [])
        // Recover an interrupted index write without loading every old conversation at startup.
        let known = Set(index.entries.map(\.id))
        for file in try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent), !known.contains(id),
                  let record = try? decoder.decode(ChatRecord.self, from: Data(contentsOf: file)) else { continue }
            index.entries.append(summary(record))
        }
        index.entries.removeAll { !fm.fileExists(atPath: recordURL($0.id).path) }
    }
    private func recordURL(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".json") }
    private func summary(_ record: ChatRecord) -> ChatSummary {
        ChatSummary(id: record.id, title: record.title, updatedAt: record.updatedAt, messageCount: record.messages.count)
    }
    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    func save(_ record: ChatRecord) throws {
        let imageURL = directory.appendingPathComponent(record.id.uuidString + ".png")
        if record.imageChanged {
            if let image = record.draftImage { try write(image, to: imageURL) }
            else if FileManager.default.fileExists(atPath: imageURL.path) { try FileManager.default.removeItem(at: imageURL) }
            record.imageChanged = false
        }
        try write(encoder.encode(record), to: recordURL(record.id))
        index.entries.removeAll { $0.id == record.id }
        index.entries.append(summary(record))
        try write(encoder.encode(index), to: directory.appendingPathComponent("index.json"))
    }
    func activate(_ id: UUID) throws {
        index.activeID = id
        try write(encoder.encode(index), to: directory.appendingPathComponent("index.json"))
    }
    func load(_ id: UUID) throws -> ChatRecord {
        let record = try decoder.decode(ChatRecord.self, from: Data(contentsOf: recordURL(id)))
        record.draftImage = try? Data(contentsOf: directory.appendingPathComponent(id.uuidString + ".png"))
        record.imageChanged = false
        // A quit/crash during a request must not silently lose the uncompleted question.
        if let pending = record.pendingQuestion {
            record.draft = pending
            record.pendingQuestion = nil
            record.messages.append(ChatMessage(speaker: "Hinweis", text: "Die letzte Anfrage wurde unterbrochen. Du kannst sie erneut senden."))
            try save(record)
        }
        return record
    }
}
