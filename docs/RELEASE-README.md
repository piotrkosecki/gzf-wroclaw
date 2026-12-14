# GZF: Wrocław — 0.6.0

Grube Zajumanie Fury

Natywna gra: spacer TPP i jeden samochód. Czysta baza obejmuje cały obszar miasta,
5143 fragmenty, bez pojazdów i robót utrwalonych w skanie.
To uproszczony model, nie ukończony fotorealizm. Wysokości i dachy części
budynków są szacowane. Wszystkie potrzebne dane są w pakiecie offline.

Obejrzyj 35 widoków miasta. Wciśnij Enter, a następnie F7 albo Shift + F7.
Esc wraca do gracza. F1 przełącza licznik FPS i wykres czasu klatek.
Pomarańczowe znaczniki wskazują klatki dłuższe niż 33,3 ms.
F4 wyświetla pamięć, czas przygotowania fragmentów miasta i liczbę wywołań rysowania.
Można zacząć grę w wybranym miejscu, np. `-- --start-neighborhood=teki`.
Inne punkty to `rynek`, `ostrow`, `sky-tower`, `krupnicza`, `grunwaldzki`, `kredka`,
`zoo`, `pergola`, `a2`, `swiebodzki`, `panorama`, `pociag`, `libacja`, `jagodno`,
`pilsudskiego`, `renoma` oraz `dworzec`.

Tekstury 1K/2K są ładowane w pobliżu i zwalniane po oddaleniu. F4 pokazuje
ich pamięć. Limity to 48 MiB tekstur i 8 MiB siatek; jedna paczka w trakcie
wczytywania może dodać około 10,7 MiB. Misje nie są jeszcze zaimplementowane.

Uruchom `Start-Linux.sh`, `Start-Windows.bat` lub `Start-macOS.command`.
Przy przenoszeniu zachowaj katalog platformy i wspólny katalog `city`.
Na macOS sprawdzono grę na M1 Max z Metal. Przebudowano też wydania Linux i Windows.
macOS: aplikacja uniwersalna, podpis ad hoc, bez notaryzacji Apple.

Krawężniki mają 12 cm, a obniżone przejścia i wjazdy 2 cm. Skrzyżowania
mają połączony asfalt; kładki i nasypy nie podnoszą jezdni Legnickiej.
Podjazdy mają nasypy; mosty i wiadukty pomosty, podpory oraz barierki.
Płoty, mury i słupki korzystają z położeń zapisanych w OSM.
Auto: do 180 km/h; licznik oparty na rzeczywistym ruchu w metrach.

Nowe wnętrza: Pasaż Grunwaldzki, Galeria Dominikańska, Renoma, Wroclavia,
Nowy Targ, Sky Tower, Wrocław Główny i Aleja Bielany. Są też dwa tunele
samochodowe i trzy przejścia piesze przy placu Dominikańskim. Można wjechać,
przejść między poziomami i wysiąść; parkingi pozostają puste. Wnętrza mają
uproszczony układ i umowną numerację poziomów. Mapa M pokazuje wejścia.

Skrót `Start-Sky-Tower.command` na Macu prowadzi pod bramę apartamentów +3.
Pozostałe wjazdy to galeria −1 przy Wielkiej i biura −2 przy rondzie Havla.
Numery są na mapie M. Między piętrami pod ziemią prowadzi oznaczona rampa.
Na wszystkich platformach dojazdy wybierzesz za pomocą
`-- --start-site=sky-tower/apartamenty`, `-- --start-site=sky-tower/wielka`
lub `-- --start-site=sky-tower/gwiazdzista`.

Na Macu otwórz `Start-Dworzec.command`, aby zacząć przy zjeździe pod plac
Dworcowy. Na każdej platformie możesz użyć `-- --start-site=wroclaw-glowny`.
Naciśnij E i ruszaj w dół. Strzałki prowadzą do wyjazdu w stronę Piłsudskiego.
Klawisz V przełącza widok z kabiny i zza samochodu.
Start na Mosiężnej: `-- --start-site=mosiezna`.
Osiedle Mosiężna 3–35 ma jeden wjazd przez blok nr 11, solidny strop nad
przejazdem oraz metalowe ogrodzenia zamykające boczne szczeliny.
Fontanna Zdrój na Rynku ma płytką nieckę, granitowe obrzeże, 29 szklanych
tafli i animowaną wodę. Dno zamyka wcześniejsze głębokie wycięcie w placu.
Model z kolizją ładuje się lokalnie i znika po oddaleniu od Rynku.
Poprawione tunele przy Dominikańskiej mają dojazdy po łuku; stropy i rampy
mają grubość oraz spody. Kamery TPP i auta uwzględniają stropy między poziomami.

Inne identyfikatory: grunwaldzki, dominikanska, renoma, wroclavia, nowy-targ,
aleja-bielany. Wszystkie miejsca są także dostępne dojazdem od Rynku.

WASD i mysz — spacer TPP; Shift — bieg; Spacja — skok / hamulec ręczny;
E — samochód; W/S — gaz/hamulec/cofanie; V — kamera; L — światła;
M — mapa; R — powrót; Esc — pauza.
F3 — jakość; F4 — pamięć; F5 — proste materiały / materiały fotograficzne;
F6 — kamera foto, Q/Z — wysokość; F2 — HUD; F11 — pełny ekran; F12 — zdjęcie.

Fotograficzne próbki asfaltu, bruku i dachówki nie są fotografiami konkretnych
wrocławskich elewacji. Nie wpływają na kolizje ani płaskość gruntu.
Autorzy i licencje: `CREDITS.md`. Sumy plików wykonywalnych: `SHA256SUMS`.
