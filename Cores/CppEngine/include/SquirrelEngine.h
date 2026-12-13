#ifndef SQUIRREL_ENGINE_H
#define SQUIRREL_ENGINE_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include "squirrel_rust_core.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    SQ_ENC_UTF8       = 0,
    SQ_ENC_UTF8_BOM   = 1,
    SQ_ENC_UTF16_LE   = 2,
    SQ_ENC_UTF16_BE   = 3,
    SQ_ENC_WINDOWS1256= 4,
    SQ_ENC_LATIN1     = 5,
    SQ_ENC_BINARY     = 6
} SquirrelEncoding;

typedef enum {
    SQ_EOL_LF   = 0,
    SQ_EOL_CRLF = 1,
    SQ_EOL_CR   = 2,
    SQ_EOL_MIXED = 3
} SquirrelLineEnding;

typedef struct SquirrelTextMetrics {
    uint64_t byte_count;
    uint64_t line_count;
    uint64_t word_count;
    uint64_t utf8_char_count;
    uint8_t  encoding;     // SquirrelEncoding
    uint8_t  line_ending;  // SquirrelLineEnding
    uint8_t  is_binary;
    uint8_t  has_rtl_chars;
    double   scan_microseconds;
} SquirrelTextMetrics;

typedef struct SquirrelMmapBuffer {
    uint8_t* normalized_utf8;
    size_t   utf8_len;
    SquirrelTextMetrics metrics;
    SquirrelLanguageSpec language;
    double   load_microseconds;
} SquirrelMmapBuffer;

// GPU-aligned 16-byte instance record shared zero-copy with Apple Metal vertex shader
typedef struct SquirrelMinimapInstance {
    float    indent_norm;    // [0..1] leading indentation ratio
    float    length_norm;    // [0..1] visual line length ratio
    uint32_t color_packed;   // RGBA8 packed syntax tint
    uint32_t flags;          // bit 0: search hit, bit 1: active cursor line
} SquirrelMinimapInstance;

// Zero-copy mmap loader + NEON encoding/newline normalizer + hex fallback for pure binaries
bool sq_cpp_load_file_fast(const char* path_utf8, SquirrelMmapBuffer* out_buf);
void sq_cpp_free_buffer(SquirrelMmapBuffer* buf);

// Atomic safe-save (write temp -> fsync -> atomic rename) with requested line ending
bool sq_cpp_save_file_atomic(
    const char* path_utf8,
    const uint8_t* utf8_ptr,
    size_t utf8_len,
    uint8_t line_ending,
    uint8_t add_utf8_bom
);

// Hardware ARM64 NEON SIMD text metrics scanner (lines, words, UTF-8 codepoints, RTL detection)
SquirrelTextMetrics sq_cpp_neon_analyze_utf8(const uint8_t* utf8_ptr, size_t utf8_len);

// Hardware ARM64 NEON SIMD substring search returning UTF-16 match ranges for NSString highlighting
size_t sq_cpp_neon_search_utf16(
    const uint8_t* haystack_utf8,
    size_t haystack_len,
    const uint8_t* needle_utf8,
    size_t needle_len,
    bool case_insensitive,
    uint32_t* out_utf16_starts,
    uint32_t* out_utf16_lengths,
    size_t max_matches
);

// Build Metal GPU minimap instance buffer in one C++20 SIMD pass (up to max_bars lines/buckets)
size_t sq_cpp_pack_metal_minimap(
    const uint8_t* utf8_ptr,
    size_t utf8_len,
    uint8_t grammar_family,
    bool dark_mode,
    uint32_t active_line_zero_based,
    const uint8_t* search_needle,
    size_t search_needle_len,
    SquirrelMinimapInstance* out_instances,
    size_t max_instances
);

// Query live Apple Silicon process physical memory footprint in bytes (Mach task_vm_info)
uint64_t sq_cpp_process_footprint_bytes(void);

// High-resolution Apple Silicon mach_continuous_time in microseconds
double sq_cpp_now_microseconds(void);

#ifdef __cplusplus
}
#endif

#endif // SQUIRREL_ENGINE_H
