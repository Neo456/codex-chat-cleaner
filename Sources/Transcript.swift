import Foundation
import SQLite3

struct Message: Codable {
    let id: String
    let author: String
    let text: String
    let time: Double?
    let phase: String?
    let attachments: [String]

    init(id: String, author: String, text: String, time: Double?, phase: String?, attachments: [String]) {
        self.id = id
        self.author = author
        self.text = text
        self.time = time
        self.phase = phase
        self.attachments = attachments
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        id = try data.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        author = try data.decode(String.self, forKey: .author)
        text = try data.decode(String.self, forKey: .text)
        time = try data.decodeIfPresent(Double.self, forKey: .time)
        phase = try data.decodeIfPresent(String.self, forKey: .phase)
        attachments = try data.decodeIfPresent([String].self, forKey: .attachments) ?? []
    }
}

struct HistoryCursor: Codable {
    let source: String
    let before: Int64
    let item: String?
    let revision: String
}

struct HistoryPage: Encodable {
    let messages: [Message]
    let cursor: HistoryCursor?
}

private func messageContent(_ parts: [[String: Any]], language: AppLanguage) -> (String, [String]) {
    var lines = [String]()
    var attachments = [String]()
    for part in parts {
        switch part["type"] as? String {
        case "text", "Text", "input_text", "output_text":
            if let text = part["text"] as? String, !text.isEmpty { lines.append(text) }
        case "image", "input_image", "localImage", "local_image":
            let path = part["path"] as? String
            attachments.append(path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? language.text("Image", "Изображение"))
        case "audio", "input_audio", "localAudio", "local_audio":
            attachments.append(language.text("Audio", "Аудио"))
        case "skill", "mention":
            if let name = part["name"] as? String { attachments.append(name) }
        default: break
        }
    }
    return (lines.joined(separator: "\n\n"), attachments)
}

private func isInjected(_ content: String) -> Bool {
    let value = content.trimmingCharacters(in: .whitespacesAndNewlines)
    return ["<environment_context>", "<user_action>", "<system-reminder>", "# AGENTS.md instructions",
            "<developer_instructions>", "<recommended_plugins>", "<skill>", "<external_codex_apps_open_page>",
            "<external_codex_apps_writing_block_edits>", "<external_codex_apps_writing_block_edits_part_"]
        .contains { value.hasPrefix($0) }
}

private func storedItem(_ payload: [String: Any], fallbackID: String, time: Double?, language: AppLanguage) -> Message? {
    let kind = payload["type"] as? String
    let id = payload["id"] as? String ?? fallbackID
    if kind == "userMessage" {
        let (text, attachments) = messageContent(payload["content"] as? [[String: Any]] ?? [], language: language)
        guard !isInjected(text), !text.isEmpty || !attachments.isEmpty else { return nil }
        return Message(id: id, author: "user", text: text, time: time, phase: nil, attachments: attachments)
    }
    guard kind == "plan" || kind == "agentMessage", let text = payload["text"] as? String, !text.isEmpty else { return nil }
    return Message(id: id, author: kind == "plan" ? "plan" : "assistant",
                   text: text, time: time, phase: payload["phase"] as? String, attachments: [])
}

private final class BackwardLines {
    private let maxLineSize = 64 * 1024 * 1024
    private let file: FileHandle?
    private let expanded: Data?
    private var offset: Int64
    private var block = Data()
    private var end = 0

    init(_ url: URL, before: Int64?, expanded: Data?) throws {
        self.expanded = expanded
        let size: Int64
        if let expanded {
            file = nil
            size = Int64(expanded.count)
        } else {
            let handle = try FileHandle(forReadingFrom: url)
            file = handle
            size = Int64(try handle.seekToEnd())
        }
        offset = min(max(0, before ?? size), size)
    }

    deinit { try? file?.close() }

