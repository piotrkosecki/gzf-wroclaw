#!/usr/bin/env python3
"""Install the public city data for a source checkout, using Python's standard library."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
from urllib.request import urlopen
from zipfile import ZipFile, BadZipFile

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://github.com/piotrkosecki/gzf-wroclaw/releases/download/v0.6.0/"
PREFIX = "GZF-Wroclaw-0.6.0/city/"
CITY = {
    "Linux": "a1efd7bd51b876a4dceb14e39d507279451d2b4c67418734deaaa0c98f006ff3",
    "Windows": "13198316ee78686165c61f381f9ce120ab6f7427b91f9516f1b8215783fc5a8f",
    "macOS": "5b4ee9181b4bf325341c69d78344abef51cca829f543eed5b036ea67e7b4c387",
}
INPUTS = "ae70043d52e5ee3a5268ac5b4a8f6712b7698bf3a0425325c801696b608a7d26"
SOURCE_FILES = ("clean-features", "street-features", "world-roads", "crossings",
                "barriers", "osm-extract-provenance")


def download(name, path):
    print(f"Pobieranie {name}", flush=True)
    with urlopen(BASE + name, timeout=120) as response, path.open("xb") as target:
        count = 0
        while block := response.read(1024 * 1024):
            target.write(block)
            count += 1
            if count % 128 == 0:
                print(f"{count} MiB", flush=True)


def extract(archive, member, dest):
    with archive.open(member) as src, dest.open("xb") as out:
        shutil.copyfileobj(src, out, length=1024 * 1024)


def install_city(archive, folder):
    extract(archive, PREFIX + "manifest.json", folder / "manifest.json")
    data = json.loads((folder / "manifest.json").read_bytes())
    if data["geometry_kind"] != "clean" or len(data["tiles"]) != 5143:
        raise ValueError("Nieoczekiwany manifest mapy.")
    for i, tile in enumerate(data["tiles"], 1):
        name = tile["id"]
        if not re.fullmatch(r"Clean--?\d+_-?\d+", name):
            raise ValueError(f"Błędna nazwa fragmentu {name!r}")
        subdir = folder / name
        subdir.mkdir()
        for file in ("low.wmesh", "collision.wcol", "high.wtex", "meta.json"):
            extract(archive, f"{PREFIX}{name}/{file}", subdir / file)
        # v0.6.0 ships one mesh per tile. The build tools expect both names.
        try:
            (subdir / "high.wmesh").hardlink_to(subdir / "low.wmesh")
        except OSError:
            shutil.copyfile(subdir / "low.wmesh", subdir / "high.wmesh")
        if i % 1000 == 0:
            print(f"{i} / 5143", flush=True)
    shutil.copyfile(subdir / "high.wtex", folder / "palette.wtex")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Użyj lokalnego ZIP-a wydania 0.6.0")
    parser.add_argument("--inputs", action="store_true", help="Pobierz dane generatora zamiast gotowej geometrii")
    args = parser.parse_args()
    dest = ROOT / ("data/source" if args.inputs else "assets/city-clean")
    if dest.exists():
        if args.inputs:
            complete = all((dest / (name + ".json")).is_file() for name in SOURCE_FILES)
        else:
            complete = (dest / "manifest.json").is_file()
        if not complete:
            raise ValueError(f"Katalog {dest} już istnieje i nie zawiera wymaganych danych. Zachowano jego zawartość.")
        print(f"Dane już istnieją w {dest}. Pozostawiono je bez zmian.")
        return
    name = "GZF-Wroclaw-0.6.0-" + ("map-sources.zip" if args.inputs else "Linux.zip")
    with tempfile.TemporaryDirectory(prefix=".gzf-", dir=dest.parent) as tmp:
        path = args.archive
        if path is None:
            path = Path(tmp) / name
            download(name, path)
        print("Sprawdzanie SHA-256…", flush=True)
        with path.open("rb") as file:
            digest = hashlib.file_digest(file, "sha256").hexdigest()
            if digest not in ((INPUTS,) if args.inputs else CITY.values()):
                raise ValueError("Suma SHA-256 nie zgadza się z wydaniem 0.6.0. Sprawdź typ i wersję archiwum.")
            file.seek(0)
            folder = Path(tmp) / "ready"
            folder.mkdir()
            (folder / ".gdignore").touch()
            with ZipFile(file) as archive:
                if args.inputs:
                    for key in SOURCE_FILES:
                        extract(archive, f"data/source/{key}.json", folder / (key + ".json"))
                    extract(archive, "MAPA.md", folder / "MAPA.md")
                else:
                    install_city(archive, folder)
            folder.rename(dest)
    print(f"Gotowe. Dane są w {dest}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, BadZipFile) as error:
        sys.exit(f"Instalacja przerwana. {error}")
