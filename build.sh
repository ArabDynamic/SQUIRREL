#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  echo "SQUIRREL requires an Apple Silicon Mac and a native arm64 shell." >&2
  exit 1
fi
echo "SQUIRREL · macOS arm64 · Release"
# VERSION is the single source for the release number, for example 1.0.0-beta.2.
SQUIRREL_VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
OUTPUT_DIR="${SQUIRREL_OUTPUT_DIR:-$ROOT_DIR}"
mkdir -p "$OUTPUT_DIR" "$ROOT_DIR/.build"
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

RUST_FLAGS=()
if command -v cargo >/dev/null 2>&1 && cargo --version >/dev/null 2>&1; then
  echo "→ [1/5] Compiling Pure Rust Core staticlib (aarch64-apple-darwin)..."
  (cd "$ROOT_DIR/Cores/RustCore" && cargo build --locked --offline --release --target-dir "$ROOT_DIR/Cores/RustCore/target")
  RUST_LIB_DIR="$ROOT_DIR/Cores/RustCore/target/release"
  RUST_FLAGS=(-Xcxx -DSQUIRREL_LINKED_RUST_STATICLIB=1 -Xlinker "-L$RUST_LIB_DIR" -Xlinker -lsquirrel_rust_core)
else
  echo "→ [1/5] Cargo unavailable. Using the C++20 implementation."
fi

echo "→ [2/5] Rendering Official SQUIRREL Dot-Matrix App Icon (SQUIRREL.icns)..."
STAGE="$(mktemp -d "$ROOT_DIR/.build/package.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
swift "$ROOT_DIR/Tools/GenerateIcon.swift" "$STAGE/icons"

echo "→ [3/5] Compiling the editor and command line helper..."
SWIFT_FLAGS=(
  -Xcxx -mcpu=apple-m1
  --disable-index-store
  --scratch-path "$ROOT_DIR/.build/bundle"
  --cache-path "$ROOT_DIR/.build/package-cache"
  -c release
)
swift build "${SWIFT_FLAGS[@]}" "${RUST_FLAGS[@]+"${RUST_FLAGS[@]}"}"

echo "→ [4/5] Packaging SQUIRREL.app..."
APP_DIR="$STAGE/SQUIRREL.app"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"
mkdir -p "$APP_DIR/Contents/Helpers"

BIN_DIR="$(swift build "${SWIFT_FLAGS[@]}" --show-bin-path)"
cp "$BIN_DIR/SquirrelStudioApp" "$APP_DIR/Contents/MacOS/SQUIRREL"
cp "$BIN_DIR/squirrel" "$APP_DIR/Contents/Helpers/squirrel"
cp "$BIN_DIR/squirrel" "$STAGE/squirrel"
chmod +x "$APP_DIR/Contents/MacOS/SQUIRREL" "$APP_DIR/Contents/Helpers/squirrel" "$STAGE/squirrel"

cp "$STAGE/icons/SQUIRREL.icns" "$APP_DIR/Contents/Resources/SQUIRREL.icns"
cp "$STAGE/icons/SQUIRREL_Logo.png" "$APP_DIR/Contents/Resources/SQUIRREL_Logo.png"
cp "$STAGE/icons/SQUIRREL_HeaderLogo.png" "$APP_DIR/Contents/Resources/SQUIRREL_HeaderLogo.png"
cp "$ROOT_DIR/LICENSE" "$APP_DIR/Contents/Resources/LICENSE"
mkdir -p "$APP_DIR/Contents/Resources/Shaders"
cp "$ROOT_DIR/Sources/SquirrelMetal/Shaders/SquirrelShaders.metal" "$APP_DIR/Contents/Resources/Shaders/SquirrelShaders.metal"

