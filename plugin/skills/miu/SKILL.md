---
name: miu
description: Change Miu (formerly Iskra), the companion girl in the Claude window (towarzyszka) - her personality, lines, behaviour toggles, size - or make her say something. Use when the user asks to change Miu's character/osobowość/teksty, turn her features on or off, or talk to her.
---

# Miu (companion in the Claude window)

`<MIU>` below = the app folder: read it from `%LOCALAPPDATA%\Miu\root.txt` (she writes it on every start).

## Two versions, one program
- **Plugin** (this one): starts by itself with the user's prompt, lives only inside the Claude window, max 30 fps, quits after 10 quiet minutes.
- **App**: the "Miu" shortcut on the desktop. Full frame rate, tray icon, can stand anywhere. Clicking it while the plugin version runs turns that one into the app.
- Turn on now: `wscript <MIU>/Iskra.vbs plugin` (first delete `<MIU>/data/pauza` if it exists: it means "closed by hand, off until tomorrow"). App: the same without `plugin`.
- Turn off: `node <MIU>/tools/iskra.js quit`. For good: `/plugin`, disable `miu`.

App: `<MIU>` (Godot). She reacts to Claude Code hooks and to which app is in the foreground.

## Personality and lines
- File: `<MIU>\godot\data\osobowosc.json` (`opis` = character, `linie` = lines per situation).
- The app reloads it by itself within ~3 s of saving (she reacts with "reload" lines). No restart needed.
- Voice: a friend on the couch next to you. Ordinary spoken Polish, whole sentences, half-words, mild grumbling and teasing.
  Never slogans ("Zielono! Wiedziałam."), "Serio.", "Szacun", motivational lines or programmer jokes: the user calls that AI-sounding.
- Rules: max ~8 words per line, at least 4 variants per category, no cringe, nothing 18+, no gendered verb forms about the user
  (write "Już na nogach?" instead of "Wstałeś?"). Keep every existing category key (the app looks them up by name);
  `{n}` = number, only in `milestone`; do not use `{p}`.
- Validate after editing: `node -e "JSON.parse(require('fs').readFileSync('<MIU>/godot/data/osobowosc.json','utf8'))"`.

## Live control (local UDP, app must be running)
`node <MIU>/tools/iskra.js <cmd>`
- `say "tekst"` - she says it (max 80 chars, shown even with bubbles off)
- `set scale 125` (50-300) | `set quiet true|false` (bubbles off/on) | `set sound true|false`
- `set apps|okna|rzut|przypomnienia true|false` - app reactions / sitting on windows / throwing / break+YouTube reminders
- `perch` / `home` - sit on the active window / jump back; `emo <name>` - force an emotion (`emo ""` = normal)
- `status` - current emotion, fps, app category, perch state

Privacy: she only ever gets event type, tool name, project folder name and an app category. Never send prompts or code to her.
