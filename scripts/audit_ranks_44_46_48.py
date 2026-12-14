#!/usr/bin/env python3
"""Audit the three ports against the exact pinned Rust source files.

Usage: python3 scripts/audit_ranks_44_46_48.py /path/to/pinned/zed
The input root must contain crates/search, crates/vim, and crates/open_ai.
This is a source coverage audit, not a behavioral equivalence test.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys

from source_inventory import inventory
from check_translation import check, check_ranked_comments_and_macros


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (44, 'buffersearch', 'buffer_search', 'crates/search/src/buffer_search.rs',
     'cd79da82b70b9c0d8635d03a4855e1d104e4498bee38fad3aac40ca06441bf6a', 71, 24, 1914),
    (46, 'vimmotion', 'vim_motion', 'crates/vim/src/motion.rs',
     '0e9e9d9f739fdc5652d69b7e418b46d79cd91e42edda2a5b1c4edba1b5020356', 72, 149, 3398),
    (48, 'openaicompletion', 'open_ai_completion', 'crates/open_ai/src/completion.rs',
     '76f52e5d049a3cd8835501dbbcf999060119bcb6ac8462b1b73571d77c0e0c4a', 37, 29, 1547),
]


def audit(source_root):
    for rank, module, prefix, relative, digest, functions, comments, last_line in PORTS:
        source = source_root / relative
        assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, (
            f'rank {rank}: expected {relative} from Zed {COMMIT}')
        actual = inventory(source, include_production_suffix=True,
                           include_const_fns=True, classify_nested_test_cfg=True)
        recorded = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(item) for item in actual['functions']] == [
            signature(item) for item in recorded['functions']
        ], f'rank {rank}: function inventory differs from the pinned Rust source'
        assert actual['comments'] == recorded['comments'], (
            f'rank {rank}: comment inventory differs from the pinned Rust source')
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last_line}]
        assert sum(not item['test_only'] for item in actual['functions']) == functions
        assert len(actual['comments']) == comments
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=functions)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line,
                                               minimum_macros=8 if rank == 46 else 0)
        print(f'rank {rank}: exact pinned source, functions, comments and V declarations agree')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
