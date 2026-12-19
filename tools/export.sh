#!/bin/sh
# Builds the light version: bin/miu.exe (Godot release engine, no editor, no debugger) + bin/miu.pck (scripts, shaders, fonts).
# The model, avatars and lines stay as plain files in godot/ and are read from disk, so editing them needs no export.
# Run again after changing anything in godot/scripts or godot/shaders. Quit Miu first (node tools/iskra.js quit).
cd "$(dirname "$0")/.." || exit 1
T="$APPDATA/Godot/export_templates/4.7.2.stable"
G=../tools/godot/Godot_v4.7.2-stable_win64_console.exe
mkdir -p bin
# a running Miu locks bin/miu.exe: close her and wait until Windows lets go of the file
if tasklist //FI "IMAGENAME eq miu.exe" 2>/dev/null | grep -qi miu.exe; then node tools/iskra.js quit; fi
for i in $(seq 1 40); do { true >> bin/miu.exe; } 2>/dev/null && break; sleep 0.5; done
{ true >> bin/miu.exe; } 2>/dev/null || { echo "EXPORT FAILED: miu.exe still locked (old build kept), run again"; exit 1; }
cp "$T/windows_release_x86_64.exe" bin/miu.exe && cp "$T/windows_release_x86_64_console.exe" bin/miu.console.exe || exit 1
"$G" --headless --path godot --export-pack "Windows Desktop" ../bin/miu.pck 2>&1 | grep -iE "error|DONE.*savepack"
[ -f bin/miu.pck ] && echo "export OK: bin/miu.exe + bin/miu.pck (test: bin/miu.console.exe -- --render --only idle)"
