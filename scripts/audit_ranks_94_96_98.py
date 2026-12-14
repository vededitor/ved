#!/usr/bin/env python3
"""Check exact source coverage for ranks 94, 96 and 98.

Usage: python3 scripts/audit_ranks_94_96_98.py /path/to/pinned/zed
The argument may also contain the three source files directly. This validates
source identity and traceability; runtime equivalence is checked separately.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, declarations

ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (94, 'openlistener', 'open_listener', 'crates/zed/src/zed/open_listener.rs',
     '1e760072b58c1bdc3389dc02c13ca723f23eb469e58e8951b3471ef6513a71f4', 1163, 25, 0, 43),
    (96, 'hyperlinks', 'hyperlinks', 'crates/terminal/src/alacritty/hyperlinks.rs',
     'c46c0313be271885894dc09ea8f6dfb8cf5895d374c4a95d7c5540569103891d', 481, 11, 0, 28),
    (98, 'contextserveroauth', 'oauth', 'crates/context_server/src/oauth.rs',
     'ff1ac627405410a27c768db48fd0b86fff4c7f3f61faea875631ca5bf2e294e3', 1294, 38, 2, 201),
]


def read_record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def closure_sites(masked):
    result, closing = [], set()
    for match in re.finditer(r'\|', masked):
        start = match.start()
        if start in closing or (start > 0 and masked[start - 1] == '|'):
            continue
        before = masked[max(0, start - 120):start]
        if not re.search(r'(?:\b(?:async\s+)?move\s*|\basync\s*|(?:[(,:]|(?<![=!<>])=(?!=))\s*(?:&\s*(?:mut\s*)?)?|\breturn\s*|=>\s*)$', before):
            continue
        end = masked.find('|', start + 1)
        if end < 0 or re.search(r'[;{}]', masked[start + 1:end]):
            continue
        closing.add(end)
        result.append((masked[:start].count('\n') + 1, start, end + 1))
    return result


def audit(source_root):
    totals = {'production_bodies': 0, 'interface_declarations': 0, 'comments': 0}
    for rank, module, stem, relative, digest, last, bodies, interfaces, comment_count in PORTS:
        path = source_root / relative
        if not path.exists():
            path = source_root / Path(relative).name
        raw = path.read_bytes()
        assert hashlib.sha256(raw).hexdigest() == digest, f'rank {rank}: wrong source revision'
        actual = inventory(path, True, True, True, True)
        recorded = read_record(stem, 'source_inventory')
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(f) for f in actual['functions']] == [signature(f) for f in recorded['functions']], f'rank {rank}: function inventory mismatch'
        assert actual['comments'] == recorded['comments'], f'rank {rank}: comment inventory mismatch'
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last}]
        assert not any(f['test_only'] for f in actual['functions'])
        assert sum(not f.get('declaration_only') for f in actual['functions']) == bodies
        assert sum(bool(f.get('declaration_only')) for f in actual['functions']) == interfaces
        assert len(actual['comments']) == comment_count

        mapping = read_record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == relative
        assert check(module, stem + '_translation_map.json', stem + '_source_inventory.json', bodies + interfaces)
        declared = declarations(module)
        for group in ['functions', 'macros', 'closures', 'async_blocks']:
            for item in mapping.get(group, []):
                assert item.get('status') == 'translated', (rank, group, item)
                assert item.get('v_symbols'), (rank, group, 'empty mapping', item)
                assert all(symbol in declared for symbol in item['v_symbols']), (rank, group, 'missing declaration', item)
                assert all((repo_path(ROOT, name)).is_file() for name in item['v_files'])

        production = ''.join(raw.decode().splitlines(keepends=True)[:last])
        masked, _ = mask_rust(production)
        macros = [(masked[:m.start()].count('\n') + 1, m[1] + '!')
            for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)]
        assert macros == [(m['source_line'], (m.get('rust_name') or m['name']).rstrip('!') + '!') for m in mapping['macros']], f'rank {rank}: macro coverage mismatch'
        closures = closure_sites(masked)
        assert [line for line, _, _ in closures] == [c['source_line'] for c in mapping['closures']], f'rank {rank}: closure coverage mismatch'
        for (_, start, end), item in zip(closures, mapping['closures']):
            if 'source_parameters' in item:
                assert item['source_parameters'] == production[start:end]
            assert item.get('ownership'), (rank, 'closure ownership missing', item)
        derives = [masked[:m.start()].count('\n') + 1 for m in re.finditer(r'#\[derive\([^]]*\)\]', masked)]
        assert derives == sorted({d['source_line'] for d in mapping['derives']}), f'rank {rank}: derive coverage mismatch'
        for derive in mapping['derives']:
            assert derive.get('v_symbols') or derive.get('adaptation'), (rank, 'unexplained derive', derive)
            assert all((repo_path(ROOT, name)).is_file() for name in derive['v_files'])
        async_blocks = [masked[:m.start()].count('\n') + 1 for m in re.finditer(r'\basync\s+(?:move\s+)?\{', masked)]
        assert async_blocks == [a['source_line'] for a in mapping['async_blocks']], f'rank {rank}: async-block coverage mismatch'

        ledger = read_record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [(c['source_line'], c['text']) for c in ledger['comments']]
        for comment in ledger['comments']:
            block = '// ' + comment['marker'] + '\n' + '\n'.join('// ' + line for line in comment['text'].splitlines())
            files = comment.get('v_files') or [comment['v_file']]
            assert any(block in (repo_path(ROOT, file)).read_text() for file in files), (rank, 'missing original comment', comment['marker'])
            symbols = comment.get('implementation_symbols') or ([comment['implementation_symbol']] if comment.get('implementation_symbol') else [])
            assert symbols and all(symbol in declared for symbol in symbols), (rank, 'comment lacks implementation mapping', comment['marker'])

        totals['production_bodies'] += bodies
        totals['interface_declarations'] += interfaces
        totals['comments'] += comment_count
        print(f'rank {rank}: {bodies} bodies, {interfaces} declarations, {comment_count} comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks verified')
    print(json.dumps(totals, sort_keys=True))


if __name__ == '__main__':
    audit(Path(sys.argv[1]))
