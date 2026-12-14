#!/usr/bin/env python3
"""Audit ranks 91, 93 and 95 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_91_93_95.py /path/to/pinned/zed
This checks source identity and translation coverage. Behavioral and ownership
checks are separate, because a declaration inventory cannot prove equivalence.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, declarations, check_ranked_comments_and_macros
from audit_ranks_94_96_98 import closure_sites


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    {
        'rank': 91, 'module': 'cloudmodels', 'stem': 'cloud_models',
        'path': 'crates/language_models_cloud/src/language_models_cloud.rs',
        'sha256': '72231ca0b737e95e00afd052d7efbcf3c61ffca314882f3aeda473f20c14ec3b',
        'git_blob': '5d51126997d1e46204ce12642fda1f49bd81f71b',
        'bytes': 115787, 'lines': 2908, 'last': 1399,
        'bodies': 35, 'interfaces': 4, 'excluded': 0, 'comments': 51,
        'cargo': 'crates/language_models_cloud/Cargo.toml',
        'cargo_blob': '611106cab8f06d6918665ef728f6cdda6386c3e5',
    },
    {
        'rank': 93, 'module': 'columnarselection', 'stem': 'columnar_selection',
        'path': 'crates/editor/src/columnar_selection.rs',
        'sha256': 'a961e829a82b11d35047bd3226154cf1113292495473766f201b90f30c0e8e75',
        'git_blob': '99654c89c25628737b1ae9f81584aa1372623e6c',
        'bytes': 113955, 'lines': 2852, 'last': 600,
        'bodies': 22, 'interfaces': 0, 'excluded': 3, 'comments': 0,
        # These cfg(test) blocks instrument production functions. Their
        # closures are test-only even though their enclosing methods are not.
        'excluded_spans': [(496, 500), (517, 521)],
        'cargo': 'crates/editor/Cargo.toml',
        'cargo_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9',
    },
    {
        'rank': 95, 'module': 'editorselection', 'stem': 'editor_selection',
        'path': 'crates/editor/src/selection.rs',
        'sha256': '34cefd499825f265c93c0685cb0c680a7ab7ade25da40a6f8eb0aa101edea23d',
        'git_blob': '3b09dc6fec6e287b40e75b69854120f0429aea8c',
        'bytes': 109171, 'lines': 2822, 'last': 2822,
        'bodies': 67, 'interfaces': 0, 'excluded': 0, 'comments': 73,
        'cargo': 'crates/editor/Cargo.toml',
        'cargo_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9',
    },
]


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def read_record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def excluded_site(functions, line):
    return any(f['test_only'] and f['source_line'] <= line <= f['end_line']
               for f in functions)


def audit_sites(rank, group, items, expected, declared, functions):
    assert [item['source_line'] for item in items] == expected, (
        f'rank {rank}: {group} source sites differ from the pinned source')
    for item in items:
        excluded = excluded_site(functions, item['source_line'])
        assert (item.get('status') == 'excluded_test') == excluded, (rank, group, item)
        if excluded:
            assert not item.get('v_symbols'), (rank, group, 'test has production mappings', item)
            continue
        assert item.get('status') == 'translated', (rank, group, item)
        assert item.get('v_symbols'), (rank, group, 'empty mapping', item)
        assert all(symbol in declared for symbol in item['v_symbols']), (
            rank, group, 'missing V declaration', item)
        assert item.get('v_files') and all((repo_path(ROOT, file)).is_file() for file in item['v_files'])
        if group in ('closures', 'async_blocks'):
            assert item.get('ownership'), (rank, group, 'missing ownership adaptation', item)


def audit(source_root):
    totals = {'production_bodies': 0, 'interface_declarations': 0,
              'excluded_helpers': 0, 'comments': 0,
              'macros': 0, 'closures': 0, 'derives': 0, 'async_blocks': 0}
    for port in PORTS:
        rank, module, stem = port['rank'], port['module'], port['stem']
        raw = (source_root / port['path']).read_bytes()
        assert len(raw) == port['bytes'] and raw.count(b'\n') == port['lines']
        assert hashlib.sha256(raw).hexdigest() == port['sha256'], f'rank {rank}: wrong source'
        assert git_blob(raw) == port['git_blob'], f'rank {rank}: wrong Git blob'
        cargo = (source_root / port['cargo']).read_bytes()
        assert git_blob(cargo) == port['cargo_blob'], f'rank {rank}: wrong Cargo manifest'
        assert b'license = "GPL-3.0-or-later"' in cargo

        actual = inventory(source_root / port['path'], True, True, True, True)
        recorded = read_record(stem, 'source_inventory')
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line',
                  'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(f) for f in actual['functions']] == [
            signature(f) for f in recorded['functions']], f'rank {rank}: function inventory mismatch'
        assert actual['comments'] == recorded['comments'], f'rank {rank}: comment inventory mismatch'
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': port['last']}]
        functions = actual['functions']
        assert sum(not f['test_only'] and not f.get('declaration_only') for f in functions) == port['bodies']
        assert sum(not f['test_only'] and bool(f.get('declaration_only')) for f in functions) == port['interfaces']
        assert sum(f['test_only'] for f in functions) == port['excluded']
        assert len(actual['comments']) == port['comments']

        upstream = read_record(stem, 'upstream')
        assert upstream['commit'] == COMMIT and upstream['path'] == port['path']
        assert upstream['sha256'] == port['sha256'] and upstream['git_blob'] == port['git_blob']
        assert upstream['license'] == 'GPL-3.0-or-later'
        mapping = read_record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == port['path']
        assert mapping['module'] == module
        assert check(module, f'{stem}_translation_map.json', f'{stem}_source_inventory.json',
                     port['bodies'] + port['interfaces'])
        assert check_ranked_comments_and_macros(module, stem, Path(port['path']).name,
                                                port['comments'], port['last'])
        declared = declarations(module)
        site_functions = functions + [
            {'source_line': start, 'end_line': end, 'test_only': True}
            for start, end in port.get('excluded_spans', [])]

        production = ''.join(raw.decode().splitlines(keepends=True)[:port['last']])
        masked, _ = mask_rust(production)
        macros = [(masked[:match.start()].count('\n') + 1, match[1] + '!')
                  for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)]
        audit_sites(rank, 'macros', mapping.get('macros', []),
                    [line for line, _ in macros], declared, site_functions)
        assert [name for _, name in macros] == [
            (item.get('rust_name') or item.get('name', '')).rstrip('!') + '!'
            for item in mapping['macros']], f'rank {rank}: macro names differ'
        closures = closure_sites(masked)
        audit_sites(rank, 'closures', mapping.get('closures', []),
                    [line for line, _, _ in closures], declared, site_functions)
        for (_, start, end), item in zip(closures, mapping['closures']):
            if 'source_parameters' in item:
                assert item['source_parameters'] == production[start:end]
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked)]
        audit_sites(rank, 'async_blocks', mapping.get('async_blocks', []),
                    async_lines, declared, site_functions)
        derives = [masked[:match.start()].count('\n') + 1
                   for match in re.finditer(r'#\[derive\([^]]*\)\]', masked)]
        assert derives == sorted({item['source_line'] for item in mapping.get('derives', [])})
        for item in mapping.get('derives', []):
            assert item.get('v_symbols') or item.get('adaptation'), (rank, 'unexplained derive', item)
            assert all(symbol in declared for symbol in item.get('v_symbols', []))
            assert item.get('v_files') and all((repo_path(ROOT, file)).is_file() for file in item['v_files'])

        ledger = read_record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [
            (c['source_line'], c['text']) for c in ledger['comments']]
        for comment in ledger['comments']:
            block = '// ' + comment['marker'] + '\n' + '\n'.join(
                '// ' + line for line in comment['text'].splitlines())
            files = comment.get('v_files') or [comment['v_file']]
            assert any(block in (repo_path(ROOT, file)).read_text() for file in files), (
                rank, 'missing original comment', comment['marker'])
            symbols = comment.get('implementation_symbols') or (
                [comment['implementation_symbol']] if comment.get('implementation_symbol') else [])
            assert symbols and all(symbol in declared for symbol in symbols), (
                rank, 'comment lacks implementation mapping', comment['marker'])
            translated_file = comment.get('translated_v_file')
            translated_marker = comment.get('translated_marker')
            translated_text = comment.get('translated_comment')
            assert translated_file and translated_text, (
                rank, 'comment lacks an adapted explanation beside V logic', comment['marker'])
            assert Path(translated_file).name != 'source_comments.v'
            if translated_marker:
                adapted = '// ' + translated_marker + '\n' + '\n'.join(
                    '// ' + line for line in translated_text.splitlines())
            else:
                assert translated_text.lstrip().startswith('//'), (
                    rank, 'adapted comment has no marker or V comment syntax', comment['marker'])
                adapted = '\n'.join(line.lstrip() for line in translated_text.splitlines())
            implementation = '\n'.join(line.lstrip() for line in (repo_path(ROOT, translated_file)).read_text().splitlines())
            assert adapted in implementation, (rank, 'adapted comment missing', translated_marker)

        for source in (repo_path(ROOT, module)).glob('*.v'):
            assert '// SPDX-License-Identifier: GPL-3.0-or-later' in source.read_text()
        totals['production_bodies'] += port['bodies']
        totals['interface_declarations'] += port['interfaces']
        totals['excluded_helpers'] += port['excluded']
        totals['comments'] += port['comments']
        totals['macros'] += sum(not excluded_site(site_functions, line) for line, _ in macros)
        totals['closures'] += sum(not excluded_site(site_functions, line) for line, _, _ in closures)
        totals['derives'] += len(derives)
        totals['async_blocks'] += sum(not excluded_site(site_functions, line) for line in async_lines)
        print(f"rank {rank}: {port['bodies']} bodies, {port['interfaces']} declarations, "
              f"{port['excluded']} excluded helpers, {port['comments']} comments; "
              f'{len(macros)} macros, {len(closures)} closures, {len(derives)} derives, '
              f'{len(async_lines)} async blocks verified')
    print(json.dumps(totals, sort_keys=True))


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]))
