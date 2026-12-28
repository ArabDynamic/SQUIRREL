#!/usr/bin/env bash
# Runs the Swift tests against the Rust core, the same pairing build.sh ships.
# Extra arguments go to `swift test`, for example --filter EditingTests.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
cargo build --locked --offline --release --manifest-path Cores/RustCore/Cargo.toml
swift test -c release \
  -Xcxx -DSQUIRREL_LINKED_RUST_STATICLIB=1 \
  -Xlinker "-L$PWD/Cores/RustCore/target/release" -Xlinker -lsquirrel_rust_core "$@"
