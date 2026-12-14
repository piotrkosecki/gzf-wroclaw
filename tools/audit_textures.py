"""Per-tile UV, mip and unchanged atlas-block audit (not a visual quality rating)."""
import concurrent.futures,json,struct
from pathlib import Path
import numpy as np
from repair_streets import mesh_arrays,ROOT,CITY,BACKUP

def audit(folder):
    report={'id':folder.name,'issues':[]}
    try:
        vertices=[]
        for level in ['high','low']:
            v,n,uv,faces=mesh_arrays(folder/(level+'.wmesh'))
            assert np.isfinite(v).all() and np.isfinite(n).all() and np.isfinite(uv).all(), 'nonfinite vertex attributes'
            assert uv.min()>=-1e-5 and uv.max()<=1.00001, 'UV outside photographic atlas'
            pair=np.ascontiguousarray(np.column_stack([v,uv]),dtype='<f4').view('V20').ravel()
            vertices.append(pair)
            raw=(folder/(level+'.wtex')).read_bytes();magic,w,h=struct.unpack('<4sII',raw[:12]);assert magic==b'WTX1'
            original=[w,h];offset=12;levels=0
            while True:
                offset+=max(1,(w+3)//4)*max(1,(h+3)//4)*8;levels+=1
                if w==h==1:break
                w=max(1,w//2);h=max(1,h//2)
            assert offset==len(raw),'truncated mip chain'
            report[level]={'texture_dimensions':original,'mip_levels':levels,'texture_bytes':len(raw)-12,'vertices':len(v),'triangles':len(faces),'uv_min':float(uv.min()),'uv_max':float(uv.max())}
        assert np.isin(vertices[1],vertices[0]).all(),'LOD changed position/UV chart correspondence'
        report['lod_uv_correspondence']='exact'
        backup=BACKUP/folder.name/'high.wtex'
        if backup.exists():
            before=backup.read_bytes();after=(folder/'high.wtex').read_bytes()
            if before==after:report['original_atlas']='byte-identical'
            else:
                _,w,h=struct.unpack('<4sII',before[:12]);_,nw,nh=struct.unpack('<4sII',after[:12]);a=b=12;checked=0
                while w>=4 and h>=4:
                    old_size=((w+3)//4)*((h+3)//4)*8;new_size=((nw+3)//4)*((nh+3)//4)*8
                    assert w==nw and before[a:a+old_size]==after[b:b+old_size],'changed source BC1 mip blocks'
                    checked+=1;a+=old_size;b+=new_size;w//=2;h//=2;nw=max(1,nw//2);nh=max(1,nh//2)
                report['original_atlas']=f'{checked} original mip levels byte-identical; restored page appended'
    except Exception as error:report['issues'].append(str(error))
    return report

def main():
    folders=sorted(p.parent for p in CITY.glob('*/meta.json'))
    with concurrent.futures.ProcessPoolExecutor(max_workers=3) as pool:reports=list(pool.map(audit,folders))
    output={'tiles':len(reports),'failed_tiles':sum(bool(r['issues']) for r in reports),'scope':'Binary texture and UV audit. Visual review is a separate record.','results':reports}
    (ROOT/'data/texture-audit.json').write_text(json.dumps(output,indent=2))
    print(output['tiles'],'tiles;',output['failed_tiles'],'failed')
    raise SystemExit(bool(output['failed_tiles']))
if __name__=='__main__':main()
