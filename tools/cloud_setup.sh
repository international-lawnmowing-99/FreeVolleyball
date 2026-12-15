#!/usr/bin/env bash
# One-step setup for a fresh cloud or CI session: installs the Godot version this project
# uses (if it isn't already on PATH) and imports the project once, so tests can run.
#
#   bash tools/cloud_setup.sh            # install if needed, import, then run the tests
#   bash tools/cloud_setup.sh --no-tests # install and import only
#
# Godot comes from the official godot-builds GitHub releases (GitHub is reachable from
# cloud sessions). The version is read from project.godot's config/features line.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

VERSION="$(grep -oE 'config/features=PackedStringArray\("[0-9.]+"' project.godot | grep -oE '[0-9]+(\.[0-9]+)+' | head -1)"
VERSION="${VERSION:-4.7}"
INSTALL_DIR="${GODOT_INSTALL_DIR:-$HOME/.local/bin}"

if command -v godot >/dev/null 2>&1 && godot --version 2>/dev/null | grep -q "^${VERSION}\.stable"; then
	echo "Godot $(godot --version) already installed."
else
	echo "Installing Godot ${VERSION}-stable to ${INSTALL_DIR}..."
	mkdir -p "$INSTALL_DIR"
	TMP="$(mktemp -d)"
	curl -fsSL -o "$TMP/godot.zip" \
		"https://github.com/godotengine/godot-builds/releases/download/${VERSION}-stable/Godot_v${VERSION}-stable_linux.x86_64.zip"
	unzip -oq "$TMP/godot.zip" -d "$TMP"
	mv "$TMP/Godot_v${VERSION}-stable_linux.x86_64" "$INSTALL_DIR/godot"
	chmod +x "$INSTALL_DIR/godot"
	rm -rf "$TMP"
	case ":$PATH:" in *":$INSTALL_DIR:"*) ;; *) export PATH="$INSTALL_DIR:$PATH" ;; esac
	echo "Installed $(godot --version). Add ${INSTALL_DIR} to PATH in later shells."
fi

# The first import builds the class cache and .godot/ (about two minutes). Errors about
# Blender and missing imported textures are expected headless and harmless for the sim.
echo "Importing the project..."
timeout 600 godot --headless --editor --quit >/dev/null 2>&1 || true
# Without Blender the headless import stops before importing anything else (U1: the theme's
# fonts and icons in ui/ must be imported), so import once more with Blender's importer off
# (a temporary override.cfg), then put back the legacy .import files that re-import rewrites.
if [[ ! -f override.cfg ]]; then
	printf '[filesystem]\n\nimport/blender/enabled=false\n' > override.cfg
	timeout 600 godot --headless --import >/dev/null 2>&1 || true
	rm -f override.cfg
	git ls-files -m -z -- '*.import' | xargs -0 -r git checkout --
fi

if [[ "${1:-}" != "--no-tests" ]]; then
	godot --headless -s res://_newhierarchy/tests/run_all.gd -- --quick
fi
