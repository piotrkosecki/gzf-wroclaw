"""Build standalone, offline release ZIPs from tools/export.sh output. No upload."""
import filecmp
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "builds"
LAUNCHERS = {
    "macOS": ["Start-macOS.command", "Start-Sky-Tower.command", "Start-Dworzec.command"],
    "Windows": ["Start-Windows.bat"],
    "Linux": ["Start-Linux.sh"],
}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write_city(target, prefix):
    city = BUILD / "city"
    manifest = json.loads((city / "manifest.json").read_text())
    ids = {tile["id"] for tile in manifest["tiles"]}
    if manifest["geometry_kind"] != "clean" or not ids or len(ids) != len(manifest["tiles"]):
        raise ValueError("Expected the clean city with unique tiles")
    with ZipFile(target, "w", ZIP_DEFLATED, compresslevel=6) as archive:
        archive.write(city / "manifest.json", prefix + "city/manifest.json")
        for idx, name in enumerate(sorted(ids), 1):
            if not re.fullmatch(r"Clean--?\d+_-?\d+", name):
                raise ValueError(name)
            folder = city / name
            # Clean mode in scripts/city.gd always uses low.wmesh at every
            # distance. A ZIP would otherwise store both hard links in full.
            low, high = folder / "low.wmesh", folder / "high.wmesh"
            if not (low.samefile(high) or filecmp.cmp(low, high, shallow=False)):
                raise ValueError(f"{name} has a distinct high-detail mesh")
            for item in ("low.wmesh", "collision.wcol", "high.wtex", "meta.json"):
                archive.write(folder / item, f"{prefix}city/{name}/{item}")
            if idx % 500 == 0:
                print(idx, "/", len(ids), flush=True)


def platform_files(platform):
    if platform == "macOS":
        app, = (BUILD / "macos").glob("GZF-*.app")
        return sorted(f for f in app.rglob("*") if f.is_file() and f.name != ".DS_Store")
    folder = BUILD / platform.lower()
    return [folder / "GZF-Wroclaw.pck", folder / ("GZF-Wroclaw.exe" if platform == "Windows" else "GZF-Wroclaw.x86_64")]


def main():
    version = re.search(r'^config/version="([\d.]+)"', (ROOT / "project.godot").read_text(), re.M)[1]
    prefix = f"GZF-Wroclaw-{version}/"
    out = BUILD / "releases" / f"gzf-wroclaw-{version}"
    out.mkdir(parents=True, exist_ok=True)
    readme = (BUILD / "README.md").read_text()
    if version not in readme.splitlines()[0]:
        raise ValueError("Check release version against exported builds")
    for line in (BUILD / "SHA256SUMS").read_text().splitlines():
        expected, file = line.split("  ", 1)
        if digest(BUILD / file) != expected:
            raise ValueError(f"Stale export checksum for {file}")
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        base = Path(tmp) / "city.zip"
        write_city(base, prefix)
        checksums = []
        for platform, launchers in LAUNCHERS.items():
            dest = Path(tmp) / f"GZF-Wroclaw-{version}-{platform}.zip"
            shutil.copyfile(base, dest)
            binaries = platform_files(platform)
            with ZipFile(dest, "a", ZIP_DEFLATED, compresslevel=6) as archive:
                for file in binaries + [BUILD / s for s in [*launchers, "CREDITS.md", "LICENSE-fonts.txt"]]:
                    archive.write(file, prefix + file.relative_to(BUILD).as_posix())
                archive.write(ROOT / "LICENSE", prefix + "LICENSE")
                sums = "".join(f"{digest(p)}  {p.relative_to(BUILD).as_posix()}\n" for p in binaries)
                archive.writestr(prefix + "SHA256SUMS", sums)
                intro = (f"GZF: Wrocław   /   {platform}\n\n"
                         f"Rozpakuj cały ZIP. Uruchom {launchers[0]} z rozpakowanego folderu.\n"
                         "Zachowaj folder city obok pliku startowego. Gra działa offline.\n"
                         "Enter rozpoczyna grę. F7 pokazuje kolejne miejsca, a Esc przywraca sterowanie.\n\n")
                guide = readme.replace("Uruchom `Start-Linux.sh`, `Start-Windows.bat` lub `Start-macOS.command`.",
                                       f"Uruchom `{launchers[0]}`.")
                archive.writestr(prefix + "README.txt", intro + guide)
            if dest.stat().st_size >= 2**31:
                raise ValueError(f"{dest.name} exceeds the GitHub Releases per-file limit")
            with ZipFile(dest) as archive:
                bad = archive.testzip()
                if bad:
                    raise ValueError(f"Invalid CRC in {bad}")
            checksums.append(f"{digest(dest)}  {dest.name}\n")
            print(dest.name, dest.stat().st_size, "bytes, CRC OK", flush=True)
        (Path(tmp) / "SHA256SUMS").write_text("".join(checksums))
        for file in [*Path(tmp).glob("GZF-Wroclaw-*.zip"), Path(tmp) / "SHA256SUMS"]:
            file.replace(out / file.name)


if __name__ == "__main__":
    main()
