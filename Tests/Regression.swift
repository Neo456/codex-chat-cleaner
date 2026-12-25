import Foundation
import SQLite3

private func check(_ condition: Bool, _ why: String) throws {
    if !condition { throw AppError("FAIL \(why)") }
}

private func pack(_ data: Data) throws -> Data {
    var result = Data(count: ZSTD_compressBound(data.count))
    let used = data.withUnsafeBytes { src in
        result.withUnsafeMutableBytes { dst in
            ZSTD_compress(dst.baseAddress, dst.count, src.baseAddress, src.count, 1)
        }
    }
    try check(ZSTD_isError(used) == 0, "compress fixture")
    return result.prefix(used)
}

private func meta(_ id: String, _ source: String = "cli") -> String {
    #"{"type":"session_meta","payload":{"id":"\#(id)","source":"\#(source)","cwd":"/sample"}}"#
}

private func record(_ n: Int, text: String? = nil) -> String {
    let line = text ?? "Запрос \(n)"
    return #"{"type":"event_msg","payload":{"type":"user_message","message":"\#(line)"}}"# + "\n"
        + #"{"type":"response_item","payload":{"type":"message","role":"user","id":"id-\#(n)","content":[{"type":"input_text","text":"\#(line)"}]}}"#
}

private func allPages(_ t: Transcript, _ chat: Chat, _ mode: String) throws -> [Message] {
    var result = [Message]()
    var cursor: HistoryCursor?
    var sizes = [Int]()
    repeat {
        let p = try t.page(chat: chat, before: cursor)
        if let next = p.cursor {
            try check(next.source == mode && next.before < (cursor?.before ?? Int64.max), "cursor progress")
        }
        sizes.append(p.messages.count)
        result = p.messages + result
        cursor = p.cursor
    } while cursor != nil
    try check(sizes == [25, 25, 3], "page sizes \(sizes)")
    return result
}

private func buildHistory(_ file: URL, id: String, bytes: Int) throws {
    var db: OpaquePointer?
    try check(sqlite3_open(file.path, &db) == SQLITE_OK, "create fixture database")
    sqlite3_close(db)
    let database = try Database(file, write: true)
    try database.query("CREATE TABLE thread_history_projection_state(thread_id TEXT,next_rollout_byte_offset INTEGER)")
    try database.query("CREATE TABLE thread_items(thread_id TEXT,rollout_ordinal INTEGER,item_id TEXT,item_type TEXT,item_json TEXT,started_at_ms INTEGER,created_at_ms INTEGER,completed_at_ms INTEGER)")
    try database.query("INSERT INTO thread_history_projection_state VALUES (?,?)", [id, String(bytes)])
    try database.query("BEGIN")
    for n in 1...53 {
        let json = #"{"type":"agentMessage","id":"db-\#(n)","text":"В базе \#(n)"}"#
        try database.query("INSERT INTO thread_items VALUES (?,?,?,'agentMessage',?,NULL,123000,NULL)",
                           [id, String(n), "db-\(n)", json])
    }
    try database.query("COMMIT")
}

@main enum Regression {
    static func main() {
        do {
            try run()
            if CommandLine.arguments.contains("--local-cli") {
                for language in AppLanguage.allCases { try verifyLocalCLI(language: language) }
            }
            if CommandLine.arguments.contains("--dialogs") { try verifyDialogs() }
        }
        catch { print(error.localizedDescription); exit(1) }
    }

