# Release notes

## Unreleased

- Long lines are no longer cut off when Word Wrap is off, and wrapping again returns the text to the window width.
- Tab and Shift-Tab indent and outdent the selected lines. Tab no longer replaces a multi-line selection.
- New commands: Go to Line (⌘L), Toggle Comment (⌘/), Shift Right (⌘]) and Shift Left (⌘[).
- Autosave now keeps a recovery draft and writes the file on disk only when you save. Writing to the original file is an option in Editor settings.
- Pasted and dropped text with CRLF or CR line endings is converted to the document's line endings.
- The window returns to its last position and size, and a Window menu adds Minimize, Zoom and Show Window.
- The interface starts in Arabic on a Mac set to Arabic.
- Settings, Find, Font Size and About open next to their buttons. On macOS 26 they opened up to 190 points away.
- Files of 100 MB or more ask before opening.
- PowerShell and AppleScript files are recognized as scripts, and SQL keywords are colored in lower case too.
- Language detection and syntax colors have one implementation, in Rust, and the tests now run against it. Building from source needs a Rust toolchain. The unused Metal, minimap and text buffer code is removed.

## 1.0.0 beta 2

- The tab close button stays at the right edge for short, long and right-to-left filenames. Its click target is now 20 × 20 points.
- The About panel links to Arab Dynamic, the developer, the repository and the MIT license.

## 1.0.0 beta 1

First public test build for Apple Silicon Macs running macOS 14 or later.

- Arabic and English UI, automatic paragraph direction for short prose, and a line-number gutter that follows the document direction.
- Tabs, a folder browser, independent undo, search and replace, ten themes and viewport syntax coloring.
- Background loading for large plain-text files, delayed autosave, recovery drafts and checks for external changes.
- Command-line inspection, a format registry and reproducible AppKit benchmarks.

The download uses an ad hoc signature without Apple notarization. Keep backups when testing. See the [file format notes](README.md#files-and-recovery) for conversion limits.
