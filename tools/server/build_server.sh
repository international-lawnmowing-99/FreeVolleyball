#!/usr/bin/env bash
# N1.2: export the small dedicated server: only the files the server reaches (ServerFiles), so
# no models, textures, fonts or client scenes.
#
#   tools/server/build_server.sh ../FreeVolleyballServer.pck        # a pack; needs no templates
#   godot --headless --main-pack ../FreeVolleyballServer.pck -- --listen=8910
#
#   tools/server/build_server.sh ../FreeVolleyballServer.x86_64     # needs the Linux export templates
#   ../FreeVolleyballServer.x86_64 --headless -- --listen=8910
#
# export_presets.cfg is the user's own (gitignored) file, so this never edits it: it moves it
# aside, exports with a file holding only the "Linux Server (small)" preset (written by
# _newhierarchy/tools/server/server_preset.gd) and puts it back, even when the export fails.
# Set GODOT to use another Godot binary.
set -euo pipefail

if [ $# -ne 1 ]; then
	echo "usage: $0 OUTPUT(.pck or binary)" >&2
	exit 2
fi
GODOT="${GODOT:-godot}"
OUTPUT="$(realpath -m "$1")"
cd "$(dirname "$0")/../.."

PRESETS="export_presets.cfg"
BACKUP="export_presets.cfg.build_server_backup"
if [ -e "$BACKUP" ]; then
	echo "$BACKUP exists: an earlier build was stopped before it could put export_presets.cfg back." >&2
	echo "Check it, move it back to $PRESETS, and run this again." >&2
	exit 1
fi

PRESET_FILE="$(mktemp)"
restore() {
	rm -f "$PRESET_FILE"
	if [ -e "$BACKUP" ]; then
		mv -f "$BACKUP" "$PRESETS"
	else
		rm -f "$PRESETS"
	fi
}
"$GODOT" --headless -s res://_newhierarchy/tools/server/server_preset.gd -- --out="$PRESET_FILE"

if [ -e "$PRESETS" ]; then
	mv "$PRESETS" "$BACKUP"
fi
trap restore EXIT
cp "$PRESET_FILE" "$PRESETS"

mkdir -p "$(dirname "$OUTPUT")"
rm -f "$OUTPUT"
if [[ "$OUTPUT" == *.pck ]]; then
	"$GODOT" --headless --export-pack "Linux Server (small)" "$OUTPUT"
else
	"$GODOT" --headless --export-release "Linux Server (small)" "$OUTPUT"
fi
if [ ! -s "$OUTPUT" ]; then
	echo "build_server: the export made no $OUTPUT (export templates missing? try a .pck)" >&2
	exit 1
fi
du -h "$OUTPUT" "${OUTPUT%.*}.pck" 2>/dev/null | sort -u
