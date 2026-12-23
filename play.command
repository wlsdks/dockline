#!/bin/bash
cd "$(dirname "$0")" || exit 1
GODOT="$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)"
[ -d .godot ] || "$GODOT" --headless --path . --import
exec "$GODOT" --path .
