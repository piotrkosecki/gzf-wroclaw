#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
engine="${GODOT_BIN:-godot}"
if [[ -z "${GODOT_BIN:-}" && -x .tools/Godot_v4.7.2-stable_linux.x86_64 ]]; then
  engine=.tools/Godot_v4.7.2-stable_linux.x86_64
fi
if [[ ! -s assets/city-clean/manifest.json ]]; then
  echo 'Najpierw uruchom python3 tools/setup_city.py' >&2
  exit 1
fi
mkdir -p builds/linux builds/windows builds/macos
"$engine" --headless --path . --editor --import
"$engine" --headless --path . --export-release Linux builds/linux/GZF-Wroclaw.x86_64
"$engine" --headless --path . --export-release Windows builds/windows/GZF-Wroclaw.exe
"$engine" --headless --path . --export-release macOS builds/macos/GZF-Wroclaw.zip
unzip -qo builds/macos/GZF-Wroclaw.zip -d builds/macos
# Link regular files locally without duplicating several GB. When this directory
# is copied to another disk/OS, the files copy normally; there are no symlinks.
python3 tools/package_city.py
cp CREDITS.md LICENSE builds/
cp docs/RELEASE-README.md builds/README.md
cp tools/launchers/* builds/
chmod +x builds/Start-Linux.sh builds/Start-macOS.command builds/Start-Dworzec.command builds/Start-Sky-Tower.command
cp assets/fonts/LICENSE.txt builds/LICENSE-fonts.txt
python3 tools/checksum_builds.py
