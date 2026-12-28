use crate::SquirrelTokenSpan;

const TOK_KEYWORD: u8 = 1;
const TOK_TYPE: u8 = 2;
const TOK_STRING: u8 = 3;
const TOK_NUMBER: u8 = 4;
const TOK_COMMENT: u8 = 5;
const TOK_PREPROCESSOR: u8 = 6;
const TOK_ATTRIBUTE: u8 = 7;
const TOK_FUNCTION: u8 = 8;
const TOK_TAG: u8 = 10;
const TOK_HEADING: u8 = 11;

fn utf16_units_for_utf8(slice: &[u8]) -> u32 {
    let mut u16_len = 0u32;
    let mut i = 0;
    while i < slice.len() {
        let b = slice[i];
        if b < 0x80 {
            u16_len += 1;
            i += 1;
        } else if (b & 0xE0) == 0xC0 {
            u16_len += 1;
            i += 2;
        } else if (b & 0xF0) == 0xE0 {
            u16_len += 1;
            i += 3;
        } else if (b & 0xF8) == 0xF0 {
            u16_len += 2; // Astral codepoint -> UTF-16 surrogate pair
            i += 4;
        } else {
            u16_len += 1;
            i += 1;
        }
    }
    u16_len
}

fn is_ident_start(b: u8) -> bool {
    b.is_ascii_alphabetic() || b == b'_' || b == b'$'
}

fn is_ident_cont(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_' || b == b'$'
}

fn is_keyword(word: &[u8], grammar: u8) -> bool {
    match grammar {
        2 => matches!(
            word,
            b"import" | b"struct" | b"class" | b"enum" | b"protocol" | b"extension" | b"func"
                | b"let" | b"var" | b"if" | b"else" | b"guard" | b"switch" | b"case" | b"default"
                | b"for" | b"in" | b"while" | b"return" | b"break" | b"continue" | b"async"
                | b"await" | b"throws" | b"throw" | b"try" | b"catch" | b"defer" | b"public"
                | b"private" | b"internal" | b"fileprivate" | b"open" | b"static" | b"mutating"
                | b"actor" | b"some" | b"any" | b"where" | b"init" | b"deinit" | b"self" | b"Self"
                | b"true" | b"false" | b"nil" | b"as" | b"is" | b"inout" | b"weak" | b"override"
        ),
        3 => matches!(
            word,
            b"use" | b"mod" | b"pub" | b"fn" | b"let" | b"mut" | b"const" | b"static" | b"struct"
                | b"enum" | b"trait" | b"impl" | b"type" | b"where" | b"for" | b"in" | b"while"
                | b"loop" | b"if" | b"else" | b"match" | b"return" | b"break" | b"continue"
                | b"async" | b"await" | b"move" | b"unsafe" | b"extern" | b"crate" | b"super"
                | b"self" | b"Self" | b"true" | b"false" | b"as" | b"ref" | b"dyn"
        ),
        4 => matches!(
            word,
            b"def" | b"class" | b"import" | b"from" | b"as" | b"if" | b"elif" | b"else" | b"for"
                | b"in" | b"while" | b"return" | b"yield" | b"try" | b"except" | b"finally"
                | b"with" | b"async" | b"await" | b"lambda" | b"pass" | b"break" | b"continue"
                | b"True" | b"False" | b"None" | b"and" | b"or" | b"not" | b"is" | b"local"
                | b"function" | b"end" | b"then" | b"do" | b"fi" | b"esac" | b"export"
        ),
        5 => matches!(
            word,
            b"import" | b"export" | b"from" | b"default" | b"function" | b"const" | b"let"
                | b"var" | b"class" | b"interface" | b"type" | b"enum" | b"extends" | b"implements"
                | b"if" | b"else" | b"switch" | b"case" | b"for" | b"of" | b"in" | b"while"
                | b"return" | b"break" | b"continue" | b"async" | b"await" | b"try" | b"catch"
                | b"finally" | b"throw" | b"new" | b"this" | b"true" | b"false" | b"null" | b"undefined"
        ),
        // SQL keywords are written in either case.
        10 => [
            "SELECT", "FROM", "WHERE", "INSERT", "INTO", "UPDATE", "DELETE", "CREATE", "TABLE", "INDEX",
            "VIEW", "DROP", "ALTER", "JOIN", "LEFT", "RIGHT", "INNER", "ON", "GROUP", "BY", "ORDER",
            "LIMIT", "AS", "AND", "OR", "NOT", "NULL", "PRIMARY", "KEY", "type", "query", "mutation",
            "message", "service", "rpc",
        ]
        .iter()
        .any(|keyword| word.eq_ignore_ascii_case(keyword.as_bytes())),
        _ => matches!(
            word,
            b"if" | b"else" | b"switch" | b"case" | b"default" | b"for" | b"while" | b"do"
                | b"return" | b"break" | b"continue" | b"struct" | b"class" | b"enum" | b"union"
                | b"namespace" | b"template" | b"typename" | b"typedef" | b"using" | b"public"
                | b"private" | b"protected" | b"virtual" | b"override" | b"const" | b"constexpr"
                | b"static" | b"inline" | b"extern" | b"auto" | b"void" | b"true" | b"false"
                | b"nullptr" | b"NULL" | b"new" | b"delete" | b"try" | b"catch" | b"throw"
                | b"kernel" | b"vertex" | b"fragment" | b"device" | b"constant" | b"threadgroup"
                | b"package" | b"import" | b"func" | b"defer" | b"go" | b"chan" | b"interface"
        ),
    }
}

