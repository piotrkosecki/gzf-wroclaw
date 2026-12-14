"""Georeferenced distant backdrop from the public national orthophoto WMS."""
from pathlib import Path
import datetime
import hashlib
import io
import json
import requests
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
URL = 'https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution'
E, N = 6432215.345944106, 5664332.702474518
SIDE = 8192
params = dict(SERVICE='WMS', VERSION='1.1.1', REQUEST='GetMap', LAYERS='Raster',
              STYLES='', SRS='EPSG:2177',
              BBOX=f'{E-SIDE/2},{N-SIDE/2},{E+SIDE/2},{N+SIDE/2}',
              WIDTH=4096, HEIGHT=4096, FORMAT='image/jpeg', TRANSPARENT='FALSE')
response = requests.get(URL, params=params, timeout=(15, 120))
response.raise_for_status()
image = Image.open(io.BytesIO(response.content))
assert image.size == (4096, 4096)
out = ROOT / 'assets/textures/orthophoto.jpg'
out.write_bytes(response.content)
meta = dict(source=response.url, crs='EPSG:2177', centre=[E, N], side_metres=SIDE,
            pixels=[4096,4096], sha256=hashlib.sha256(response.content).hexdigest(),
            retrieved_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
            survey_date='Current WMS mosaic; capture date varies by sheet and was not inferred.')
(ROOT/'data/processed/orthophoto.json').write_text(json.dumps(meta, indent=2))
print(out, len(response.content), 'bytes', flush=True)
