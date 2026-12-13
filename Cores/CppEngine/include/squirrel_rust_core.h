#ifndef SQUIRREL_RUST_CORE_H
#define SQUIRREL_RUST_CORE_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    SQ_TOK_PLAIN        = 0,
    SQ_TOK_KEYWORD      = 1,
    SQ_TOK_TYPE         = 2,
    SQ_TOK_STRING       = 3,
    SQ_TOK_NUMBER       = 4,
    SQ_TOK_COMMENT      = 5,
    SQ_TOK_PREPROCESSOR = 6,
    SQ_TOK_ATTRIBUTE    = 7,
    SQ_TOK_FUNCTION     = 8,
    SQ_TOK_OPERATOR     = 9,
    SQ_TOK_TAG          = 10,
    SQ_TOK_HEADING      = 11
};

enum {
    SQ_GRAMMAR_PLAIN     = 0,
    SQ_GRAMMAR_CLIKE     = 1,
    SQ_GRAMMAR_SWIFT     = 2,
    SQ_GRAMMAR_RUST      = 3,
    SQ_GRAMMAR_SCRIPT    = 4,
    SQ_GRAMMAR_WEB_JS    = 5,
    SQ_GRAMMAR_MARKUP    = 6,
    SQ_GRAMMAR_STYLE     = 7,
    SQ_GRAMMAR_DATA      = 8,
    SQ_GRAMMAR_PROSE     = 9,
    SQ_GRAMMAR_SQL       = 10
};

typedef struct SquirrelTokenSpan {
    uint32_t start;
    uint32_t length;
    uint8_t  kind;
    uint8_t  reserved0;
    uint16_t reserved1;
} SquirrelTokenSpan;

typedef struct SquirrelLanguageSpec {
    char     name[40];
    char     category[28];
    uint8_t  grammar;
    uint8_t  is_rich_import;
    uint8_t  supports_rtl;
    uint8_t  tab_width;
} SquirrelLanguageSpec;

typedef struct SquirrelRopeHandle SquirrelRopeHandle;

SquirrelLanguageSpec sq_rust_detect_language(
    const char* file_path_utf8,
    const uint8_t* sample_bytes,
    size_t sample_len
);

size_t sq_rust_supported_format_count(void);

bool sq_rust_get_supported_format(
    size_t index,
    char* out_name,
    size_t name_cap,
    char* out_extensions,
    size_t ext_cap,
    uint8_t* out_grammar
);

size_t sq_rust_lex_utf8_to_utf16_spans(
    const uint8_t* utf8_ptr,
    size_t utf8_len,
    uint8_t grammar_family,
    SquirrelTokenSpan* out_spans,
    size_t max_spans
);

SquirrelRopeHandle* sq_rust_rope_create(const uint8_t* initial_utf8, size_t len);
void sq_rust_rope_destroy(SquirrelRopeHandle* handle);
size_t sq_rust_rope_byte_len(const SquirrelRopeHandle* handle);
size_t sq_rust_rope_line_count(const SquirrelRopeHandle* handle);
bool sq_rust_rope_insert(SquirrelRopeHandle* handle, size_t byte_offset, const uint8_t* utf8_ptr, size_t len);
bool sq_rust_rope_delete(SquirrelRopeHandle* handle, size_t byte_offset, size_t byte_len);

#ifdef __cplusplus
}
#endif

#endif // SQUIRREL_RUST_CORE_H
