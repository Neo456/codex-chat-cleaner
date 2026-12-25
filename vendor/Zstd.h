// Stable public Zstandard C API, subset used by this project (libzstd 1.5.7).
// See Zstd-LICENSE.txt. No system-wide installation is required.
#pragma once
#include <stddef.h>
#include <stdint.h>
typedef struct ZSTD_DCtx_s ZSTD_DStream;
typedef struct { const void *src; size_t size; size_t pos; } ZSTD_inBuffer;
typedef struct { void *dst; size_t size; size_t pos; } ZSTD_outBuffer;
ZSTD_DStream *ZSTD_createDStream(void);
size_t ZSTD_initDStream(ZSTD_DStream *stream);
size_t ZSTD_freeDStream(ZSTD_DStream *stream);
size_t ZSTD_decompressStream(ZSTD_DStream *stream, ZSTD_outBuffer *dst, ZSTD_inBuffer *src);
unsigned ZSTD_isError(size_t result);
unsigned long long ZSTD_getFrameContentSize(const void *src, size_t size);
size_t ZSTD_findFrameCompressedSize(const void *src, size_t size);
#ifdef CLEANER_TESTS
size_t ZSTD_compressBound(size_t size);
size_t ZSTD_compress(void *dst, size_t capacity, const void *src, size_t size, int level);
#endif
