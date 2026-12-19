# Miu - instalator (Windows 10/11). Uruchom z folderu repo:
#   powershell -ExecutionPolicy Bypass -File install.ps1
# Robi: pobiera gotowe pliki programu (GitHub Release tego repo), instaluje plugin "miu" do Claude Code,
# robi skrot "Miu" na pulpicie i w Start, i odpala ja. Nic nie wysyla, zero telemetrii.
# Odinstalowanie: powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repo = 'r1vkus/miu'
$ws = New-Object -ComObject WScript.Shell
$desk = [Environment]::GetFolderPath('Desktop')
$start = Join-Path ([Environment]::GetFolderPath('Programs')) 'Miu'

function Find-Claude {
    $c = Get-Command claude -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
    if (Test-Path $p) { return $p }
    return $null
}
# every Claude Code config folder (~/.claude, ~/.claude-xyz) gets the plugin
function Get-ClaudeDirs {
    Get-ChildItem $env:USERPROFILE -Directory -Force | Where-Object { $_.Name -match '^\.claude(-[a-z0-9]+)?$' -and (Test-Path (Join-Path $_.FullName 'settings.json')) }
}
function Invoke-Claude($dir, [string[]]$a) {
    $old = $env:CLAUDE_CONFIG_DIR
    if ($dir.Name -ne '.claude') { $env:CLAUDE_CONFIG_DIR = $dir.FullName } else { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
    try { & $script:claude plugin @a 2>&1 | Out-Null } catch { }
    if ($old) { $env:CLAUDE_CONFIG_DIR = $old } else { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
}

$script:claude = Find-Claude
try { & node "$root\tools\iskra.js" quit 2>$null | Out-Null } catch { }   # no Node.js: nothing to quit this way

if ($Uninstall) {
    if ($script:claude) { foreach ($d in Get-ClaudeDirs) { Invoke-Claude $d @('uninstall', 'miu@miu'); Invoke-Claude $d @('uninstall', 'miu-pane@miu'); Invoke-Claude $d @('marketplace', 'remove', 'miu') } }
    Remove-Item (Join-Path $desk 'Miu.lnk'), (Join-Path $desk 'Miu (w Claude).lnk') -ErrorAction SilentlyContinue
    Remove-Item $start -Recurse -ErrorAction SilentlyContinue
    reg delete 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' /v Iskra /f 2>$null | Out-Null
    Write-Host 'Miu odinstalowana (folder z repo mozesz skasowac recznie).'
    exit 0
}

# 1) program files (engine + compiled helpers) from the release, unless they are already here
if (-not (Test-Path "$root\bin\miu.exe") -or -not (Test-Path "$root\bin\miu.pck")) {
    $zip = Join-Path $env:TEMP 'miu-win64.zip'
    Write-Host 'Pobieram Miu (ok. 40 MB)...'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest "https://github.com/$repo/releases/latest/download/miu-win64.zip" -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $root -Force
    Remove-Item $zip
}
New-Item -ItemType Directory -Force "$root\data" | Out-Null
$la = Join-Path $env:LOCALAPPDATA 'Miu'; New-Item -ItemType Directory -Force $la | Out-Null
Set-Content (Join-Path $la 'root.txt') $root -Encoding ASCII

# 2) Claude Code plugin (hooks + skill)
if ($script:claude) {
    $n = 0
    foreach ($d in Get-ClaudeDirs) {
        Invoke-Claude $d @('marketplace', 'add', $root); Invoke-Claude $d @('marketplace', 'update', 'miu')
        Invoke-Claude $d @('install', 'miu@miu'); Invoke-Claude $d @('update', 'miu@miu'); Invoke-Claude $d @('install', 'miu-pane@miu'); Invoke-Claude $d @('update', 'miu-pane@miu'); $n++
    }
    Write-Host "Plugin miu zainstalowany w $n konfiguracjach Claude Code (dziala w nowych sesjach)."
} else { Write-Host 'Nie znalazlem Claude Code (komenda claude). Zainstaluj go i odpal ten skrypt jeszcze raz.' }

# 3) shortcuts with the icon
New-Item -ItemType Directory -Force $start | Out-Null
foreach ($dir in @($desk, $start)) {
    # one shortcut: the plugin starts her on its own anyway, and "W czacie / Wszedzie" is in her right-click menu
    Remove-Item (Join-Path $dir 'Miu (w Claude).lnk') -ErrorAction SilentlyContinue
    foreach ($x in @(@{n = 'Miu'; a = "`"$root\Iskra.vbs`""; d = 'Miu - towarzyszka dla Claude Code'})) {
        $l = $ws.CreateShortcut((Join-Path $dir ($x.n + '.lnk')))
        $l.TargetPath = "$env:WINDIR\System32\wscript.exe"; $l.Arguments = $x.a; $l.WorkingDirectory = $root
        $l.IconLocation = "$root\assets\miu.ico,0"; $l.Description = $x.d; $l.Save()
    }
}

# 4) start her
Start-Process "$env:WINDIR\System32\wscript.exe" -ArgumentList "`"$root\Iskra.vbs`" plugin" -WorkingDirectory $root
Write-Host 'Gotowe. Miu pojawi sie w oknie z Claude (nowa sesja Claude Code = reaguje na wszystko). Skrot "Miu" = wersja na pulpit.'
