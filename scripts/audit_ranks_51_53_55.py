#!/usr/bin/env python3
"""Audit ranks 51, 53 and 55 against their exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_51_53_55.py /path/to/pinned/zed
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
from audit_keymap_editor_sql import audit_sql
from audit_migrator_registry import audit_registry


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (51, 'keymapeditor', 'keymap_editor', 'crates/keymap_editor/src/keymap_editor.rs',
     'f287122a4b6f62049f78a08c9be79ab36cb0abd31f5b8f32c7d895e599feba51', 146, 57, 4054, 0, False),
    (53, 'migrator', 'migrator', 'crates/migrator/src/migrator.rs',
     '39ae79bca2fadc6120ce552447743721d3975e7d529106e1f3aa9f94c1aa3613', 4, 19, 390, 0, False),
    (55, 'collabpanel', 'collab_panel', 'crates/collab_ui/src/collab_panel.rs',
     '0561ede87df79f95eac8353ac85c38fd6e213fa740b0573d29732db00d54cc05', 118, 27, 4346, 1, False),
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
                   for item in actual['functions']) == 0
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
        assert len(source_macros) == {51: 61, 53: 31, 55: 37}[rank]
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=functions)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line, minimum_macros=len(source_macros))
        print(f'rank {rank}: exact pinned source, functions, comments and V declarations agree')
    audit_sql(source_root)
    audit_registry(source_root)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
