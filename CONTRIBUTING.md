# Contributing

Use [Issues](https://github.com/ArabDynamic/SQUIRREL/issues/new/choose) for reproducible bugs or feature requests in Arabic or English. For a text layout issue, share a short synthetic sample, the expected caret position, the file encoding and the direction setting. Remove private paths and document contents from screenshots.

## Before opening a pull request

Use an Apple Silicon Mac and Swift 6. Keep the change focused, add a regression test and run the following from the project root.

```sh
swift test -c release
cargo test --locked --offline --manifest-path Cores/RustCore/Cargo.toml
./Tools/package-release.sh
git diff --check
```

SwiftPM exercises the C++ fallback. The second command requires Cargo. With Cargo installed, packaging links the Rust implementation, verifies the extracted archive, inspects a document with the CLI and runs the AppKit interaction tests. Keep shared C declarations and behavior in sync between both engines.

For UI work, check Arabic and English, light and dark, and a narrow window with many tabs. To regenerate the three documentation images using the real editor and isolated sample files, run the following on macOS and review the PNGs before committing.

```sh
SQUIRREL_SCREENSHOTS="$PWD/docs/images" swift test -c release --filter DocumentationTests
```

For performance changes, include your Mac model, test inputs, settings and repeated results. See [Measurements](docs/PERFORMANCE.md). Keep releases, private keys, drafts and local configuration out of Git.

## Optional maintainer shortcut

On a checkout with push access, run `./Tools/sync.sh "Explain the change"` from the project root. The command tests a clean copy of the staged snapshot, commits it and pushes to `origin/main`. It requires Cargo and Swift 6. If nothing is staged, it stages tracked edits and deletions. Use `git add` to select a subset or include a new file. Untracked files are never added automatically.

If local and remote history differ, review them before pushing. If a push fails after a successful commit, the commit stays local. This shortcut does not publish a downloadable release.
