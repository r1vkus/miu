#!/bin/sh
# Builds the native parts: helper/bin/iskra-helper.exe, hook/bin/iskra-hook.exe (NativeAOT) and tools/bin/t3route.exe (.NET Framework, UI Automation).
# Quit Miu first (node tools/iskra.js quit), otherwise the exe files are locked.
cd "$(dirname "$0")/.." || exit 1
mkdir -p tools/bin
FW=/c/Windows/Microsoft.NET/Framework64/v4.0.30319
"$FW/csc.exe" -nologo -optimize -out:'tools\bin\t3route.exe' -r:"$(cygpath -w $FW/WPF/UIAutomationClient.dll)" \
  -r:"$(cygpath -w $FW/WPF/UIAutomationTypes.dll)" -r:"$(cygpath -w $FW/WPF/WindowsBase.dll)" 'tools\T3Route.cs' || exit 1
powershell.exe -NoProfile -Command '$env:PATH = "C:\Program Files (x86)\Microsoft Visual Studio\Installer;" + $env:PATH; $env:DOTNET_CLI_TELEMETRY_OPTOUT = "1"; Set-Location helper; dotnet publish -c Release -o bin_new -v q -nologo; if ($LASTEXITCODE) { exit 1 }; Set-Location ../hook/src; dotnet publish -c Release -o ../bin_new -v q -nologo; exit $LASTEXITCODE' || exit 1
mkdir -p helper/bin && cp helper/bin_new/iskra-helper.exe helper/bin/iskra-helper.exe || exit 1
cp hook/bin_new/iskra-hook.exe hook/bin/iskra-hook.exe && echo "built OK"
cp hook/bin/iskra-hook.exe plugin/hooks/iskra-hook.exe && echo "plugin hook updated"
