import Foundation
import SQLite3
import Darwin

final class Database {
    private let connection: OpaquePointer?
    private let snapshot: (URL, FileStamp)?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private static func noJournal(_ url: URL) -> Bool {
        ["-wal", "-shm", "-journal"].allSatisfy { !FileManager.default.fileExists(atPath: url.path + $0) }
    }

    init(_ file: URL, write: Bool = false) throws {
        var db: OpaquePointer?
        let flags = write ? SQLITE_OPEN_READWRITE : SQLITE_OPEN_READONLY
        var status = sqlite3_open_v2(file.path, &db, flags | SQLITE_OPEN_FULLMUTEX, nil)
        // A checkpointed WAL database may be readable but SQLite cannot create
        // its sidecars in a read-only directory. Never ignore an existing WAL.
        if !write, status == SQLITE_OK, Self.noJournal(file),
           sqlite3_exec(db, "SELECT 1 FROM sqlite_master LIMIT 1", nil, nil, nil) == SQLITE_CANTOPEN,
           let stamp = FileStamp(file), Self.noJournal(file) {
            sqlite3_close(db)
            db = nil
            status = sqlite3_open_v2(file.absoluteString + "?mode=ro&immutable=1", &db,
                                     flags | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_URI, nil)
            snapshot = (file, stamp)
        } else {
            snapshot = nil
        }
        guard status == SQLITE_OK else {
            sqlite3_close(db)
            throw AppError("Couldn’t open the database “\(file.lastPathComponent)”.", "Не удалось открыть базу «\(file.lastPathComponent)».")
        }
        connection = db
        sqlite3_busy_timeout(db, 3_000)
    }

    deinit { sqlite3_close(connection) }

    func query(_ sql: String, _ parameters: [String] = [], row: (OpaquePointer?) -> Void = { _ in }) throws {
        try checkSnapshot()
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else {
            throw AppError(String(cString: sqlite3_errmsg(connection)))
        }
        defer { sqlite3_finalize(statement) }
        for (index, value) in parameters.enumerated() {
            guard sqlite3_bind_text(statement, Int32(index + 1), value, -1, Self.transient) == SQLITE_OK else {
                throw AppError(String(cString: sqlite3_errmsg(connection)))
            }
        }
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            row(statement)
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else {
            throw AppError(String(cString: sqlite3_errmsg(connection)))
        }
        try checkSnapshot()
    }

    private func checkSnapshot() throws {
        if let (url, stamp) = snapshot, !Self.noJournal(url) || FileStamp(url) != stamp {
            throw AppError("The history database changed while it was being read. Refresh the list.", "База истории изменилась во время чтения. Обновите список.")
        }
    }
}

func columnText(_ row: OpaquePointer?, _ index: Int32) -> String? {
    sqlite3_column_text(row, index).map { String(cString: $0) }
}

