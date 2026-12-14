# Źródła i autorzy

## Licencja projektu

GZF: Wrocław © 2026 Piotr Kosecki. Autorski kod gry, narzędzia, shadery,
dokumentację techniczną oraz autorskie zasoby wchodzące w skład oprogramowania
udostępniamy na licencji [0BSD](LICENSE). Możesz ich używać, zmieniać je
i rozpowszechniać, także odpłatnie, bez obowiązku podawania autora kodu.

Prawa do elementów innych autorów pozostają przy ich twórcach.

- Baza mapy, dane pochodne OSM w `data/processed`, współrzędne i obrysy z OSM
  w danych autorskich oraz paczka wejściowa generatora pozostają na
  [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
  Zachowaj oznaczenie © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)
  i odpowiednio udostępniaj zmienione bazy na ODbL.
- Materiały Poly Haven, niebo i źródłowy model auta mają licencję CC0.
  Plik `assets/fonts/LICENSE.txt` zawiera warunki dystrybucji fontów DejaVu.
- Eksportowane gry zawierają [Godot Engine na licencji MIT](https://godotengine.org/license/).
  Przy dystrybucji zachowaj informacje o licencji silnika i jego składnikach.
- Poniższe informacje o fotogrametrii i archiwalnych podkładach opisują także
  wcześniejsze eksperymenty. Surowe skany, ortofotomapa, modele detekcji i ich
  lokalne kopie robocze nie wchodzą w skład publicznych źródeł gry.


## Czysty model roboczy miasta (domyślna wersja 0.5.2)

Geometria ulic, obrysy budynków, woda, zieleń, bariery, ogrodzenia i granica administracyjna:
© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
[Geofabrik — Dolnośląskie](https://download.geofabrik.de/europe/poland/dolnoslaskie.html),
stan `2026-10-17T20:20:51Z`, ODbL 1.0. Baza pochodna zachowuje ODbL 1.0.
Skrypty `prepare_clean_features.py` i `build_clean_city.py` zapisują pochodzenie
i wysokości określone z tagów lub oszacowane. To model roboczy, nie pomiar
terenu: płaski poziom odniesienia, uogólnione dachy, dojazdy do wiaduktów
z ograniczonym nachyleniem. Materiały powierzchni nie zawierają fotografii pojazdów.

## Parkingi i tunele — sprawdzenie 19.10.2026

Poniższe strony posłużyły do ustalenia charakteru obiektów i stron dostępu.
Nie kopiowano z nich tekstur ani dokumentacji technicznej. Obrysy, przebieg
ulic i punkty `parking_entrance` pochodzą z powyższego wyciągu OSM.
Siatki wnętrz są wygenerowanym, autorskim przybliżeniem do rozgrywki.

- [Pasaż Grunwaldzki](https://pasazgrunwaldzki.pl/udogodnienia/wygodny-i-przestronny-parking/): parking wielopoziomowy, dostęp od Curie-Skłodowskiej i Grunwaldzkiej. Model: trzy umowne poziomy nad ziemią.
- [Galeria Dominikańska](https://galeria-dominikanska.pl/parking/): zadaszony parking trzypoziomowy. Model zachowuje parking nad ziemią, lecz numeruje piętra 0/+1/+2 i zastępuje spiralne dojazdy prostymi rampami.
- [Renoma](https://renoma-wroclaw.pl/parking/): wjazd od Czystej, ładowarki opisane na +5. Model kompresuje układ do trzech kondygnacji parkingowych; nie odwzorowuje pięter handlowych ani rzeczywistej numeracji.
- [Wroclavia](https://www.westfield.com/pl/poland/wroclavia/parking/): dostęp od Borowskiej i Joannitów, parking na czterech poziomach. Model ma cztery kondygnacje parkingowe i dodatkowy hol przejazdowy 0; rozmieszczenie ramp jest autorskie.
- [Nowy Targ — Indigo](https://www.park-indigo.pl/reference/nowy-targ-parking-podziemny/) oraz [wykonawca](https://dunapolska.pl/en/realizations/parking-nowy-targ/): parking pod placem, trzy kondygnacje podziemne. W grze dwa dostępy samochodowe i pochylnia piesza; operator podaje cztery wjazdy. Nie mylić z parkingiem biurowca Nowy Targ.
- [Regulamin parkingu Sky Tower](https://skytower.pl/wp-content/uploads/2026/09/Regulamin-parkingu-Sky-Tower.pdf) opisuje galerię, biura −2 i parking wspólnoty +3. Rozmieszczenie wjazdów w grze przybliżono na podstawie OSM i [ortofotomapy GUGiK](https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution?SERVICE=WMS&REQUEST=GetCapabilities). Bramę przy rondzie Havla przypisano do −2, a parę sąsiednich otworów od północnej strony Gwiaździstej połączono w jeden dwukierunkowy wjazd na +3. To interpretacja na potrzeby rozgrywki. Wirtualne rampy, połączenie pięter i dostęp bez karty są umowne.
- [Aleja Bielany](https://www.alejabielany.pl/pl/udogodnienia/parking): parking podziemny i parkingi na powierzchni. Dodano wnętrze pod budynkiem przy Czekoladowej 7 i dwa dojazdy; otoczenie obejmuje istniejące parkingi powierzchniowe.
- [Miasto — tunele samochodowe pod placem Dominikańskim](https://www.wroclaw.pl/inwestycje-wroclaw/przebudowa-tunelu-samochodowego-pod-pl-dominikanskim-ii-etap-polnocny-wraz-z-aktualizacja-dokumentacji-projektowej): dwa osobne tunele dwupasowe. Przebieg z OSM, robocza głębokość 5,5 m i otwarte dojazdy bez robót.
- [ZDiUM — przejścia podziemne](https://bip.zdium.wroc.pl/artykul/utrzymanie-i-konserwacja-wyposazenia-przejsc-podziemnych-i-tuneli-pieszo-rowerowych-na-terenie-miasta-wroclawia-z-podzialem-na-czesci): przejścia w rejonie placu Dominikańskiego. Model Winogronowego, Słodowego i Oławskiego wykorzystuje pochylnię zamiast dokładnych schodów. Głębokości 3,5/3,5/5,4 m dobrano tak, by korytarze nie przecinały jezdni tuneli; nie są pomiarem geodezyjnym.

Parkingi są zawsze otwarte, bez opłat, zamkniętych szlabanów, ruchu i dodatkowych
samochodów. Liczba namalowanych miejsc nie odtwarza rzeczywistej pojemności.
Nie dodano galerii sklepowych ani funkcjonujących wind.

## Mosiężna — korekta 19.10.2026

18 obrysów budynków przypisanych do nieparzystych numerów 1–35 pochodzi
z OSM; punkty adresowe służą wyłącznie przypisaniu obrysów. Zachowano
wysokości zapisane w OSM, a brakujące uzupełniono jawnymi szacunkami.
Szare spadziste dachy, kremowe elewacje, okna i pomarańczowe balkony
są autorskim uproszczeniem, nie kopią fotografii ani dokumentacji budowlanej.

- [Lokum Mosiężna — opis i fotografia dewelopera](https://lokum-deweloper.pl/oferta/lokum-mosiezna/).
- [Archiwalny opis kondygnacji](https://rynekpierwotny.pl/oferty/lokum-deweloper/osiedle-lokum-mosiezna-wroclaw-fabryczna-gajowice-6516/).
- [Ortofotomapa GUGiK](https://www.geoportal.gov.pl/pl/dane/ortofotomapa-orto/), bieżąca mozaika WMS StandardResolution,
  pobrana 19.10.2026 do porównania układu osiedla. Data nalotu tego arkusza
  nie została ustalona. Zdjęcie dewelopera i ortofotomapa pozostają referencjami
  w katalogu roboczym, nie są dołączone jako tekstury gry.

Konfiguracja korekt i źródła: `data/authoring/mosiezna.json`.
Lokalne historie dla przyszłej fabuły mają osobne źródła w
[QUEST_PROPOSALS.md](docs/QUEST_PROPOSALS.md); questów nie zaimplementowano.

## Wrocław — zachowana fotogrametria referencyjna

Poniższy skan i ortofotomapa pozostają źródłem referencji. Nie są wczytywane
w domyślnym, czystym świecie ani dołączane do jego pakietu `builds/city`.

Źródło: Główny Urząd Geodezji i Kartografii / Państwowy Zasób Geodezyjny
i Kartograficzny; dane wykonane na zlecenie Gminy Wrocław. Naloty z marca 2025,
wykonawca MGGP Aero. Numer zgłoszenia: `DFT.7201.010.2025`.

- [Informacja GUGiK o publikacji danych, 02.09.2026](https://www.gov.pl/web/gugik/wroclaw-i-oborniki-z-nowymi-danymi-fotogrametrycznymi-w-pzgik)
- [Opis i pobieranie modeli siatkowych](https://www.geoportal.gov.pl/pl/dane/3d-mesh/)
- [Opis miejskich danych i terminów nalotu](https://geoportal.wroclaw.pl/mapy/obliview/)
- [WFS indeksu modeli](https://mapy.geoportal.gov.pl/wss/service/PZGIK/NMT/WFS/ModeleSiatkowe3D?SERVICE=WFS&REQUEST=GetCapabilities)

Geoportal udostępnia modele do bezpłatnego pobierania. Metadane WFS wskazują
`Fees: Brak ograniczeń`, `AccessConstraints: Brak ograniczeń`. Nie oznaczamy tych
danych jako CC0. Zachowujemy identyfikację źródła, autora zbioru, datę i informacje
o przekształceniach.

Zmiany w projekcie: przesunięcie układu EPSG:2177 do lokalnego początku,
zamiana osi na układ Godota, usunięcie zdegenerowanych powierzchni,
uproszczenie dalekich modeli i kolizji, mipmapy i kompresja/downsampling tekstur.
Pakiet offline dodatkowo przeszedł filtr małych, odłączonych fragmentów skanu;
indeksy usuniętych powierzchni są zapisane w `assets/city/*/cleanup.json`.
Fotografie zachowują zastane oświetlenie z dnia nalotu. W wybranych miejscach
usunięto pojazdy zapisane w siatce, odtworzono nawierzchnię, UV i kolizję.
Lista zmian i kopii źródłowych: `assets/city/*/street-repair.json`.
Przy fontannie na Rynku fragment zasłoniętego bruku zrekonstruowano narzędziem
OpenAI imagegen, na podstawie zdjęcia tego samego miejsca. To rekonstrukcja
do gry, a nie nowy pomiar geodezyjny. Plik, prompt i pochodzenie:
`data/processed/texture-reconstructions.json`. Oryginalne bloki atlasu wokół
tego fragmentu zachowano; nową fotografię dołączono do strumieniowanego atlasu.
Źródłowe adresy i sumy kontrolne plików offline: `assets/city/*/meta.json`.
Pełny katalog nalotu: `data/processed/city-catalog.json`.

Dalekie tło korzysta również z [ortofotomapy GUGiK](https://www.geoportal.gov.pl/pl/dane/ortofotomapa-orto/),
warstwa `Raster` usługi WMS StandardResolution. Pobrano 18.10.2026,
obszar 8192 × 8192 m wokół początku świata, 4096 × 4096 pikseli.
Adres zapytania i SHA-256: `data/processed/orthophoto.json`. To bieżąca mozaika
WMS; data wykonania zdjęć poszczególnych arkuszy nie została ustalona.
Obraz jest płaskim tłem widokowym pod siatką 3D, bez kolizji.

## Nazwy ulic i mapa

© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).
Baza danych na [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
Początkowy obszar pobrano z [Overpass API](https://overpass-api.de/).
Pełny zestaw ulic rozszerzono 18.10.2026 z wyciągu
[Geofabrik — Dolnośląskie](https://download.geofabrik.de/europe/poland/dolnoslaskie.html),
stan danych `2026-10-17T20:20:51Z`.
Przetworzona baza dróg `data/processed/roads.json` pozostaje na ODbL 1.0.
Zmiany: wybór 19 873 nazwanych odcinków ulic i ciągów pieszych we Wrocławiu
i okolicach, przeliczenie współrzędnych na lokalne metry oraz indeks przestrzenny.
Obrysy budynków i obiektów ulicznych służą też do ochrony zabudowy przy
przygotowywaniu poprawek skanu.

## Fotograficzne materiały powierzchni

Poly Haven, CC0: [Asphalt 02](https://polyhaven.com/a/asphalt_02),
[Cobblestone Floor 08](https://polyhaven.com/a/cobblestone_floor_08),
[Roof Tiles 14](https://polyhaven.com/a/roof_tiles_14) — Rob Tuytel.
Pobrano 18.10.2026: mapy koloru, normalnych OpenGL i szorstkości 1K.
To ogólne materiały referencyjne, nie zdjęcia konkretnych wrocławskich ulic.
Są nakładane we współrzędnych metrycznych; nie zmieniają geometrii ani kolizji.
Dokładne adresy, autorzy i SHA-256: `data/processed/clean-materials.json`.

## Samochód

BMW demo: **Mike Pan i Morgan McGuire**, CC0 / Public Domain zgodnie z metadanymi
[McGuire Computer Graphics Archive](https://casual-effects.com/g3d/data10/index.html).
[Metadane konkretnego modelu](https://casual-effects.com/g3d/data10/research/model/bmw/info.js).

Zmiany: konwersja do glTF, rzeczywista skala, materiały PBR, kolor nadwozia,
usunięcie nakładającej się powłoki wewnętrznej i utworzenie osi obrotu kół.
W kabinie dodano uproszczoną, animowaną kierownicę i wskaźniki.
Projekt nie jest produktem ani promocją producenta samochodu.

## Niebo

**Kloofendal 48d Partly Cloudy (Pure Sky)** — Greg Zaal, Jarod Guest (edycja nieba),
[Poly Haven](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky),
[CC0](https://polyhaven.com/license), plik HDR 2K.

## Silnik i narzędzia

- [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/),
  [licencja MIT i informacje o składnikach](https://godotengine.org/license/).
- Blender 4.5.9 LTS do przygotowania modelu samochodu.
- meshoptimizer — Arseny Kapoulkine i współautorzy, MIT.
- fast-simplification, trimesh, NumPy, pyproj, Pillow, requests, Shapely, pyosmium
  i OpenCV do przygotowania i kontroli danych.
- Pomocniczy detektor offline: [EdgeFirst / VisDrone YOLO11](https://huggingface.co/EdgeFirst/visdrone-yolo11-det),
  model YOLO11m ONNX, licencja modelu AGPL-3.0 według karty repozytorium.
  Służy wyłącznie do wyszukiwania kandydatów do ręcznej kontroli; model i
  biblioteki wnioskowania nie są dołączone do aplikacji gry.

## Fonty i dźwięk

DejaVu Sans / DejaVu Sans Bold: zespół DejaVu, pochodne Bitstream Vera.
Pełne informacje licencyjne: `assets/fonts/LICENSE.txt`.

Dźwięk kroków, zapętlony syntetyczny silnik i tło dźwiękowe zostały wygenerowane
proceduralnie dla tego projektu. Nie są nagraniami terenowymi Wrocławia ani
nagraniem konkretnego modelu samochodu.

Postać TPP, animacje, uogólnione nasypy, pomosty, podpory i barierki: geometria
proceduralna projektu. Nie są skanami ani dokładnymi modelami konkretnych osób
i konstrukcji. Narzędzia: `clean_structures.py`, `avatar.gd`.

### Mosiężna — przejazd przez blok, korekta 0.5.2

- [OSM: przejazd 322187218](https://www.openstreetmap.org/way/322187218).
- [Mmaciek, 25.10.2009, fasada Mosiężna 11–15](https://fotopolska.eu/81855,foto.html).
- [Mmaciek, 29.12.2007, brama od strony dziedzińca](https://fotopolska.eu/83301,foto.html).
- [Wacław Grabkowski, 11.01.2025, widok ulicy](https://fotopolska.eu/2625859,foto.html).

Fotografie oglądano jako odniesienie przestrzenne; nie są kopiowane do tekstur
ani eksportów. Street View nie udało się otworzyć — w sesji nie była dostępna
przeglądarka. Położenie bramy opiera się na OSM i zdjęciach, a pojedynczy wjazd
potwierdził użytkownik. Wymiary i cztery domknięcia metalowym ogrodzeniem są
autorskim przybliżeniem, zgodnym z prośbą o brak dodatkowych wjazdów.

### Fontanna Zdrój — model 0.5.2

- [Biuletyn miejski 46/2024](https://www.wroclaw.pl/beta2/files/dokumenty/691775/biuletyn-wroclawpl-46%28207%292024.pdf): niecka 22,5 × 2,3 m, 29 tafli i 222 dysze rzeczywistego obiektu.
- [Wrocław.pl — remont i fotografie fontanny](https://www.wroclaw.pl/dla-mieszkanca/remont-fontanny-zdroj-plac-golebi-rynek): zdjęcia Oleksandra Poliakovsky'ego, trójwarstwowe szkło 3 × 12 mm.
- [ZDiUM — wymiana szklanych bloków](https://www.zdium.wroc.pl/drugi-etap-wymiana-szklanych-blokow-w-fontannie-na-placu-golebim/).
- Lokalizacja i obrys w mapie: OSM, obiekt 277426784, © OpenStreetMap contributors, ODbL.

Fotografie służą wyłącznie jako odniesienie kształtu i materiałów, nie są
pakowane z grą. Niecka, tafle, kamienie i proceduralne shadery to autorski model
przybliżony. Zamiast dokładnego układu 222 dysz zastosowano 72 uproszczone
strumienie. Przedstawiono działającą fontannę, bez prac remontowych.

### Materiały otoczenia questów — 0.6.0

Próbki PBR pobrano z [Poly Haven, CC0](https://polyhaven.com/license):

- [grey_plaster_03](https://polyhaven.com/a/grey_plaster_03) — Rob Tuytel.
- [concrete_wall_006](https://polyhaven.com/a/concrete_wall_006) — Dario Barresi, Charlotte Baglioni.
- [granite_tile_03](https://polyhaven.com/a/granite_tile_03) — Charlotte Baglioni.
- [brick_wall_003](https://polyhaven.com/a/brick_wall_003) — Rob Tuytel, Dimitrios Savva.
- [gravel_floor_02](https://polyhaven.com/a/gravel_floor_02) — Jenelle van Heerden, Dimitrios Savva.

27 map koloru, normalnych i szorstkości; 1K/2K, żwir tylko 1K. Adresy plików,
autorzy, skala źródłowa oraz MD5/SHA-256 są zapisane w
`data/processed/neighborhood-materials.json`. Pobieranie odtwarza
`tools/fetch_neighborhood_materials.py`. Okna, ramy, szkło i podziały ścian
są proceduralnym opracowaniem projektu. Bryły pochodzą z OSM (ODbL).

Odniesienia oglądane przy doborze charakteru materiałów, bez kopiowania
fotografii do tekstur lub eksportu:

- [PWr — osiedle Wittiga](https://drugidom.pwr.edu.pl/akademiki/osiedle-wittiga) oraz
  [miejska galeria akademików](https://www.wroclaw.pl/akademicki-wroclaw/galeria/akademiki-wroclaw-domy-studenckie,p,3):
  jasne elewacje, rytm okien, żółte dolne kondygnacje i czerwone ramy.
- [Hala Stulecia — Pergola](https://halastulecia.pl/zwiedzanie/pergola/):
  szorstki beton i jasne alejki. Kolumnada pozostaje uproszczona.
- [Radio Wrocław — skwer po 14 latach, 2024](https://www.radiowroclaw.pl/articles/view/143501/Jak-wyglada-miejsce-legendarnej-Libacji-na-skwerku-Po-14-latach-odnalezlismy-skwer-w-centrum-Wroclawia):
  pastelowe kamienice wokół Trzebnickiej i św. Wincentego.
- [Sky Tower — opis obiektu](https://www.skytower.pl/o-skytower/) i tagi OSM:
  przeszklone części B2/B3 oraz kamienny charakter podstawy.
- [Urbanity — Krupnicza 6–8](https://www.urbanity.pl/dolnoslaskie/wroclaw/krupnicza-68,b19680):
  materiał projektowy z wizualizacją przebudowy, **nie zdjęcie stanu obecnego**.
  Zastosowano uproszczone pionowe podziały i witryny. Nie odtworzono wnętrza
  historycznego Beate Uhse ani nie uznano wizualizacji za aktualną fotografię.
- [Wrocław.pl — Jagodno, krasnale i kolejka](https://www.wroclaw.pl/dla-mieszkanca/jagodno-krasnale-kolejka-wyborcow):
  punkt Jagodzińska 15 i kontekst zabudowy. Fotografie nie pokazują każdej
  elewacji; biało-szara paleta sąsiedztwa jest przybliżeniem.

## Punkty orientacyjne i lokalne tekstury

Geometria korzysta z danych © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)
na licencji ODbL 1.0, z wyciągu Geofabrik z 17 października 2026 r.
Dane budynków, części dachów i lokalizacje rzeźb przeliczono do układu projektu.
Wysokości bez pomiarów, część detali i układ otworów są przybliżone.

[Street View przy fontannie Zdrój](https://www.google.com/maps/@51.110443,17.0308345,3a,75y,110.83h,90t/data=!3m4!1e1!3m2!1s7kGSl6Ewl61OIR66aDmWMg!2e0)
oraz poniższe fotografie posłużyły jako odniesienie wizualne. W grze wykorzystano
wygenerowane atlasy okien, materiały proceduralne i próbki CC0 opisane wyżej.
Pakiet nie zawiera zdjęć z Google ani zdjęć z wymienionych stron.

- [Kolegiata Świętego Krzyża](https://www.wroclaw.pl/dla-mieszkanca/kolegiata-pw-swietego-krzyza-na-ostrowie-tumskim-gotowy-nowy-dach-polnocnej-wiezy), [UWr](https://uwr.edu.pl/uwr-zmieniamy-sie/konserwacja-auli-leopoldynskiej/historia-i-wystroj/) i [widok Uniwersytetu znad Odry](https://commons.wikimedia.org/wiki/File:Wroclaw_-_Uniwersytet_Wroclawski_o_poranku.jpg).
- [Hala Targowa](https://www.wroclaw.pl/dla-mieszkanca/zjawiskowa-hala-targowa-w-detalach-architektoniczna-perelka-wroclawia-zdjecia), [gmach Muzeum Narodowego](https://mnwr.pl/oddzialy/muzeum-narodowe/historia/) i [rotunda Panoramy](https://mnwr.pl/wroclawska-rotunda-panoramy-raclawickiej/).
- [Dworzec Świebodzki](https://www.wroclaw.pl/dla-mieszkanca/dworzec-swiebodzki-w-przepieknym-detalu-zobacz-zdjecia-architektonicznej-perelki-wroclawia) i [wejście do A2 przy Góralskiej w 2019 roku](https://fotopolska.eu/1503292,wroclaw-ul-goralska-goralska-5,zdjecie.html).
- [Krzesło Tadeusza Kantora](https://commons.wikimedia.org/wiki/File:Krzes%C5%82o_ul._Rze%C5%BAnicza.jpg) i [Pociąg do nieba Andrzeja Jarodzkiego](https://commons.wikimedia.org/wiki/File:2017_Poci%C4%85g_do_nieba_we_Wroc%C5%82awiu.jpg).
- [Kredka i Ołówek](https://www.wroclaw.pl/dla-mieszkanca/akademiki-kredka-olowek-domy-studenckie-uniwersytet-wroclawski), [Wittigowo](https://przewodnik.pwr.edu.pl/pl/obiekt/104/opis-obiektu/1041) i [Pasaż Grunwaldzki](https://lbit.pl/wp-content/uploads/2020/08/l-bit-katalog-layout-small.pdf#page=23).
- [Sedesowce](https://commons.wikimedia.org/wiki/Category:Manhattan_estate,_Wroc%C5%82aw) i [wiaty ronda Reagana](https://www.wroclaw.pl/zielony-wroclaw/bambus-trawy-ozdobne-bluszcz-rondo-reagana-zielone-przystanki).
- [Hala Stulecia](https://commons.wikimedia.org/wiki/File:Wroclaw_-_Hala_Stulecia_03a.jpg), [Iglica](https://halastulecia.pl/zwiedzanie/iglica/) i [Afrykarium](https://architektura.muratorplus.pl/realizacje/afrykarium-we-wroclawskim-zoo-aa-iqSo-NvR8-kSky.html).


## Piłsudskiego, Renoma i Wrocław Główny

Układ jezdni, szyn, części budynków, drzew i lamp wykorzystuje ten sam wyciąg OSM.
[Materiały miejskie o Piłsudskiego](https://www.wroclaw.pl/przedsiebiorczy-wroclaw/projekt-zmian-ulicy-pilsudskiego-program-brg),
[Renoma](https://renoma-wroclaw.pl/o-renomie/),
[Hotel Europejski](https://europejskiwroclaw.pl/lokalizacja/) i
[Grand](https://www.wroclaw.pl/przedsiebiorczy-wroclaw/grand-hotel-wroclaw-mvenpick-otwarcie-2025-zdjecia)
pomogły zidentyfikować zabudowę i dobrać detale.

[Informacje PKP o Wrocławiu Głównym](https://www.pkp.pl/pl/dworce/wroclaw-glowny-informacje-dla-podroznych)
posłużyły do ustalenia pojemności parkingu pod placem Dworcowym.
Na poziomie −1 wyznaczono 217 miejsc. Położenie wjazdów oparto na mapie.
Łuki ramp, przejście dla pieszych, układ sali i oznakowanie zaprojektowano do gry.
