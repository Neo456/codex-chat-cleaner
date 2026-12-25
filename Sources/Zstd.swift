import Foundation

/// A bounded streaming decoder. The catalog stops at the first line. Only the
/// selected conversation needs a full decode if the SQLite view cannot be used.
enum Zstd {
    private static let blockSize = 128 * 1024
    private static let badFile = AppError("Couldn’t decompress this chat. The Zstandard file is damaged or incomplete.", "Не удалось распаковать историю. Файл Zstandard повреждён или записан не полностью.")

    /// Byte offsets in thread_history always refer to the uncompressed JSONL.
    /// A frame size is conclusive only for a complete, single-frame file.
    static func logicalSize(_ url: URL) -> Int64? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), !data.isEmpty else { return nil }
        return data.withUnsafeBytes { bytes in
            let length = ZSTD_getFrameContentSize(bytes.baseAddress, bytes.count)
            guard let size = Int64(exactly: length), size > 0 else { return nil }
            let frameSize = ZSTD_findFrameCompressedSize(bytes.baseAddress, bytes.count)
            guard ZSTD_isError(frameSize) == 0, frameSize == bytes.count else { return nil }
            return size
        }
    }

    /// The callback returns false to stop early (for session_meta).
    static func stream(_ url: URL, consume: (Data) throws -> Bool) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let stream = ZSTD_createDStream() else { throw AppError("There isn’t enough memory to decompress this chat.", "Недостаточно памяти для распаковки чата.") }
        defer { ZSTD_freeDStream(stream) }
        guard ZSTD_isError(ZSTD_initDStream(stream)) == 0 else { throw badFile }
        var output = Data(count: blockSize)
        var atFrameEnd = false
        while let block = try handle.read(upToCount: blockSize), !block.isEmpty {
            let more = try block.withUnsafeBytes { input -> Bool in
                var src = ZSTD_inBuffer(src: input.baseAddress, size: input.count, pos: 0)
                repeat {
                    let previous = src.pos
                    let (hint, used) = output.withUnsafeMutableBytes { raw -> (Int, Int) in
                        var dst = ZSTD_outBuffer(dst: raw.baseAddress, size: raw.count, pos: 0)
                        let hint = ZSTD_decompressStream(stream, &dst, &src)
                        return (hint, dst.pos)
                    }
                    guard ZSTD_isError(hint) == 0 else { throw badFile }
                    atFrameEnd = hint == 0
                    if used > 0, try !consume(output.prefix(used)) { return false }
                    // A full output buffer can leave more output pending even
                    // when the input block has already been consumed.
                    if src.pos == src.size && (atFrameEnd || used < blockSize) { break }
                    guard previous != src.pos || used > 0 else { throw badFile }
                } while true
                return true
            }
            if !more { return }
        }
        guard atFrameEnd else { throw badFile }
    }

    static func expanded(_ url: URL) throws -> Data {
        var result = Data()
        let limit = 256 * 1024 * 1024
        try stream(url) { chunk in
            guard chunk.count <= limit - result.count else {
                throw AppError("The uncompressed chat exceeds 256 MB. Open it in Codex.", "Переписка больше 256 МБ после распаковки. Откройте её в Codex.")
            }
            result.append(chunk)
            return true
        }
        return result
    }
}
