#!/usr/bin/env python3
"""Download public GUGiK photogrammetry and prepare streamed native game tiles.

Geometry remains survey geometry. Only far LOD and collision are simplified.
Coordinates: PL-2000 zone 6 (EPSG:2177), metres, local origin near Rynek.
No API keys, Google tiles, authentication or external service needed at runtime.
"""
from __future__ import annotations
import argparse
import concurrent.futures
import ctypes
import hashlib
import io
import json
import math
import os
from pathlib import Path
import struct
import time
import zipfile
import xml.etree.ElementTree as ET

import fast_simplification
import meshoptimizer
from meshoptimizer.simplifier import lib as meshopt_lib
import numpy as np
from PIL import Image
from pyproj import Transformer
import requests
import trimesh

ROOT = Path(__file__).resolve().parents[1]
CITY = ROOT / 'assets/city'
CACHE = ROOT / 'data/cache'
SOURCE = ROOT / 'data/source'
ORIGIN = [6432215.345944106, 5664332.702474518, 115.0]
WFS = 'https://mapy.geoportal.gov.pl/wss/service/PZGIK/NMT/WFS/ModeleSiatkowe3D'
NS = {'g': 'https://www.gugik.gov.pl', 'm': 'http://www.opengis.net/gml/3.2'}
# The 0.2.30a0 Python wrapper omits this experimental function's ABI declaration.
# Declare it explicitly so 64-bit lengths and float error are passed correctly.
meshopt_lib.meshopt_simplifyWithAttributes.argtypes = [
    ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_uint), ctypes.c_size_t,
    ctypes.POINTER(ctypes.c_float), ctypes.c_size_t, ctypes.c_size_t,
    ctypes.POINTER(ctypes.c_float), ctypes.c_size_t, ctypes.POINTER(ctypes.c_float),
    ctypes.c_size_t, ctypes.POINTER(ctypes.c_ubyte), ctypes.c_size_t,
    ctypes.c_float, ctypes.c_uint, ctypes.POINTER(ctypes.c_float)]
meshopt_lib.meshopt_simplifyWithAttributes.restype = ctypes.c_size_t


def atomic_bytes(path: Path, content: bytes):
    tmp = path.with_suffix(path.suffix + '.part')
    tmp.write_bytes(content)
    tmp.replace(path)


def index_area(radius: float):
    tr = Transformer.from_crs(4326, 2180, always_xy=True)
    e, n = tr.transform(17.032, 51.110)
    # Include Rynek, river islands, Cathedral, Opera and approaches to centre.
    bounds = [n-radius*.75, e-radius, n+radius, e+radius*1.4]
    params = dict(SERVICE='WFS', REQUEST='GetFeature', VERSION='2.0.0',
                  TYPENAMES='gugik:SkorowidzModeleSiatkowe3D', COUNT=1000,
                  BBOX=','.join(map(str, bounds))+',urn:ogc:def:crs:EPSG::2180')
    found = []
    start = 0
    while True:
        params['STARTINDEX'] = start
        r = requests.get(WFS, params=params, timeout=90)
        r.raise_for_status()
        atomic_bytes(SOURCE / f'mesh-index-{start}.gml', r.content)
        doc = ET.fromstring(r.content)
        nodes = doc.findall('.//g:SkorowidzModeleSiatkowe3D', NS)
        for node in nodes:
            d = {x.tag.split('}')[-1]: x.text for x in node
                 if x.tag.startswith('{https://www.gugik.gov.pl}') and x.text and x.text.strip()}
            if d.get('uklad_xy') != 'PL-2000:S6':
                continue
            pts = list(map(float, node.find('.//m:posList', NS).text.split()))
            d['polygon2180'] = [[pts[i+1], pts[i]] for i in range(0, len(pts), 2)]
            d['center2180'] = np.mean(d['polygon2180'][:4], axis=0).tolist()
            found.append(d)
        start += len(nodes)
        matched = doc.attrib.get('numberMatched', 'unknown')
        if not nodes or (matched.isdigit() and start >= int(matched)):
            break
    # Latest survey per module, deterministic order from starting location outwards.
    dedup = {}
    for d in sorted(found, key=lambda x: x.get('Aktualnosc', '')):
        dedup[d['modul']] = d
    found = sorted(dedup.values(), key=lambda x: sum((a-b)**2 for a,b in zip(x['center2180'], [e,n])))
    atomic_bytes(SOURCE/'mesh-index.json', json.dumps(found, ensure_ascii=False, indent=2).encode())
    return found


