import Foundation

@main enum HistoryTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("screen-chat-store-test-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let store = try ChatHistoryStore(directory: root)
        let first = ChatRecord()
        first.messages = [ChatMessage(speaker: "Du", text: " Erste Frage 🐉\nmit Absatz "), ChatMessage(speaker: "Antwort", text: "Antwort mit [Quelle](https://example.com)")]
        first.turns = [ChatTurn(question: "Erste Frage", answer: "Antwort")]
        first.draft = "Ungesendet 🐉"
        first.draftImage = Data([1, 2, 3, 4])
        try store.save(first)
        try store.activate(first.id)
        let imageURL = root.appendingPathComponent(first.id.uuidString + ".png")
        let imageDate = try imageURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        first.draft += " weiter"
        try store.save(first)
        let unchangedDate = try imageURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        assert(unchangedDate == imageDate)
        let second = ChatRecord()
        second.messages = [ChatMessage(speaker: "Du", text: "Zweite Frage")]
        try store.save(second)
        try store.activate(second.id)
        let restored = try ChatHistoryStore(directory: root)
        assert(restored.activeID == second.id && restored.entries.count == 2)
        let old = try restored.load(first.id)
        assert(old.title == "Erste Frage 🐉 mit Absatz")
        assert(old.messages == first.messages && old.turns == first.turns)
        assert(old.draft == "Ungesendet 🐉 weiter" && old.draftImage == Data([1, 2, 3, 4]))
        old.draftImage = nil
        try restored.save(old)
        assert(!fm.fileExists(atPath: imageURL.path))
        second.pendingQuestion = "Unterbrochene Frage"
        try restored.save(second)
        let interrupted = try restored.load(second.id)
        assert(interrupted.pendingQuestion == nil && interrupted.draft == "Unterbrochene Frage")
        assert(interrupted.messages.last?.speaker == "Hinweis")
        let again = try restored.load(second.id)
        assert(again.messages.count == interrupted.messages.count)
        let permissions = try fm.attributesOfItem(atPath: root.appendingPathComponent("index.json").path)[.posixPermissions] as! NSNumber
        assert(permissions.intValue == 0o600)
        try Data("invalid index".utf8).write(to: root.appendingPathComponent("index.json"))
        let recovered = try ChatHistoryStore(directory: root)
        assert(recovered.entries.count == 2)
        let recoveredFirst = try recovered.load(first.id)
        assert(recoveredFirst.draft == old.draft)
        print("PASS: chat persistence, titles, separate draft/image/context, lazy metadata, unchanged image not rewritten, image removal, interrupted request recovery, index recovery, private permissions")
    }
}
