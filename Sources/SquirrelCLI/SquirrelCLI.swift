import Foundation
import SquirrelCppEngine

@main
struct SquirrelCLIMain {
    private static func cStr<T>(_ tuple: T) -> String {
        withUnsafePointer(to: tuple) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) {
                String(cString: $0)
            }
        }
    }

    private static func printHelp() {
        print(
            """
            SQUIRREL 1.0.0 beta 2 — Arabic and English text and code editor
            Native macOS editor • AppKit, SwiftUI and ARM64 NEON

            Usage:
              squirrel                         Launch SQUIRREL.app
              squirrel <file_or_folder...>     Open any file(s) or folder in SQUIRREL.app
              squirrel --inspect <file>        Inspect format, encoding, lines and speed with the native file scanner
              squirrel --formats               List all registered language & written format families
              squirrel --benchmark             Measure scan, syntax, capped search and buffer timing
            """)
    }

    private static func runFormatsCatalog() {
        let count = sq_rust_supported_format_count()
        print("SQUIRREL Universal Format & Language Registry (\(count) families):")
        print("─────────────────────────────────────────────────────────────────────────────────")
        var nameBuf = [CChar](repeating: 0, count: 64)
        var extBuf = [CChar](repeating: 0, count: 160)
        var grammar: UInt8 = 0
        for i in 0..<count {
            if sq_rust_get_supported_format(i, &nameBuf, nameBuf.count, &extBuf, extBuf.count, &grammar) {
                let name = String(cString: nameBuf).padding(toLength: 36, withPad: " ", startingAt: 0)
                let exts = String(cString: extBuf)
                print("  • \(name) [\(exts)]")
            }
        }
    }

    private static func runInspect(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        var buf = SquirrelMmapBuffer()
        guard expanded.withCString({ sq_cpp_load_file_fast($0, &buf) }) else {
            fputs("Error: Could not open file at \(expanded)\n", stderr)
            exit(1)
        }
        defer { sq_cpp_free_buffer(&buf) }

        let lang = cStr(buf.language.name)
        let cat = cStr(buf.language.category)
        let ramMB = Double(sq_cpp_process_footprint_bytes()) / (1024.0 * 1024.0)

        print("SQUIRREL File Inspection")
        print("──────────────────────────────────────────────")
        print("  Path        : \(expanded)")
        print("  Language    : \(lang) (\(cat))")
        print("  Bytes       : \(buf.metrics.byte_count)")
        print("  Lines       : \(buf.metrics.line_count)")
        print("  Words       : \(buf.metrics.word_count)")
        print("  UTF-8 Chars : \(buf.metrics.utf8_char_count)")
        let encodings = [
            "UTF-8", "UTF-8 BOM", "UTF-16 LE", "UTF-16 BE", "Windows-1256", "Legacy single-byte",
            "Binary",
        ]
        print("  Encoding    : \(encodings[Int(buf.metrics.encoding)])")
        print(
            "  Binary/Hex  : \(buf.metrics.is_binary != 0 ? "Yes (Safe Hex Mode)" : "No (Editable Text)")"
        )
        print(String(format: "  mmap+NEON   : %.1f µs", buf.load_microseconds))
        print(String(format: "  Process RAM : %.2f MB", ramMB))
    }

    private static func runBenchmark() {
        let sampleBlock = """
            // SQUIRREL Apple Silicon Native Benchmark — Swift + C++20 NEON + Rust + Metal
            @main struct SquirrelKernel {
                public static func dispatchMetal(lines: Int, device: String = "Apple M-Series") -> Bool {
                    let throughput = 12_800 * lines
                    return throughput > 0
                }
            }

            """
        let repeats = 28_500
        var payload = String()
        payload.reserveCapacity(sampleBlock.utf8.count * repeats)
        for _ in 0..<repeats {
            payload.append(sampleBlock)
        }

        let totalMB = Double(payload.utf8.count) / (1024.0 * 1024.0)

        let metrics = payload.withUTF8 { ptr in
            sq_cpp_neon_analyze_utf8(ptr.baseAddress, ptr.count)
        }
        let neonThroughputGBs =
            (Double(payload.utf8.count) / 1_000_000_000.0)
            / max(metrics.scan_microseconds / 1_000_000.0, 0.000001)

        var vCopy = String(payload.prefix(4096))
        var spans = [SquirrelTokenSpan](repeating: SquirrelTokenSpan(), count: 4096)
        let tLex0 = sq_cpp_now_microseconds()
        let spanCount = vCopy.withUTF8 { ptr in
            sq_rust_lex_utf8_to_utf16_spans(
                ptr.baseAddress, ptr.count, UInt8(SQ_GRAMMAR_SWIFT), &spans, 4096)
        }
        let lexUs = sq_cpp_now_microseconds() - tLex0

        var starts = [UInt32](repeating: 0, count: 1024)
        var lengths = [UInt32](repeating: 0, count: 1024)
        var needle = "dispatchMetal"
        let tSearch0 = sq_cpp_now_microseconds()
        let hits = payload.withUTF8 { hPtr in
            needle.withUTF8 { nPtr in
                sq_cpp_neon_search_utf16(
                    hPtr.baseAddress, hPtr.count, nPtr.baseAddress, nPtr.count, false, &starts, &lengths, 1024
                )
            }
        }
        let searchUs = sq_cpp_now_microseconds() - tSearch0

        let tRope0 = sq_cpp_now_microseconds()
        let rope = vCopy.withUTF8 { sq_rust_rope_create($0.baseAddress, $0.count) }
        var insertStr = "// Fast piece-table edit\n"
        _ = insertStr.withUTF8 { sq_rust_rope_insert(rope, 0, $0.baseAddress, $0.count) }
        let ropeLines = sq_rust_rope_line_count(rope)
        sq_rust_rope_destroy(rope)
        let ropeUs = sq_cpp_now_microseconds() - tRope0

        let ramMB = Double(sq_cpp_process_footprint_bytes()) / (1024.0 * 1024.0)

        print("╔════════════════════════════════════════════════════════════════════╗")
        print("║  SQUIRREL Apple Silicon (arm64) Performance & Memory Benchmark      ║")
        print("╚════════════════════════════════════════════════════════════════════╝")
        print(
            String(
                format: "  Corpus Size               : %.2f MB (%llu lines)", totalMB, metrics.line_count))
        print(
            String(
                format: "  ARM64 NEON Line/UTF8 Scan : %.1f µs (%.2f GB/s)", metrics.scan_microseconds,
                neonThroughputGBs))
        print(
            String(
                format: "  Viewport Syntax Lexer     : %.1f µs (%d tokens in 4 KB viewport)", lexUs,
                spanCount))
        print(String(format: "  NEON Search (limited)     : %.1f µs (%d hits capped)", searchUs, hits))
        print(
            String(format: "  Piece buffer edit         : %.1f µs (%d lines tracked)", ropeUs, ropeLines))
        print(String(format: "  Physical RAM Footprint    : %.2f MB (Mach phys_footprint)", ramMB))
    }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if let first = args.first {
            switch first {
            case "-h", "--help":
                printHelp()
                return
            case "--formats", "--languages":
                runFormatsCatalog()
                return
            case "--benchmark":
                runBenchmark()
                return
            case "--inspect":
                guard args.count >= 2 else {
                    fputs("Usage: squirrel --inspect <file>\n", stderr)
                    exit(1)
                }
                runInspect(args[1])
                return
            default:
                break
            }
        }

        let execURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let candidateBundles: [URL] = [
            execURL.deletingLastPathComponent().appendingPathComponent("SQUIRREL.app"),
            execURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent(),
        ]

        guard
            let bundleURL = candidateBundles.first(where: {
                $0.pathExtension == "app" && FileManager.default.fileExists(atPath: $0.path)
            })
        else {
            fputs(
                "SQUIRREL.app bundle not found next to CLI. Use --benchmark or --inspect <file>.\n", stderr)
            exit(1)
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        var openArgs = ["-a", bundleURL.path]
        if !args.isEmpty {
            openArgs.append(
                contentsOf: args.map {
                    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL.path
                })
        }
        proc.arguments = openArgs
        do { try proc.run() } catch {
            fputs("Could not launch SQUIRREL.\n", stderr)
            exit(1)
        }
        proc.waitUntilExit()
        exit(proc.terminationStatus)
    }
}