cat << 'PLIST' > "$APP_DIR/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>ar</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>SQUIRREL</string>
    <key>CFBundleIconFile</key>
    <string>SQUIRREL</string>
    <key>CFBundleIdentifier</key>
    <string>com.squirrel.editor</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>SQUIRREL</string>
    <key>CFBundleDisplayName</key>
    <string>SQUIRREL</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>2026.12.14</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSMultipleInstancesProhibited</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Source Code, Text &amp; Documents</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.text</string>
                <string>public.plain-text</string>
                <string>public.utf8-plain-text</string>
                <string>public.source-code</string>
                <string>public.script</string>
                <string>public.shell-script</string>
                <string>public.c-source</string>
                <string>public.c-header</string>
                <string>public.c-plus-plus-source</string>
                <string>public.c-plus-plus-header</string>
                <string>public.objective-c-source</string>
                <string>public.objective-c-plus-plus-source</string>
                <string>public.swift-source</string>
                <string>public.python-script</string>
                <string>public.ruby-script</string>
                <string>public.perl-script</string>
                <string>public.php-script</string>
                <string>com.netscape.javascript-source</string>
                <string>public.json</string>
                <string>public.xml</string>
                <string>public.yaml</string>
                <string>public.html</string>
                <string>public.xhtml</string>
                <string>public.css</string>
                <string>public.rtf</string>
                <string>net.daringfireball.markdown</string>
                <string>org.openxmlformats.wordprocessingml.document</string>
                <string>com.microsoft.word.doc</string>
                <string>org.oasis-open.opendocument.text</string>
                <string>public.comma-separated-values-text</string>
                <string>public.tab-separated-values-text</string>
                <string>com.apple.property-list</string>
                <string>public.log</string>
                <string>public.data</string>
                <string>public.item</string>
            </array>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>txt</string><string>md</string><string>markdown</string><string>rst</string><string>log</string><string>rtf</string><string>doc</string><string>docx</string><string>odt</string>
                <string>swift</string><string>rs</string><string>c</string><string>h</string><string>cpp</string><string>cc</string><string>cxx</string><string>hpp</string><string>hh</string><string>m</string><string>mm</string><string>metal</string>
                <string>py</string><string>pyw</string><string>js</string><string>mjs</string><string>cjs</string><string>jsx</string><string>ts</string><string>tsx</string><string>vue</string><string>svelte</string>
                <string>html</string><string>htm</string><string>xhtml</string><string>css</string><string>scss</string><string>sass</string><string>less</string><string>svg</string>
                <string>json</string><string>jsonc</string><string>jsonl</string><string>lottie</string><string>yaml</string><string>yml</string><string>toml</string><string>xml</string><string>plist</string><string>ini</string><string>cfg</string><string>conf</string><string>env</string>
                <string>sh</string><string>zsh</string><string>bash</string><string>fish</string><string>ps1</string><string>bat</string>
                <string>sql</string><string>graphql</string><string>gql</string><string>prisma</string>
                <string>go</string><string>java</string><string>kt</string><string>kts</string><string>scala</string><string>groovy</string><string>gradle</string>
                <string>cs</string><string>fs</string><string>vb</string><string>php</string><string>rb</string><string>pl</string><string>lua</string><string>dart</string><string>ex</string><string>exs</string><string>erl</string><string>hs</string><string>ml</string><string>zig</string><string>nim</string><string>r</string><string>jl</string>
                <string>csv</string><string>tsv</string><string>srt</string><string>vtt</string><string>tex</string><string>bib</string><string>diff</string><string>patch</string><string>cmake</string><string>makefile</string><string>dockerfile</string><string>proto</string><string>tf</string><string>hcl</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${SQUIRREL_VERSION%%-*}" "$APP_DIR/Contents/Info.plist"
plutil -lint "$APP_DIR/Contents/Info.plist"

echo "→ [5/5] Applying and verifying the ad hoc signature..."
codesign --force --deep --sign - "$APP_DIR"
codesign --force --sign - "$STAGE/squirrel"
codesign --verify --deep --strict "$APP_DIR"
if [[ -d "$OUTPUT_DIR/SQUIRREL.app" ]]; then
  mv "$OUTPUT_DIR/SQUIRREL.app" "$STAGE/previous.app"
fi
if ! mv "$APP_DIR" "$OUTPUT_DIR/SQUIRREL.app"; then
  if [[ -d "$STAGE/previous.app" ]]; then mv "$STAGE/previous.app" "$OUTPUT_DIR/SQUIRREL.app"; fi
  exit 1
fi
APP_DIR="$OUTPUT_DIR/SQUIRREL.app"
mv "$STAGE/squirrel" "$OUTPUT_DIR/squirrel"

LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ "$OUTPUT_DIR" == "$ROOT_DIR" && -x "$LSREG" ]]; then
  "$LSREG" -f "$APP_DIR" >/dev/null 2>&1 || true
fi

APP_SIZE="$(du -sh "$APP_DIR" | awk '{print $1}')"
echo "✅ SQUIRREL built cleanly! Bundle: $APP_DIR ($APP_SIZE) | CLI: $OUTPUT_DIR/squirrel"
