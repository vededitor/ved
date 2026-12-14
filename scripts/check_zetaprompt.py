#!/usr/bin/env python3
"""Audit the complete rank-34 function mapping, comments, and source provenance."""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0,str(ROOT/'scripts'))
from check_translation import check
from source_inventory import inventory


def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,help='Optional pinned zeta_prompt.rs to independently re-inventory')
    args=parser.parse_args()
    if not check('zetaprompt','zeta_prompt_translation_map.json','zeta_prompt_source_inventory.json',104):
        return 1
    inv=json.loads((ROOT/'translations/inventories/zeta_prompt_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/agent/zeta_prompt_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inv['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    assert expected==actual and len(actual)==284
    for comment in ledger['comments']:
        block='// '+comment['marker']+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        assert any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']),comment['source_line']
    print('zetaprompt: 284 exact production comments retained.')
    if args.source:
        upstream=json.loads((ROOT/'translations/upstream/zeta_prompt_upstream.json').read_text())
        assert hashlib.sha256(args.source.read_bytes()).hexdigest()==upstream['sha256']
        fresh=inventory(args.source,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True)
        fresh['file']=inv['file']
        assert fresh==inv,'Fresh source inventory differs'
        print('zetaprompt: pinned source SHA-256 and fresh production inventory match.')
    return 0

if __name__=='__main__':
    raise SystemExit(main())
