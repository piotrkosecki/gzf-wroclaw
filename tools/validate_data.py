"""Validate the shipped binary geometry/texture package and source coverage."""
from pathlib import Path
import json
import struct
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
CITY=ROOT/'assets/city'
manifest=json.loads((CITY/'manifest.json').read_text())
failures=[]
triangles=0
rendered_triangles=0
for tile in manifest['tiles']:
    folder=CITY/tile['id']
    try:
        for level in ['high','low']:
            path=folder/f'{level}.wmesh'
            with path.open('rb') as f:
                magic,nv,ni=struct.unpack('<4sII',f.read(12))
            assert magic==b'WMS1' and ni%3==0 and nv>0
            assert path.stat().st_size==12+nv*32+ni*4
            indices=np.memmap(path,dtype='<i4',offset=12+nv*32,mode='r',shape=(ni,))
            assert int(indices.min())>=0 and int(indices.max())<nv
            del indices
            if level=='high':
                assert ni//3==tile['triangles']
                triangles+=tile.get('source_triangles',ni//3)
                rendered_triangles+=ni//3
            texture=folder/f'{level}.wtex'
            with texture.open('rb') as f:
                magic,w,h=struct.unpack('<4sII',f.read(12))
            assert magic==b'WTX1' and w>0 and h>0
            expected=12
            while True:
                expected+=max(1,(w+3)//4)*max(1,(h+3)//4)*8
                if w==1 and h==1:break
                w=max(1,w//2);h=max(1,h//2)
            assert texture.stat().st_size==expected
        col=folder/'collision.wcol'
        with col.open('rb') as f: assert f.read(4)==b'WCL1'
        assert col.stat().st_size==4+tile['collision_triangles']*36
        assert len(tile['sha256'])==64
        assert tile['source'].startswith('https://opendata.geoportal.gov.pl/')
    except Exception as exc:
        failures.append({'tile':tile['id'],'error':repr(exc)})
catalog=json.loads((ROOT/'data/processed/city-catalog.json').read_text())
assert len({t['id'] for t in catalog['tiles']})==30586
catalog_ids={t['id'] for t in catalog['tiles']}
assert all(t['id'] in catalog_ids for t in manifest['tiles'])
result={'offline_tiles':len(manifest['tiles']),'catalog_tiles':len(catalog_ids),
        'source_triangles':triangles,'rendered_triangles':rendered_triangles,'failures':failures}
(ROOT/'data/data-validation.json').write_text(json.dumps(result,indent=2))
print(json.dumps(result,indent=2))
raise SystemExit(bool(failures))
