// Optional integration test. Only use the random IDs and new temporary home made
// by this test. Never import sessions, environment paths or IDs from a real user.
import Foundation

private func compressed(_ data: Data) throws -> Data {
    var output = Data(count: ZSTD_compressBound(data.count))
    let used = data.withUnsafeBytes { input in
        output.withUnsafeMutableBytes { destination in
            ZSTD_compress(destination.baseAddress, destination.count, input.baseAddress, input.count, 1)
        }
    }
    guard ZSTD_isError(used) == 0 else { throw AppError("Cannot create test fixture") }
    return output.prefix(used)
}

func verifyLocalCLI(language: AppLanguage) throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("Cleaner-CLI-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: home, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: home) }
    let catalog = Catalog(home: home)
    let variants = [(false,false),(false,true),(true,false),(true,true),(false,false)]
    var urls = [URL]()
    var ids = [String]()
    var originals = [Data]()
    var index = ""
    for (i,(archived,zipped)) in variants.enumerated() {
        let id = UUID().uuidString.lowercased()
        let dir = home.appendingPathComponent(archived ? "archived_sessions" : "sessions/2026/01/01")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("rollout-2026-01-01T10-00-0\(i)-\(id).jsonl" + (zipped ? ".zst" : ""))
        let stamp = "2026-01-01T10:00:0\(i).000Z"
        let metadata: [String: String] = [
            "id": id, "source": "cli", "originator": "codex_cli_rs", "cli_version": "0.0.0",
            "model_provider": "openai", "cwd": home.path, "timestamp": stamp
        ]
        let head: [String: Any] = ["type": "session_meta", "timestamp": stamp, "payload": metadata]
        let user = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Local test \#(i)"}]}}"#
        let body = try JSONSerialization.data(withJSONObject:head) + Data(("\n" + user + "\n").utf8)
        let bytes = zipped ? try compressed(body) : body
        try bytes.write(to: url, options: .withoutOverwriting)
        index += #"{"id":"\#(id)","thread_name":"Test \#(i)","updated_at":"\#(stamp)"}"# + "\n"
        ids.append(id)
        urls.append(url)
        originals.append(bytes)
    }
    let indexFile = home.appendingPathComponent("session_index.jsonl")
    try Data(index.utf8).write(to:indexFile, options:.withoutOverwriting)
    let allowedPaths = Set(urls.map { $0.standardizedFileURL.path })
    for i in 0..<4 {
        let remaining = Set(ids[i...])
        let loaded = catalog.reload()
        guard Set(loaded.map(\.id)) == remaining,
              loaded.allSatisfy({ $0.files.count == 1 && allowedPaths.contains($0.files[0].standardizedFileURL.path) }),
              let chat = loaded.first(where: { $0.id == ids[i] }),
              chat.archived == variants[i].0, chat.files[0].lastPathComponent == urls[i].lastPathComponent else {
            throw AppError("Unexpected test catalog. CLI was not invoked.")
        }
        let result = try Deletion(catalog:catalog).run([chat],language:language)
        guard result.removed == [ids[i]], result.errors.isEmpty, !fm.fileExists(atPath:urls[i].path) else {
            throw AppError("CLI fixture \(i) failed. " + (result.errors[ids[i]] ?? ""))
        }
        for j in i+1..<ids.count {
            guard try Data(contentsOf: urls[j]) == originals[j] else { throw AppError("Unselected fixture changed") }
        }
        print("PASS  \(language.rawValue) local CLI, \(variants[i].0 ? "archive" : "active"), \(variants[i].1 ? "Zstd" : "JSONL"), unselected files unchanged")
    }
    guard catalog.reload().map(\.id) == [ids[4]] else { throw AppError("Wrong final set") }
}
