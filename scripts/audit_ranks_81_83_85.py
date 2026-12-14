#!/usr/bin/env python3
"""Audit the pinned source, production coverage, and translated comment records.

Usage: python3 scripts/audit_ranks_81_83_85.py /path/to/pinned/zed
The source directory may also contain the three Rust files directly. Use
--module MODULE for an incremental audit. This checks identity and traceability;
the behavior and ownership scripts exercise the implementations separately.
"""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import re

from source_inventory import inventory, mask_rust
from check_translation import check, declarations
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    (81, 'completionprovider', 'completion_provider',
     'crates/agent_ui/src/completion_provider.rs',
     '2f5ecb7d424ce18fc362e75933d0e6501e221df9',
     2843, 75, 4, 87, 'GPL-3.0-or-later'),
    (83, 'geometry', 'geometry', 'crates/gpui/src/geometry.rs',
     '1ef6d6243d6b3d38785573d0175d3d6c5d4a30b0',
     4081, 263, 4, 1555, 'Apache-2.0'),
    (85, 'visualtestrunner', 'visual_test_runner',
     'crates/zed/src/visual_test_runner.rs',
     '2e293e9ab71ea968775657bae8ed5dee79919140',
     3601, 30, 0, 352, 'GPL-3.0-or-later'),
]


def record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def audit(source_root, selected=None):
    totals = dict(production_bodies=0, interface_declarations=0, comments=0)
    top = (ROOT / 'translations/rankings/top200.txt').read_text()
    for rank, module, stem, relative, blob, last, bodies, interfaces, count, license_id in PORTS:
        if selected and module not in selected:
            continue
        ranked = re.search(
            rf'^\s*{rank}\s+(\d+)\s+(\d+)\s+{re.escape(relative)}$', top, re.M)
        assert ranked, (module, 'not in top 200.txt')
        path = source_root / relative
        if not path.exists():
            path = source_root / Path(relative).name
        raw = path.read_bytes()
        git_blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert git_blob == blob, (module, 'source differs from pinned GitHub blob')
        assert len(raw) == int(ranked[1]) and raw.count(b'\n') == int(ranked[2])

        actual = inventory(path, True, True, True, True)
        saved = record(stem, 'source_inventory')
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line',
                  'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(f) for f in actual['functions']] == [
            signature(f) for f in saved['functions']
        ], (module, 'source function inventory differs')
        assert actual['comments'] == saved['comments'], (module, 'source comments differ')
        sections = [{'start_line': 1, 'end_line': last}]
        assert actual['production_sections'] == saved['production_sections'] == sections
        assert actual['excluded_inline_test_modules'] == saved['excluded_inline_test_modules']
        assert not any(f['test_only'] for f in actual['functions'])
        assert sum(not f.get('declaration_only') for f in actual['functions']) == bodies
        assert sum(bool(f.get('declaration_only')) for f in actual['functions']) == interfaces
        assert len(actual['comments']) == count

        provenance = record(stem, 'upstream')
        expected = {
            'rank': rank, 'commit': COMMIT, 'path': relative, 'git_blob': blob,
            'repository': 'https://github.com/zed-industries/zed',
            'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw),
            'lines': raw.count(b'\n'), 'license': license_id,
            'production_functions': bodies, 'interface_declarations': interfaces,
            'production_comments': count, 'production_sections': sections,
            'excluded_test_helpers': 0,
        }
        for key, value in expected.items():
            assert provenance.get(key) == value, (module, key, provenance.get(key), value)

        mapping = record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == relative
        assert mapping['module'] == module
        assert check(module, stem + '_translation_map.json',
                     stem + '_source_inventory.json', bodies + interfaces)
        declared = declarations(module)
        for group in ('functions', 'macros', 'closures', 'async_blocks'):
            for item in mapping[group]:
                assert item.get('status') == 'translated', (module, group, item)
                assert item.get('v_symbols'), (module, group, 'empty mapping', item)
                assert all(symbol in declared for symbol in item['v_symbols']), (
                    module, group, 'missing implementation', item)
                assert item.get('v_files'), (module, group, 'missing files', item)
                assert all((repo_path(ROOT, name)).is_file() and not name.endswith('_test.v')
                           for name in item['v_files']), (module, group, item)
                assert all(not declared[symbol].endswith('_test.v')
                           for symbol in item['v_symbols']), (module, group, item)

        production = ''.join(raw.decode().splitlines(keepends=True)[:last])
        masked, _ = mask_rust(production)
        line_at = lambda offset: masked[:offset].count('\n') + 1
        macros = [(line_at(m.start()), m[1] + '!') for m in re.finditer(
            r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)]
        assert macros == [(m['source_line'],
                           (m.get('rust_name') or m['name']).rstrip('!') + '!')
                          for m in mapping['macros']], (module, 'macro coverage differs')
        closures = closure_sites(masked)
        assert [line for line, _, _ in closures] == [c['source_line']
                                                   for c in mapping['closures']], (
            module, 'closure coverage differs')
        for (_, start, end), closure in zip(closures, mapping['closures']):
            assert closure.get('source_parameters') == production[start:end], (
                module, 'closure parameters differ', closure)
            assert closure.get('ownership'), (module, 'missing capture ownership', closure)
        derives = [line_at(m.start()) for m in re.finditer(r'#\[derive\([^]]*\)\]', masked)]
        assert derives == sorted({d['source_line'] for d in mapping['derives']}), (
            module, 'derive coverage differs')
        for derive in mapping['derives']:
            assert derive.get('v_symbols') or derive.get('adaptation'), (module, derive)
            assert all((repo_path(ROOT, name)).is_file() for name in derive['v_files'])
        async_blocks = [line_at(m.start()) for m in re.finditer(
            r'\basync\s+(?:move\s+)?\{', masked)]
        assert async_blocks == [a['source_line'] for a in mapping['async_blocks']], (
            module, 'async-block coverage differs')
        for key, expected_count in (
            ('production_macros', len(macros)), ('closures', len(closures)),
            ('derives', len(derives)), ('separate_async_blocks', len(async_blocks)),
        ):
            assert provenance[key] == expected_count, (module, key, expected_count)

        ledger = record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [
            (c['source_line'], c['text']) for c in ledger['comments']
        ], (module, 'comment preservation coverage differs')
        for comment in ledger['comments']:
            block = '// ' + comment['marker'] + '\n' + '\n'.join(
                '// ' + line for line in comment['text'].splitlines())
            assert block in (repo_path(ROOT, comment['v_file'])).read_text(), (
                module, 'missing source comment', comment['marker'])
            symbols = comment.get('implementation_symbols') or (
                [comment['implementation_symbol']] if comment.get('implementation_symbol') else [])
            assert symbols and all(symbol in declared for symbol in symbols), (
                module, 'comment lacks implementation mapping', comment['marker'])
            adapted = comment.get('translated_comment')
            assert adapted and adapted in (repo_path(ROOT, comment['translated_v_file'])).read_text(), (
                module, 'missing adapted comment', comment['marker'])
            assert comment['translated_v_file'] != comment['v_file'], (
                module, 'adapted comment must accompany implementation', comment['marker'])

        totals['production_bodies'] += bodies
        totals['interface_declarations'] += interfaces
        totals['comments'] += count
        print(f'rank {rank}: {bodies} bodies, {interfaces} declarations, {count} comments, '
              f'{len(macros)} macros, {len(closures)} closures, {len(derives)} derives, '
              f'{len(async_blocks)} async blocks verified')
    print(json.dumps(totals, sort_keys=True))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', choices=[port[1] for port in PORTS])
    args = parser.parse_args()
    audit(args.source_root, args.module)
