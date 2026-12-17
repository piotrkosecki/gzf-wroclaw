#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root="$(cd ../.. && pwd)"
work="$root/.tools/integra"
engine="$work/engine"
godot="${GODOT:-godot}"
mode="${1:-proof}"
if (( $# )); then shift; fi
case "$mode" in
  proof|record|check) ;;
  *) echo "Use render.sh [proof|record|check] [shot ...]" >&2; exit 2 ;;
esac
if [[ ! -f "$root/assets/city-clean/manifest.json" ]]; then
  echo "Run python3 tools/setup_city.py from the GZF root first." >&2; exit 1
fi
mkdir -p "$work"/{clips,proof,geometry}
if [[ ! -d "$root/.godot/imported" ]]; then
  "$godot" --headless --path "$root" --import
fi
for script in poses signs fountain facades; do
  "$godot" --headless --path "$root" --script "tools/integra/$script.gd"
done
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/target}"
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-5}" CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_DEV_OPT_LEVEL=0 CARGO_PROFILE_DEV_BUILD_OVERRIDE_DEBUG=0
cargo +stable build --locked --manifest-path translate/Cargo.toml
python3 convert.py "$CARGO_TARGET_DIR/debug/gzf-wgsl"
python3 prepare.py "${INTEGRA_REPO:-https://github.com/radarsu/integra.git}"
cargo_args=(--config 'profile.dev.package.integra-render.opt-level=2' --locked -p integra-render --example gzf_look)
if [[ "$(uname -s)" == Darwin ]]; then cargo_args+=(--features wgpu/angle); fi
if [[ "$mode" == check ]]; then
  (cd "$engine" && cargo +stable check "${cargo_args[@]}")
  exit
fi
(cd "$engine" && cargo +stable run "${cargo_args[@]}" -- "$root" "$work" "$mode" "$@")
python3 finish.py "$mode" "$@"
