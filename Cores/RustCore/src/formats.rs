#[repr(u8)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GrammarFamily {
    Plain = 0,
    CLike = 1,
    Swift = 2,
    Rust = 3,
    Script = 4,
    WebJs = 5,
    Markup = 6,
    Style = 7,
    Data = 8,
    Prose = 9,
    Sql = 10,
}

pub struct FormatDef {
    pub name: &'static str,
    pub category: &'static str,
    pub extensions: &'static [&'static str],
    pub exact_names: &'static [&'static str],
    pub grammar: GrammarFamily,
    pub is_rich_import: bool,
    pub supports_rtl: bool,
    pub tab_width: u8,
}

pub static FORMAT_CATALOG: &[FormatDef] = &[
    FormatDef { name: "Swift", category: "Apple & Systems", extensions: &["swift", "swiftinterface"], exact_names: &["Package.swift"], grammar: GrammarFamily::Swift, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Rust", category: "Apple & Systems", extensions: &["rs"], exact_names: &[], grammar: GrammarFamily::Rust, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "C / C++", category: "Apple & Systems", extensions: &["c", "h", "cpp", "hpp", "cc", "cxx", "hh", "hxx", "ipp", "inl"], exact_names: &[], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Objective-C / ObjC++", category: "Apple & Systems", extensions: &["m", "mm"], exact_names: &[], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Apple Metal (MSL)", category: "Apple & Systems", extensions: &["metal"], exact_names: &[], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Zig / Odin / Nim / D", category: "Apple & Systems", extensions: &["zig", "odin", "nim", "d"], exact_names: &[], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Go", category: "Apple & Systems", extensions: &["go", "mod", "sum"], exact_names: &["go.mod", "go.sum"], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Assembly (ARM64/x86)", category: "Apple & Systems", extensions: &["s", "S", "asm", "nasm"], exact_names: &[], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "JavaScript", category: "Web & Frontend", extensions: &["js", "mjs", "cjs", "jsx"], exact_names: &[], grammar: GrammarFamily::WebJs, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "TypeScript", category: "Web & Frontend", extensions: &["ts", "mts", "cts", "tsx"], exact_names: &[], grammar: GrammarFamily::WebJs, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "HTML / Vue / Svelte", category: "Web & Frontend", extensions: &["html", "htm", "xhtml", "vue", "svelte", "astro", "ejs", "hbs"], exact_names: &[], grammar: GrammarFamily::Markup, is_rich_import: false, supports_rtl: true, tab_width: 2 },
    FormatDef { name: "CSS / SCSS / LESS", category: "Web & Frontend", extensions: &["css", "scss", "sass", "less", "styl"], exact_names: &[], grammar: GrammarFamily::Style, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "Python", category: "Scripting & Data", extensions: &["py", "pyi", "pyw", "ipynb"], exact_names: &[], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Shell / Zsh / Bash", category: "Scripting & Data", extensions: &["sh", "bash", "zsh", "fish", "ksh", "csh", "command", "ps1", "applescript"], exact_names: &[".zshrc", ".bashrc", ".zprofile", ".profile"], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "Ruby / Perl / Lua / PHP", category: "Scripting & Data", extensions: &["rb", "erb", "rake", "gemspec", "pl", "pm", "lua", "php", "phtml"], exact_names: &["Podfile", "Gemfile", "Rakefile", "Fastfile"], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "R / Julia / MATLAB", category: "Scripting & Data", extensions: &["r", "R", "rmd", "jl"], exact_names: &[], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "Java / Kotlin / Scala", category: "JVM & Enterprise", extensions: &["java", "kt", "kts", "scala", "groovy", "gradle"], exact_names: &["build.gradle", "settings.gradle"], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "C# / F# / Dart", category: "Managed & Mobile", extensions: &["cs", "csx", "fs", "fsx", "dart", "vb"], exact_names: &[], grammar: GrammarFamily::CLike, is_rich_import: false, supports_rtl: false, tab_width: 4 },
    FormatDef { name: "Functional (Elixir/Haskell/ML)", category: "Functional", extensions: &["ex", "exs", "erl", "hrl", "hs", "lhs", "ml", "mli", "clj", "cljs", "edn", "lisp", "scm", "rkt"], exact_names: &[], grammar: GrammarFamily::Script, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "JSON / JSONC / JSONL", category: "Config & Structured", extensions: &["json", "jsonc", "json5", "jsonl", "ndjson", "geojson", "har"], exact_names: &[".prettierrc", ".eslintrc", ".babelrc"], grammar: GrammarFamily::Data, is_rich_import: false, supports_rtl: true, tab_width: 2 },
    FormatDef { name: "YAML / TOML", category: "Config & Structured", extensions: &["yaml", "yml", "toml", "lock"], exact_names: &["Cargo.toml", "Cargo.lock", "pyproject.toml"], grammar: GrammarFamily::Data, is_rich_import: false, supports_rtl: true, tab_width: 2 },
    FormatDef { name: "XML / Apple Plist / SVG", category: "Config & Structured", extensions: &["xml", "plist", "svg", "xsd", "xsl", "csproj", "fsproj", "xcodeproj", "entitlements", "storyboard", "xib"], exact_names: &[], grammar: GrammarFamily::Markup, is_rich_import: false, supports_rtl: true, tab_width: 2 },
    FormatDef { name: "INI / Env / Build Config", category: "Config & Structured", extensions: &["ini", "cfg", "conf", "env", "properties", "xcconfig", "editorconfig", "cmake", "mk", "nix", "tf", "hcl", "dockerfile"], exact_names: &["Makefile", "CMakeLists.txt", "Dockerfile", "Containerfile", ".env", ".gitignore", ".gitattributes", ".editorconfig"], grammar: GrammarFamily::Data, is_rich_import: false, supports_rtl: true, tab_width: 2 },
    FormatDef { name: "SQL / GraphQL / Protobuf", category: "Query & Schema", extensions: &["sql", "psql", "prisma", "graphql", "gql", "proto", "thrift", "capnp"], exact_names: &[], grammar: GrammarFamily::Sql, is_rich_import: false, supports_rtl: false, tab_width: 2 },
    FormatDef { name: "CSV / TSV", category: "Tabular Text", extensions: &["csv", "tsv", "psv"], exact_names: &[], grammar: GrammarFamily::Data, is_rich_import: false, supports_rtl: true, tab_width: 4 },
    FormatDef { name: "Markdown / Docs / LaTeX", category: "Written Prose", extensions: &["md", "markdown", "mdx", "rst", "adoc", "asciidoc", "org", "tex", "bib", "sty", "cls"], exact_names: &["README", "CHANGELOG", "AUTHORS"], grammar: GrammarFamily::Prose, is_rich_import: false, supports_rtl: true, tab_width: 4 },
    FormatDef { name: "Plain Text / Logs / Subtitles", category: "Written Prose", extensions: &["txt", "text", "log", "out", "err", "srt", "vtt", "ass", "ssa", "diff", "patch", "nfo"], exact_names: &["LICENSE", "COPYING", "NOTICE", "TODO"], grammar: GrammarFamily::Prose, is_rich_import: false, supports_rtl: true, tab_width: 4 },
    FormatDef { name: "Rich Document (RTF/DOCX/ODT)", category: "Rich Written Docs", extensions: &["rtf", "doc", "docx", "odt"], exact_names: &[], grammar: GrammarFamily::Prose, is_rich_import: true, supports_rtl: true, tab_width: 4 },
];

pub fn detect_format(file_path: &str, sample: &[u8]) -> &'static FormatDef {
    let filename = file_path.rsplit('/').next().unwrap_or(file_path);

    for def in FORMAT_CATALOG {
        if def.exact_names.iter().any(|&exact| exact.eq_ignore_ascii_case(filename)) {
            return def;
        }
    }

    if let Some(dot_idx) = filename.rfind('.') {
        let ext = &filename[dot_idx + 1..];
        if !ext.is_empty() {
            for def in FORMAT_CATALOG {
                if def.extensions.iter().any(|&e| e.eq_ignore_ascii_case(ext)) {
                    return def;
                }
            }
        }
    }

    // Shebang inspection for extensionless scripts
    if sample.starts_with(b"#!") {
        let first_line_end = sample.iter().position(|&b| b == b'\n').unwrap_or(sample.len().min(128));
        let shebang = core::str::from_utf8(&sample[..first_line_end]).unwrap_or("");
        if shebang.contains("python") {
            return &FORMAT_CATALOG[12];
        } else if shebang.contains("node") || shebang.contains("deno") || shebang.contains("bun") {
            return &FORMAT_CATALOG[8];
        } else if shebang.contains("swift") {
            return &FORMAT_CATALOG[0];
        } else if shebang.contains("ruby") || shebang.contains("perl") || shebang.contains("lua") || shebang.contains("php") {
            return &FORMAT_CATALOG[14];
        }
        return &FORMAT_CATALOG[13];
    }

    if sample.starts_with(b"<?xml") || sample.starts_with(b"<!DOCTYPE html") || sample.starts_with(b"<html") {
        return &FORMAT_CATALOG[10];
    }
    if sample.starts_with(b"{\\rtf") {
        return &FORMAT_CATALOG[27];
    }

    // Default universal written text fallback
    &FORMAT_CATALOG[26]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detects_by_extension_exact_name_and_first_line() {
        assert_eq!(detect_format("/tmp/run.PS1", b"").name, "Shell / Zsh / Bash");
        assert_eq!(detect_format("menu.applescript", b"").name, "Shell / Zsh / Bash");
        assert_eq!(detect_format("/x/Makefile", b"").grammar as u8, GrammarFamily::Data as u8);
        assert_eq!(detect_format("tool", b"#!/usr/bin/env python3\n").name, "Python");
        assert_eq!(detect_format("notes.unknown", b"").name, "Plain Text / Logs / Subtitles");
    }
}