    // Assemble long lines once, in forward order. Repeated prepends turned an
    // embedded image into quadratic copying and could block subsequent chats.
    func next() throws -> (position: Int64, data: Data)? {
        if let expanded {
            while offset > 0 {
                let end = Int(offset)
                let start = (expanded[..<end].lastIndex(of: 10) ?? -1) + 1
                offset = Int64(max(0, start - 1))
                if end > start && end - start <= maxLineSize {
                    return (Int64(start), Data(expanded[start..<end]))
                }
            }
            return nil
        }
        guard let file else { return nil }
        var pieces = [Data]()
        var length = 0
        while end > 0 || offset > 0 {
            if end == 0 {
                let count = Int(min(offset, 65_536))
                offset -= Int64(count)
                try file.seek(toOffset: UInt64(offset))
                guard let chunk = try file.read(upToCount: count), chunk.count == count else {
                    throw AppError("The chat file changed. Refresh the list.", "Файл чата изменился. Обновите список.")
                }
                block = chunk
                end = chunk.count
            }
            let start = (block[..<end].lastIndex(of: 10) ?? -1) + 1
            let part = block[start..<end]
            length += part.count
            end = max(0, start - 1)
            if start == 0 && offset > 0 {
                if length <= maxLineSize { pieces.append(part) }
                else { pieces.removeAll() }
                continue
            }
            if length > 0 && length <= maxLineSize {
                var line = Data(capacity: length)
                line.append(part)
                for piece in pieces.reversed() { line.append(piece) }
                return (offset + Int64(start), line)
            }
            pieces.removeAll()
            length = 0
        }
        return nil
    }
}

final class Transcript {
    private let catalog: Catalog
    private let pageSize = 25
    private let dated = ISO8601DateFormatter()
    private let fractional = ISO8601DateFormatter()
    // Keep at most one expanded file in RAM. Never create plaintext copies on disk.
    private var cache: (file: URL, stamp: FileStamp, data: Data)?

    func clearCache() { cache = nil }

