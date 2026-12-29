#include "squirrel_rust_core.h"

// Language detection and syntax colors live in Cores/RustCore. build.sh and Tools/test.sh build that
// crate, define SQUIRREL_LINKED_RUST_STATICLIB and link it. A plain `swift build` has no Cargo step, so it
// compiles these placeholders to keep the package linking. They stop the program with the reason.
#ifndef SQUIRREL_LINKED_RUST_STATICLIB

#include <cstdio>
#include <cstdlib>

namespace {

[[noreturn]] void rust_core_missing() {
    std::fputs(
        "SQUIRREL was built without its Rust core. Build the app with ./build.sh "
        "or run the tests with ./Tools/test.sh.\n",
        stderr);
    std::abort();
}

} // namespace

extern "C" {

SquirrelLanguageSpec sq_rust_detect_language(const char*, const uint8_t*, size_t) { rust_core_missing(); }

size_t sq_rust_supported_format_count(void) { rust_core_missing(); }

bool sq_rust_get_supported_format(size_t, char*, size_t, char*, size_t, uint8_t*) { rust_core_missing(); }

size_t sq_rust_lex_utf8_to_utf16_spans(const uint8_t*, size_t, uint8_t, SquirrelTokenSpan*, size_t) {
    rust_core_missing();
}

} // extern "C"

#endif // !SQUIRREL_LINKED_RUST_STATICLIB
