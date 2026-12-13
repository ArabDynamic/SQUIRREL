# Contributing · المساهمة

<p dir="rtl">نرحّب بالملاحظات والتعديلات بالعربية والإنجليزية. أرفق مثالًا صغيرًا لا يحتوي على بيانات شخصية، واذكر إصدار النظام والتطبيق واتجاه الكتابة وترميز الملف. عند تعديل المحرّر اختبر النص العربي والإنجليزي في المظهرين الفاتح والداكن، وأضف اختبارًا يوضّح المشكلة.</p>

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
