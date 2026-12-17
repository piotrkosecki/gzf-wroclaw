[![GZF: Wrocław — Grube Zajumanie Fury](media/gzf-wroclaw.jpg)](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-720p.mp4)

# GZF: Wrocław

**Grube Zajumanie Fury** to gra o zwiedzaniu Wrocławia pieszo i za kierownicą. Zaczynasz na Rynku. Podejdź do auta, wciśnij **E** i spróbuj dojechać na Dworzec Główny bez otwierania mapy. Potem sprawdź, dokąd prowadzą trzy wjazdy do parkingów Sky Tower.

## Gałąź eksperymentalna · Integra v3

[Instrukcja uruchomienia i porównanie obrazów](tools/integra/README.md) · [Kod renderera GZF](tools/integra/gzf_look.rs)

Na tej gałęzi można wyrenderować Wrocław w Integrze z 16 ujęć użytych w filmie. Grywalne wydanie poniżej korzysta z Godota.

## Pobierz grę · 0.6.0

<a href="https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-0.6.0-Windows.zip"><img width="32%" src="media/windows.svg" alt="Pobierz na Windows, x64, 1,56 GiB"></a> <a href="https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-0.6.0-macOS.zip"><img width="32%" src="media/macos.svg" alt="Pobierz na macOS, Apple Silicon i Intel, 1,58 GiB"></a> <a href="https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-0.6.0-Linux.zip"><img width="32%" src="media/linux.svg" alt="Pobierz na Linux, x86-64, 1,55 GiB"></a>

[Film · Full HD, 60 FPS](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw.mp4) · [Film · 720p](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-720p.mp4) · [Opis wydania](https://github.com/piotrkosecki/gzf-wroclaw/releases/tag/v0.6.0) · [Sumy SHA-256](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/SHA256SUMS)

## Zrób własną wersję

[Pobierz kod źródłowy](https://github.com/piotrkosecki/gzf-wroclaw/archive/refs/heads/main.zip) · [Uruchamianie, przebudowa mapy i eksport](docs/BUILDING.md) · [Dane generatora miasta](https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/GZF-Wroclaw-0.6.0-map-sources.zip)

Możesz zmieniać autorski kod, publikować własne wersje i sprzedawać gry na jego podstawie. Licencja [0BSD](LICENSE) pozwala na to bez obowiązku podawania autora kodu. [Dane OpenStreetMap](https://www.openstreetmap.org/copyright), fonty i inne [materiały zewnętrzne](CREDITS.md) mają własne warunki.

```sh
git clone https://github.com/piotrkosecki/gzf-wroclaw.git
cd gzf-wroclaw
python3 tools/setup_city.py
```

Skrypt wymaga Pythona 3.11 lub nowszego i pobiera mapę z wydania gry. Otwórz `project.godot` w **Godot 4.7.2** i naciśnij **F5**. Jeśli masz już ZIP z grą, możesz [użyć go bez ponownego pobierania](docs/BUILDING.md#gotowa-mapa).

![Widoki z gry. Rynek, Ostrów Tumski, Hala Stulecia, Wrocław Główny, Piłsudskiego i Sky Tower.](media/miasto.jpg)

## Co można zobaczyć?

- **Stare Miasto** · fontanna Zdrój, Nowy Ratusz, Uniwersytet i Hala Targowa
- **Nad Odrą** · Ostrów Tumski, Muzeum Narodowe i Panorama Racławicka
- **W stronę Wielkiej Wyspy** · Sedesowce, rondo Reagana, Kredka i Ołówek, Hala Stulecia i zoo
- **Na południe** · Renoma, Capitol, Dworzec Główny i Sky Tower

Wersja 0.6.0 to grywalny prototyp. Mapa obejmuje całe miasto, a w 18 obszarach znajdziesz więcej detali. Budynki i wnętrza są uproszczone. Na tym etapie po ulicach jeździsz samodzielnie, bez ruchu ulicznego i misji.

## Jak zacząć?

Rozpakuj cały ZIP i zachowaj folder `city` obok pliku startowego. Przygotuj około **13 GB wolnego miejsca** na pobranie i rozpakowanie. Gra działa offline.

| System | Otwórz po rozpakowaniu |
| --- | --- |
| Windows | `Start-Windows.bat` |
| macOS | `Start-macOS.command` |
| Linux | `Start-Linux.sh` |

Wydanie testowe na macOS ma podpis ad hoc i nie przeszło notaryzacji Apple. [System może zatrzymać pierwsze uruchomienie](https://support.apple.com/pl-pl/102445).

Po uruchomieniu naciśnij **Enter**.

| Klawisze | Działanie |
| --- | --- |
| **WASD**, mysz, **Shift** | Ruch, obrót kamery i bieg |
| **E** | Wsiadanie lub wysiadanie przy zatrzymanym aucie |
| **W**, **S**, **Spacja** | Gaz, hamowanie lub cofanie, hamulec ręczny |
| **V**, **L** | Zmiana kamery w aucie i światła |
| **M**, **R** | Mapa i powrót na start |
| **F7**, **Shift + F7**, **Esc** | Przeglądanie 35 widoków miasta i powrót do gry |
| **F6**, **F12** | Swobodna kamera i zrzut ekranu |
| **F1**, **F3** | Wykres czasu klatek i zmiana jakości grafiki |

## Co poprawić?

Znasz miejsce, które warto dodać? [Podaj nazwę ulicy lub skrzyżowania](https://github.com/piotrkosecki/gzf-wroclaw/issues/new). Przy zgłoszeniu błędu dołącz system, model karty graficznej i zrzut ekranu z włączonym wykresem **F1**.

Dane mapy © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. [Źródła i autorzy](CREDITS.md).
