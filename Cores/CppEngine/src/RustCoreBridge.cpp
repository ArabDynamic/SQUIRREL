#include "squirrel_rust_core.h"

#ifndef SQUIRREL_LINKED_RUST_STATICLIB

#include <algorithm>
#include <array>
#include <cctype>
#include <cstring>
#include <string>
#include <string_view>
#include <vector>

struct SquirrelRopeHandle {
    std::vector<std::vector<uint8_t>> chunks;
    size_t total_bytes = 0;
    size_t total_lines = 1;
};

namespace {

struct CppFormatEntry {
    const char* name;
    const char* category;
    const char* extensions_csv;
    const char* const* exts;
    size_t ext_count;
    const char* const* exacts;
    size_t exact_count;
    uint8_t grammar;
    uint8_t is_rich;
    uint8_t rtl;
    uint8_t tab;
};

#define ARR_LEN(a) (sizeof(a) / sizeof((a)[0]))

static const char* const EXT_SWIFT[]  = {"swift", "swiftinterface"};
static const char* const EXA_SWIFT[]  = {"Package.swift"};
static const char* const EXT_RUST[]   = {"rs"};
static const char* const EXT_CPP[]    = {"c", "h", "cpp", "hpp", "cc", "cxx", "hh", "hxx", "ipp", "inl"};
static const char* const EXT_OBJC[]   = {"m", "mm"};
static const char* const EXT_METAL[]  = {"metal"};
static const char* const EXT_ZIG[]    = {"zig", "odin", "nim", "d"};
static const char* const EXT_GO[]     = {"go", "mod", "sum"};
static const char* const EXA_GO[]     = {"go.mod", "go.sum"};
static const char* const EXT_ASM[]    = {"s", "S", "asm", "nasm"};
static const char* const EXT_JS[]     = {"js", "mjs", "cjs", "jsx"};
static const char* const EXT_TS[]     = {"ts", "mts", "cts", "tsx"};
static const char* const EXT_HTML[]   = {"html", "htm", "xhtml", "vue", "svelte", "astro", "ejs", "hbs"};
static const char* const EXT_CSS[]    = {"css", "scss", "sass", "less", "styl"};
static const char* const EXT_PY[]     = {"py", "pyi", "pyw", "ipynb"};
static const char* const EXT_SH[]     = {"sh", "bash", "zsh", "fish", "ksh", "csh", "command", "ps1", "applescript"};
static const char* const EXA_SH[]     = {".zshrc", ".bashrc", ".zprofile", ".profile"};
static const char* const EXT_RUBY[]   = {"rb", "erb", "rake", "gemspec", "pl", "pm", "lua", "php", "phtml"};
static const char* const EXA_RUBY[]   = {"Podfile", "Gemfile", "Rakefile", "Fastfile"};
static const char* const EXT_R[]      = {"r", "R", "rmd", "jl"};
static const char* const EXT_JVM[]    = {"java", "kt", "kts", "scala", "groovy", "gradle"};
static const char* const EXA_JVM[]    = {"build.gradle", "settings.gradle"};
static const char* const EXT_CS[]     = {"cs", "csx", "fs", "fsx", "dart", "vb"};
static const char* const EXT_FUNC[]   = {"ex", "exs", "erl", "hrl", "hs", "lhs", "ml", "mli", "clj", "cljs", "edn", "lisp", "scm", "rkt"};
static const char* const EXT_JSON[]   = {"json", "jsonc", "json5", "jsonl", "ndjson", "geojson", "har"};
static const char* const EXA_JSON[]   = {".prettierrc", ".eslintrc", ".babelrc"};
static const char* const EXT_YAML[]   = {"yaml", "yml", "toml", "lock"};
static const char* const EXA_YAML[]   = {"Cargo.toml", "Cargo.lock", "pyproject.toml"};
static const char* const EXT_XML[]    = {"xml", "plist", "svg", "xsd", "xsl", "csproj", "fsproj", "entitlements", "storyboard", "xib"};
static const char* const EXT_INI[]    = {"ini", "cfg", "conf", "env", "properties", "xcconfig", "editorconfig", "cmake", "mk", "nix", "tf", "hcl", "dockerfile"};
static const char* const EXA_INI[]    = {"Makefile", "CMakeLists.txt", "Dockerfile", "Containerfile", ".env", ".gitignore", ".gitattributes", ".editorconfig"};
static const char* const EXT_SQL[]    = {"sql", "psql", "prisma", "graphql", "gql", "proto", "thrift", "capnp"};
static const char* const EXT_CSV[]    = {"csv", "tsv", "psv"};
static const char* const EXT_MD[]     = {"md", "markdown", "mdx", "rst", "adoc", "asciidoc", "org", "tex", "bib", "sty", "cls"};
static const char* const EXA_MD[]     = {"README", "CHANGELOG", "AUTHORS"};
static const char* const EXT_TXT[]    = {"txt", "text", "log", "out", "err", "srt", "vtt", "ass", "ssa", "diff", "patch", "nfo"};
static const char* const EXA_TXT[]    = {"LICENSE", "COPYING", "NOTICE", "TODO"};
static const char* const EXT_RICH[]   = {"rtf", "doc", "docx", "odt"};

static const CppFormatEntry CATALOG[] = {
    {"Swift", "Apple & Systems", "swift, swiftinterface", EXT_SWIFT, ARR_LEN(EXT_SWIFT), EXA_SWIFT, ARR_LEN(EXA_SWIFT), SQ_GRAMMAR_SWIFT, 0, 0, 4},
    {"Rust", "Apple & Systems", "rs", EXT_RUST, ARR_LEN(EXT_RUST), nullptr, 0, SQ_GRAMMAR_RUST, 0, 0, 4},
    {"C / C++", "Apple & Systems", "c, h, cpp, hpp, cc, cxx, hh, inl", EXT_CPP, ARR_LEN(EXT_CPP), nullptr, 0, SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Objective-C / ObjC++", "Apple & Systems", "m, mm", EXT_OBJC, ARR_LEN(EXT_OBJC), nullptr, 0, SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Apple Metal (MSL)", "Apple & Systems", "metal", EXT_METAL, ARR_LEN(EXT_METAL), nullptr, 0, SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Zig / Odin / Nim / D", "Apple & Systems", "zig, odin, nim, d", EXT_ZIG, ARR_LEN(EXT_ZIG), nullptr, 0, SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Go", "Apple & Systems", "go, mod, sum", EXT_GO, ARR_LEN(EXT_GO), EXA_GO, ARR_LEN(EXA_GO), SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Assembly (ARM64/x86)", "Apple & Systems", "s, S, asm, nasm", EXT_ASM, ARR_LEN(EXT_ASM), nullptr, 0, SQ_GRAMMAR_SCRIPT, 0, 0, 4},
    {"JavaScript / JSX", "Web & Frontend", "js, mjs, cjs, jsx", EXT_JS, ARR_LEN(EXT_JS), nullptr, 0, SQ_GRAMMAR_WEB_JS, 0, 0, 2},
    {"TypeScript / TSX", "Web & Frontend", "ts, mts, cts, tsx", EXT_TS, ARR_LEN(EXT_TS), nullptr, 0, SQ_GRAMMAR_WEB_JS, 0, 0, 2},
    {"HTML / Vue / Svelte", "Web & Frontend", "html, htm, vue, svelte, astro", EXT_HTML, ARR_LEN(EXT_HTML), nullptr, 0, SQ_GRAMMAR_MARKUP, 0, 1, 2},
    {"CSS / SCSS / LESS", "Web & Frontend", "css, scss, sass, less", EXT_CSS, ARR_LEN(EXT_CSS), nullptr, 0, SQ_GRAMMAR_STYLE, 0, 0, 2},
    {"Python", "Scripting & Data", "py, pyi, pyw, ipynb", EXT_PY, ARR_LEN(EXT_PY), nullptr, 0, SQ_GRAMMAR_SCRIPT, 0, 0, 4},
    {"Shell / Zsh / Bash / AppleScript", "Scripting & Data", "sh, zsh, bash, fish, command, ps1, applescript", EXT_SH, ARR_LEN(EXT_SH), EXA_SH, ARR_LEN(EXA_SH), SQ_GRAMMAR_SCRIPT, 0, 0, 2},
    {"Ruby / Perl / Lua / PHP", "Scripting & Data", "rb, pl, lua, php, rake", EXT_RUBY, ARR_LEN(EXT_RUBY), EXA_RUBY, ARR_LEN(EXA_RUBY), SQ_GRAMMAR_SCRIPT, 0, 0, 2},
    {"R / Julia", "Scripting & Data", "r, R, rmd, jl", EXT_R, ARR_LEN(EXT_R), nullptr, 0, SQ_GRAMMAR_SCRIPT, 0, 0, 2},
    {"Java / Kotlin / Scala", "JVM & Enterprise", "java, kt, kts, scala, gradle", EXT_JVM, ARR_LEN(EXT_JVM), EXA_JVM, ARR_LEN(EXA_JVM), SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"C# / F# / Dart", "Managed & Mobile", "cs, fs, dart, vb", EXT_CS, ARR_LEN(EXT_CS), nullptr, 0, SQ_GRAMMAR_CLIKE, 0, 0, 4},
    {"Functional (Elixir/Haskell/ML/Lisp)", "Functional", "ex, exs, erl, hs, ml, clj, lisp, scm", EXT_FUNC, ARR_LEN(EXT_FUNC), nullptr, 0, SQ_GRAMMAR_SCRIPT, 0, 0, 2},
    {"JSON / JSONC / JSONL", "Config & Structured", "json, jsonc, json5, jsonl, geojson", EXT_JSON, ARR_LEN(EXT_JSON), EXA_JSON, ARR_LEN(EXA_JSON), SQ_GRAMMAR_DATA, 0, 1, 2},
    {"YAML / TOML", "Config & Structured", "yaml, yml, toml, lock", EXT_YAML, ARR_LEN(EXT_YAML), EXA_YAML, ARR_LEN(EXA_YAML), SQ_GRAMMAR_DATA, 0, 1, 2},
    {"XML / Apple Plist / SVG", "Config & Structured", "xml, plist, svg, xsd, entitlements", EXT_XML, ARR_LEN(EXT_XML), nullptr, 0, SQ_GRAMMAR_MARKUP, 0, 1, 2},
    {"INI / Env / CMake / Docker / Nix", "Config & Structured", "ini, cfg, conf, env, cmake, mk, nix, tf", EXT_INI, ARR_LEN(EXT_INI), EXA_INI, ARR_LEN(EXA_INI), SQ_GRAMMAR_DATA, 0, 1, 2},
    {"SQL / GraphQL / Protobuf", "Query & Schema", "sql, prisma, graphql, gql, proto", EXT_SQL, ARR_LEN(EXT_SQL), nullptr, 0, SQ_GRAMMAR_SQL, 0, 0, 2},
    {"CSV / TSV", "Tabular Text", "csv, tsv, psv", EXT_CSV, ARR_LEN(EXT_CSV), nullptr, 0, SQ_GRAMMAR_DATA, 0, 1, 4},
    {"Markdown / LaTeX / Docs", "Written Prose", "md, mdx, rst, adoc, org, tex, bib", EXT_MD, ARR_LEN(EXT_MD), EXA_MD, ARR_LEN(EXA_MD), SQ_GRAMMAR_PROSE, 0, 1, 4},
    {"Plain Text / Logs / Subtitles", "Written Prose", "txt, log, srt, vtt, diff, patch", EXT_TXT, ARR_LEN(EXT_TXT), EXA_TXT, ARR_LEN(EXA_TXT), SQ_GRAMMAR_PROSE, 0, 1, 4},
    {"Rich Document (RTF/DOCX/ODT)", "Rich Written Docs", "rtf, doc, docx, odt", EXT_RICH, ARR_LEN(EXT_RICH), nullptr, 0, SQ_GRAMMAR_PROSE, 1, 1, 4}
};

bool iequals(std::string_view a, std::string_view b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) {
        if (std::tolower(static_cast<unsigned char>(a[i])) != std::tolower(static_cast<unsigned char>(b[i]))) {
            return false;
        }
    }
    return true;
}

void copy_str(char* dst, size_t cap, const char* src) {
    if (!dst || cap == 0) return;
    std::memset(dst, 0, cap);
    if (!src) return;
    const size_t n = std::min(cap - 1, std::strlen(src));
    std::memcpy(dst, src, n);
}

uint32_t utf16_units(const uint8_t* s, size_t len) {
    uint32_t u16 = 0;
    size_t i = 0;
    while (i < len) {
        uint8_t b = s[i];
        if (b < 0x80) { u16 += 1; i += 1; }
        else if ((b & 0xE0) == 0xC0) { u16 += 1; i += 2; }
        else if ((b & 0xF0) == 0xE0) { u16 += 1; i += 3; }
        else if ((b & 0xF8) == 0xF0) { u16 += 2; i += 4; }
        else { u16 += 1; i += 1; }
    }
    return u16;
}

inline bool is_id_start(uint8_t b) {
    return std::isalpha(b) || b == '_' || b == '$';
}

inline bool is_id_cont(uint8_t b) {
    return std::isalnum(b) || b == '_' || b == '$';
}

bool match_kw(std::string_view w, uint8_t g) {
    if (g == SQ_GRAMMAR_SWIFT) {
        static const char* const kws[] = {
            "import","struct","class","enum","protocol","extension","func","let","var","if","else",
            "guard","switch","case","default","for","in","while","return","break","continue","async",
            "await","throws","throw","try","catch","defer","public","private","internal","fileprivate",
            "open","static","mutating","actor","some","any","where","init","deinit","self","Self",
            "true","false","nil","as","is","inout","weak","override"
        };
        for (const char* k : kws) if (w == k) return true;
        return false;
    }
    if (g == SQ_GRAMMAR_RUST) {
        static const char* const kws[] = {
            "use","mod","pub","fn","let","mut","const","static","struct","enum","trait","impl","type",
            "where","for","in","while","loop","if","else","match","return","break","continue","async",
            "await","move","unsafe","extern","crate","super","self","Self","true","false","as","ref","dyn"
        };
        for (const char* k : kws) if (w == k) return true;
        return false;
    }
    if (g == SQ_GRAMMAR_SCRIPT) {
        static const char* const kws[] = {
            "def","class","import","from","as","if","elif","else","for","in","while","return","yield",
            "try","except","finally","with","async","await","lambda","pass","break","continue","True",
            "False","None","and","or","not","is","local","function","end","then","do","fi","esac","export"
        };
        for (const char* k : kws) if (w == k) return true;
        return false;
    }
    if (g == SQ_GRAMMAR_WEB_JS) {
        static const char* const kws[] = {
            "import","export","from","default","function","const","let","var","class","interface","type",
            "enum","extends","implements","if","else","switch","case","for","of","in","while","return",
            "break","continue","async","await","try","catch","finally","throw","new","this","true","false",
            "null","undefined"
        };
        for (const char* k : kws) if (w == k) return true;
        return false;
    }
    if (g == SQ_GRAMMAR_SQL) {
        static const char* const kws[] = {
            "SELECT","FROM","WHERE","INSERT","INTO","UPDATE","DELETE","CREATE","TABLE","INDEX","VIEW",
            "DROP","ALTER","JOIN","LEFT","RIGHT","INNER","ON","GROUP","BY","ORDER","LIMIT","AS","AND",
            "OR","NOT","NULL","PRIMARY","KEY","type","query","mutation","message","service","rpc"
        };
        for (const char* k : kws) if (iequals(w, k)) return true;
        return false;
    }
    static const char* const kws[] = {
        "if","else","switch","case","default","for","while","do","return","break","continue","struct",
        "class","enum","union","namespace","template","typename","typedef","using","public","private",
        "protected","virtual","override","const","constexpr","static","inline","extern","auto","void",
        "true","false","nullptr","NULL","new","delete","try","catch","throw","kernel","vertex","fragment",
        "device","constant","threadgroup","package","import","func","defer","go","chan","interface"
    };
    for (const char* k : kws) if (w == k) return true;
    return false;
}

} // namespace

