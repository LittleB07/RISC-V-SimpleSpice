"""Compare an actual board response to a second CPU run with the exact same nonce."""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
import sys
from regression import BASE, CASES, post
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'webapp'))
import engine

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--port',required=True)
    parser.add_argument('--url',default='http://127.0.0.1:8765')
    parser.add_argument('--report',type=Path)
    args = parser.parse_args()
    records = []
    success = True
    for name,changes,region in CASES:
        p = dict(BASE,**changes)
        record = dict(name=name,params=p)
        try:
            d = post(args.url,dict(mode='basys3',port=args.port,params=p))
            nonce = int(d['uart']['nonce'],16)
            artifacts = d['artifacts']
            image = ('\n'.join(artifacts['hex_lines']) + '\n').encode('ascii')
            record['image_sha256'] = artifacts['sha256']
            cycles,words,_,_,snapshot = engine.execute(nonce, image)
            matched = (d['mode']=='basys3' and d['uart']['signature_ok'] and d['uart']['crc_ok']
                       and d['status']==region and d['passed'] and cycles==d['cycles']
                       and words==d['raw_output'])
            record.update(board=d,xsim_words=words,xsim_cycles=cycles,snapshot=snapshot,passed=matched)
        except Exception as exc:
            record.update(passed=False,error=str(exc))
        success = success and record['passed']
        records.append(record)
        print(name,record['passed'],record.get('error',''),flush=True)
    if args.report:
        obj = dict(utc=datetime.now(timezone.utc).isoformat(),port=args.port,
                   cases=records)
        args.report.write_text(json.dumps(obj,ensure_ascii=False,indent=2),encoding='utf8')
    return not success

if __name__=='__main__':
    sys.exit(main())
