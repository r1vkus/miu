# Miu (dla agentów)

## Użytkownik prosi o instalację
1. Sklonuj repo do `%USERPROFILE%\miu` (jeśli go tam nie ma).
2. Uruchom `powershell -ExecutionPolicy Bypass -File install.ps1` w tym folderze. Skrypt pobiera program z Releases,
   instaluje plugin `miu@miu` we wszystkich `~/.claude*`, robi skróty i odpala ją.
3. Nie edytuj ręcznie `settings.json`. Hooki dostarcza plugin.
4. Powiedz użytkownikowi, że reaguje w nowych sesjach Claude Code. Skrót „Miu” odpala wersję na pulpit.

Odinstalowanie: `install.ps1 -Uninstall`.

## Budowa
- `godot/`: aplikacja (Godot 4.7, GDScript). Postać to model VRM wczytywany w locie (`godot/model/iskra.vrm`),
  a teksty są w `godot/data/osobowosc.json`.
- `hook/src`: hook Claude Code (C# NativeAOT). Wysyła mały pakiet UDP na 127.0.0.1:47391.
- `helper/`: okna Windows (przepuszczanie kliknięć, dokowanie do okna Claude, pełny ekran).
- `plugin/`: plugin Claude Code (hooks.json + skill `miu`). `.claude-plugin/marketplace.json` to lokalny marketplace.
- `tools/build.sh` buduje helpery (.NET 10 SDK), a `tools/export.sh` buduje lekki silnik `bin/miu.exe` + `bin/miu.pck`
  (wymaga Godota 4.7.2 i export templates).
- Sterowanie na żywo: `node tools/iskra.js say "..."`, `set <klucz> <wartość>`, `status`.
- Prywatność: do aplikacji trafia tylko typ zdarzenia, nazwa narzędzia i nazwa folderu projektu.
