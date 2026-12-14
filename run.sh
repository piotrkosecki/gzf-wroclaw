#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
if [[ "$(uname -s)" == "Linux" && -x builds/linux/GZF-Wroclaw.x86_64 ]]; then
  exec builds/linux/GZF-Wroclaw.x86_64 "$@"
fi
if [[ "$(uname -s)" == "Darwin" && -d "builds/macos/GZF- Wrocław.app" ]]; then
  exec "builds/macos/GZF- Wrocław.app/Contents/MacOS/GZF- Wrocław" "$@"
fi
if [[ -x .tools/Godot_v4.7.2-stable_linux.x86_64 ]]; then
  exec .tools/Godot_v4.7.2-stable_linux.x86_64 --path . "$@"
fi
if command -v godot >/dev/null 2>&1; then exec godot --path . "$@"; fi
if command -v godot4 >/dev/null 2>&1; then exec godot4 --path . "$@"; fi
printf '%s\n' 'Zainstaluj Godot 4.7.2 i otwórz project.godot: https://godotengine.org/download/archive/4.7.2-stable/'
exit 1
