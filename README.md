<div align="center">
  <img src="Resources/SQUIRREL_Logo.png" alt="" width="108">
  <h1>SQUIRREL</h1>
  <strong>A native Mac editor for Arabic, English and code</strong>
  <p><a href="https://github.com/ArabDynamic/SQUIRREL/releases/download/v1.0.0-beta.2/SQUIRREL-1.0.0-beta.2-macOS-arm64.zip"><strong>Download for Apple Silicon</strong></a> &nbsp; · &nbsp; <a href="https://github.com/ArabDynamic/SQUIRREL/releases">Releases</a> &nbsp; · &nbsp; <a href="LICENSE">MIT</a></p>
  <p>macOS 14+ &nbsp; · &nbsp; Apple Silicon &nbsp; · &nbsp; 1.0.0 beta 2</p>
</div>

Write a paragraph in Arabic, add an English heading, then switch to a Swift file. In a short text document, each paragraph can follow its own writing direction. In source files, line numbers return to the left and your Arabic strings stay intact.

![SQUIRREL in Tokyo Night with a project folder, Swift code and Arabic star names](docs/images/swift.png)

## Download and install

1. On an **Apple Silicon Mac running macOS 14 or later**, download the [app ZIP](https://github.com/ArabDynamic/SQUIRREL/releases/download/v1.0.0-beta.2/SQUIRREL-1.0.0-beta.2-macOS-arm64.zip) and [SHA256SUMS.txt](https://github.com/ArabDynamic/SQUIRREL/releases/download/v1.0.0-beta.2/SHA256SUMS.txt). The GitHub source archives contain code for building the app.
2. With both files in Downloads, check the ZIP in Terminal. Continue only if the result ends in `OK`.

   ```sh
   cd ~/Downloads
   shasum -a 256 -c SHA256SUMS.txt
   ```

3. Double-click the ZIP in Finder, drag **SQUIRREL.app** to **Applications**, then open it.

**First launch** · This beta has an ad hoc signature. It has no Developer ID signature or Apple notarization. macOS may block the downloaded app. Read [Apple’s guidance](https://support.apple.com/en-us/102445) or [build from source](#build-from-source). A matching checksum checks the download against the published file. It does not authenticate the publisher.

## Try both writing directions

Click the globe in the toolbar to change the interface language. In a new tab, write an Arabic paragraph, an English heading and another Arabic paragraph on separate lines. With automatic direction enabled, the Arabic paragraphs start on the right and the English heading starts on the left.

![Arabic interface in the light theme with the gutter on the right and English lines on the left](docs/images/arabic.png)

- **Writing direction** follows each paragraph in supported prose under 65,536 UTF-16 units. Longer documents use one direction for layout. You can force either direction in Settings.
- **Tabs and folders** keep several files in one window. Each tab has its own undo history. Opening a folder lists its contents without loading every file.
- **Editing** includes indentation, paired brackets, word wrap, ten themes, and optional syntax coloring around the visible text. The format registry groups files into 28 families. Several languages share a highlighting engine.
- **Search** supports literal text, case matching, whole words and undoable replacements in the current tab. Replace All uses non-overlapping matches.

<p align="center"><img src="docs/images/search.png" alt="Find and replace in Arabic, with two matches for the word sky" width="380"></p>

| Shortcut | Action |
| --- | --- |
| ⌘N / ⌘O | New tab / open files or a folder |
| ⌘F / ⌘G / ⌘L | Find and replace / next match / go to line |
| Tab / ⇧Tab | Indent / outdent the selected lines |
| ⌘] / ⌘[ / ⌘/ | Shift right / shift left / comment or uncomment lines |
| ⌘S / ⇧⌘S | Save / save as |
| ⌘, | Editor settings |
| ⌥⌘T / ⌥⌘L | Toggle light and dark themes / line numbers |
| ⌘W / ⇧⌘W / ⌘Q | Close tab / hide window / quit |
| ⌘M / ⌘1 | Minimize / show the window |

## Files and recovery

**Autosave is on by default** after a 0.9 second pause. It keeps a recovery draft and leaves the file on disk unchanged until you press ⌘S. To have autosave write to the file itself, turn on **Write Changes to the Original File** in Editor settings. If the original changes on disk, use **Save As** to keep your edits separately. Drafts are stored locally in `~/Library/Application Support/SQUIRREL/Drafts/`. Recovered drafts open as independent documents. SQUIRREL does not encrypt drafts. Keep separate backups.

Files of 100 MB or more open only after you confirm.

| File type | What to expect |
| --- | --- |
| Plain text and code | Preserves uniform LF, CRLF or CR endings and supports UTF-8 with or without BOM, UTF-16 with BOM, Latin-1 and Windows-1256. If legacy encoding detection is wrong, set a default before reopening. Mixed endings require a new copy. |
| RTF, DOC, DOCX, ODT | Autosaves a draft and exports to a new file using macOS conversion. Complex formatting can change. |
| dotLottie | Edits the first supported animation JSON entry up to 64 MiB uncompressed. No animation preview. |
| Detected binary data | Read-only hex preview of up to 64 KiB. Save As exports the preview as text. |

## Build from source

Use Xcode with Swift 6 and the macOS SDK on Apple Silicon, and a Rust toolchain from [rustup.rs](https://rustup.rs). The build compiles the local Rust crate, which has no dependencies to download.

```sh
git clone https://github.com/ArabDynamic/SQUIRREL.git
cd SQUIRREL
./build.sh
open SQUIRREL.app
```

The script also creates a command-line helper. The downloaded app includes the same helper at `/Applications/SQUIRREL.app/Contents/Helpers/squirrel`.

```sh
./squirrel .
./squirrel --formats
./squirrel --inspect README.md
```

## Testing and feedback

[Reproduce the performance measurements](docs/PERFORMANCE.md) · [Run the tests and contribute](CONTRIBUTING.md) · [Report a problem](https://github.com/ArabDynamic/SQUIRREL/issues/new/choose) · [Release notes](CHANGELOG.md)

Built by [Abdallah](https://github.com/Binhanaa) at [Arab Dynamic](https://github.com/ArabDynamic). Free and open source under the [MIT License](LICENSE).
