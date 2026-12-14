"""Record checksums of the distributable native executables and resource packs."""
import hashlib
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'builds'
names = ['linux/GZF-Wroclaw.x86_64', 'linux/GZF-Wroclaw.pck', 'windows/GZF-Wroclaw.exe',
         'windows/GZF-Wroclaw.pck', 'macos/GZF-Wroclaw.zip']
lines = []
for name in names:
    with (root / name).open('rb') as file:
        digest = hashlib.file_digest(file, 'sha256').hexdigest()
    lines.append(f'{digest}  {name}')
(root / 'SHA256SUMS').write_text('\n'.join(lines) + '\n')
