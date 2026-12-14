# Widoki Wrocławia

Po starcie gry naciśnij **Enter**, potem **F7**. Następne wciśnięcie F7 przełącza
widok, Shift + F7 cofa, a Esc przywraca kamerę postaci albo auta. Można swobodnie
poruszać kamerą za pomocą WASD i Q/Z. Po dużym skoku poczekaj chwilę na detale.

[Galeria](../media/miasto.jpg) · [Film z gry](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw.mp4)

Trasa prowadzi od fontanny i kamienic przez wieżę św. Elżbiety, Mostek Pokutnic,
Krzesło Kantora, Uniwersytet, Halę Targową, katedrę i kolegiatę do Muzeum
Narodowego oraz Panoramy Racławickiej. Dalej pokazuje Dworzec Świebodzki, A2,
Pociąg do nieba, Piłsudskiego, Renomę, Capitol, Polonię, dworzec główny,
parking pod placem, Sky Tower i jego trzy wjazdy, Sedesowce, rondo Reagana, Pasaż Grunwaldzki,
Dwudziestolatkę, Kredkę i Ołówek, bramę zoo, Afrykarium, Halę Stulecia, Iglicę i Teki.

## Jak czytać wykres

**F1** włącza lub wyłącza panel w prawym górnym rogu. FPS jest uśredniany
przez co najmniej 350 ms. Wykres pokazuje ostatnie 110 odstępów między klatkami
w milisekundach. Wyższy punkt oznacza dłuższą klatkę. Linie pomocnicze odpowiadają
60 i 30 FPS. Pomarańczowe znaczniki wyróżniają odstępy powyżej 33,33 ms.
Wykres kończy się na 48 ms, liczba przy „max” zachowuje rzeczywistą wartość.

**F4** pokazuje ostatni koszt zaplanowania fragmentów miasta i instalacji danych
oraz liczbę wywołań rysowania. To wskazówki do diagnozy. Pomiar pojedynczego
etapu nie obejmuje całego czasu CPU ani GPU. **F3** przełącza zasięg z 760 na 520 m,
wyłącza MSAA 2× i wybiera mniejsze mapy materiałów, jeśli są dostępne.

## Kamera samochodu

Przy symulacji 60 Hz na prostym odcinku Legnickiej i wymuszonych 90 FPS
kamera w kabinie wcześniej pozostawała nieruchoma w 65 ze 196 próbek.
Po włączeniu interpolacji żadna pozycja się nie powtórzyła. Także na
Piłsudskiego przy 43, 90 i 120 FPS obie kamery poruszały się w każdej próbce.
Test mierzy przesunięcie wzdłuż osi jazdy przy około 50 km/h po rozpędzeniu.
Czas przygotowania klatki przez GPU i doczytywanie miasta sprawdzaj osobno
na wykresie F1.

```bash
godot --headless --fixed-fps 90 --script tools/verify_car_camera.gd -- --pilsudskiego
```

## Pomiar na Rynku

Porównanie na Apple M1 Max w Godot 4.7.2, Metal, Forward Mobile, okno 1440 × 900,
z synchronizacją pionową. Skrypt ustawia kamerę, czeka 420 klatek i mierzy
600 klatek postoju oraz 600 klatek ruchu. Powtarza te same pozycje i obroty.
Pomiary dotyczą rozgrzanej sceny w trybie foto. Nie mierzą pierwszej kompilacji
shaderów ani skoków kamery między odległymi dzielnicami.

| Próba | Śr. FPS | Mediana ms | P95 ms | P99 ms | Maks. ms | Ponad 25 ms | Fragmenty na końcu |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Postój przed | 40,3 | 24,76 | 28,88 | 32,88 | 42,09 | 267 | 123 |
| Postój po | 44,8 | 22,15 | 28,57 | 32,12 | 39,57 | 134 | 38 |
| Ruch przed | 40,6 | 24,86 | 27,57 | 29,46 | 36,18 | 276 | 127 |
| Ruch po | 44,5 | 22,72 | 28,73 | 34,15 | 42,29 | 140 | 43 |

W ruchu liczba rysowanych prymitywów spadła średnio z 2,04 mln do 0,87 mln
na klatkę. Średni FPS się poprawił i rzadziej przekraczaliśmy 25 ms.
W tej próbie najwolniejszy 1% klatek w ruchu trwał jednak dłużej. Jeden przebieg
nie pozwala przypisać wszystkich przycięć liczbie fragmentów miasta.

## Powtarzanie pomiarów i testów

Uruchom w katalogu projektu. W dwóch poleceniach graficznych potrzebne jest
okno i dostęp do Metal. Ustaw zmienną GODOT na własny plik wykonywalny, jeżeli
silnik jest zainstalowany w innym miejscu.

