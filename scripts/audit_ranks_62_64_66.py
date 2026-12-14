#!/usr/bin/env python3
"""Audit ranks 62, 64 and 66 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_62_64_66.py /path/to/pinned/zed
This checks source coverage, declarations, comments and macros, not behavioral equivalence.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, check_ranked_comments_and_macros


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (62, 'zedfs', 'fs', 'crates/fs/src/fs.rs',
     'd838a38d1ae3132d520260379d262ab1eac53ea829757012bcf69d42b4dc5395', 85, 42, 212, 4037, 125, 43),
    (64, 'editprediction', 'edit_prediction', 'crates/edit_prediction/src/edit_prediction.rs',
     '18d6f4aba61536512dd9b222d352ec679d0b29ed8d3219f27f5efe6254165f9e', 100, 0, 66, 3640, 1, 39),
    (66, 'terminalview', 'terminal_view', 'crates/terminal_view/src/terminal_view.rs',
     'fdc9e83373af4b5d315f13b0ce1f848a02ba07fffba8397072a9a9c7b7476bb8', 107, 0, 84, 2302, 0, 19),
]


def audit(source_root):
    for rank, module, prefix, relative, digest, bodies, declarations, comments, last_line, excluded, macros in PORTS:
        source = source_root / relative
        assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, (
            f'rank {rank}: expected {relative} from Zed {COMMIT}')
        actual = inventory(source, include_production_suffix=True,
                           include_const_fns=True, classify_nested_test_cfg=True,
                           include_qualified_fns=True)
        recorded = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(item) for item in actual['functions']] == [
            signature(item) for item in recorded['functions']
        ], f'rank {rank}: function inventory differs from the pinned Rust source'
        assert actual['comments'] == recorded['comments'], (
            f'rank {rank}: comment inventory differs from the pinned Rust source')
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last_line}]
        production_entries = [item for item in actual['functions'] if not item['test_only']]
        assert sum(not item.get('declaration_only', False) for item in production_entries) == bodies
        assert sum(bool(item.get('declaration_only')) for item in production_entries) == declarations
        assert sum(bool(item['test_only']) for item in actual['functions']) == excluded
        assert len(actual['comments']) == comments

        mapping = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_translation_map.json'))).read_text())
        key = lambda item: (item['source_line'], item['rust_owner'], item['rust_name'])
        mapped_entries = {key(item): item for item in mapping['functions']}
        for item in actual['functions']:
            mapped = mapped_entries.get(key(item))
            assert mapped is not None, f'rank {rank}: missing function {key(item)}'
            assert (mapped['status'] == 'excluded_test') == bool(item['test_only']), (
                f'rank {rank}: incorrect test exclusion for {key(item)}')
            if not item['test_only']:
                assert mapped.get('v_symbols'), f'rank {rank}: empty production mapping for {key(item)}'

        production = ''.join(source.read_text().splitlines(keepends=True)[:last_line])
        masked, _ = mask_rust(production)
        source_macros, source_excluded_macros = [], []
        for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
            line = masked[:match.start()].count('\n') + 1
            target = source_excluded_macros if any(
                item['test_only'] and item['source_line'] <= line <= item['end_line']
                for item in actual['functions']) else source_macros
            target.append((line, match[1] + '!'))
        macro_key = lambda item: (item['source_line'],
                                  (item.get('rust_name') or item['name']).rstrip('!') + '!')
        mapped_macros = [macro_key(item) for item in mapping.get('macros', [])
                         if item.get('status') != 'excluded_test']
        mapped_excluded_macros = [macro_key(item) for item in mapping.get('macros', [])
                                  if item.get('status') == 'excluded_test']
        mapped_excluded_macros += [macro_key(item) for item in mapping.get('excluded_macros', [])]
        assert all(item.get('v_symbols') for item in mapping.get('macros', [])
                   if item.get('status') != 'excluded_test'), f'rank {rank}: empty production macro mapping'
        assert sorted(source_macros) == sorted(mapped_macros), (
            f'rank {rank}: macro inventory differs from the pinned Rust source')
        assert sorted(source_excluded_macros) == sorted(mapped_excluded_macros), (
            f'rank {rank}: excluded macro inventory differs from the pinned Rust source')
        assert len(source_macros) == macros
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=bodies + declarations)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line, minimum_macros=macros)
        print(f'rank {rank}: exact pinned source, {bodies} bodies, {declarations} interface declarations, comments and macros agree')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
