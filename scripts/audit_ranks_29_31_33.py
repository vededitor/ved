#!/usr/bin/env python3
"""Audit ranks 29, 31 and 33 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_29_31_33.py /path/to/pinned/zed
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
        'rank': 29, 'module': 'inlayhints', 'stem': 'inlay_hints',
        'path': 'crates/editor/src/inlays/inlay_hints.rs',
        'sha256': '30f87d797ce03c46049da3b8fd0859f310dfd288ec93f59b9c354ecc48f7103f',
        'git_blob': '3afd8c12adf8c333328b666bf0cd31730da3e137',
        'bytes': 310265, 'lines': 7424, 'last': 1723,
        'bodies': 39, 'interfaces': 0, 'excluded': 0, 'comments': 55,
        'cargo': 'crates/editor/Cargo.toml',
        'cargo_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9',
    },
    {
        'rank': 31, 'module': 'projectcore', 'stem': 'project_core',
        'path': 'crates/project/src/project.rs',
        'sha256': '3a5060e4d987b6a035ac37039977aefd27c6588157fc2032262e8baa6b7ffe60',
        'git_blob': 'd036d7c5b0a69409c6212b12007be11e9874a63b',
        'bytes': 265745, 'lines': 7524, 'last': 7483,
        'bodies': 342, 'interfaces': 4, 'excluded': 12, 'comments': 244,
        'cargo': 'crates/project/Cargo.toml',
        'cargo_blob': 'eb7e0ba9c446d124d11d61084ed033b19fa702b1',
    },
    {
        'rank': 33, 'module': 'gitrepository', 'stem': 'git_repository',
        'path': 'crates/git/src/repository.rs',
        'sha256': '80552bf52ae46907fdee89d47b897d3a853b11da84cb1d47402a4b5291e93670',
        'git_blob': 'be442f7af725053d97afb8d79c1ebdee0f89cb7f',
        'bytes': 249671, 'lines': 7183, 'last': 4275,
        'bodies': 152, 'interfaces': 62, 'excluded': 2, 'comments': 222,
        'cargo': 'crates/git/Cargo.toml',
        'cargo_blob': '551a9253182b8b4f170c77272d2f02c8439b833e',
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
                    ('// ' + line).rstrip() for line in translated_text.splitlines())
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
