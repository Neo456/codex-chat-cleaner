import Foundation

struct Snapshot: Codable {
    let format: String
    let title: String
    let originalURL: String?
    let messages: [Message]

    /// A saved file never gets to supply an arbitrary navigation target.
    private static func original(_ value: String?) -> String? {
        guard let value, let url = URLComponents(string: value),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "chatgpt.com",
              url.user == nil, url.password == nil, url.port == nil,
              url.path.hasPrefix("/c/"), let id = UUID(uuidString: String(url.path.dropFirst(3))) else { return nil }
        return "https://chatgpt.com/c/" + id.uuidString.lowercased()
    }

    static func read(_ file: URL) throws -> Snapshot {
        guard let stamp = FileStamp(file), stamp.bytes < 20_000_000 else {
            throw AppError("Choose a nonempty JSON transcript smaller than 20 MB.", "Выберите непустой JSON-файл переписки размером до 20 МБ.")
        }
        let data = try Data(contentsOf: file)
        guard data.count < 20_000_000, let read = try? JSONDecoder().decode(Self.self, from: data),
              read.format == "codex-chat-cleaner-transcript",
              read.messages.allSatisfy({ ["user", "assistant", "plan"].contains($0.author) }) else {
            throw AppError("Unsupported format. Choose a Codex Chat Cleaner JSON transcript.", "Формат файла не поддерживается. Выберите JSON-переписку Codex Chat Cleaner.")
        }
        let title = oneLine(read.title)
        return Snapshot(format: read.format, title: title.isEmpty ? file.deletingPathExtension().lastPathComponent : String(title.prefix(240)),
                        originalURL: original(read.originalURL), messages: read.messages)
    }
}