```bash
GODOT=.tools/Godot.app/Contents/MacOS/Godot
"$GODOT" --rendering-method mobile --rendering-driver metal --audio-driver Dummy --script tools/benchmark_rynek.gd
"$GODOT" --rendering-method mobile --rendering-driver metal --audio-driver Dummy --script tools/review_landmarks.gd
"$GODOT" --headless --fixed-fps 60 --script tools/verify_landmark_keys.gd
"$GODOT" --path . --headless --fixed-fps 120 -- --verify --verify-neighborhoods-only
"$GODOT" --path . --headless --fixed-fps 120 -- --verify --verify-city-coverage --verify-residency --verify-structures --verify-roads
"$GODOT" --path . --headless --fixed-fps 120 -- --verify --verify-fountain-only
"$GODOT" --path . --headless --fixed-fps 60 -- --verify --verify-interiors-only
```

Skrypt widoków zapisuje obrazy do `screenshots/check-*.png`. Po `--` można
podać identyfikatory z `scripts/landmark_views.gd`, np. `-- ostrow hala-stulecia teki`.
Pliki ujęć i paczki są lokalne i pomijane przez Git. Aplikacja potrzebuje wspólnego
katalogu `builds/city`. W obszarach bez lokalnych detali nadal widać uproszczone bryły.

## Tekstury elewacji

[Źródła i zdjęcia odniesienia](../CREDITS.md#punkty-orientacyjne-i-lokalne-tekstury)
pomogły dobrać detale. Dwa nowe atlasy modułów powstały w narzędziu OpenAI
`image_gen`. Zostały użyte jako tekstury powierzchni. Dachy, wieże, balkony,
kolumny i rzeźby powstają z geometrii 3D. Modele odtwarzają wygląd zewnętrzny
w przybliżeniu. Nie obejmują wnętrz zabytków.

### [Rynek](../assets/materials/rynek.png)

```text
Create a photorealistic video game texture atlas, square 2048x2048, exactly FOUR columns by FOUR rows of equal square architectural modules covering every pixel. Perfectly frontal orthographic scan of Wrocław Rynek Polish old town tenement facade details. NO sky, NO roof, NO pavement, no perspective. No gutters, separators, text, letters, labels, signs, watermarks, people, objects crossing cells or borders. Each tile is 1/4 canvas width and height, contains ONE centered window OR ONE shopfront OR ONE door including a margin of wall plaster around it. All 16 tiles use the SAME light neutral warm off-white plaster around edges so they can be tinted and tiled. Detailed real material grain and patina, overcast diffuse albedo, subtle ambient occlusion, sharp relief details.
Top row EXACTLY four distinct upstairs window modules, each a tall rectangular vertical white wood casement window with mullions, cool reflective blue grey glazing, cream projecting moulded limestone jambs and sills. First restrained early Renaissance, second grand Baroque with triangular pediment stucco scrolls, third ornate curved pediment and floral cartouche, fourth simple classically fluted with small red geranium flower box.
Second row four different upstairs single sash windows with different lintels, carved stone details, curtains, dark walnut or white frames, one with an iron Juliet railing, one with window flowers, one with open sage shutters. 
Third row: FOUR different quaint ground-floor commercial bays. One dark wood arched glass cafe front, one rectangular shop window framed dark green, one sandstone arched shop window with amber light, one elegant bistro display window dark wood with short wine red fabric awning. 
Bottom row: FOUR individual authentic ornate old Wrocław arched sandstone entrance portals reaching bottom edge with recessed studded paneled wooden double doors in dark stained oak, bottle green, walnut, oxblood red, iron hardware and leaded glass fanlights. 
Keep consistent 4x4 layout, entire canvas is wall texture. No gaps. Highly crisp photographic realism.
```

### [Ostrów Tumski i Nowy Ratusz](../assets/materials/ostrow.png)

```text
Photorealistic video game texture atlas, one SQUARE image. A strict two by two grid, 4 quadrants of exactly equal size, no border or gutters. Four architectural facade bays seen perfectly front-on as flat orthographic textures, inspired by Wrocław cathedral island Ostrów Tumski and the New Town Hall. The TOP HALF of the canvas is a single deep warm red medieval hand-fired weathered brick wall containing precisely TWO tall gothic pointed arched openings, one per quadrant. At top LEFT centered in its square a tall slender pointed arch window of dark stained glass and intricate pale gothic stone tracery and recessed stepped red brick arch, occupies 52% width and 88% of height of its square. At top RIGHT a gothic lancet arch pair of dark timber belfry louvers in intricate pointed brick surround. The BOTTOM HALF is a single light ivory rusticated limestone wall with precisely TWO separate window openings. Bottom LEFT centered in its square a large round arched recessed dark ground floor window with ornate wrought iron grille, fanlight and heavy carved stone arch. Bottom RIGHT centered in its square is a tall rectangular three-part mullioned renaissance dark wood casement window with six blue reflective panes, dark projecting brown stone lintel and flower box of red geraniums on the windowsill. Plenty of wall at left and right of each window. Continuous masonry to all edges, no vertical dividing lines. Full bleed photographic wall scan, fine grain sharp details, soft neutral overcast light no cast shadows. No ground, no roof, no sky, no people, no text or logos, no perspective.
```
