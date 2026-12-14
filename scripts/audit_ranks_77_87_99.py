#!/usr/bin/env python3
"""Verify pinned-source coverage for the three independently translated modules.

Usage: python3 scripts/audit_ranks_77_87_99.py /path/to/pinned/zed
Use --module MODULE to audit a completed translation before the remaining ones.
This checks source identity and traceability; behavior and ownership are compiled
and exercised separately by the module validation scripts.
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
    (77, 'branchpicker', 'branch_picker', 'crates/git_ui/src/branch_picker.rs',
     'b8e91a1fc33db763ebf594655b38781b2f3f33b1fdb18310154ed365d89bf648',
     2187, 67, 0, 31, 2),
    (87, 'settingsstore', 'settings_store', 'crates/settings/src/settings_store.rs',
     'a7d18df1537a784314c002bbabace5f07052977898fde33318f547ddf25ce523',
     1707, 81, 9, 114, 3),
    (99, 'agentserverstore', 'agent_server_store', 'crates/project/src/agent_server_store.rs',
     '19202cf68f2dd188a6b2513be0a1c90fe1c13f45fee1476129951448e550b2aa',
     2032, 93, 3, 123, 1),
]


def record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def classify_nested_helpers(source_inventory):
    # A local function inherits its containing test-only function's cfg. In
    # settings_store.rs this excludes `trail`, nested in update_user_settings.
    functions = source_inventory['functions']
    for function in functions:
        if any(parent['test_only']
               and parent['source_line'] < function['source_line'] <= parent['end_line']
               for parent in functions):
            function['test_only'] = True


def audit(source_root, selected):
    totals = dict(production_bodies=0, interface_declarations=0, comments=0)
    top = (ROOT / 'translations/rankings/top200.txt').read_text()
    for rank, module, stem, relative, digest, last, bodies, interfaces, count, excluded in PORTS:
        if selected and module not in selected:
            continue
        assert re.search(rf'^\s*{rank}\s+\d+\s+\d+\s+{re.escape(relative)}$', top, re.M)
        path = source_root / relative
        if not path.exists():
            path = source_root / Path(relative).name
        raw = path.read_bytes()
        assert hashlib.sha256(raw).hexdigest() == digest, f'{module}: wrong source revision'
        actual = inventory(path, True, True, True, True)
        classify_nested_helpers(actual)
        saved = record(stem, 'source_inventory')
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line',
                  'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(f) for f in actual['functions']] == [
            signature(f) for f in saved['functions']
        ], f'{module}: source function inventory differs'
        assert actual['comments'] == saved['comments'], f'{module}: source comments differ'
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last}]
        production_functions = [f for f in actual['functions'] if not f['test_only']]
        assert sum(not f.get('declaration_only') for f in production_functions) == bodies
        assert sum(bool(f.get('declaration_only')) for f in production_functions) == interfaces
        assert sum(f['test_only'] for f in actual['functions']) == excluded
        assert len(actual['comments']) == count

        provenance = record(stem, 'upstream')
        assert provenance['commit'] == COMMIT and provenance['path'] == relative
        assert provenance['sha256'] == digest and provenance['bytes'] == len(raw)
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert provenance['git_blob'] == blob
        assert provenance['license'] == 'GPL-3.0-or-later'
        assert provenance['production_functions'] == bodies
        assert provenance['interface_declarations'] == interfaces
        assert provenance['production_comments'] == count
        assert provenance['excluded_test_helpers'] == excluded

        mapping = record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == relative
        assert check(module, stem + '_translation_map.json',
                     stem + '_source_inventory.json', bodies + interfaces)
        declared = declarations(module)
        test_spans = [(f['source_line'], f['end_line']) for f in actual['functions']
                      if f['test_only']]

        def is_production(line):
            return not any(first <= line <= end for first, end in test_spans)

        for group in ('functions', 'macros', 'closures', 'async_blocks'):
            for item in mapping[group]:
                if item.get('status') == 'excluded_test':
                    assert not is_production(item['source_line']), (module, group, item)
                    continue
                assert item.get('status') == 'translated', (module, group, item)
                assert item.get('v_symbols'), (module, group, 'empty mapping', item)
                assert all(symbol in declared for symbol in item['v_symbols']), (
                    module, group, 'missing implementation', item)
                assert item.get('v_files'), (module, group, 'missing V files', item)
                assert all((repo_path(ROOT, name)).is_file() and not name.endswith('_test.v')
                           for name in item['v_files']), (module, group, item)
                assert all(not declared[symbol].endswith('_test.v')
                           for symbol in item['v_symbols']), (module, group, item)

        production = ''.join(raw.decode().splitlines(keepends=True)[:last])
        masked, _ = mask_rust(production)
        line_at = lambda offset: masked[:offset].count('\n') + 1
        macros = [(line_at(m.start()), m[1] + '!') for m in re.finditer(
            r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)
            if is_production(line_at(m.start()))]
        recorded_macros = [(m['source_line'],
                            (m.get('rust_name') or m['name']).rstrip('!') + '!')
                           for m in mapping['macros'] if m['status'] != 'excluded_test']
        assert macros == recorded_macros, f'{module}: macro coverage differs'
        closures = [(line, start, end) for line, start, end in closure_sites(masked)
                    if is_production(line)]
        recorded_closures = [c for c in mapping['closures'] if c['status'] != 'excluded_test']
        assert [line for line, _, _ in closures] == [c['source_line'] for c in recorded_closures], (
            module, 'closure coverage differs')
        for (_, start, end), closure in zip(closures, recorded_closures):
            if 'source_parameters' in closure:
                assert closure['source_parameters'] == production[start:end]
            assert closure.get('ownership'), (module, 'missing capture ownership', closure)
        derives = [line_at(m.start()) for m in re.finditer(r'#\[derive\([^]]*\)\]', masked)
                   if is_production(line_at(m.start()))]
        assert derives == sorted({d['source_line'] for d in mapping['derives']
                                  if d.get('status') != 'excluded_test'}), (
            module, 'derive coverage differs')
        for derive in mapping['derives']:
            assert derive.get('v_symbols') or derive.get('adaptation'), (module, derive)
            assert all((repo_path(ROOT, name)).is_file() for name in derive['v_files'])
        async_blocks = [line_at(m.start()) for m in re.finditer(r'\basync\s+(?:move\s+)?\{', masked)
                        if is_production(line_at(m.start()))]
        assert async_blocks == [a['source_line'] for a in mapping['async_blocks']
                                if a['status'] != 'excluded_test'], (
            module, 'async block coverage differs')
        for key, expected_count in (
            ('production_macros', len(macros)),
            ('closures', len(closures)),
            ('derives', len(derives)),
            ('separate_async_blocks', len(async_blocks)),
        ):
            assert provenance[key] == expected_count, (module, key, expected_count)

        ledger = record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [
            (c['source_line'], c['text']) for c in ledger['comments']
        ], f'{module}: comment preservation coverage differs'
        for comment in ledger['comments']:
            block = '// ' + comment['marker'] + '\n' + '\n'.join(
                '// ' + line for line in comment['text'].splitlines())
            assert block in (repo_path(ROOT, comment['v_file'])).read_text(), (
                module, 'missing exact comment', comment['marker'])
            symbols = comment.get('implementation_symbols') or (
                [comment['implementation_symbol']] if comment.get('implementation_symbol') else [])
            assert symbols and all(symbol in declared for symbol in symbols), (
                module, 'missing comment implementation', comment['marker'])
            adapted = comment.get('translated_comment')
            assert adapted and adapted in (repo_path(ROOT, comment['translated_v_file'])).read_text(), (
                module, 'missing adapted comment beside implementation', comment['marker'])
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
