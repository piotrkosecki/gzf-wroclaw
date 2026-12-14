"""Share one offline city package between the three native platform builds."""
from pathlib import Path
import os
import shutil

root = Path(__file__).resolve().parents[1]
src = root/'assets/city-clean'
dst = root/'builds/city'
# Remove only obsolete distribution tile copies; retain all source scans.
if dst.exists():
    for child in dst.iterdir():
        if child.is_dir() and child.name.startswith('Tile-'):
            shutil.rmtree(child)
for path in src.rglob('*'):
    if path.is_file() and not path.name.endswith('.part'):
        target = dst/path.relative_to(src)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            if target.stat().st_ino == path.stat().st_ino:
                continue
            target.unlink()
        try: os.link(path, target)
        except OSError: shutil.copy2(path, target)
print(f'Offline city ready: {dst}')