    private static func run() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("CleanerTests-" + UUID().uuidString)
        let active = home.appendingPathComponent("sessions/2026/01")
        let archive = home.appendingPathComponent("archived_sessions")
        try fm.createDirectory(at: active, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        try fm.createDirectory(at: archive, withIntermediateDirectories: true)
        let catalog = Catalog(home: home)
        let reader = Transcript(catalog: catalog)
        func uuid() -> String { UUID().uuidString.lowercased() }
        func url(_ id: String, zipped: Bool = true, archived: Bool = false) -> URL {
            (archived ? archive : active).appendingPathComponent("rollout-2026-01-01T10-00-00-\(id).jsonl" + (zipped ? ".zst" : ""))
        }
        let plainID = uuid(), zippedID = uuid(), multiID = uuid(), oldID = uuid()
        let body = (1...53).map { record($0, text: ($0 == 28 || $0 == 29) ? "Повтор" : nil) }.joined(separator: "\n")
        let expected = (1...53).map { "id-\($0)" }
        let jsonl = Data((meta(zippedID) + "\n" + body).utf8)
        let compressed = try pack(jsonl)
        try compressed.write(to: url(zippedID))
        try Data((meta(plainID) + "\n" + body + "\n").utf8).write(to: url(plainID, zipped: false))
        try pack(Data(meta(oldID).utf8)).write(to: url(oldID, archived: true))
        let multi = try pack(Data((meta(multiID) + "\n").utf8)) + pack(Data(body.utf8))
        try multi.write(to: url(multiID))
        try check(Zstd.logicalSize(url(multiID)) == nil, "concatenated frames")
        try check(Zstd.logicalSize(url(zippedID)) == Int64(jsonl.count), "logical size")
        let mismatch = url(uuid())
        try compressed.write(to: mismatch) // valid frame, mismatched name
        try Data([0,1,2,3,4]).write(to: url(uuid()))
        let link = url(uuid())
        try fm.createSymbolicLink(at: link, withDestinationURL: url(zippedID))
        let childID = uuid()
        let child = meta(childID).replacingOccurrences(of: "\"source\":\"cli\"", with: "\"source\":{\"subagent\":{}}")
        try pack(Data(child.utf8)).write(to: url(childID))
        let listing = catalog.reload()
        try check(listing.count == 4 && listing.filter(\.archived).count == 1, "list and filter")
        try check(!catalog.warnings.isEmpty, "warn on damaged or mismatched files")
        try check(try catalog.require(zippedID).protectedReason != nil, "conflicting header prevents deletion")
        let reveal = try catalog.filesToReveal(zippedID)
        try check(Set(reveal.map(\.lastPathComponent)) == Set([mismatch.lastPathComponent,url(zippedID).lastPathComponent]), "only related file paths for Finder")
        try fm.removeItem(at: mismatch)
        _ = catalog.reload()
        let chat = try catalog.require(zippedID)
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(chat)) as? [String:Any]
        try check(encoded?["files"] == nil && encoded?["stamps"] == nil, "private file details")
        for id in [plainID,zippedID,multiID] {
            let messages = try allPages(reader, catalog.require(id), "file")
            try check(messages.map(\.id) == expected, "pagination and identical user messages")
        }
        try check(try reader.page(chat:catalog.require(oldID), before:nil).messages.isEmpty, "empty session")
        print("PASS  JSONL, Zstd, multiple frames, ID checks, archives and pagination")

