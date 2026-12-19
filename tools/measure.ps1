# measure Iskra (Godot) RAM + CPU over N seconds, optionally forcing an emotion via UDP. usage: measure.ps1 [seconds] [emotion]
param([int]$sec = 10, [string]$emo = "")
if ($emo -ne "") { $u = New-Object System.Net.Sockets.UdpClient; $b = [Text.Encoding]::UTF8.GetBytes("{`"e`":`"_emo`",`"v`":`"$emo`"}"); $u.Send($b, $b.Length, "127.0.0.1", 47391) | Out-Null; Start-Sleep 2 }
$p = Get-Process Godot_v4.7.2-stable_win64 | Sort-Object WorkingSet64 -Descending | Select-Object -First 1
$c0 = $p.TotalProcessorTime.TotalSeconds; Start-Sleep $sec; $p.Refresh()
$cpu = (($p.TotalProcessorTime.TotalSeconds - $c0) / $sec) / [Environment]::ProcessorCount * 100
$st = Get-Content "$PSScriptRoot\..\data\status3d.json" | ConvertFrom-Json
"{0,-8} WS={1:N0}MB Private={2:N0}MB CPU={3:N2}% (of all {4} threads) fps={5} cap={6}" -f $(if ($emo) { $emo } else { $st.emo }), ($p.WorkingSet64 / 1MB), ($p.PrivateMemorySize64 / 1MB), $cpu, [Environment]::ProcessorCount, $st.fps, $st.fps_cap
