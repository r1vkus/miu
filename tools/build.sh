#!/bin/sh
# Builds the native part: helper/bin/iskra-helper.exe (NativeAOT; tray, focus/fullscreen watch, click-through).
# Quit Miu first (node tools/iskra.js quit), otherwise the exe is locked.
cd "$(dirname "$0")/.." || exit 1
powershell.exe -NoProfile -Command '$env:PATH = "C:\Program Files (x86)\Microsoft Visual Studio\Installer;" + $env:PATH; $env:DOTNET_CLI_TELEMETRY_OPTOUT = "1"; Set-Location helper; dotnet publish -c Release -o bin_new -v q -nologo; exit $LASTEXITCODE' || exit 1
mkdir -p helper/bin && cp helper/bin_new/iskra-helper.exe helper/bin/iskra-helper.exe && echo "built OK"
