"""Prepare the GZF adapter in a dedicated, pinned Integra checkout."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
WORK = HERE.parents[1] / ".tools/integra"
ENGINE = WORK / "engine"
PIN = "8c3d709b8e84e533510679c1507e445fe6ca0b46"
PATCH = HERE / "renderer.patch"
SHADER = "crates/render/src/shaders/static_mesh.wgsl"


def git(*args):
    return subprocess.check_output(["git", "-C", ENGINE, *args], text=True)


def checkout(source):
    if not ENGINE.exists():
        ENGINE.mkdir()
        git("init", "--quiet")
    if not (ENGINE / ".git").is_dir():
        sys.exit(f"Expected a dedicated Git checkout in {ENGINE}")
    if not (ENGINE / ".git/gzf-base").exists():
        if git("status", "--porcelain"):
            sys.exit(f"Refusing to overwrite an existing checkout in {ENGINE}")
        git("fetch", "--depth=1", "--no-tags", source, PIN)
        git("checkout", "--detach", PIN)
        (ENGINE / ".git/gzf-base").write_text(PIN)
    if git("rev-parse", "HEAD").strip() != PIN:
        sys.exit("Unexpected Integra revision")
    stamp = ENGINE / ".git/gzf-patch"
    digest = hashlib.sha256(PATCH.read_bytes()).hexdigest()
    if not stamp.exists():
        git("apply", "--check", str(PATCH))
        git("apply", str(PATCH))
        stamp.write_text(digest)
    if stamp.read_text() != digest:
        sys.exit("Patch changed. Move .tools/integra/engine aside and run again.")
    git("apply", "--reverse", "--check", str(PATCH))


def insert(text, start, end, replacement):
    a = text.index(start)
    b = text.index(end, a)
    return text[:a] + replacement.rstrip() + "\n\n" + text[b:]


def write_if_changed(path, data):
    if not path.exists() or path.read_bytes() != data:
        path.write_bytes(data)


def prepare():
    shader = git("show", "HEAD:" + SHADER)
    shader = insert(shader, "@vertex fn vs_textured(", "// The way across a blade", (HERE / "vertex.wgsl").read_text())
    # Use just the generated GZF material functions, without Naga's entry point.
    translated = (WORK / "raw.wgsl").read_text().split("fn main_1(")[0]
    translated = translated.replace("fn ", "@diagnostic(off, derivative_uniformity)\nfn ")
    shader = insert(shader, "@group(1) @binding(3) var scan_base:", "// A tangent-space normal", translated)
    shader = insert(shader, "@fragment\nfn fs_textured(", "// ---- foliage", (HERE / "material.wgsl").read_text())
    write_if_changed(ENGINE / SHADER, shader.encode())
    write_if_changed(ENGINE / "crates/render/examples/gzf_look.rs", (HERE / "gzf_look.rs").read_bytes())
    for name in ("scene.json", "trees.json", "linden.json"):
        shutil.copyfile(HERE / name, WORK / name)


def check():
    cameras = json.loads((WORK / "cameras.json").read_text())
    scenes = json.loads((WORK / "scene.json").read_text())
    trees = json.loads((WORK / "trees.json").read_text())
    if not all((WORK / (name + ".bin")).stat().st_size for name in ("fountain", "station", "renoma")):
        sys.exit("Incomplete export of objects")
    frames = 0
    for shot, scene in zip(cameras, scenes, strict=True):
        if shot["id"] != scene["shot"] or shot["id"] not in trees or shot["start"] != frames:
            sys.exit(f"Inconsistent shot {shot['id']}")
        frames += len(shot["poses"])
        for key in scene["active"]:
            f = WORK / "geometry" / (key + ".dat")
            with f.open("rb") as stream:
                n = int.from_bytes(stream.read(4), "little")
            if not n or f.stat().st_size != 4 + 56 * n:
                sys.exit(f"Invalid facade {key}")
        for key in scene["tiles"]:
            tile = HERE.parents[1] / "assets/city-clean" / key / "low.wmesh"
            if not tile.is_file():
                sys.exit(f"Missing map tile {tile}")
    if len(cameras) != 16 or frames != 2448:
        sys.exit("Expected 16 shots and 2448 frames")
    print(f"Checked {len(cameras)} shots and {frames} frames")


if __name__ == "__main__":
    checkout(sys.argv[1])
    prepare()
    check()
