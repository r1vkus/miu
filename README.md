# Miu: towarzyszka dla Claude Code

![Miu w każdym stroju](docs/img/stroje.png)

Mała dziewczyna 3D, która siedzi w oknie Claude Code i na żywo pokazuje, co robi agent:

- skupia się i stuka w klawiaturę, gdy pisze kod; bierze lupę, gdy szuka,
- cieszy się, gdy testy przejdą; martwi się przy błędach, a po 3 z rzędu łapie się za głowę,
- macha i woła, gdy Claude czeka na twoją zgodę; mówi „gotowe ✓” z nazwą projektu i dzwoni,
- nudzi się i zasypia, gdy nic się nie dzieje; rano wita, a w nocy ziewa i każe iść spać,
- każdy model ma własny strój (Claude, ChatGPT/Codex, Gemini, DeepSeek, Qwen, Grok, inne). Przy zmianie modelu przebiera się z obrotem.

![Przebieranie](docs/img/przebieranie.png)

## Instalacja

Najprościej powiedz swojemu Claude Code:

> Pobierz i zainstaluj Miu z https://github.com/r1vkus/miu

Albo ręcznie, w PowerShellu:

```powershell
git clone https://github.com/r1vkus/miu "$env:USERPROFILE\miu"
cd "$env:USERPROFILE\miu"
powershell -ExecutionPolicy Bypass -File install.ps1
```

Instalator pobiera gotowy program (ok. 40 MB, z zakładki Releases tego repo) i instaluje plugin `miu` do Claude Code
(hooki + skill do zmiany jej charakteru i tekstów). Robi też skróty na pulpicie i w Start, a potem ją odpala.
Reaguje w **nowych** sesjach Claude Code.

Wymagania: Windows 10/11 i Claude Code. Opcjonalnie Node.js (skill `miu`: „powiedz Miu, żeby…”, zmiana tekstów na żywo)
i Python (integracja z T3 Code: postać zależna od otwartego czatu).

## Gdzie stoi

Plugin sam ją odpala przy pierwszym prompcie, skrót „Miu” jest tylko do ręcznego włączenia. Prawy klik na niej otwiera
menu, a w nim „Miejsce”:

- **W czacie**: widać ją tylko w oknie z Claude, działa najwyżej w 30 FPS i po 10 minutach ciszy sama się wyłącza.
- **Wszędzie**: stoi tam, gdzie ją postawisz, z ikonką w zasobniku i pełną płynnością.

Zużycie w spoczynku: ok. 25 MB RAM i ok. 0,3% CPU. Na pełnym ekranie (gry, filmy) sama się chowa i nie kradnie fokusu.

## Głos i kreska

Miu czyta swoje dymki na głos, słowo w słowo, po polsku. Każdy model AI ma inny głos, a charakter lekko zmienia jego wysokość.
Włączasz w Ustawienia → Zachowanie → „Dźwięki” i „Głos”. Czarną anime-kreskę wyłączysz w Wygląd → „Czarny kontur jak w anime”.

**Głos jest wygenerowany przez AI** (syntezator [Supertonic 3](https://huggingface.co/Supertone/supertonic-3), licencja OpenRAIL-M),
to nie jest nagranie żywej osoby. Gotowe kwestie są w paczce, nic nie jest wysyłane do internetu. Dymki z nazwą projektu albo
godziną Miu przeczyta tylko wtedy, gdy masz Pythona z `onnxruntime` i `numpy`, `ffmpeg` oraz model w `data/supertonic3`.

## Claude pisze w jej stylu (opcja)

W ustawieniach → Osobowość możesz włączyć „Claude pisze w stylu Miu”. Wtedy Claude odpisuje tonem wybranego charakteru
(Słodka = ciepło i z otuchą, Rzeczowa = krótko, Psotna = z humorem). Treść, kod i poprawność się nie zmieniają.
**Uwaga: zużywa tokeny.** Wtyczka dopisuje do każdej twojej wiadomości krótką instrukcję (ok. 60 tokenów), więc limit
schodzi trochę szybciej. Domyślnie wyłączone.

## Prywatność

Zero internetu i zero telemetrii. Hook wysyła do niej przez localhost tylko typ zdarzenia, nazwę narzędzia i nazwę
folderu projektu. Treść promptów i kodu nigdy nie opuszcza hooka. Hook kończy się w < 150 ms i zawsze kończy się sukcesem,
więc gdy Miu jest wyłączona, Claude Code działa normalnie.

## Odinstalowanie

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

## Licencje

- Kod: MIT (plik `LICENSE`).
- Model postaci: przerobiony model przykładowy VRoid (© pixiv Inc.). Jego licencja VRM pozwala na modyfikację
  i redystrybucję.
- Silnik: [Godot](https://godotengine.org) (MIT). Dodatki [godot-vrm i MToon](https://github.com/V-Sekai/godot-vrm) (MIT).
  Czcionka Nunito (SIL OFL).
