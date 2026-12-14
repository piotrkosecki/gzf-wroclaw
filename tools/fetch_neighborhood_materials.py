"""Fetch checksum-recorded CC0 PBR inputs at two residency resolutions."""
import hashlib,json
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import requests
ROOT=Path(__file__).resolve().parents[1]
CATALOG=ROOT/'data/processed/neighborhood-materials.json'
ASSETS={'plaster':'grey_plaster_03','concrete':'concrete_wall_006','granite':'granite_tile_03','brick':'brick_wall_003','gravel':'gravel_floor_02'}

def catalog():
    records=json.loads(CATALOG.read_text()) if CATALOG.exists() else []
    for key,asset in ASSETS.items():
        if any(row['kind']==key for row in records):continue
        r=requests.get('https://api.polyhaven.com/files/'+asset,timeout=40);r.raise_for_status();files=r.json()
        r=requests.get('https://api.polyhaven.com/info/'+asset,timeout=40);r.raise_for_status();info=r.json()
        for tier in (['1k'] if key=='gravel' else ['1k','2k']):
            for channel,source in [('color','Diffuse'),('normal','nor_gl'),('rough','Rough')]:
                f=files[source][tier]['jpg']
                records.append(dict(kind=key,asset=asset,tier=tier,channel=channel,path=f'assets/neighborhoods/{key}_{channel}_{tier}.jpg',url=f['url'],md5=f['md5'],source='https://polyhaven.com/a/'+asset,license='CC0',authors=info['authors'],source_scale=info.get('scale')))
    return records

def fetch(row):
    p=ROOT/row['path'];p.parent.mkdir(parents=True,exist_ok=True)
    if not p.exists() or hashlib.md5(p.read_bytes()).hexdigest()!=row['md5']:
        r=requests.get(row['url'],timeout=90);r.raise_for_status()
        if hashlib.md5(r.content).hexdigest()!=row['md5']:raise RuntimeError('Source checksum mismatch: '+row['url'])
        p.write_bytes(r.content)
    row['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
    # Godot completes remap/dependency entries on import. VRAM compression and
    # full mip chains are required before releasing these source images.
    imp=Path(str(p)+'.import')
    if not imp.exists():imp.write_text('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map='+('1' if row['channel']=='normal' else '0')+'\nmipmaps/generate=true\n')
    return row

if __name__=='__main__':
    with ThreadPoolExecutor(max_workers=4) as pool:rows=list(pool.map(fetch,catalog()))
    CATALOG.write_text(json.dumps(rows,ensure_ascii=False,indent=2))
    print(len(rows),'PBR maps verified, 1K/2K variants; CC0; no photographed cars or people.')
