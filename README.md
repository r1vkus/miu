# Miu: towarzyszka na pulpit

![Miu w każdym stroju](docs/img/stroje.png)

Mała dziewczyna 3D, która stoi na twoim pulpicie, żyje własnym życiem i można z nią pogadać:

- **klik = rozmowa**: odpowiadasz, klikając gotowe odpowiedzi; są też minigry (papier-kamień-nożyce, zgadnij liczbę),
- reaguje na to, co robisz (edytor, gra, YouTube, muzyka…), patrzy w stronę aktywnego okna i siada na jego krawędzi,
- „Żywe reakcje”: tańczy przy Spotify, stuka razem z tobą w edytorze, ogląda YouTube'a z popcornem, zerka na Discorda,
- dla T3 Code (opcja, domyślnie wyłączona, potrzebny Python): dymek „GOTOWE” albo „TWÓJ RUCH”, gdy wątek skończy albo czeka na ciebie,
- można ją przeciągnąć, rzucić i potrząsnąć; nudzi się i zasypia, rano wita, w nocy ziewa i każe iść spać,
- tryb skupienia 25/50 min i przypomnienia (przerwa, sen, własne),
- stroje do wyboru (motywy Claude, ChatGPT, Gemini, DeepSeek, Qwen, Grok i inne), przy zmianie przebiera się z obrotem.

![Przebieranie](docs/img/przebieranie.png)

## Instalacja

W PowerShellu:

```powershell
git clone https://github.com/r1vkus/miu "$env:USERPROFILE\miu"
cd "$env:USERPROFILE\miu"
powershell -ExecutionPolicy Bypass -File install.ps1
```

Instalator pobiera gotowy program (ok. 40 MB, z zakładki Releases tego repo), robi skróty „Miu” na pulpicie i w Start,
a potem ją odpala. Wymagania: Windows 10/11.

Prawy klik na niej albo ikona w zasobniku = menu i ustawienia. Start z Windows włączysz w Ustawienia → Zachowanie.

Zużycie w spoczynku: ok. 25 MB RAM i ok. 0,3% CPU. Na pełnym ekranie i przy grach sama się chowa i nie kradnie fokusu.

## Rozmowa z AI (opcja)

Bez niczego rozmawia gotowymi dialogami. Jeśli chcesz, żeby odpowiadała na to, co wpiszesz, wrzuć do `data\ai\`
[llama.cpp](https://github.com/ggml-org/llama.cpp) (`llama\llama-server.exe`) i model `model.gguf`.
Polecany: [Gemma 4 12B QAT Q4_0](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) (7 GB, Apache 2.0), nazwa pliku `model.gguf`.
Na kartach NVIDIA wrzuć wersję llama.cpp z CUDA do `data\ai\llama-cuda\` (razem z plikami `cudart`): jest kilka razy szybsza.
Model sam dopasowuje się do wolnej pamięci karty. Mniejsze modele (ok. 4B) gadają po polsku dużo słabiej.
Działa w całości na twoim komputerze, bez internetu i bez limitów.

## Kreska

Czarną anime-kreskę wyłączysz w Wygląd → „Czarny kontur jak w anime”.

## Prywatność

Zero internetu i zero telemetrii. Apka wie tylko, jakiego rodzaju program masz na wierzchu (np. „edytor”, „gra”),
nigdy tytułów okien. „Żywe reakcje” biorą jeszcze tylko czas od ostatniego ruchu myszy/klawiatury (to samo, co wygaszacz
ekranu) i to, czy jest uruchomiony program do muzyki. Nie czyta, które klawisze wciskasz, i nie słucha dźwięku. Powiadomienia z T3 Code czytają lokalną bazę T3 tylko do odczytu
i nic nie wysyłają poza twój komputer. Rozmowa zostaje na dysku, „Zapomnij” ją kasuje.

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