func object(_ data: Data) -> [String: Any]? {
    (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func oneLine(_ value: String?) -> String {
    (value ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

func seconds(_ value: Double) -> Double {
    guard value.isFinite, value > 0 else { return 0 }
    let timestamp = value > 10_000_000_000 ? value / 1000 : value
    return timestamp < 8_640_000_000_000 ? timestamp : 0
}

struct Chat: Encodable {
    let id: String
    let title: String
    let preview: String
    let folder: String
    let updated: Double
    let archived: Bool
    let bytes: Int64
    let protectedReason: LocalizedText?
    let files: [URL]
    let stamps: [FileStamp]

    private enum CodingKeys: String, CodingKey {
        case id, title, preview, folder, updated, archived, bytes, protectedReason
    }
}

// Never use URL's cached resource values when checking for changes.
struct FileStamp: Equatable, Hashable {
    let bytes: Int64
    let modified: Date
    let inode: UInt64
    let device: UInt64

    // Opaque within one process. Do not send file paths or inode numbers to WebKit.
    var revision: String { String(hashValue, radix: 16) }

    init?(_ file: URL) {
        guard let values = try? FileManager.default.attributesOfItem(atPath: file.path),
              values[.type] as? FileAttributeType == .typeRegular,
              let size = values[.size] as? NSNumber, size.int64Value > 0,
              let date = values[.modificationDate] as? Date,
              let number = values[.systemFileNumber] as? NSNumber else { return nil }
        bytes = size.int64Value
        modified = date
        inode = number.uint64Value
        device = (values[.systemNumber] as? NSNumber)?.uint64Value ?? 0
    }
}

private struct CoreMetadata {
    let title: String
    let preview: String
    let folder: String
    let source: String
    let attached: Bool
    let updated: Double
    let archived: Bool
    let rolloutPath: String?
}

final class Catalog {
    static let sources = Set(["vscode", "cli", "appServer", "appserver", "mcp", "exec"])
    let home: URL
    private(set) var chats = [String: Chat]()
    private(set) var warnings = [LocalizedText]()
    private let manager = FileManager.default
    private var metadataFailed = false
    private var related = [String: [URL]]()

    init(home: URL? = nil) {
        let defaultHome = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let environmentHome = ProcessInfo.processInfo.environment["CODEX_HOME"]
            .flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
        self.home = (home ?? environmentHome ?? defaultHome).resolvingSymlinksInPath().standardizedFileURL
    }

    func database(_ prefix: String) -> URL? {
        let files = (try? manager.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file -> (Int, URL)? in
            let name = file.lastPathComponent
            guard name.hasPrefix(prefix + "_"), name.hasSuffix(".sqlite"),
                  let version = Int(name.dropFirst(prefix.count + 1).dropLast(7)), version >= 0 else { return nil }
            return (version, file)
        }.max { $0.0 < $1.0 }?.1
    }

    private struct Rollout {
        let file: URL
        let source: String
        let folder: String
        let attached: Bool
        let archived: Bool
        let stamp: FileStamp
    }

    // A file that cannot be parsed still reserves its filename ID. Otherwise the
    // CLI might be handed an ID for which there are two different candidates.
    private struct Scan {
        var entries = [String: [Rollout]]()
        var blocked = [String: [URL]]()
        var incomplete = false
    }

    private func rollouts(report: Bool = false) -> Scan {
        var scan = Scan()
        var unreadable = 0, mismatches = 0, missing = 0
        for directory in ["sessions", "archived_sessions"] {
            let root = home.appendingPathComponent(directory)
            guard manager.fileExists(atPath: root.path) else { missing += 1; continue }
            guard root.resolvingSymlinksInPath().path == root.path,
                  let walker = manager.enumerator(
                    at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants],
                    errorHandler: { _, _ in unreadable += 1; scan.incomplete = true; return true }
                  ) else { unreadable += 1; scan.incomplete = true; continue }
            for case let file as URL in walker {
                let name = file.lastPathComponent
                let suffix = name.hasSuffix(".zst") ? ".jsonl.zst" : ".jsonl"
                guard name.hasPrefix("rollout-"), name.hasSuffix(suffix),
                      let filenameID = UUID(uuidString: String(name.dropLast(suffix.count).suffix(36))) else { continue }
                autoreleasepool {
                    let key = filenameID.uuidString.lowercased()
                    guard let stamp = FileStamp(file),
                          let meta = try? header(file), let storedID = meta["id"] as? String,
                          let id = UUID(uuidString: storedID) else {
                        unreadable += 1
                        scan.blocked[key, default: []].append(file)
                        return
                    }
                    guard id == filenameID else {
                        mismatches += 1
                        scan.blocked[key, default: []].append(file)
                        scan.blocked[id.uuidString.lowercased(), default: []].append(file)
                        return
                    }
                    // Structured sources are internal agents. Do not fall back
                    // to a stale interactive source in the metadata database.
                    let origin = meta["source"] as? String ?? (meta["source"] == nil ? "" : "internal")
                    let entry = Rollout(file: file,
                                        source: origin,
                                        folder: meta["cwd"] as? String ?? "",
                                        attached: !(meta["attached_thread_parent_id"] as? String ?? "").isEmpty,
                                        archived: directory == "archived_sessions", stamp: stamp)
                    scan.entries[key, default: []].append(entry)
                }
            }
        }
        if report {
            if missing == 2 { warnings.append(LocalizedText("No local history folders were found in \(home.path). Check access and CODEX_HOME.", "Папки с локальной историей не найдены в \(home.path). Проверьте доступ и CODEX_HOME.")) }
            if unreadable > 0 { warnings.append(LocalizedText("Unreadable files or folders (\(unreadable)). Check permissions and file integrity.", "Не удалось прочитать файлы или папки истории (\(unreadable)). Проверьте доступ и целостность файлов.")) }
            if mismatches > 0 { warnings.append(LocalizedText("Files skipped because the name and header have different IDs (\(mismatches)).", "Пропущено файлов с разными ID в названии и заголовке — \(mismatches).")) }
        }
        return scan
    }

    private func sameDirectory(_ lhs: URL, _ rhs: URL) -> Bool {
        if lhs.path == rhs.path { return true }
        guard let a = realpath(lhs.path, nil) else { return false }
        defer { free(a) }
        guard let b = realpath(rhs.path, nil) else { return false }
        defer { free(b) }
        return strcmp(a, b) == 0
    }

    private func reason(_ id: String, _ candidates: [Rollout], _ scan: Scan, _ saved: CoreMetadata?) -> LocalizedText? {
        guard !scan.incomplete, !metadataFailed else {
            return LocalizedText("Couldn’t verify the entire history. Check access and refresh the list.", "Не удалось проверить всю историю. Проверьте доступ и обновите список.")
        }
        if scan.blocked[id] != nil {
            return LocalizedText("A related file has a different ID or an unreadable header. Deletion is disabled.", "Есть связанный файл с другим ID или нечитаемым заголовком. Удаление отключено.")
        }
        guard candidates.count == 1, let entry = candidates.first else {
            return LocalizedText("Several files share this ID. Deletion is disabled.", "У нескольких файлов один ID. Удаление отключено.")
        }
        let source = entry.source.isEmpty ? saved?.source ?? "" : entry.source
        guard Self.sources.contains(source), saved?.attached != true, !entry.attached else {
            return LocalizedText("The chat type changed. Refresh the list.", "Тип чата изменился. Обновите список.")
        }
        if let location = saved?.rolloutPath, !location.isEmpty {
            let stored = URL(fileURLWithPath: location, relativeTo: home).standardizedFileURL
            // A compressed file can be registered under its non-existent
            // .jsonl path. Resolve the parent separately (e.g. /var on macOS).
            let recorded = stored.lastPathComponent
            let actual = entry.file.lastPathComponent
            guard (recorded == actual || recorded + ".zst" == actual),
                  sameDirectory(stored.deletingLastPathComponent(), entry.file.deletingLastPathComponent()) else {
                return LocalizedText("The path in the Codex database doesn’t match the chat file. Refresh the list.", "Путь в базе Codex не совпадает с файлом чата. Обновите список.")
            }
        }
        return nil
    }

    // Both the list and the final preflight use exactly the same title,
    // directory and archive status. A rename can leave the rollout untouched.
    private func displayContext(_ entry: Rollout, _ saved: CoreMetadata?, _ visibleTitle: String?)
        -> (title: String, folder: String, archived: Bool) {
        let titles = [visibleTitle ?? "", saved?.title ?? "", String((saved?.preview ?? "").prefix(110))]
        let title = titles.first { !$0.isEmpty } ?? ""
        let folder = saved?.folder ?? ""
        return (String(title.prefix(240)), folder.isEmpty ? entry.folder : folder, entry.archived || saved?.archived == true)
    }

    func deletionProblems(_ selected: [Chat]) -> [String: LocalizedText] {
        let metadata = coreMetadata()
        let names = visibleTitles()
        let scan = rollouts()
        var errors = [String: LocalizedText]()
        for chat in selected {
            let items = scan.entries[chat.id] ?? []
            guard let entry = items.first, let listed = chats[chat.id], listed.stamps == chat.stamps,
                  listed.files == chat.files, items.map(\.file) == chat.files,
                  items.map(\.stamp) == chat.stamps else {
                errors[chat.id] = LocalizedText("The chat files changed. Refresh the list.", "Файлы чата изменились. Обновите список.")
                continue
            }
            if let problem = chat.protectedReason ?? reason(chat.id, items, scan, metadata[chat.id]) {
                errors[chat.id] = problem
                continue
            }
            let current = displayContext(entry, metadata[chat.id], names[chat.id])
            if current.title != chat.title || current.folder != chat.folder || current.archived != chat.archived {
                errors[chat.id] = LocalizedText("The chat title, folder or section changed. Review your selection again.", "Название, папка или раздел чата изменились. Проверьте выбор ещё раз.")
            }
        }
        return errors
    }

    private func coreMetadata() -> [String: CoreMetadata] {
        metadataFailed = false
        guard let file = database("state") else { return [:] }
        do { return try readMetadata(Database(file)) }
        catch {
            metadataFailed = true
            warnings.append(LocalizedText("Couldn’t read the Codex database. The list is based on local files. Try refreshing it.", "Не удалось открыть список чатов в базе Codex. Показаны данные из файлов. Обновите список."))
            return [:]
        }
    }

    private func readMetadata(_ db: Database) throws -> [String: CoreMetadata] {
        var columns = Set<String>()
        try db.query("PRAGMA table_info(threads)") {
            if let column = columnText($0, 1) { columns.insert(column) }
        }
        let expected = ["name", "title", "preview", "first_user_message", "cwd", "source", "attached_thread_parent_id", "updated_at", "archived", "rollout_path", "updated_at_ms"]
        let projection = expected.map { columns.contains($0) ? $0 : "NULL" }.joined(separator: ", ")
        var rows = [String: CoreMetadata]()
        try db.query("SELECT id, \(projection) FROM threads") { row in
            guard let id = columnText(row, 0) else { return }
            let name = oneLine(columnText(row, 1))
            let title = name.isEmpty ? oneLine(columnText(row, 2)) : name
            let preview = oneLine(columnText(row, 3))
            rows[id.lowercased()] = CoreMetadata(
                title: title, preview: preview.isEmpty ? oneLine(columnText(row, 4)) : preview,
                folder: columnText(row, 5) ?? "", source: columnText(row, 6) ?? "",
                attached: !(columnText(row, 7) ?? "").isEmpty,
                updated: max(seconds(sqlite3_column_double(row, 8)), seconds(sqlite3_column_double(row, 11))),
                archived: sqlite3_column_int(row, 9) == 1, rolloutPath: columnText(row, 10)
            )
        }
        return rows
    }

    private func visibleTitles() -> [String: String] {
        var names = [String: String]()
        let index = home.appendingPathComponent("session_index.jsonl")
        if let values = try? String(contentsOf: index, encoding: .utf8) {
            for line in values.split(separator: "\n") {
                guard let entry = object(Data(line.utf8)), let id = entry["id"] as? String else { continue }
                let name = oneLine(entry["thread_name"] as? String)
                if !name.isEmpty { names[id.lowercased()] = name }
            }
        }
        let cache = home.appendingPathComponent("sqlite/codex.db")
        if let db = try? Database(cache) {
            try? db.query("SELECT thread_id, display_title FROM local_thread_catalog WHERE host_id='local'") { row in
                guard let id = columnText(row, 0) else { return }
                let name = oneLine(columnText(row, 1))
                if names[id.lowercased()] == nil, !name.isEmpty { names[id.lowercased()] = name }
            }
        }
        return names
    }

    private func header(_ file: URL) throws -> [String: Any]? {
        var prefix = Data()
        let maximum = 1_048_576
        func append(_ block: Data) -> Bool {
            if let end = block.firstIndex(of: 10) {
                prefix.append(block.prefix(upTo: end))
                return false
            }
            prefix.append(block)
            return prefix.count <= maximum
        }
        if file.pathExtension == "zst" {
            try Zstd.stream(file, consume: append)
        } else {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            while let block = try handle.read(upToCount: 32_768), !block.isEmpty {
                if !append(block) { break }
            }
        }
        guard prefix.count <= maximum, let record = object(prefix),
              record["type"] as? String == "session_meta" else { return nil }
        return record["payload"] as? [String: Any]
    }

    func reload() -> [Chat] {
        warnings.removeAll()
        let metadata = coreMetadata()
        let names = visibleTitles()
        var result = [String: Chat]()
        let scan = rollouts(report: true)
        related = scan.blocked
        for (id, candidates) in scan.entries {
            let saved = metadata[id]
            let sorted = candidates.sorted { a, b in
                if a.archived != b.archived { return !a.archived }
                if a.stamp.modified != b.stamp.modified { return a.stamp.modified > b.stamp.modified }
                return a.file.path < b.file.path
            }
            guard let selected = sorted.first else { continue }
            let source = selected.source.isEmpty ? saved?.source ?? "" : selected.source
            guard Self.sources.contains(source), saved?.attached != true, !selected.attached else { continue }
            let context = displayContext(selected, saved, names[id])
            let fileDate = selected.stamp.modified.timeIntervalSince1970
            let savedDate = saved?.updated ?? 0
            result[id] = Chat(
                id: id, title: context.title, preview: String((saved?.preview ?? "").prefix(240)),
                folder: context.folder,
                updated: selected.file.pathExtension == "zst" && savedDate > 0 ? savedDate : max(savedDate, fileDate),
                archived: context.archived,
                bytes: selected.stamp.bytes, protectedReason: reason(id, candidates, scan, saved),
                files: sorted.map(\.file), stamps: sorted.map(\.stamp)
            )
        }
        let protected = result.values.filter { $0.protectedReason != nil }.count
        if protected > 0 {
            warnings.append(LocalizedText("Read-only chats (\(protected)). Open one to see why it’s locked and locate the files in Finder.", "Чатов только для чтения — \(protected). Откройте такой чат, чтобы узнать причину и найти файлы в Finder."))
        }
        chats = result
        return result.values.sorted { a, b in
            a.updated == b.updated ? a.id < b.id : a.updated > b.updated
        }
    }

    // Resolve only files discovered by the catalog, never a path sent by the page.
    func filesToReveal(_ id: String) throws -> [URL] {
        let chat = try require(id)
        let roots = ["sessions", "archived_sessions"].map { home.appendingPathComponent($0).path + "/" }
        let paths = (chat.files + (related[id] ?? [])).filter { file in
            let path = file.standardizedFileURL.path
            return roots.contains(where: { path.hasPrefix($0) }) && file.resolvingSymlinksInPath().path == path
                && FileStamp(file) != nil
        }
        guard !paths.isEmpty else { throw AppError("The files are unavailable. Refresh the list.", "Файлы недоступны. Обновите список.") }
        return paths
    }

    func require(_ id: String) throws -> Chat {
        guard let chat = chats[id] else { throw AppError("This chat is no longer listed. Refresh the history.", "Чат исчез из списка. Обновите историю.") }
        return chat
    }
}
