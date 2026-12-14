"""Reproduce the photographic material inputs from the recorded source URLs."""
import hashlib,json
from pathlib import Path
import requests
ROOT=Path(__file__).resolve().parents[1]
for item in json.loads((ROOT/'data/processed/clean-materials.json').read_text()):
    target=ROOT/item['path']
    if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest()==item['sha256']:continue
    response=requests.get(item['url'],timeout=90);response.raise_for_status()
    if hashlib.sha256(response.content).hexdigest()!=item['sha256']:raise RuntimeError('Source changed: '+item['url'])
    target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(response.content)
    print(target.relative_to(ROOT))
print('All 9 photographic material maps match the recorded SHA-256 checksums.')
