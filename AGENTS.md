# Miu (dla agentów)

## Użytkownik prosi o instalację
1. Sklonuj repo do `%USERPROFILE%\miu` (jeśli go tam nie ma).
2. Uruchom `powershell -ExecutionPolicy Bypass -File install.ps1` w tym folderze. Skrypt pobiera program z Releases,
   robi skróty „Miu” (pulpit + Start) i ją odpala. Jeśli była stara wersja-plugin Claude Code, sam ją zdejmuje.
3. Nie edytuj żadnych `settings.json`: Miu to zwykła apka, nie potrzebuje hooków.

Odinstalowanie: `install.ps1 -Uninstall`.

## Budowa
- `godot/`: aplikacja (Godot 4.7, GDScript). Postać to model VRM wczytywany w locie (`godot/model/iskra.vrm`),
  teksty w `godot/data/osobowosc.json`, rozmowy w `godot/data/dialogi.json`.
- `helper/`: okna Windows (przepuszczanie kliknięć, pełny ekran, aktywna apka).
- `tools/build.sh` buduje helper (.NET 10 SDK), a `tools/export.sh` buduje lekki silnik `bin/miu.exe` + `bin/miu.pck`
  (wymaga Godota 4.7.2 i export templates).
- Sterowanie na żywo: `node tools/iskra.js say "..."`, `set <klucz> <wartość>`, `status`, `quit`.
- Opcjonalne AI w rozmowie: llama.cpp w `data/ai/` (`model.gguf` + `llama/llama-server.exe`), tylko lokalnie.
