# GZF: Wrocław ze źródeł

Do zmiany fizyki auta, kamery czy sterowania wystarczy projekt z gotową mapą. Jeżeli chcesz przesuwać ulice lub zmieniać obrysy budynków, przejdź do [przebudowy miasta](#przebudowa-miasta).

## Gotowa mapa

1. Pobierz [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/) i Pythona 3.11 lub nowszego. Do instalacji mapy wystarcza biblioteka standardowa Pythona.
2. Sklonuj repozytorium lub rozpakuj [ZIP projektu](https://github.com/piotrkosecki/gzf-wroclaw/archive/refs/heads/main.zip). Otwórz terminal w katalogu z `project.godot`.
3. Przygotuj około 13 GB wolnego miejsca. Uruchom poniższe polecenie. W Windows możesz użyć `py -3` w miejsce `python3`.

```sh
python3 tools/setup_city.py
```

Skrypt pobiera najmniejszą paczkę z [wydania 0.6.0](https://github.com/piotrkosecki/gzf-wroclaw/releases/tag/v0.6.0) (Linux, 1,55 GiB). Dane miasta są identyczne dla trzech systemów. Skrypt sprawdza SHA-256 i wypakowuje samą mapę do `assets/city-clean`. Na dysku bez obsługi dowiązań twardych kopia geometrii zajmie dodatkowe miejsce. Przygotuj wtedy około 20 GB.

**Masz już ZIP z grą?** Podaj ścieżkę do pobranego archiwum dla Windows, macOS lub Linuksa w wersji 0.6.0.

```sh
python3 tools/setup_city.py --archive "/ścieżka/GZF-Wroclaw-0.6.0-Windows.zip"
```

Możesz też pominąć Pythona i ręcznie skopiować zawartość rozpakowanego folderu `city` do `assets/city-clean`. Po skopiowaniu sprawdź, czy istnieje plik `assets/city-clean/manifest.json`. Ta metoda wystarcza do grania. Skrypt dodatkowo tworzy dowiązania do geometrii dla narzędzi kontrolnych i eksportu.

**Uruchomienie** · W menedżerze projektów Godota wybierz **Importuj**, wskaż `project.godot` i poczekaj na import materiałów. Naciśnij **F5**, potem **Enter**. Przy kolejnych uruchomieniach możesz też użyć `godot --path .` w terminalu. Gra działa offline.

Instalator zostawia istniejące katalogi danych bez zmian. Jeśli przenosisz własną mapę, zachowaj jej kopię przed ponowną instalacją. Plików z `assets/city-clean` i `data/source` nie trzeba dodawać do Gita.

## Gdzie wprowadzać zmiany

| Chcesz zmienić | Zacznij tutaj |
| --- | --- |
| Obsługę gry i sterowanie | [game.gd](../scripts/game.gd), [player.gd](../scripts/player.gd) |
| Jazdę i kamerę | [car.gd](../scripts/car.gd), [camera_collision.gd](../scripts/camera_collision.gd) |
| Wczytywanie fragmentów miasta i detali | [city.gd](../scripts/city.gd), [neighborhoods.gd](../scripts/neighborhoods.gd) |
| Punkty widokowe i pomiar wydajności | [landmark_views.gd](../scripts/landmark_views.gd), [opis skrótów F1, F4 i F7](landmarks.md) |
| Elewacje i zabytki | [prepare_quest_neighborhoods.py](../tools/prepare_quest_neighborhoods.py), [dane autorskie](../data/authoring) |
| Parkingi i wjazdy | [interiors.py](../tools/interiors.py), [sky_parking.py](../tools/sky_parking.py) |

## Przebudowa miasta

[Dane wejściowe generatora](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-0.6.0-map-sources.zip) mają około 61 MB. Zawierają geometrię i wybrane znaczniki z wyciągu Geofabrik dla Dolnego Śląska z 17 października 2026 r. Dane © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) na licencji [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

Do generowania użyj Pythona 3.12 na Linuksie lub macOS. W Windows użyj Linuksa w WSL, ponieważ generator korzysta z `fork`. Pracuj w osobnym klonie. Nawet przy podaniu `--output` narzędzia aktualizują wspólne indeksy w `data/processed`.

```sh
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python tools/setup_city.py --inputs
python tools/prepare_road_index.py
python tools/test_road_levels.py
```

Jeśli masz pobrane archiwum danych, dodaj do `--inputs` opcję `--archive /ścieżka/GZF-Wroclaw-0.6.0-map-sources.zip`. Dane trafią do `data/source`. Do przebudowy z tej paczki nie potrzebujesz pliku PBF.

### Próba w centrum

```sh
python tools/build_clean_city.py --radius 360 --workers 2 --output data/preview-work/city
python tools/prepare_quest_neighborhoods.py
godot --path . -- --city-dir="$PWD/data/preview-work/city"
```

Przy pierwszym uruchomieniu zaimportuj projekt w edytorze. Próba obejmuje cztery fragmenty wokół Rynku. Testowa przebudowa dała 147 263 trójkąty. Te same fragmenty wydania 0.6.0 zawierają 146 736. Jeśli potrzebujesz dokładnie tej geometrii, którą widzą gracze, użyj [gotowej mapy](#gotowa-mapa).

### Cały Wrocław

W klonie przeznaczonym do generowania wykonaj poniższe polecenia po przygotowaniu danych i indeksu dróg. Domyślne miejsce zapisu to `assets/city-clean`.

```sh
python tools/build_clean_city.py --workers 2
python tools/prepare_quest_neighborhoods.py
python tools/validate_clean_city.py
python tools/verify_interiors.py
```

Własny wyciąg [Geofabrik](https://download.geofabrik.de/europe/poland/dolnoslaskie.html) możesz umieścić jako `data/source/dolnoslaskie-latest.osm.pbf`. Przed przygotowaniem indeksu uruchom kolejno skrypty `prepare_street_features.py`, `prepare_clean_features.py`, `prepare_barriers.py` i `prepare_crossings.py` z katalogu `tools`. Przy zmianie daty wyciągu zaktualizuj opis pochodzenia danych i sprawdź dopasowanie ręcznie przygotowanych obiektów.

## Eksport do paczek dla graczy

Przygotuj pełną mapę skryptem instalacyjnym lub generatorem. Pobierz szablony eksportu **4.7.2 Standard** z tej samej strony co edytor. Użyj powłoki Bash, programu `unzip` i Pythona 3.11 lub nowszego. Dopasuj ścieżki do archiwum TPZ oraz pliku wykonywalnego Godota.

```sh
mkdir -p .tools
unzip "/ścieżka/Godot_v4.7.2-stable_export_templates.tpz" \
  templates/linux_release.x86_64 templates/windows_release_x86_64.exe \
  templates/macos.zip -d .tools
GODOT_BIN="/ścieżka/do/godot" bash tools/export.sh
python3 tools/package_releases.py
```

Skrypt eksportu tworzy wersje dla Linuksa, Windows i macOS w `builds`. Pakowanie zapisuje samodzielne archiwa ZIP i sumy kontrolne w `builds/releases`. Przed dalszym udostępnianiem zapoznaj się z [licencją kodu](../LICENSE) i [warunkami korzystania z danych, silnika i pozostałych materiałów](../CREDITS.md).