        let modernID = uuid()
        var records = [meta(modernID)]
        for n in 1...53 {
            let question = n % 2 == 1
            let itemType = question ? "UserMessage" : "AgentMessage"
            let author = question ? "user" : "assistant"
            let textType = question ? "text" : "Text"
            let answer = #"{"type":"response_item","payload":{"role":"\#(author)","type":"message","content":[{"type":"text","text":"Message \#(n) [marker]"}]}}"#
            let completed = #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"\#(itemType)","id":"id-\#(n)","content":[{"type":"\#(textType)","text":"Message \#(n)"}]}}}"#
            if question { records.append(answer) }
            records.append(completed)
            if !question && n % 4 != 0 { records.append(answer) }
        }
        records.append(#"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","content":[{"type":"Text","text":"internal"}]}}}"#)
        try pack(Data(records.joined(separator:"\n").utf8)).write(to:url(modernID))
        _ = catalog.reload()
        let combined = try allPages(reader, catalog.require(modernID), "file")
        try check(combined.map(\.id) == expected, "completed items with and without response records")
        try check(combined.map(\.text) == (1...53).map { "Message \($0)" }, "prefer visible text")
        print("PASS  modern completed messages, mixed records and hidden tool data")

        let mixedID = uuid()
        let mixed: [String] = [
            meta(mixedID),
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","id":"short","content":[{"type":"Text","text":"Да"}]}}}"#,
            #"{"type":"response_item","payload":{"role":"assistant","type":"message","id":"long","content":[{"type":"text","text":"Да, результат готов."}]}}"#,
            #"{"type":"event_msg","payload":{"type":"user_message","message":"Загрузить"}}"#,
            #"{"type":"response_item","payload":{"role":"user","type":"message","content":[{"type":"input_text","text":"Загрузить"},{"type":"input_image","image_url":"ignored"}]}}"#,
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","id":"photo","content":[{"type":"text","text":"Загрузить"}]}}}"#
        ]
        try Data(mixed.joined(separator:"\n").utf8).write(to:url(mixedID,zipped:false))
        _ = catalog.reload()
        let mixedPage = try reader.page(chat:catalog.require(mixedID), before:nil)
        try check(mixedPage.messages.map(\.id) == ["short","long","photo"], "short unrelated message and three representations")
        try check(mixedPage.messages.last?.attachments == ["Image"], "retain attachments from model-facing response")
        let russianPage = try reader.page(chat:catalog.require(mixedID), before:nil, language:.ru)
        try check(russianPage.messages.last?.attachments == ["Изображение"], "localized media type")
        try check(mixedPage.messages.map(\.text) == russianPage.messages.map(\.text), "never translate user data")

        let boundaryID = uuid()
        let boundaryPayload = (1...53).map { record($0,text:String(repeating:"я",count:$0*1450)) }.joined(separator:"\r\n")
        let boundaryURL = url(boundaryID,zipped:false)
        try Data((meta(boundaryID) + "\n" + boundaryPayload).utf8).write(to:boundaryURL)
        _ = catalog.reload()
        let boundaryChat = try catalog.require(boundaryID)
        try check(try allPages(reader,boundaryChat,"file").map(\.id) == expected, "cross-block CRLF and UTF-8")
        let boundaryPage = try reader.page(chat:boundaryChat,before:nil)
        try Data((meta(boundaryID)+"\n"+record(99)).utf8).write(to:boundaryURL,options:.atomic)
        do {
            _ = try reader.page(chat:boundaryChat,before:boundaryPage.cursor)
            throw AppError("FAIL accepted replaced plain file")
        } catch let err as AppError where !err.message.hasPrefix("FAIL") {}
        print("PASS  Similar messages, attachment merging, long UTF-8 lines and file replacement")

        let history = home.appendingPathComponent("thread_history_99.sqlite")
        try buildHistory(history, id:zippedID, bytes:jsonl.count)
        let projected = try allPages(reader, chat, "db")
        try check(projected.map(\.id) == (1...53).map { "db-\($0)" }, "prefer current projection")
        let savedPage = try reader.page(chat:chat, before:nil)
        let indexing = try Database(history, write:true)
        try indexing.query("UPDATE thread_history_projection_state SET next_rollout_byte_offset=?", [String(compressed.count)])
        try check(try allPages(reader, chat, "file").map(\.id) == expected, "reject stale projection")
        do {
            _ = try reader.page(chat:chat, before:savedPage.cursor)
            throw AppError("FAIL accepted stale projection cursor")
        } catch let err as AppError where !err.message.hasPrefix("FAIL") {}
        try indexing.query("UPDATE thread_history_projection_state SET next_rollout_byte_offset=?", [String(jsonl.count)])
        for n in 54...90 {
            let item = #"{"type":"userMessage","content":[{"type":"text","text":"<environment_context>"}]}"#
            try indexing.query("INSERT INTO thread_items VALUES (?,?,?,'userMessage',?,NULL,123000,NULL)",[zippedID,String(n),"hidden-\(n)",item])
        }
        try check(try allPages(reader, chat, "db").map(\.id) == projected.map(\.id), "skip hidden SQL rows before paginating")
        print("PASS  SQLite logical offsets, stale cursors and hidden records")

        try indexing.query("ALTER TABLE thread_history_projection_state ADD COLUMN items_revision TEXT")
        let generation = try reader.page(chat:chat, before:nil)
        try indexing.query("UPDATE thread_history_projection_state SET items_revision='next'")
        do {
            _ = try reader.page(chat:chat,before:generation.cursor)
            throw AppError("FAIL accepted replaced projection at same offset")
        } catch let err as AppError where !err.message.hasPrefix("FAIL") {}
        print("PASS  Index generation changed at the same logical offset")

        let snapshot = home.appendingPathComponent("Пример.json")
        let template = #"{"format":"codex-chat-cleaner-transcript","title":"","originalURL":"LINK","messages":[{"author":"user","text":"Тест"}]}"#
        let allowed = "https://chatgpt.com/c/" + uuid()
        try Data(template.replacingOccurrences(of:"LINK",with:allowed+"?source=test").utf8).write(to:snapshot)
        let sample = try Snapshot.read(snapshot)
        try check(sample.originalURL == allowed && sample.title == "Пример" && sample.messages[0].attachments.isEmpty, "older JSON snapshot and normalized link")
        for bad in ["file:///tmp/test", "https://chatgpt.com.example/c/" + uuid(), "https://user@chatgpt.com/c/" + uuid(), allowed + "/another"] {
            try Data(template.replacingOccurrences(of:"LINK",with:bad).utf8).write(to:snapshot)
            try check(try Snapshot.read(snapshot).originalURL == nil, "invalid reference removed")
        }
        try Data("{}".utf8).write(to:snapshot)
        do { _ = try Snapshot.read(snapshot); throw AppError("FAIL accepted unrelated JSON") }
        catch let err as AppError where !err.message.hasPrefix("FAIL") {}
        let suite = "local.CleanerTest." + uuid()
        let isolate = UserDefaults(suiteName:suite)!
        defer { isolate.removePersistentDomain(forName:suite) }
        let preferences = Preferences(theme:.dark,initialScope:.archive,showFolders:false,showSizes:true,compact:true)
        try preferences.store(in:isolate)
        try check(Preferences.read(from:isolate) == preferences, "persistent and isolated preferences")
        print("PASS  Saved file validation, trusted destinations and preferences")

        try check(Preferences().language == .en && AppLanguage.allCases == [.en,.ru], "English first")
        let legacy = #"{"theme":"dark","initialScope":"archive","showFolders":false,"showSizes":true,"compact":true}"#
        let preferenceKey = "LibraryPreferences.v1"
        isolate.set(Data(legacy.utf8),forKey:preferenceKey)
        try check(Preferences.read(from:isolate) == preferences,"legacy settings migrate to English without resetting choices")
        for value in [#""fr""#, "null", "17", "false"] {
            let invalid = String(legacy.dropLast()) + ",\"language\":" + value + "}"
            isolate.set(Data(invalid.utf8),forKey:preferenceKey)
            try check(Preferences.read(from:isolate) == preferences,"unknown language leaves other preferences intact")
        }
        for language in [AppLanguage.ru, .en, .ru] {
            var updated = preferences
            updated.language = language
            try updated.store(in:isolate)
            try check(Preferences.read(from:UserDefaults(suiteName:suite)!) == updated, "language survives reopening defaults")
        }
        try check(AppLanguage.en.deleteWarning(1).contains("the selected chat and"), "singular confirmation")
        try check(AppLanguage.en.deleteWarning(24).contains("24 selected chats"), "plural confirmation")
        try check(AppLanguage.ru.deleteWarning(24).contains("(24)"), "Russian confirmation")
        try check(AppLanguage.ru.sections == ["Все чаты","Активные","Архив"],"Russian navigation")
        try check(AppLanguage.en.sections == ["All Chats","Active","Archive"],"English navigation")
        let localized = try catalog.require(zippedID)
        try check(localized.title.isEmpty,"unnamed chat must not store a localized title")
        do {
            _ = try Snapshot.read(snapshot)
            throw AppError("FAIL accepted invalid transcript")
        } catch let error as AppError {
            try check(error.description(in:.en).contains("Unsupported format") &&
                      error.description(in:.ru).contains("не поддерживается"),"localized validation errors")
        }
        print("PASS  English defaults, legacy migration, language persistence, confirmations and errors")

        let bigID = uuid()
        let bigData = Data((meta(bigID) + "\n" + String(repeating:" ",count:300000) + "\n" + record(1)).utf8)
        let big = try pack(bigData)
        try big.write(to: url(bigID))
        try check(try Zstd.expanded(url(bigID)) == bigData, "stream output flush")
        try big.dropLast(2).write(to: url(bigID))
        do { _ = try Zstd.expanded(url(bigID)); throw AppError("FAIL accepted truncated data") }
        catch let err as AppError where !err.message.hasPrefix("FAIL") {}
        let largeLine = #"{"type":"response_item","payload":{"role":"user","type":"message","content":[{"type":"input_text","text":"Photo"},{"type":"input_image","image_url":""# + String(repeating:"A",count:17*1024*1024) + #""}]}}"#
        try pack(Data((meta(bigID) + "\n" + largeLine).utf8)).write(to: url(bigID))
        _ = catalog.reload()
        let largePage = try reader.page(chat:catalog.require(bigID), before:nil)
        try check(largePage.messages.count == 1 && largePage.messages.first?.attachments.count == 1, "image larger than 16 MiB")
        print("PASS  truncated frame, large output and embedded image")

        // Only a test double is ever launched. It knows one generated filename.
        let fake = home.appendingPathComponent("fake-codex")
        let mark = home.appendingPathComponent("invoked")
        let fakeScript = """
        #!/bin/sh
        set -eu
        test "$1" = "delete" && test "$2" = "--force" && test "$5" = "\(zippedID)" || exit 91
        test -f "$CODEX_HOME/fixture-only" || exit 92
        touch "$CODEX_HOME/invoked"
        mv "$CODEX_HOME/sessions/2026/01/\(url(zippedID).lastPathComponent)" "$CODEX_HOME/removed-fixture"
        """
        try Data().write(to: home.appendingPathComponent("fixture-only"))
        try Data(fakeScript.utf8).write(to: fake)
        try fm.setAttributes([.posixPermissions:0o700], ofItemAtPath:fake.path)
        let deletion = Deletion(catalog:catalog,binary:fake)
        try pack(Data((meta(zippedID) + "\n" + record(7)).utf8)).write(to:url(zippedID), options:.atomic)
        let changed = try deletion.run([chat])
        try check(changed.removed.isEmpty && !fm.fileExists(atPath:mark.path), "reject changed chat before CLI")
        _ = catalog.reload()
        let fresh = try catalog.require(zippedID)
        let duplicate = url(zippedID, zipped:false)
        try Data("damaged".utf8).write(to:duplicate)
        let blocked = try deletion.run([fresh])
        try check(blocked.removed.isEmpty && blocked.errors[zippedID] != nil && !fm.fileExists(atPath:mark.path), "damaged duplicate blocks deletion")
        try Data(meta(zippedID).utf8).write(to:duplicate)
        _ = catalog.reload()
        try check(try catalog.require(zippedID).protectedReason != nil, "ambiguous ID read-only in UI")
        try fm.removeItem(at:duplicate)
        _ = catalog.reload()
        let indexURL = home.appendingPathComponent("state_100.sqlite")
        var stateHandle: OpaquePointer?
        try check(sqlite3_open(indexURL.path, &stateHandle)==SQLITE_OK,"create state database")
        sqlite3_close(stateHandle)
        let state = try Database(indexURL,write:true)
        try state.query("CREATE TABLE threads(id TEXT,source TEXT,rollout_path TEXT,cwd TEXT,title TEXT)")
        try state.query("INSERT INTO threads VALUES (?,'cli',?,'','title')",[zippedID,url(plainID,zipped:false).path])
        let redirected = try deletion.run([fresh])
        try check(redirected.errors[zippedID] != nil && !fm.fileExists(atPath:mark.path), "reject different path from state database")
        try state.query("UPDATE threads SET rollout_path=?",[url(zippedID,zipped:false).path])
        _ = catalog.reload()
        let valid = try catalog.require(zippedID)
        try check(valid.protectedReason == nil && valid.folder == "/sample","logical .jsonl path for Zstd and fallback folder")
        print("PASS  Finder associations, unreadable duplicates and SQLite path validation")
        // A rename or an archive operation can change the context in the
        // confirmation dialog without touching the actual messages file.
        try state.query("ALTER TABLE threads ADD COLUMN archived INTEGER DEFAULT 0")
        for update in ["title='new name'", "cwd='/new/project'", "archived=1"] {
            try state.query("UPDATE threads SET " + update)
            try check(catalog.deletionProblems([valid])[zippedID] != nil, "stale confirmation after " + update)
            try state.query("UPDATE threads SET title='title',cwd='',archived=0")
        }
        let sessionIndex = home.appendingPathComponent("session_index.jsonl")
        try Data(#"{"id":"\#(zippedID)","thread_name":"New title"}"#.utf8).write(to:sessionIndex)
        try check(catalog.deletionProblems([valid])[zippedID] != nil, "new session index title blocks deletion")
        try fm.removeItem(at:sessionIndex)
        try check(catalog.deletionProblems([valid]).isEmpty, "matching metadata still deletable")
        print("PASS  Renamed, moved and newly archived chats require a new confirmation")
        let whileOpen = try deletion.run([valid],desktopRunning: { true })
        try check(whileOpen.removed.isEmpty && !fm.fileExists(atPath:mark.path), "desktop relaunched")
        let never = home.appendingPathComponent("fake-hanging")
        try Data("#!/bin/sh\ntrap '' TERM\nwhile true; do :; done\n".utf8).write(to:never)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:never.path)
        let timed = try Deletion(catalog:catalog,binary:never,timeout:0.15).run([valid])
        try check(timed.errors[zippedID]?.contains("timed out") == true, "unresponsive CLI interrupted")
        let timedRU = try Deletion(catalog:catalog,binary:never,timeout:0.15).run([valid],language:.ru)
        try check(timedRU.errors[zippedID]?.contains("вовремя") == true, "timeout in Russian")
        let cacheDir = home.appendingPathComponent("sqlite")
        try fm.createDirectory(at:cacheDir,withIntermediateDirectories:false)
        var caches = [Database]()
        for name in ["codex.db","codex-dev.db"] {
            let file = cacheDir.appendingPathComponent(name)
            var handle: OpaquePointer?
            try check(sqlite3_open(file.path,&handle) == SQLITE_OK, "create sidebar cache fixture")
            sqlite3_close(handle)
            let db = try Database(file,write:true)
            try db.query("CREATE TABLE local_thread_catalog(host_id TEXT,thread_id TEXT,source_kind TEXT,display_title TEXT)")
            try db.query("""
                INSERT INTO local_thread_catalog VALUES ('local',?,'cli',NULL),('remote',?,'cli',NULL),
                ('local',?,'internal',NULL),('local',?,'cli',NULL)
                """,[zippedID,zippedID,zippedID,plainID])
            caches.append(db)
        }
        let outcome = try deletion.run([catalog.require(zippedID),valid])
        if !outcome.errors.isEmpty { print("Mock errors",outcome.errors) }
        try check(outcome.removed == [zippedID] && fm.fileExists(atPath:mark.path), "test double invoked")
        print("PASS  changes block deletion and mock CLI handles the selected fixture")
        try check(!outcome.cacheWarning,"cache cleanup succeeded")
        for db in caches {
            var rows = [String]()
            try db.query("SELECT host_id||'-'||thread_id||'-'||source_kind FROM local_thread_catalog ORDER BY rowid") {
                rows.append(columnText($0,0) ?? "")
            }
            try check(rows == ["remote-"+zippedID+"-cli","local-"+zippedID+"-internal","local-"+plainID+"-cli"],
                      "preserve remote, internal and unselected sidebar entries")
        }
        print("PASS  Both sidebar caches preserve remote, internal and unselected entries")
    }
}
