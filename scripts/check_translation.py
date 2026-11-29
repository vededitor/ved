#!/usr/bin/env python3
"""Verify the recorded production-function inventory against V declarations."""
from pathlib import Path
import json,re,sys
ROOT=Path(__file__).resolve().parent.parent

def declarations():
    found={}
    rx=re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',re.M)
    for path in (ROOT/'acpthread').glob('*.v'):
        for m in rx.finditer(path.read_text()):
            receiver=(m[1].split()[-1].lstrip('&') if m[1] else m[2])
            symbol=(receiver+'.' if receiver else '')+m[3]
            found[symbol]=str(path.relative_to(ROOT))
    return found

if __name__=='__main__':
    found=declarations()
    source_map=json.loads((ROOT/'docs/translation_map.json').read_text())
    missing=[]
    for item in source_map['functions']:
        if item['status']=='excluded_test':continue
        for symbol in item['v_symbols']:
            if symbol.endswith('{}') or item.get('mapping_kind')=='field':continue
            if symbol not in found:missing.append(symbol)
    if missing:
        print('Missing translated symbols:',', '.join(missing));sys.exit(1)
    total=sum(f['status']!='excluded_test' for f in source_map['functions'])
    excluded=sum(f['status']=='excluded_test' for f in source_map['functions'])
    print(f'{total} production function mappings present; {excluded} test helpers excluded.')