pub fn lex_slice_to_utf16(bytes: &[u8], grammar: u8, out: &mut [SquirrelTokenSpan]) -> usize {
    if grammar == 0 {
        return 0;
    }
    let mut count = 0usize;
    let mut i = 0usize;
    let mut u16_pos = 0u32;
    let n = bytes.len();
    let mut at_line_start = true;

    fn push_span(out: &mut [SquirrelTokenSpan], count: &mut usize, start: u32, length: u32, kind: u8) {
        if length > 0 && *count < out.len() {
            out[*count] = SquirrelTokenSpan {
                start,
                length,
                kind,
                reserved0: 0,
                reserved1: 0,
            };
            *count += 1;
        }
    }

    while i < n && count < out.len() {
        let b = bytes[i];
        if b == b'\n' {
            i += 1;
            u16_pos += 1;
            at_line_start = true;
            continue;
        }
        if b == b' ' || b == b'\t' || b == b'\r' {
            i += 1;
            u16_pos += 1;
            continue;
        }

        // Markdown / Prose headings & inline code
        if grammar == 9 {
            if at_line_start && b == b'#' {
                let start_i = i;
                let start_u16 = u16_pos;
                while i < n && bytes[i] != b'\n' {
                    i += 1;
                }
                let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
                push_span(out, &mut count, start_u16, len_u16, TOK_HEADING);
                u16_pos += len_u16;
                at_line_start = false;
                continue;
            }
            if b == b'`' {
                let start_i = i;
                let start_u16 = u16_pos;
                i += 1;
                while i < n && bytes[i] != b'`' && bytes[i] != b'\n' {
                    i += 1;
                }
                if i < n && bytes[i] == b'`' {
                    i += 1;
                }
                let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
                push_span(out, &mut count, start_u16, len_u16, TOK_STRING);
                u16_pos += len_u16;
                at_line_start = false;
                continue;
            }
            // Capitalized words, URLs and numbers in prose are not source code.
            let start = i;
            while i < n && bytes[i] != b'\n' && bytes[i] != b'`' {
                i += 1;
            }
            u16_pos += utf16_units_for_utf8(&bytes[start..i]);
            at_line_start = false;
            continue;
        }

        // Line comments: //, --, # (for script/data)
        if (b == b'/' && i + 1 < n && bytes[i + 1] == b'/')
            || (grammar == 10 && b == b'-' && i + 1 < n && bytes[i + 1] == b'-')
            || ((grammar == 4 || grammar == 8) && b == b'#')
        {
            let start_i = i;
            let start_u16 = u16_pos;
            while i < n && bytes[i] != b'\n' {
                i += 1;
            }
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            push_span(out, &mut count, start_u16, len_u16, TOK_COMMENT);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Block comments /* ... */
        if b == b'/' && i + 1 < n && bytes[i + 1] == b'*' {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 2;
            while i + 1 < n && !(bytes[i] == b'*' && bytes[i + 1] == b'/') {
                i += 1;
            }
            i = (i + 2).min(n);
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            push_span(out, &mut count, start_u16, len_u16, TOK_COMMENT);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // C/C++/Metal Preprocessor #include / #define / #[attr]
        if b == b'#' && (grammar == 1 || grammar == 2 || grammar == 3) {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            while i < n && (bytes[i].is_ascii_alphanumeric() || bytes[i] == b'_' || bytes[i] == b'[' || bytes[i] == b']') {
                i += 1;
            }
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            push_span(out, &mut count, start_u16, len_u16, TOK_PREPROCESSOR);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // @Attributes (@main, @State, @Published)
        if b == b'@' {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            while i < n && is_ident_cont(bytes[i]) {
                i += 1;
            }
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            if len_u16 > 1 {
                push_span(out, &mut count, start_u16, len_u16, TOK_ATTRIBUTE);
            }
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Markup Tags <tag ...>
        if grammar == 6 && b == b'<' {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            if i < n && (bytes[i] == b'/' || bytes[i] == b'!' || bytes[i] == b'?') {
                i += 1;
            }
            while i < n && (bytes[i].is_ascii_alphanumeric() || bytes[i] == b'-' || bytes[i] == b':' || bytes[i] == b'_') {
                i += 1;
            }
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            push_span(out, &mut count, start_u16, len_u16, TOK_TAG);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Strings "..." or '...'
        if b == b'"' || (b == b'\'' && grammar != 3 && grammar != 9) {
            let quote = b;
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            while i < n && bytes[i] != quote && bytes[i] != b'\n' {
                if bytes[i] == b'\\' && i + 1 < n {
                    i += 2;
                } else {
                    i += 1;
                }
            }
            if i < n && bytes[i] == quote {
                i += 1;
            }
            let len_u16 = utf16_units_for_utf8(&bytes[start_i..i]);
            // JSON / YAML key check
            let mut look = i;
            while look < n && (bytes[look] == b' ' || bytes[look] == b'\t') {
                look += 1;
            }
            let kind = if grammar == 8 && look < n && bytes[look] == b':' {
                TOK_ATTRIBUTE
            } else {
                TOK_STRING
            };
            push_span(out, &mut count, start_u16, len_u16, kind);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Numbers
        if b.is_ascii_digit() {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            while i < n && (bytes[i].is_ascii_hexdigit() || matches!(bytes[i], b'x' | b'X' | b'b' | b'o' | b'.' | b'_')) {
                i += 1;
            }
            let len_u16 = (i - start_i) as u32;
            push_span(out, &mut count, start_u16, len_u16, TOK_NUMBER);
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Identifiers, Keywords, Types, Functions
        if is_ident_start(b) {
            let start_i = i;
            let start_u16 = u16_pos;
            i += 1;
            while i < n && is_ident_cont(bytes[i]) {
                i += 1;
            }
            let word = &bytes[start_i..i];
            let len_u16 = word.len() as u32;
            let kind = if grammar == 8 && i < n && bytes[i] == b':' {
                TOK_ATTRIBUTE
            } else if is_keyword(word, grammar) {
                TOK_KEYWORD
            } else if word[0].is_ascii_uppercase() {
                TOK_TYPE
            } else if i < n && (bytes[i] == b'(' || bytes[i] == b'!') {
                TOK_FUNCTION
            } else {
                0
            };
            if kind != 0 {
                push_span(out, &mut count, start_u16, len_u16, kind);
            }
            u16_pos += len_u16;
            at_line_start = false;
            continue;
        }

        // Advance single UTF-8 scalar cleanly
        let step = if b < 0x80 {
            1
        } else if (b & 0xE0) == 0xC0 {
            2
        } else if (b & 0xF0) == 0xE0 {
            3
        } else if (b & 0xF8) == 0xF0 {
            4
        } else {
            1
        };
        let end = (i + step).min(n);
        u16_pos += if step == 4 { 2 } else { 1 };
        i = end;
        at_line_start = false;
    }

    count
}

#[cfg(test)]
mod tests {
    use super::*;
    const EMPTY: SquirrelTokenSpan = SquirrelTokenSpan { start: 0, length: 0, kind: 0, reserved0: 0, reserved1: 0 };

    #[test]
    fn respects_output_capacity_and_utf16_positions() {
        let mut output = [EMPTY; 1];
        let sample = "🐿 عربي let x = 4";
        assert_eq!(lex_slice_to_utf16(sample.as_bytes(), 2, &mut output), 1);
        assert_eq!(output[0].start, "🐿 عربي ".encode_utf16().count() as u32);
        assert_eq!(output[0].kind, TOK_KEYWORD);
        assert_eq!(lex_slice_to_utf16(sample.as_bytes(), 2, &mut []), 0);
    }

    #[test]
    fn skips_bilingual_prose_before_inline_code() {
        let mut output = [EMPTY; 8];
        let prefix = "Vega 2026 سماء 🌙 https://example.org/ ";
        let source = format!("{prefix}`sky`");
        assert_eq!(lex_slice_to_utf16(source.as_bytes(), 9, &mut output), 1);
        assert_eq!(output[0].start, prefix.encode_utf16().count() as u32);
        assert_eq!(output[0].kind, TOK_STRING);
    }

    #[test]
    fn sql_keywords_match_in_any_case() {
        let mut output = [EMPTY; 8];
        assert_eq!(lex_slice_to_utf16(b"insert Into t", 10, &mut output), 2);
        assert_eq!((output[0].start, output[0].length, output[0].kind), (0, 6, TOK_KEYWORD));
        assert_eq!((output[1].start, output[1].length, output[1].kind), (7, 4, TOK_KEYWORD));
    }

    #[test]
    fn marks_arabic_heading_and_string() {
        let mut output = [EMPTY; 8];
        let source = "# نص\n`example`";
        assert_eq!(lex_slice_to_utf16(source.as_bytes(), 9, &mut output), 2);
        assert_eq!(output[0].kind, TOK_HEADING);
        assert_eq!(output[1].kind, TOK_STRING);
    }
}
