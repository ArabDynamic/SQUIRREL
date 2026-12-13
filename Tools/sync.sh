#!/usr/bin/env bash
# Opt-in maintainer shortcut. No daemon, background commits or release creation.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$PATH"

if [[ $# != 1 || -z "$1" || "$1" == -* ]]; then
  echo 'Usage: ./Tools/sync.sh "Describe this change"' >&2
  exit 2
fi
if [[ "$(git branch --show-current)" != main ]]; then
  echo "This shortcut only updates main. Use your normal Git workflow on other branches." >&2
  exit 1
fi
for operation in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do
  if [[ -e "$(git rev-parse --git-path "$operation")" ]]; then
    echo "Finish the current Git operation first." >&2
    exit 1
  fi
done

# Honor a partial staging selection. Otherwise include only already tracked files.
if git diff --cached --quiet; then
  git add --update -- .
fi
if git diff --cached --quiet; then
  echo "No tracked changes. Stage new files explicitly with git add."
  exit 0
fi
git diff --cached --check
git diff --cached --stat
if ! git diff --quiet || [[ -n "$(git ls-files --others --exclude-standard)" ]]; then
  echo "Only the staged files above will be committed. Other changes will stay local."
fi

base="$(git rev-parse HEAD)"
tree="$(git write-tree)"
git fetch origin main
if [[ "$(git rev-parse FETCH_HEAD)" != "$base" ]]; then
  echo "Local and remote main differ. Review git status before syncing." >&2
  exit 1
fi

# Exercise the exact staged snapshot, including newly staged files and deletions.
mkdir -p .build
scratch="$(mktemp -d "$PWD/.build/sync.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
git archive "$tree" | tar -xf - -C "$scratch"
(
  cd "$scratch"
  unset SQUIRREL_SCREENSHOTS
  swift test -c release
  cargo test --locked --offline --manifest-path Cores/RustCore/Cargo.toml
  ./Tools/package-release.sh
)
if [[ "$(git branch --show-current)" != main || "$(git rev-parse HEAD)" != "$base" ||
      "$(git write-tree)" != "$tree" ]]; then
  echo "The staged snapshot or branch changed during testing. Run the checks again." >&2
  exit 1
fi
git commit -m "$1"
commit="$(git rev-parse HEAD)"
if [[ "$(git rev-parse "$commit^{tree}")" != "$tree" || "$(git rev-parse "$commit^")" != "$base" ]]; then
  echo "The commit differs from the tested snapshot. Inspect it before pushing." >&2
  exit 1
fi
git push origin "$commit:refs/heads/main"
