#!/usr/bin/env python3
"""Audit ranks 45, 47 and 49 against their exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_45_47_49.py /path/to/pinned/zed
This audits source coverage, declarations and comments, not behavioral equivalence.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, check_ranked_comments_and_macros
from audit_markdown_preview_sql import audit_sql


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (45, 'displaymap', 'display_map', 'crates/editor/src/display_map.rs',
     'a9ad581e4cfa5e978b252472c939a10db818a9ae3fb8336e1624c67bd7574274', 147, 159, 2772, 4, False),
    (47, 'markdownpreview', 'markdown_preview', 'crates/markdown_preview/src/markdown_preview_view.rs',
     '5ff7028c4b2675213827aca7f4218e79776173c551921f0a25afe88918449c6d', 97, 38, 2357, 0, False),
    (49, 'hoverpopover', 'hover_popover', 'crates/editor/src/hover_popover.rs',
     '1c7397c732cb9bd28bef3688ccf7b3da4f493b4f1f2304dbca09951db7e1b1a8', 43, 35, 1837, 0, False),
]


def audit(source_root):
    for rank, module, prefix, relative, digest, functions, comments, last_line, excluded, qualified in PORTS:
        source = source_root / relative
        assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, (
            f'rank {rank}: expected {relative} from Zed {COMMIT}')
        actual = inventory(source, include_production_suffix=True,
                           include_const_fns=True, classify_nested_test_cfg=True,
                           include_qualified_fns=qualified)
        recorded = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(item) for item in actual['functions']] == [
            signature(item) for item in recorded['functions']
        ], f'rank {rank}: function inventory differs from the pinned Rust source'
        assert actual['comments'] == recorded['comments'], (
            f'rank {rank}: comment inventory differs from the pinned Rust source')
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last_line}]
        assert sum(not item['test_only'] for item in actual['functions']) == functions
        assert sum(bool(item['test_only']) for item in actual['functions']) == excluded
        assert len(actual['comments']) == comments
        assert sum(not item['test_only'] and bool(item.get('declaration_only'))
                   for item in actual['functions']) == (1 if rank == 45 else 0)
        provenance = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_upstream.json'))).read_text())
        assert provenance['commit'] == COMMIT and provenance['sha256'] == digest
        if qualified:
            assert recorded.get('includes_qualified_functions'), 'Native unsafe/extern callbacks must be inventoried'
        production = ''.join(source.read_text().splitlines(keepends=True)[:last_line])
        masked, _ = mask_rust(production)
        source_macros = []
        source_excluded_macros = []
        for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
            line = masked[:match.start()].count('\n') + 1
            if any(item['test_only'] and item['source_line'] <= line <= item['end_line']
                   for item in actual['functions']):
                source_excluded_macros.append((line, match[1] + '!'))
                continue
            source_macros.append((line, match[1] + '!'))
        mapping = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_translation_map.json'))).read_text())
        macro_key = lambda item: (item['source_line'],
                                  (item.get('rust_name') or item['name']).rstrip('!') + '!')
        mapped_macros = [macro_key(item)
                         for item in mapping.get('macros', [])
                         if item.get('status') != 'excluded_test']
        mapped_excluded_macros = [macro_key(item)
                                  for item in mapping.get('macros', [])
                                  if item.get('status') == 'excluded_test']
        mapped_excluded_macros += [macro_key(item) for item in mapping.get('excluded_macros', [])]
        assert sorted(source_macros) == sorted(mapped_macros), (
            f'rank {rank}: macro inventory differs from the pinned Rust source')
        assert sorted(source_excluded_macros) == sorted(mapped_excluded_macros), (
            f'rank {rank}: excluded macro inventory differs from the pinned Rust source')
        assert len(source_macros) == {45: 10, 47: 17, 49: 13}[rank]
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=functions)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line, minimum_macros=len(source_macros))
        print(f'rank {rank}: exact pinned source, functions, comments and V declarations agree')
    audit_sql(source_root)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