extern "C" {

SquirrelLanguageSpec sq_rust_detect_language(
    const char* file_path_utf8,
    const uint8_t* sample_bytes,
    size_t sample_len
) {
    std::string_view path = file_path_utf8 ? file_path_utf8 : "";
    auto slash = path.rfind('/');
    std::string_view fname = (slash == std::string_view::npos) ? path : path.substr(slash + 1);

    const CppFormatEntry* chosen = &CATALOG[26]; // Plain Text default
    bool matched = false;

    for (const auto& entry : CATALOG) {
        for (size_t k = 0; k < entry.exact_count; ++k) {
            if (iequals(fname, entry.exacts[k])) {
                chosen = &entry;
                matched = true;
                break;
            }
        }
        if (matched) break;
    }

    if (!matched) {
        auto dot = fname.rfind('.');
        if (dot != std::string_view::npos && dot + 1 < fname.size()) {
            std::string_view ext = fname.substr(dot + 1);
            for (const auto& entry : CATALOG) {
                for (size_t k = 0; k < entry.ext_count; ++k) {
                    if (iequals(ext, entry.exts[k])) {
                        chosen = &entry;
                        matched = true;
                        break;
                    }
                }
                if (matched) break;
            }
        }
    }

    if (!matched && sample_bytes && sample_len >= 2) {
        std::string_view sv(reinterpret_cast<const char*>(sample_bytes), std::min<size_t>(sample_len, 128));
        if (sv.starts_with("#!")) {
            if (sv.find("python") != std::string_view::npos) chosen = &CATALOG[12];
            else if (sv.find("node") != std::string_view::npos || sv.find("deno") != std::string_view::npos || sv.find("bun") != std::string_view::npos) chosen = &CATALOG[8];
            else if (sv.find("swift") != std::string_view::npos) chosen = &CATALOG[0];
            else if (sv.find("ruby") != std::string_view::npos || sv.find("perl") != std::string_view::npos ||
                     sv.find("php") != std::string_view::npos || sv.find("lua") != std::string_view::npos) chosen = &CATALOG[14];
            else chosen = &CATALOG[13];
        } else if (sv.starts_with("<?xml") || sv.starts_with("<!DOCTYPE html") || sv.starts_with("<html")) {
            chosen = &CATALOG[10];
        } else if (sv.starts_with("{\\rtf")) {
            chosen = &CATALOG[27];
        }
    }

    SquirrelLanguageSpec spec{};
    copy_str(spec.name, sizeof(spec.name), chosen->name);
    copy_str(spec.category, sizeof(spec.category), chosen->category);
    spec.grammar = chosen->grammar;
    spec.is_rich_import = chosen->is_rich;
    spec.supports_rtl = chosen->rtl;
    spec.tab_width = chosen->tab;
    return spec;
}

size_t sq_rust_supported_format_count(void) {
    return ARR_LEN(CATALOG);
}

bool sq_rust_get_supported_format(
    size_t index,
    char* out_name,
    size_t name_cap,
    char* out_extensions,
    size_t ext_cap,
    uint8_t* out_grammar
) {
    if (index >= ARR_LEN(CATALOG)) return false;
    const auto& e = CATALOG[index];
    copy_str(out_name, name_cap, e.name);
    std::string extensions;
    for (size_t k = 0; k < e.ext_count; ++k) {
        if (k) extensions += ", ";
        extensions += e.exts[k];
    }
    copy_str(out_extensions, ext_cap, extensions.c_str());
    if (out_grammar) *out_grammar = e.grammar;
    return true;
}

size_t sq_rust_lex_utf8_to_utf16_spans(
    const uint8_t* bytes,
    size_t n,
    uint8_t grammar,
    SquirrelTokenSpan* out,
    size_t max_spans
) {
    if (!bytes || !out || n == 0 || max_spans == 0 || grammar == SQ_GRAMMAR_PLAIN) return 0;

    size_t count = 0;
    size_t i = 0;
    uint32_t u16_pos = 0;
    bool at_line_start = true;

    auto push = [&](uint32_t s, uint32_t len, uint8_t kind) {
        if (len > 0 && count < max_spans) {
            out[count++] = SquirrelTokenSpan{s, len, kind, 0, 0};
        }
    };

    while (i < n && count < max_spans) {
        uint8_t b = bytes[i];
        if (b == '\n') {
            i++; u16_pos++; at_line_start = true; continue;
        }
        if (b == ' ' || b == '\t' || b == '\r') {
            i++; u16_pos++; continue;
        }

        if (grammar == SQ_GRAMMAR_PROSE) {
            if (at_line_start && b == '#') {
                size_t s = i; uint32_t su = u16_pos;
                while (i < n && bytes[i] != '\n') i++;
                uint32_t lu = utf16_units(bytes + s, i - s);
                push(su, lu, SQ_TOK_HEADING);
                u16_pos += lu; at_line_start = false; continue;
            }
            if (b == '`') {
                size_t s = i; uint32_t su = u16_pos;
                i++;
                while (i < n && bytes[i] != '`' && bytes[i] != '\n') i++;
                if (i < n && bytes[i] == '`') i++;
                uint32_t lu = utf16_units(bytes + s, i - s);
                push(su, lu, SQ_TOK_STRING);
                u16_pos += lu; at_line_start = false; continue;
            }
            // Keep the fallback in sync with the Rust prose lexer.
            const size_t start = i;
            while (i < n && bytes[i] != '\n' && bytes[i] != '`') i++;
            u16_pos += utf16_units(bytes + start, i - start);
            at_line_start = false;
            continue;
        }

        if ((b == '/' && i + 1 < n && bytes[i + 1] == '/') ||
            (grammar == SQ_GRAMMAR_SQL && b == '-' && i + 1 < n && bytes[i + 1] == '-') ||
            ((grammar == SQ_GRAMMAR_SCRIPT || grammar == SQ_GRAMMAR_DATA) && b == '#')) {
            size_t s = i; uint32_t su = u16_pos;
            while (i < n && bytes[i] != '\n') i++;
            uint32_t lu = utf16_units(bytes + s, i - s);
            push(su, lu, SQ_TOK_COMMENT);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (b == '/' && i + 1 < n && bytes[i + 1] == '*') {
            size_t s = i; uint32_t su = u16_pos;
            i += 2;
            while (i + 1 < n && !(bytes[i] == '*' && bytes[i + 1] == '/')) i++;
            i = std::min(n, i + 2);
            uint32_t lu = utf16_units(bytes + s, i - s);
            push(su, lu, SQ_TOK_COMMENT);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (b == '#' && (grammar == SQ_GRAMMAR_CLIKE || grammar == SQ_GRAMMAR_SWIFT || grammar == SQ_GRAMMAR_RUST)) {
            size_t s = i; uint32_t su = u16_pos;
            i++;
            while (i < n && (std::isalnum(bytes[i]) || bytes[i] == '_' || bytes[i] == '[' || bytes[i] == ']')) i++;
            uint32_t lu = utf16_units(bytes + s, i - s);
            push(su, lu, SQ_TOK_PREPROCESSOR);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (b == '@') {
            size_t s = i; uint32_t su = u16_pos;
            i++;
            while (i < n && is_id_cont(bytes[i])) i++;
            uint32_t lu = utf16_units(bytes + s, i - s);
            if (lu > 1) push(su, lu, SQ_TOK_ATTRIBUTE);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (grammar == SQ_GRAMMAR_MARKUP && b == '<') {
            size_t s = i; uint32_t su = u16_pos;
            i++;
            if (i < n && (bytes[i] == '/' || bytes[i] == '!' || bytes[i] == '?')) i++;
            while (i < n && (std::isalnum(bytes[i]) || bytes[i] == '-' || bytes[i] == ':' || bytes[i] == '_')) i++;
            uint32_t lu = utf16_units(bytes + s, i - s);
            push(su, lu, SQ_TOK_TAG);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (b == '"' || (b == '\'' && grammar != SQ_GRAMMAR_RUST && grammar != SQ_GRAMMAR_PROSE)) {
            uint8_t q = b;
            size_t s = i; uint32_t su = u16_pos;
            i++;
            while (i < n && bytes[i] != q && bytes[i] != '\n') {
                if (bytes[i] == '\\' && i + 1 < n) i += 2;
                else i++;
            }
            if (i < n && bytes[i] == q) i++;
            uint32_t lu = utf16_units(bytes + s, i - s);
            size_t lk = i;
            while (lk < n && (bytes[lk] == ' ' || bytes[lk] == '\t')) lk++;
            uint8_t kind = (grammar == SQ_GRAMMAR_DATA && lk < n && bytes[lk] == ':') ? SQ_TOK_ATTRIBUTE : SQ_TOK_STRING;
            push(su, lu, kind);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (std::isdigit(b)) {
            size_t s = i; uint32_t su = u16_pos;
            i++;
            while (i < n && (std::isxdigit(bytes[i]) || bytes[i] == 'x' || bytes[i] == 'X' || bytes[i] == 'b' || bytes[i] == 'o' || bytes[i] == '.' || bytes[i] == '_')) i++;
            uint32_t lu = static_cast<uint32_t>(i - s);
            push(su, lu, SQ_TOK_NUMBER);
            u16_pos += lu; at_line_start = false; continue;
        }

        if (is_id_start(b)) {
            size_t s = i; uint32_t su = u16_pos;
            i++;
            while (i < n && is_id_cont(bytes[i])) i++;
            std::string_view word(reinterpret_cast<const char*>(bytes + s), i - s);
            uint32_t lu = static_cast<uint32_t>(word.size());
            uint8_t kind = SQ_TOK_PLAIN;
            if (grammar == SQ_GRAMMAR_DATA && i < n && bytes[i] == ':') kind = SQ_TOK_ATTRIBUTE;
            else if (match_kw(word, grammar)) kind = SQ_TOK_KEYWORD;
            else if (std::isupper(static_cast<unsigned char>(word[0]))) kind = SQ_TOK_TYPE;
            else if (i < n && (bytes[i] == '(' || bytes[i] == '!')) kind = SQ_TOK_FUNCTION;
            if (kind != SQ_TOK_PLAIN) push(su, lu, kind);
            u16_pos += lu; at_line_start = false; continue;
        }

        size_t step = 1;
        if (b < 0x80) step = 1;
        else if ((b & 0xE0) == 0xC0) step = 2;
        else if ((b & 0xF0) == 0xE0) step = 3;
        else if ((b & 0xF8) == 0xF0) step = 4;
        i = std::min(n, i + step);
        u16_pos += (step == 4) ? 2 : 1;
        at_line_start = false;
    }
    return count;
}

SquirrelRopeHandle* sq_rust_rope_create(const uint8_t* initial_utf8, size_t len) {
    auto* h = new SquirrelRopeHandle();
    if (!initial_utf8 || len == 0) {
        h->chunks.emplace_back();
        return h;
    }
    h->total_bytes = len;
    h->total_lines = 1;
    for (size_t i = 0; i < len; ++i) if (initial_utf8[i] == '\n') h->total_lines++;
    constexpr size_t CHUNK = 4096;
    size_t pos = 0;
    while (pos < len) {
        size_t end = std::min(len, pos + CHUNK);
        while (end < len && (initial_utf8[end] & 0xC0) == 0x80) end++;
        h->chunks.emplace_back(initial_utf8 + pos, initial_utf8 + end);
        pos = end;
    }
    return h;
}

void sq_rust_rope_destroy(SquirrelRopeHandle* handle) {
    delete handle;
}

size_t sq_rust_rope_byte_len(const SquirrelRopeHandle* handle) {
    return handle ? handle->total_bytes : 0;
}

size_t sq_rust_rope_line_count(const SquirrelRopeHandle* handle) {
    return handle ? handle->total_lines : 1;
}

bool sq_rust_rope_insert(SquirrelRopeHandle* h, size_t byte_offset, const uint8_t* utf8_ptr, size_t len) {
    if (!h || byte_offset > h->total_bytes) return false;
    if (len == 0) return true;
    size_t nl = 0;
    for (size_t i = 0; i < len; ++i) if (utf8_ptr[i] == '\n') nl++;
    size_t cur = 0;
    for (size_t idx = 0; idx < h->chunks.size(); ++idx) {
        size_t clen = h->chunks[idx].size();
        if (byte_offset <= cur + clen || idx + 1 == h->chunks.size()) {
            size_t local = std::min(clen, byte_offset - cur);
            h->chunks[idx].insert(h->chunks[idx].begin() + static_cast<ptrdiff_t>(local), utf8_ptr, utf8_ptr + len);
            h->total_bytes += len;
            h->total_lines += nl;
            return true;
        }
        cur += clen;
    }
    return false;
}

bool sq_rust_rope_delete(SquirrelRopeHandle* h, size_t byte_offset, size_t byte_len) {
    if (!h || byte_offset + byte_len > h->total_bytes) return false;
    if (byte_len == 0) return true;
    size_t rem = byte_len;
    size_t cur = 0;
    for (size_t idx = 0; idx < h->chunks.size() && rem > 0;) {
        size_t clen = h->chunks[idx].size();
        if (byte_offset < cur + clen) {
            size_t ls = byte_offset - cur;
            size_t take = std::min(rem, clen - ls);
            size_t nl = 0;
            for (size_t k = ls; k < ls + take; ++k) if (h->chunks[idx][k] == '\n') nl++;
            h->chunks[idx].erase(
                h->chunks[idx].begin() + static_cast<ptrdiff_t>(ls),
                h->chunks[idx].begin() + static_cast<ptrdiff_t>(ls + take)
            );
            h->total_bytes -= take;
            h->total_lines = std::max<size_t>(1, h->total_lines - nl);
            rem -= take;
            if (h->chunks[idx].empty() && h->chunks.size() > 1) {
                h->chunks.erase(h->chunks.begin() + static_cast<ptrdiff_t>(idx));
                continue;
            }
        } else {
            cur += clen;
        }
        idx++;
    }
    return true;
}

} // extern "C"

#endif // !SQUIRREL_LINKED_RUST_STATICLIB