    init(catalog: Catalog) {
        self.catalog = catalog
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func page(chat: Chat, before: HistoryCursor?, language: AppLanguage = .en) throws -> HistoryPage {
        guard let file = chat.files.first, let stamp = FileStamp(file),
              file.resolvingSymlinksInPath().path == file.standardizedFileURL.path else {
            throw AppError("The chat file is no longer available. Refresh the list.", "Файл чата перестал быть доступен. Обновите список.")
        }
        let changed = AppError("The conversation changed. Refresh the list and reopen the chat.", "Переписка изменилась. Обновите список и откройте чат заново.")
        guard stamp == chat.stamps.first else { throw changed }
        if let before {
            guard before.before >= 0,
                  (before.source == "file" && before.revision == stamp.revision)
                    || (before.source == "db" && before.item != nil) else { throw changed }
        }
        let compressed = file.pathExtension == "zst"
        if cache?.file != file || cache?.stamp != stamp { clearCache() }
        if before?.source != "file", let locator = catalog.database("thread_history"),
           let db = try? Database(locator) {
            // Validate every page inside the same read transaction as the rows.
            // A rebuild between clicks must never splice two different histories.
            let projected: HistoryPage? = try? {
                try db.query("BEGIN")
                defer { try? db.query("ROLLBACK") }
                var projectionOffset: Int64 = 0
                var signature = Hasher()
                signature.combine(stamp)
                signature.combine(locator)
                // Include items_revision and any other available generation fields,
                // while retaining compatibility with older offset-only schemas.
                try db.query("SELECT * FROM thread_history_projection_state WHERE thread_id=?", [chat.id]) { row in
                    for column in 0..<sqlite3_column_count(row) {
                        let name = String(cString: sqlite3_column_name(row, column))
                        if name == "next_rollout_byte_offset" { projectionOffset = sqlite3_column_int64(row, column) }
                        signature.combine(name)
                        signature.combine(columnText(row, column))
                    }
                }
                let revision = String(signature.finalize(), radix: 16)
                guard before == nil || before?.revision == revision, projectionOffset > 0 else { throw changed }
                let currentSize = compressed ? Zstd.logicalSize(file) : stamp.bytes
                guard projectionOffset == currentSize else { throw changed }
                return try projection(db, chat.id, before: before, revision: revision, language: language)
            }()
            if let history = projected, !history.messages.isEmpty {
                guard FileStamp(file) == stamp else { throw changed }
                return history
            }
        }
        guard before?.source != "db" else { throw changed }
        if compressed && cache == nil {
            let data = try Zstd.expanded(file)
            guard FileStamp(file) == stamp else { throw changed }
            cache = (file, stamp, data)
        }
        let result = try readFile(file, before: before, expanded: cache?.data, revision: stamp.revision, language: language)
        guard FileStamp(file) == stamp else { throw changed }
        return result
    }

    private func projection(_ db: Database, _ id: String, before: HistoryCursor?, revision: String, language: AppLanguage) throws -> HistoryPage {
        // Count only renderable messages toward a page. An entire SQL batch can
        // consist of service context or invalid entries that should be skipped.
        var records = [(ordinal: Int64, id: String, message: Message)]()
        var boundary = before
        let batchSize = pageSize + 1
        while records.count <= pageSize {
            var parameters = [id]
            var condition = ""
            if let boundary, let item = boundary.item {
                condition = "AND (rollout_ordinal < ? OR (rollout_ordinal = ? AND item_id < ?))"
                parameters += [String(boundary.before), String(boundary.before), item]
            }
            var count = 0
            let previous = boundary
            try db.query("""
                SELECT rollout_ordinal, item_id, item_json,
                  coalesce(started_at_ms, created_at_ms, completed_at_ms)
                FROM thread_items
                WHERE thread_id=? AND item_type IN ('userMessage','agentMessage','plan') \(condition)
                ORDER BY rollout_ordinal DESC, item_id DESC LIMIT \(batchSize)
                """, parameters) { row in
                count += 1
                let ordinal = sqlite3_column_int64(row, 0)
                let key = columnText(row, 1) ?? String(ordinal)
                boundary = HistoryCursor(source: "db", before: ordinal, item: key, revision: revision)
                let time = sqlite3_column_double(row, 3) / 1000
                guard records.count <= pageSize,
                      let json = columnText(row, 2), let item = object(Data(json.utf8)),
                      let message = storedItem(item, fallbackID: key, time: time > 0 && time.isFinite ? time : nil, language: language)
                else { return }
                records.append((ordinal, key, message))
            }
            if count < batchSize { break }
            if previous?.before == boundary?.before && previous?.item == boundary?.item {
                throw AppError("Couldn’t read the conversation index.", "Не удалось прочитать индекс переписки.")
            }
        }
        let displayed = records.prefix(pageSize)
        let cursor = records.count > pageSize ? displayed.last.map {
            HistoryCursor(source: "db", before: $0.ordinal, item: $0.id, revision: revision)
        } : nil
        return HistoryPage(messages: displayed.reversed().map(\.message), cursor: cursor)
    }

    private enum RecordKind { case response, legacyEvent, completed }

    private func rawMessage(_ record: [String: Any], position: Int64, language: AppLanguage) -> (Message, RecordKind)? {
        guard let type = record["type"] as? String, let data = record["payload"] as? [String: Any] else { return nil }
        let kind = data["type"] as? String
        guard (type == "response_item" && kind == "message") ||
              (type == "event_msg" && ["item_completed", "user_message", "agent_message"].contains(kind)) else { return nil }
        let time = (record["timestamp"] as? String)
            .flatMap { fractional.date(from: $0) ?? dated.date(from: $0) }?.timeIntervalSince1970
        let id = data["id"] as? String ?? "file-\(position)"
        if type == "response_item", kind == "message", let role = data["role"] as? String,
           role == "user" || role == "assistant" {
            let (text, attachments) = messageContent(data["content"] as? [[String: Any]] ?? [], language: language)
            guard role != "user" || !isInjected(text), !text.isEmpty || !attachments.isEmpty else { return nil }
            return (Message(id: id, author: role, text: text, time: time, phase: data["phase"] as? String,
                            attachments: attachments), .response)
        }
        // Newer logs store some final answers only as completed items.
        // Decode visible chat messages only, never arbitrary tool/agent records.
        if type == "event_msg", kind == "item_completed",
           let item = data["item"] as? [String: Any], let itemType = item["type"] as? String,
           itemType == "UserMessage" || itemType == "AgentMessage" {
            let author = itemType == "UserMessage" ? "user" : "assistant"
            let (text, attachments) = messageContent(item["content"] as? [[String: Any]] ?? [], language: language)
            guard author != "user" || !isInjected(text), !text.isEmpty || !attachments.isEmpty else { return nil }
            return (Message(id: item["id"] as? String ?? id, author: author, text: text,
                            time: time, phase: item["phase"] as? String, attachments: attachments), .completed)
        }
        if type == "event_msg", kind == "user_message" || kind == "agent_message",
           let content = data["message"] as? String, !content.isEmpty, kind != "user_message" || !isInjected(content) {
            return (Message(id: id, author: kind == "user_message" ? "user" : "assistant",
                            text: content, time: time, phase: data["phase"] as? String, attachments: []), .legacyEvent)
        }
        return nil
    }

    /// File order is response then completion for user turns and the reverse
    /// for assistant turns. The scanner visits records from newest to oldest.
    private func pair(_ newer: Message, _ newKind: RecordKind,
                      _ older: Message, _ oldKind: RecordKind) -> Message? {
        guard newer.author == older.author else { return nil }
        if (newKind == .legacyEvent && oldKind == .response) ||
           (newKind == .response && oldKind == .legacyEvent) {
            return newer.text == older.text ? (newKind == .response ? newer : older) : nil
        }
        let completion: Message, response: Message
        if newer.author == "user", newKind == .completed, oldKind == .response {
            completion = newer; response = older
        } else if newer.author == "assistant", newKind == .response, oldKind == .completed {
            completion = older; response = newer
        } else { return nil }
        // Model-facing responses may also include attachment markers or metadata.
        let text = completion.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if completion.id != response.id, text != raw {
            guard !text.isEmpty, let match = raw.range(of: text) else { return nil }
            let prefix = raw[..<match.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            let suffix = raw[match.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            // A short answer can occur in an unrelated longer message. Only
            // strip recognized attachment or request wrappers, never prose.
            let prefixOK = prefix.isEmpty || prefix.hasPrefix("# Files mentioned by the user:")
                || prefix.hasPrefix("<image") || prefix.hasPrefix("[Image")
            let suffixOK = suffix.isEmpty || suffix.hasPrefix("<image") || suffix.hasPrefix("[Image")
                || suffix.hasPrefix("<attachment") || (suffix.hasPrefix("[") && suffix.hasSuffix("]"))
            guard prefixOK, suffixOK else { return nil }
        }
        if completion.attachments.isEmpty, !response.attachments.isEmpty {
            return Message(id: completion.id, author: completion.author, text: completion.text, time: completion.time,
                           phase: completion.phase, attachments: response.attachments)
        }
        return completion
    }

    private func readFile(_ file: URL, before: HistoryCursor?, expanded: Data?, revision: String, language: AppLanguage) throws -> HistoryPage {
        let lines = try BackwardLines(file, before: before?.before, expanded: expanded)
        var messages = [Message]()
        var lastPosition: Int64 = 0
        var group = [(Message, RecordKind)]()
        while let line = try lines.next() {
            let item: (Message, RecordKind)? = autoreleasepool {
                guard let record = object(line.data) else { return nil }
                return rawMessage(record, position: line.position, language: language)
            }
            guard let (message, kind) = item else { continue }
            if !group.contains(where: { $0.1 == kind }),
               let chosen = group.lazy.compactMap({ self.pair($0.0, $0.1, message, kind) }).first {
                if !group.contains(where: { $0.1 == .completed }) || kind != .legacyEvent {
                    messages[messages.count - 1] = chosen
                }
                group.append((message,kind))
                // Move the cursor past every representation of the message.
                lastPosition = line.position
                continue
            }
            if messages.count == pageSize {
                return HistoryPage(messages: messages.reversed(),
                                   cursor: HistoryCursor(source: "file", before: lastPosition, item: nil, revision: revision))
            }
            messages.append(message)
            lastPosition = line.position
            group = [(message,kind)]
        }
        return HistoryPage(messages: messages.reversed(), cursor: nil)
    }
}
