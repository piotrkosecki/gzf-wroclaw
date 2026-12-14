"""Conservative removal of small, disconnected airborne scan fragments.

Never removes the main surface or a component touching the tile boundary.
Keeps the original survey ZIP and records the source face indices for reversal.
"""
from __future__ import annotations

import concurrent.futures
import json
from pathlib import Path
import struct

import fast_simplification
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
import trimesh

from prepare_city import CITY, atomic_bytes, manifest, visual_lod, write_mesh


def clean_tile(folder: Path):
    info = json.loads((folder / 'meta.json').read_text())
    if info.get('cleanup_version') == 1:
        return info['id'], info.get('removed_floating_triangles', 0)
    with (folder / 'high.wmesh').open('rb') as f:
        magic, nv, ni = struct.unpack('<4sII', f.read(12))
        assert magic == b'WMS1'
        v = np.frombuffer(f.read(nv * 12), dtype='<f4').reshape(-1, 3)
        normals = np.frombuffer(f.read(nv * 12), dtype='<f4').reshape(-1, 3)
        uv = np.frombuffer(f.read(nv * 8), dtype='<f4').reshape(-1, 2)
        faces = np.frombuffer(f.read(ni * 4), dtype='<i4').reshape(-1, 3)[:, ::-1]
    # Weld only for connectivity; preserve original texture chart vertices.
    points, remap = np.unique(np.round(v, 4), axis=0, return_inverse=True)
    welded = remap[faces]
    edges = np.concatenate([welded[:, [0, 1]], welded[:, [1, 2]]])
    graph = coo_matrix((np.ones(len(edges), dtype=np.uint8),
                        (edges[:, 0], edges[:, 1])),
                       shape=(len(points), len(points))).tocsr()
    count, labels = connected_components(graph, directed=False)
    face_labels = labels[welded[:, 0]]
    sizes = np.bincount(face_labels, minlength=count)
    main = int(sizes.argmax())
    support = cKDTree(points[labels == main])
    lo, hi = points.min(axis=0), points.max(axis=0)
    remove = np.zeros(count, dtype=bool)
    for component in np.flatnonzero((sizes > 0) & (sizes <= 1000)):
        if component == main:
            continue
        cluster = points[labels == component]
        a, b = cluster.min(axis=0), cluster.max(axis=0)
        if (b-a).max() > 6:
            continue
        if np.any(a[[0, 2]] < lo[[0, 2]] + .75) or np.any(b[[0, 2]] > hi[[0, 2]] - .75):
            continue
        # Nearby ornaments, roof details and connected trees are preserved.
        if support.query(cluster)[0].min() > .8:
            remove[component] = True
    removed = np.flatnonzero(remove[face_labels])
    info['source_triangles'] = info.get('source_triangles', len(faces))
    if len(removed):
        kept = faces[~remove[face_labels]]
        used, indices = np.unique(kept, return_inverse=True)
        v, normals, uv = v[used], normals[used], uv[used]
        faces = indices.reshape(-1, 3)
        write_mesh(folder / 'high.wmesh', v, faces, normals, uv)
        info['low_triangles'] = visual_lod(folder, v, faces, normals, uv)
        solid = trimesh.Trimesh(v, faces, process=True)
        cv, cf = fast_simplification.simplify(np.asarray(solid.vertices), np.asarray(solid.faces),
                                             target_count=min(18000, len(solid.faces)), agg=4)
        triangles = np.asarray(cv[cf[:, ::-1]].reshape(-1, 3), dtype='<f4')
        atomic_bytes(folder / 'collision.wcol', b'WCL1' + triangles.tobytes())
        info['collision_triangles'] = len(cf)
        atomic_bytes(folder / 'cleanup.json', json.dumps({
            'version': 1, 'source_sha256': info['sha256'],
            'removed_source_faces': removed.tolist(),
            'method': 'detached <=1000 faces, extent <=6m, gap >0.8m, preserved tile edges',
        }, separators=(',', ':')).encode())
    info['triangles'] = len(faces)
    info['removed_floating_triangles'] = len(removed)
    info['cleanup_version'] = 1
    atomic_bytes(folder / 'meta.json', json.dumps(info, ensure_ascii=False, indent=2).encode())
    return info['id'], len(removed)


if __name__ == '__main__':
    total = 0
    with concurrent.futures.ProcessPoolExecutor(max_workers=3) as pool:
        for name, removed in pool.map(clean_tile, sorted(p.parent for p in CITY.glob('*/meta.json'))):
            total += removed
            print(name, 'removed', removed, flush=True)
    manifest()
    print('Removed detached triangles:', total)
