# GZF: Wrocław w Integrze · v3

Ta gałąź pozwala wyrenderować 16 ujęć Wrocławia z kamery użytej w filmie GZF. Godot przygotowuje geometrię i ruch kamery. Integra rysuje scenę na GPU. Sterowanie, jazda i fizyka gry nadal działają w Godocie.

![Porównanie wcześniejszego i nowego wariantu Integry na Rynku, nad Odrą, przy Muzeum Narodowym i przy Pociągu do nieba](preview.jpg)

## Pierwsze uruchomienie

Testowałem na macOS z Apple Silicon i Metal. Potrzebujesz Git, Bash, Pythona 3.11+, stabilnego Rusta przez rustup, Godota 4.7.2 oraz FFmpeg z ffprobe i libx264. Pierwsze uruchomienie pobiera źródła Integry i zależności Cargo. Dane miasta zajmują kilka GB. Jeśli masz już katalog `assets/city-clean` z wydania 0.6.0, pomiń pobieranie mapy.

Z katalogu głównego projektu wykonaj

```bash
python3 tools/setup_city.py
export GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
bash tools/integra/render.sh proof rynek hala-targowa
```

Jeśli polecenie `godot` jest w PATH, pomiń `export`. Dla lokalnej kopii repozytorium Integry ustaw `INTEGRA_REPO` na jej bezwzględną ścieżkę. Skrypt pobiera wskazany commit do wydzielonego katalogu `.tools/integra/engine` i tam nakłada [zmiany renderera](renderer.patch). Źródłem jest [radarsu/integra, rewizja 8c3d709](https://github.com/radarsu/integra/tree/8c3d709b8e84e533510679c1507e445fe6ca0b46).

## Wyniki

| Polecenie z katalogu głównego | Wynik |
| --- | --- |
| `bash tools/integra/render.sh check` | Sprawdzenie danych oraz kompilacji |
| `bash tools/integra/render.sh proof` | Środkowa klatka każdego ujęcia jako PNG w `builds/integra` |
| `bash tools/integra/render.sh record rynek` | Krótki test w `builds/integra/selection.mp4` |
| `bash tools/integra/render.sh record` | `builds/integra/GZF-Wroclaw-Integra-v3.mp4`, 1920 × 1080, 60 kl./s, 40,8 s |

Można podać kilka identyfikatorów. Kolejność montażu jest stała.

```text
centrum  rynek  kamienice  krzeslo  uniwersytet  hala-targowa  ostrow  muzeum
panorama  hala  kredka  pociag  dworzec  auto  renoma  sky
```

Pliki wynikowe zawierają obraz bez napisów i muzyki. Kolejne wywołanie nadpisuje dany wynik. Render odbywa się offline. Czas zapisu obejmuje synchronizację GPU, kopiowanie obrazu i kompresję, więc nie mierzy płynności gry.

## Jak powstaje scena

- `poses.gd`, `facades.gd`, `fountain.gd` i `signs.gd` eksportują pozycje kamery i samochodu, 825 elewacji, fontannę i napisy. `scene.json` ustala wybór budynków, kafli i materiałów dla ujęć.
- `convert.py` i `translate/` przetwarzają siedem shaderów GZF przez GLSL i Naga do WGSL. `material.wgsl` łączy atlasy GZF z materiałami i oświetleniem Integry. W pięciu ujęciach dodaje przybliżony układ okien na pustych ścianach w tle.
- `gzf_look.rs` uruchamia renderer. Wykorzystuje atmosferę, cienie kontaktowe i cztery kaskady cieni słonecznych, SSAO, odbicia w wodzie, proceduralny grunt, AgX i automatyczną ekspozycję. Kierunek słońca dobrałem osobno dla części ujęć. Światło odbite bazuje na uproszczonej geometrii ścian i płaskim gruncie.
- `linden.json` opisuje drzewa tworzone przez integra-props. `trees.json` zawiera pozycje z OpenStreetMap i proceduralne uzupełnienia zieleni. Renderer dobiera jeden z trzech poziomów szczegółowości. Dla grup z co najmniej 256 instancjami może sprawdzać widoczność na GPU. Logi `CHECK` i `LIGHT` pokazują próbki z przebiegów renderowania oraz statystyki światła. Odczyt GPU jest asynchroniczny.

### Opcjonalne przeliczenie drzew

Po pierwszym uruchomieniu można ponownie wyznaczyć pozycje drzew. Potrzebne są NumPy, Pillow i dane źródłowe mapy. Poniższe polecenia zastępują `tools/integra/trees.json`.

```bash
python3 tools/setup_city.py --inputs
cd tools/integra
python3 street.py
python3 parks.py
```

Dane mapy © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. Źródła i warunki użycia pozostałych materiałów opisano w [CREDITS.md](../../CREDITS.md). Silnik Integra pozostaje odrębnym projektem.
