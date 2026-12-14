#!/usr/bin/env python3
"""Audit the exact pinned SSH and WGPU production sources against their V ports.

Usage: python3 scripts/audit_ranks_89_97.py /path/to/pinned/zed [--module MODULE]
The source root may also contain ssh.rs and wgpu_renderer.rs directly.
This establishes source identity and traceability; native builds, behavioral
checks, and negative ownership fixtures are separate validation gates.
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
    (89, 'remotessh', 'ssh', 'crates/remote/src/transport/ssh.rs',
     '1693f5ebaedd851d81023fa593a8fcd15810e16c', 2332, 75, 108,
     'GPL-3.0-or-later'),
    (97, 'wgpurenderer', 'wgpu_renderer', 'crates/gpui_wgpu/src/wgpu_renderer.rs',
     'a9b32890dc549fdea050b0902c634034cfb43a0a', 2573, 61, 141,
     'Apache-2.0'),
]


def record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def audit(source_root, selected=None):
    top = (ROOT / 'translations/rankings/top200.txt').read_text()
    totals = {'production_bodies': 0, 'comments': 0}
    # Each port is pushed separately. Default to the modules included in this
    # commit; a present module must still have every inventory and mapping.
    if selected is None:
        selected = [port[1] for port in PORTS if (repo_path(ROOT, port[1])).is_dir()]
        assert selected, 'No rank 89/97 translation is present in this checkout'
    for rank, module, stem, relative, blob, last, bodies, count, license_id in PORTS:
        if module not in selected:
            continue
        ranked = re.search(
            rf'^\s*{rank}\s+(\d+)\s+(\d+)\s+{re.escape(relative)}$', top, re.M)
        assert ranked, (module, 'missing from top 200.txt')
        path = source_root / relative
        if not path.exists():
            path = source_root / Path(relative).name
        raw = path.read_bytes()
        actual_blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert actual_blob == blob, (module, 'source differs from pinned GitHub blob')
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
        assert not any(f['test_only'] or f.get('declaration_only') for f in actual['functions'])
        assert len(actual['functions']) == bodies and len(actual['comments']) == count

        provenance = record(stem, 'upstream')
        expected = {
            'rank': rank, 'repository': 'https://github.com/zed-industries/zed',
            'commit': COMMIT, 'path': relative, 'git_blob': blob,
            'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw),
            'lines': raw.count(b'\n'), 'license': license_id,
            'production_functions': bodies, 'interface_declarations': 0,
            'production_comments': count, 'production_sections': sections,
            'excluded_test_helpers': 0,
        }
        for key, value in expected.items():
            assert provenance.get(key) == value, (module, key, provenance.get(key), value)

        mapping = record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == relative
        assert mapping['module'] == module
        assert check(module, stem + '_translation_map.json',
                     stem + '_source_inventory.json', bodies)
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
        totals['comments'] += count
        print(f'rank {rank}: {bodies} bodies, {count} comments, '
              f'{len(macros)} macros, {len(closures)} closures, {len(derives)} derives, '
              f'{len(async_blocks)} async blocks mapped to production V')
    return totals


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', choices=[port[1] for port in PORTS])
    args = parser.parse_args()
    audit(args.source_root, args.module)
