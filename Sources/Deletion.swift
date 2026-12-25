import Foundation
import Darwin

struct DeletionResult: Encodable {
    let removed: [String]
    let errors: [String: String]
    let cacheWarning: Bool
    let bytes: Int64
}

final class Deletion {
    private let catalog: Catalog
    private let nativeBinary: URL?

    private let timeout: TimeInterval

    init(catalog: Catalog, binary: URL? = nil, timeout: TimeInterval = 30) {
        self.catalog = catalog
        nativeBinary = binary
        self.timeout = timeout
    }

    private func binary() throws -> URL {
        if let nativeBinary { return nativeBinary }
        let manager = FileManager.default
        let applications = [URL(fileURLWithPath: "/Applications"),
                            manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        for directory in applications {
            for name in ["ChatGPT.app", "Codex.app"] {
                let resources = directory.appendingPathComponent(name + "/Contents/Resources")
                for location in ["codex-cli/bin/codex", "codex"] {
                    let executable = resources.appendingPathComponent(location)
                    if manager.isExecutableFile(atPath: executable.path) { return executable }
                }
            }
        }
        throw AppError("To delete chats, install ChatGPT or Codex in Applications.", "Для удаления установите ChatGPT или Codex в папку «Программы».")
    }

    func run(_ selected: [Chat], language: AppLanguage = .en, desktopRunning: () -> Bool = { false },
             progress: (Int, Int) -> Void = { _, _ in }) throws -> DeletionResult {
        let executable = try binary()
        var removed = [String]()
        var seen = Set<String>()
        let batch = selected.filter { seen.insert($0.id).inserted }
        var errors = catalog.deletionProblems(batch).mapValues { $0.value(in: language) }
        var bytes: Int64 = 0
        let manager = FileManager.default

        for (index, chat) in batch.enumerated() {
            defer { progress(index + 1, batch.count) }
            guard errors[chat.id] == nil else { continue }
            if desktopRunning() {
                for pending in batch[index...] where errors[pending.id] == nil {
                    errors[pending.id] = language.text("ChatGPT or Codex reopened. Quit it with ⌘Q and try again.", "ChatGPT или Codex снова открыт. Закройте приложение через ⌘Q и повторите попытку.")
                }
                break
            }
            guard UUID(uuidString: chat.id) != nil, chat.files.count == 1,
                  let path = chat.files.first, path.resolvingSymlinksInPath().path == path.standardizedFileURL.path,
                  let original = chat.stamps.first, FileStamp(path) == original else {
                errors[chat.id] = language.text("The chat files changed. Refresh the list.", "Файлы чата изменились. Обновите список.")
                continue
            }
            do {
                let plain = path.pathExtension == "zst" ? path.deletingPathExtension() : path
                let other = path == plain ? plain.appendingPathExtension("zst") : plain
                guard (try? manager.attributesOfItem(atPath: other.path)) == nil else {
                    throw AppError("Another version of this chat appeared. Refresh the list.", "Появилась ещё одна версия чата. Обновите список.")
                }
                try delete(chat.id, executable: executable)
                guard [plain, plain.appendingPathExtension("zst")].allSatisfy({ !manager.fileExists(atPath: $0.path) }) else {
                    throw AppError("The chat file is still on disk.", "Файл чата всё ещё на диске.")
                }
                removed.append(chat.id)
                bytes += chat.bytes
            } catch {
                errors[chat.id] = error.description(in: language)
            }
        }
        let cacheWarning = !removed.isEmpty && (desktopRunning() || !updateSidebar(removed))
        return DeletionResult(removed: removed, errors: errors, cacheWarning: cacheWarning, bytes: bytes)
    }

    private func delete(_ id: String, executable: URL) throws {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = ["delete", "--force", "-c", "analytics.enabled=false", id]
        process.currentDirectoryURL = catalog.home
        var environment = ProcessInfo.processInfo.environment
        environment["CODEX_HOME"] = catalog.home.path
        process.environment = environment
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        // A subprocess may keep its inherited pipe open after the CLI exits.
        // Never block on EOF, and retain only the last part of a diagnostic.
        let fd = pipe.fileHandleForReading.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else {
            throw AppError("Couldn’t prepare to run Codex.", "Не удалось подготовить запуск Codex.")
        }
        try process.run()
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        func drain() {
            for _ in 0..<16 {
                let readCount = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
                if readCount <= 0 { break }
                output.append(contentsOf: buffer.prefix(readCount))
                if output.count > 16_384 { output.removeFirst(output.count - 16_384) }
            }
        }
        var timedOut = false
        while process.isRunning {
            drain()
            if ProcessInfo.processInfo.systemUptime >= deadline {
                timedOut = true
                process.terminate()
                let grace = ProcessInfo.processInfo.systemUptime + 0.6
                while process.isRunning && ProcessInfo.processInfo.systemUptime < grace {
                    drain()
                    Thread.sleep(forTimeInterval: 0.02)
                }
                if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
                break
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
        process.waitUntilExit()
        drain()
        if timedOut { throw AppError("Codex timed out. Refresh the list and check the chat.", "Codex не ответил вовремя. Обновите список и проверьте состояние чата.") }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            let detail = oneLine(String(decoding: output, as: UTF8.self))
            let diagnostic = detail.isEmpty ? "" : "\n" + String(detail.suffix(360))
            throw AppError("Codex couldn’t delete this chat." + diagnostic, "Codex не смог удалить чат." + diagnostic)
        }
    }

    private func updateSidebar(_ ids: [String]) -> Bool {
        var success = true
        for name in ["codex.db", "codex-dev.db"] {
            let path = catalog.home.appendingPathComponent("sqlite").appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: path.path),
                  path.resolvingSymlinksInPath().path == path.standardizedFileURL.path else { continue }
            do {
                let db = try Database(path, write: true)
                var tableExists = false
                try db.query("SELECT 1 FROM sqlite_master WHERE type='table' AND name='local_thread_catalog'") { _ in
                    tableExists = true
                }
                guard tableExists else { continue }
                try db.query("BEGIN IMMEDIATE")
                do {
                    for id in ids {
                        try db.query("""
                            DELETE FROM local_thread_catalog WHERE host_id='local' AND thread_id=?
                            AND source_kind IN ('cli','vscode','appServer','appserver','mcp','exec')
                            """, [id])
                    }
                    try db.query("COMMIT")
                } catch {
                    try? db.query("ROLLBACK")
                    throw error
                }
            } catch {
                success = false
            }
        }
        return success
    }
}
