#!/usr/bin/env bash
# Installs the TouchDev bridge extension into VS Code (symlink, so edits apply after a window reload).
set -euo pipefail
SRC="$(cd "$(dirname "$0")/../vscode-extension" && pwd)"
for base in "$HOME/.vscode/extensions" "$HOME/.vscode-insiders/extensions"; do
  [ -d "$base" ] || continue
  ln -sfn "$SRC" "$base/touchdev.touchdev-0.1.0"
  echo "Linked $base/touchdev.touchdev-0.1.0"
done
echo "Riavvia VS Code (Developer: Reload Window) per attivare l'estensione."
