# Miu - instalator (Windows 10/11). Uruchom z folderu repo:
#   powershell -ExecutionPolicy Bypass -File install.ps1
# Robi: pobiera gotowe pliki programu (GitHub Release tego repo), robi skrot "Miu" na pulpicie i w Start, i odpala ja.
# Nic nie wysyla, zero telemetrii.
# Odinstalowanie: powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repo = 'r1vkus/miu'
$ws = New-Object -ComObject WScript.Shell
$desk = [Environment]::GetFolderPath('Desktop')
$start = Join-Path ([Environment]::GetFolderPath('Programs')) 'Miu'

# old versions were also a Claude Code plugin: take it out if it is still there (harmless when it isn't)
function Remove-OldPlugin {
    $c = Get-Command claude -ErrorAction SilentlyContinue
    if (-not $c) { return }
    Get-ChildItem $env:USERPROFILE -Directory -Force | Where-Object { $_.Name -match '^\.claude(-[a-z0-9]+)?$' -and (Test-Path (Join-Path $_.FullName 'settings.json')) } | ForEach-Object {
        $old = $env:CLAUDE_CONFIG_DIR
        if ($_.Name -ne '.claude') { $env:CLAUDE_CONFIG_DIR = $_.FullName } else { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
        foreach ($a in @(@('uninstall', 'miu@miu'), @('uninstall', 'miu-pane@miu'), @('marketplace', 'remove', 'miu'))) { try { & $c.Source plugin @a 2>&1 | Out-Null } catch { } }
        if ($old) { $env:CLAUDE_CONFIG_DIR = $old } else { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
    }
}

try { & node "$root\tools\iskra.js" quit 2>$null | Out-Null } catch { }   # no Node.js: nothing to quit this way
Remove-OldPlugin
Remove-Item (Join-Path $desk 'Miu (w Claude).lnk'), (Join-Path $start 'Miu (w Claude).lnk') -ErrorAction SilentlyContinue

if ($Uninstall) {
    Remove-Item (Join-Path $desk 'Miu.lnk') -ErrorAction SilentlyContinue
    Remove-Item $start -Recurse -ErrorAction SilentlyContinue
    reg delete 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' /v Iskra /f 2>$null | Out-Null
    Write-Host 'Miu odinstalowana (folder z repo mozesz skasowac recznie).'
    exit 0
}

# 1) program files (engine + compiled helper) from the release, unless they are already here
if (-not (Test-Path "$root\bin\miu.exe") -or -not (Test-Path "$root\bin\miu.pck")) {
    $zip = Join-Path $env:TEMP 'miu-win64.zip'
    Write-Host 'Pobieram Miu (ok. 40 MB)...'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest "https://github.com/$repo/releases/latest/download/miu-win64.zip" -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $root -Force
    Remove-Item $zip
}
New-Item -ItemType Directory -Force "$root\data" | Out-Null

# 2) shortcuts with the icon
New-Item -ItemType Directory -Force $start | Out-Null
foreach ($dir in @($desk, $start)) {
    $l = $ws.CreateShortcut((Join-Path $dir 'Miu.lnk'))
    $l.TargetPath = "$env:WINDIR\System32\wscript.exe"; $l.Arguments = "`"$root\Iskra.vbs`""; $l.WorkingDirectory = $root
    $l.IconLocation = "$root\assets\miu.ico,0"; $l.Description = 'Miu - towarzyszka na pulpit'; $l.Save()
}

# 3) start her
Start-Process "$env:WINDIR\System32\wscript.exe" -ArgumentList "`"$root\Iskra.vbs`"" -WorkingDirectory $root
Write-Host 'Gotowe. Miu stoi na pulpicie. Klik = rozmowa, prawy klik = menu, start z Windows wlaczysz w ustawieniach.'
