"""Prepare a contiguous southern extension from the already downloaded full catalog."""
import argparse
import concurrent.futures
import json
import shutil
from pathlib import Path

from prepare_city import ROOT, CITY, prepare, manifest, atomic_bytes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--limit', type=int, default=120)
    parser.add_argument('--workers', type=int, default=2)
    args = parser.parse_args()
    catalog = json.loads((ROOT/'data/processed/city-catalog.json').read_text())
    candidates = [t for t in catalog['tiles']
                  if -550 <= t['center'][0] <= 850 and 550 <= t['center'][2] <= 1500
                  and not (CITY/t['id']/'meta.json').exists()]
    candidates.sort(key=lambda t: (t['center'][2], abs(t['center'][0]-100)))
    candidates = candidates[:args.limit]
    # Reserve working space for original ZIPs, prepared models and reversible edits.
    if shutil.disk_usage(ROOT).free < len(candidates)*110*1024*1024+8*1024**3:
        raise SystemExit('Not enough free space for this extension and working reserve.')
    report={'region':'Southern continuation: Świdnicka / Piłsudskiego / railway station approaches',
            'bounds_local':[-550,550,850,1500], 'requested':[t['id'] for t in candidates],
            'prepared':[], 'failures':[]}
    print('Preparing',len(candidates),'new tiles',flush=True)
    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as pool:
        jobs={pool.submit(prepare,{'modul':t['id'],'URL_do_pobrania':t['source'],
                                 'Aktualnosc':t['survey']},8192):t for t in candidates}
        for future in concurrent.futures.as_completed(jobs):
            t=jobs[future]
            try:
                result=future.result()
                report['prepared'].append(result['id'])
                print(len(report['prepared']), '/', len(candidates), result['id'],flush=True)
            except Exception as error:
                report['failures'].append({'id':t['id'],'error':repr(error)})
                print('FAILED',t['id'],repr(error),flush=True)
            if (len(report['prepared'])+len(report['failures']))%10==0: manifest()
            atomic_bytes(ROOT/'data/processed/south-expansion.json',json.dumps(report,indent=2).encode())
    print('Total prepared:',manifest(),flush=True)
    if report['failures']: raise SystemExit(1)


if __name__=='__main__': main()
