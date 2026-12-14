#!/usr/bin/env python3
"""Audit the exact pinned Rust bodies and comments for ranks 107–109."""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import re
from source_inventory import inventory
from check_translation import check, declarations

ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (107, 'sandbox', 'sandbox', 'crates/sandbox/src/sandbox.rs',
     '4d8d73cabf4d9b4f5ecddbbb67596e4dc967c06a', 52, 355, 'GPL-3.0-or-later'),
    (108, 'rustlang', 'rust_language', 'crates/languages/src/rust.rs',
     'f7c1203eb3ab24956f5d6be4749770207bf2343e', 35, 36, 'GPL-3.0-or-later'),
    (109, 'gpuigestures', 'gpui_gestures', 'crates/gpui/src/gestures.rs',
     '665da3dd0e51ba3edef60e1ec0e22f5645c4fafc', 36, 221, 'Apache-2.0'),
]

def record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())

def audit(source_root, selected=None):
    selected = selected or [p[1] for p in PORTS if (repo_path(ROOT, p[1])).is_dir()]
    assert selected, 'No rank 107–109 port is present'
    ranking = (ROOT / 'translations/rankings/top200.txt').read_text()
    totals = {'bodies': 0, 'comments': 0}
    for rank, module, stem, relative, blob, bodies, comment_count, license_name in PORTS:
        if module not in selected:
            continue
        source = source_root / relative
        raw = source.read_bytes()
        assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == blob, (module, 'source mismatch')
        ranked = re.search(rf'^\s*{rank}\s+(\d+)\s+(\d+)\s+{re.escape(relative)}$', ranking, re.M)
        assert ranked and (len(raw), raw.count(b'\n')) == (int(ranked[1]), int(ranked[2])), (module, 'ranking mismatch')
        actual = inventory(source, True, True, True, True)
        saved = record(stem, 'source_inventory')
        for key in ('functions', 'comments', 'production_sections', 'excluded_inline_test_modules'):
            assert actual[key] == saved[key], (module, key, 'inventory differs from pinned source')
        production = [f for f in actual['functions'] if not f['test_only']]
        assert len(production) == bodies and not any(f.get('declaration_only') for f in production)
        assert len(actual['comments']) == comment_count
        upstream = record(stem, 'upstream')
        expected = {
            'rank': rank, 'commit': COMMIT, 'path': relative, 'git_blob': blob,
            'bytes': len(raw), 'lines': raw.count(b'\n'),
            'production_functions': bodies, 'production_comments': comment_count,
            'production_sections': actual['production_sections'], 'license': license_name,
        }
        for key, value in expected.items():
            assert upstream.get(key) == value, (module, key, upstream.get(key), value)
        if 'sha256' in upstream:
            assert upstream['sha256'] == hashlib.sha256(raw).hexdigest()
        assert check(module, stem + '_translation_map.json', stem + '_source_inventory.json', bodies)
        mapping = record(stem, 'translation_map')
        declared = declarations(module)
        assert (mapping['commit'], mapping['source'], mapping['module']) == (COMMIT, relative, module)
        for entry in mapping['functions']:
            if entry['status'] == 'excluded_test':
                assert any(f['source_line'] == entry['source_line'] and f['test_only'] for f in actual['functions'])
                continue
            assert entry['status'] == 'translated' and entry['v_symbols'], (module, entry)
            for symbol in entry['v_symbols']:
                assert symbol in declared and not declared[symbol].endswith('_test.v'), (module, symbol)
            assert entry['v_files'], (module, entry, 'missing implementation files')
            assert all((repo_path(ROOT, name)).is_file() and not name.endswith('_test.v') for name in entry['v_files'])
        ledger = record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [
            (c['source_line'], c['text']) for c in ledger['comments']
        ], (module, 'comment ledger mismatch')
        for comment in ledger['comments']:
            block = '// ' + comment['marker'] + '\n' + '\n'.join('// ' + line for line in comment['text'].splitlines())
            assert block in (repo_path(ROOT, comment['v_file'])).read_text(), (module, comment['marker'])
            if 'translated_comment' in comment:
                assert comment['translated_comment'] in (repo_path(ROOT, comment['translated_v_file'])).read_text(), (module, comment['marker'], 'translated comment missing')
            for symbol in comment.get('implementation_symbols', []):
                assert symbol in declared, (module, comment['marker'], symbol)
        totals['bodies'] += bodies
        totals['comments'] += comment_count
        print(f'rank {rank}: {bodies} production bodies and {comment_count} source comments verified against {blob}')
    return totals

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', choices=[p[1] for p in PORTS])
    args = parser.parse_args()
    print(json.dumps(audit(args.source_root, args.module)))