def texture(im: Image.Image, path: Path, limit: int):
    im = im.convert('RGB')
    if max(im.size) > limit:
        im.thumbnail((limit, limit), Image.Resampling.LANCZOS)
    width, height = im.size
    chunks = [struct.pack('<4sII', b'WTX1', width, height)]
    while True:
        out = io.BytesIO()
        im.save(out, format='DDS', pixel_format='DXT1')
        chunks.append(out.getvalue()[128:])
        if im.size == (1,1):
            break
        im = im.resize((max(1,im.width//2), max(1,im.height//2)), Image.Resampling.LANCZOS)
    atomic_bytes(path, b''.join(chunks))


def write_mesh(path, vertices, faces, normals, uv):
    # Godot front faces are clockwise; source OBJ is counterclockwise.
    faces = np.asarray(faces)[:, ::-1]
    data = [struct.pack('<4sII', b'WMS1', len(vertices), faces.size),
            np.asarray(vertices, dtype='<f4').tobytes(),
            np.asarray(normals, dtype='<f4').tobytes(),
            np.asarray(uv, dtype='<f4').tobytes(),
            np.asarray(faces, dtype='<i4').tobytes()]
    atomic_bytes(path, b''.join(data))


def visual_lod(folder, vertices, faces, normals, uv):
    """Collapse indices while preserving UV chart boundaries and original UVs."""
    positions = np.ascontiguousarray(vertices, dtype=np.float32)
    indices = np.ascontiguousarray(faces, dtype=np.uint32).reshape(-1)
    attrs = np.ascontiguousarray(uv, dtype=np.float32)
    output = np.empty_like(indices)
    count = meshoptimizer.simplify_with_attributes(
        output, indices, positions, attrs, np.array([.2,.2], dtype=np.float32),
        target_index_count=24000, target_error=.008,
    )
    selected, remap = np.unique(output[:count], return_inverse=True)
    write_mesh(folder/'low.wmesh', positions[selected], remap.reshape(-1,3),
               np.asarray(normals)[selected], attrs[selected])
    return count//3


def upgrade_lod(folder, info):
    with (folder/'high.wmesh').open('rb') as f:
        magic, nv, ni = struct.unpack('<4sII', f.read(12))
        assert magic == b'WMS1'
        vertices = np.frombuffer(f.read(nv*12),dtype='<f4').reshape(-1,3)
        normals = np.frombuffer(f.read(nv*12),dtype='<f4').reshape(-1,3)
        uv = np.frombuffer(f.read(nv*8),dtype='<f4').reshape(-1,2)
        faces = np.frombuffer(f.read(ni*4),dtype='<i4').reshape(-1,3)[:,::-1]
    info['low_triangles'] = visual_lod(folder,vertices,faces,normals,uv)
    info['lod_version'] = 2
    atomic_bytes(folder/'meta.json',json.dumps(info,ensure_ascii=False,indent=2).encode())
    return info


def prepare(d, texture_size=8192):
    ident = d['modul']
    folder = CITY/ident
    complete = folder/'meta.json'
    if complete.exists():
        info = json.loads(complete.read_text())
        return info if info.get('lod_version') == 2 else upgrade_lod(folder,info)
    folder.mkdir(parents=True, exist_ok=True)
    url = d['URL_do_pobrania']
    archive = CACHE/url.rsplit('/',1)[-1]
    if not archive.exists():
        for attempt in range(4):
            try:
                with requests.get(url, stream=True, timeout=(15,120)) as r:
                    r.raise_for_status()
                    tmp = archive.with_suffix('.part')
                    with tmp.open('wb') as f:
                        for chunk in r.iter_content(1024*1024):
                            f.write(chunk)
                    with zipfile.ZipFile(tmp) as z:
                        if z.testzip():
                            raise ValueError('ZIP CRC mismatch')
                    tmp.replace(archive)
                break
            except (requests.RequestException, zipfile.BadZipFile):
                if attempt == 3:
                    raise
                time.sleep(2**attempt)
    with zipfile.ZipFile(archive) as z:
        obj_name = next(n for n in z.namelist() if n.endswith('.obj'))
        jpg_name = next(n for n in z.namelist() if n.lower().endswith(('.jpg','.png')))
        # trimesh loads OBJ arrays efficiently; do not weld UV seams.
        mesh = trimesh.load(io.BytesIO(z.read(obj_name)), file_type='obj',
                            process=False, skip_materials=True, maintain_order=False)
        if isinstance(mesh, trimesh.Scene):
            mesh = mesh.to_geometry()
        v = np.asarray(mesh.vertices).copy()
        # Keep double precision until the six-million metre offset is subtracted.
        v = np.column_stack([v[:,0]-ORIGIN[0], v[:,2]-ORIGIN[2], -(v[:,1]-ORIGIN[1])])
        normals = np.asarray(mesh.vertex_normals)
        normals = np.column_stack([normals[:,0], normals[:,2], -normals[:,1]])
        uv = np.asarray(mesh.visual.uv).copy()
        uv[:,1] = 1-uv[:,1]
        faces = np.asarray(mesh.faces)
        center = (v.min(axis=0)+v.max(axis=0))*.5
        center[1] = 0
        v -= center
        write_mesh(folder/'high.wmesh', v, faces, normals, uv)
        low_triangles = visual_lod(folder,v,faces,normals,uv)
        # Collision: weld UV seams, then reduce topology while retaining height.
        solid = trimesh.Trimesh(v,faces,process=True)
        cv, cf = fast_simplification.simplify(np.asarray(solid.vertices),np.asarray(solid.faces),
                                            target_count=min(18000,len(solid.faces)), agg=4)
        triangles = np.asarray(cv[cf[:,::-1]].reshape(-1,3),dtype='<f4')
        atomic_bytes(folder/'collision.wcol', b'WCL1'+triangles.tobytes())
        im = Image.open(io.BytesIO(z.read(jpg_name)))
        texture(im,folder/'high.wtex',texture_size)
        texture(im,folder/'low.wtex',1024)
    info = dict(id=ident, center=center.tolist(), minimum=(v.min(axis=0)+center).tolist(),
                maximum=(v.max(axis=0)+center).tolist(), triangles=len(faces),
                collision_triangles=len(cf), low_triangles=low_triangles, lod_version=2,
                source=url, survey=d['Aktualnosc'],
                sha256=hashlib.sha256(archive.read_bytes()).hexdigest())
    atomic_bytes(complete,json.dumps(info,ensure_ascii=False,indent=2).encode())
    return info


def manifest():
    tiles = [json.loads(p.read_text()) for p in sorted(CITY.glob('*/meta.json'))]
    result = dict(format_version=1, crs='EPSG:2177', origin=ORIGIN,
                  source='GUGiK / Gmina Wrocław, photogrammetry March 2025',
                  prepared_utc=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()), tiles=tiles)
    atomic_bytes(CITY/'manifest.json',json.dumps(result,ensure_ascii=False,indent=2).encode())
    return len(tiles)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--radius',type=float,default=750,help='query extent in metres around Rynek')
    p.add_argument('--limit',type=int,default=0,help='0 = all tiles in the queried extent')
    p.add_argument('--workers',type=int,default=2)
    p.add_argument('--refresh-index',action='store_true')
    p.add_argument('--texture-size',type=int,default=8192,choices=[2048,4096,8192])
    args = p.parse_args()
    for path in [CITY,CACHE,SOURCE]: path.mkdir(parents=True,exist_ok=True)
    (SOURCE/'.gdignore').touch(); (CACHE/'.gdignore').touch()
    index = SOURCE/'mesh-index.json'
    records = index_area(args.radius) if args.refresh_index or not index.exists() else json.loads(index.read_text())
    if args.limit: records = records[:args.limit]
    print(f'Preparing {len(records)} tiles, original survey geometry. Resumable cache: {CACHE}',flush=True)
    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as pool:
        jobs={pool.submit(prepare,d,args.texture_size):d for d in records}
        failures=[]
        for job in concurrent.futures.as_completed(jobs):
            d=jobs[job]
            try:
                result=job.result()
                print(f"{manifest()}/{len(records)} {result['id']}: {result['triangles']:,} triangles",flush=True)
            except Exception as e:
                failures.append(d['modul']);print(f"ERROR {d['modul']}: {e!r}",flush=True)
    count=manifest()
    print(f'Finished: {count} available tiles; failures={failures}',flush=True)
    if failures: raise SystemExit(1)

if __name__=='__main__': main()
