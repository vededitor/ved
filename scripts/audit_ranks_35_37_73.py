#!/usr/bin/env python3
"""Audit exact Rust sources, function mappings, comments and ownership adaptations.

Usage: python3 scripts/audit_ranks_35_37_73.py /path/to/pinned/zed [--rank N]
The rank selector permits an independent audit before each incremental main push.
This is a source-coverage audit; it does not establish behavioral equivalence.
"""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import re

from source_inventory import inventory, mask_rust
from check_translation import check, declarations, check_ranked_comments_and_macros
from audit_ranks_94_96_98 import closure_sites


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    {
        'rank': 35, 'module': 'terminalcore', 'stem': 'terminal_core',
        'path': 'crates/terminal/src/terminal.rs',
        'sha256': 'fe9a378dc60a5d5fdc060ae8aa427c9d9b8fca39ca98e926c207a01ff03eae96',
        'git_blob': 'a2c7c3f84089bf1f53b5ad0dba661796d7431da3',
        'bytes': 240723, 'lines': 6510,
        'sections': [(1, 554), (609, 3673)],
        'bodies': 161, 'interfaces': 0, 'excluded': 3, 'comments': 255,
        'cargo': 'crates/terminal/Cargo.toml',
        'cargo_blob': 'a46453696aceb65149bbe463427626700f0802fb',
        'license': 'GPL-3.0-or-later',
    },
    {
        'rank': 37, 'module': 'gpuidiv', 'stem': 'gpui_div',
        'path': 'crates/gpui/src/elements/div.rs',
        'sha256': '3b3c61655357fe87015b447dc3ec02a37e9941296203aeef20bdf7009d340100',
        'git_blob': '754a975419427990e514dfdd4c53cf0b95bb6125',
        'bytes': 233887, 'lines': 5865, 'sections': [(1, 4538)],
        'bodies': 210, 'interfaces': 1, 'excluded': 0, 'comments': 688,
        'cargo': 'crates/gpui/Cargo.toml',
        'cargo_blob': '415400b4738c51f34a23e2e93d84e8fee8707106',
        'license': 'Apache-2.0',
    },
    {
        'rank': 73, 'module': 'textbuffer', 'stem': 'text_buffer',
        'path': 'crates/text/src/text.rs',
        'sha256': '638b1357f31b77c2fb9d7acf4d1e4dcbfb19fecc81b261702a4e3badae0bb91a',
        'git_blob': '6718afdecb5266fcec91e42b74afff241d71e160',
        'bytes': 130237, 'lines': 3885, 'sections': [(1, 3885)],
        'bodies': 268, 'interfaces': 6, 'excluded': 7, 'comments': 95,
        'cargo': 'crates/text/Cargo.toml',
        'cargo_blob': 'de64476d43166b5e76c6430fbfd1c1bcf5b642f2',
        'license': 'GPL-3.0-or-later',
    },
]


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def read_record(stem, suffix):
    return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())


def production_text(text, sections):
    """Remove inline test modules without shifting the remaining source locations."""
    return ''.join(
        line if any(start <= number <= end for start, end in sections)
        else re.sub(r'[^\n]', ' ', line)
        for number, line in enumerate(text.splitlines(keepends=True), 1)
    )


def excluded_site(functions, line):
    return any(item['test_only'] and item['source_line'] <= line <= item['end_line']
               for item in functions)


def audit_sites(port, group, items, lines, declared, functions):
    rank = port['rank']
    assert [item['source_line'] for item in items] == lines, (
        rank, group, 'source sites differ from the pinned Rust source')
    for item in items:
        excluded = excluded_site(functions, item['source_line'])
        assert (item.get('status') == 'excluded_test') == excluded, (rank, group, item)
        if excluded:
            assert not item.get('v_symbols'), (rank, group, 'excluded site maps to production')
            continue
        assert item.get('status') == 'translated', (rank, group, item)
        assert item.get('v_symbols'), (rank, group, 'empty implementation mapping', item)
        for symbol in item['v_symbols']:
            assert symbol in declared, (rank, group, 'missing V declaration', symbol)
            assert declared[symbol] in item['v_files'], (
                rank, group, 'mapped file does not declare symbol', symbol)
        assert item.get('v_files') and all((repo_path(ROOT, file)).is_file() for file in item['v_files'])
        if group in ('closures', 'async_blocks'):
            assert item.get('ownership'), (rank, group, 'missing capture ownership adaptation')


def audit(source_root, selected=None):
    totals = dict(production_bodies=0, interface_declarations=0, excluded_helpers=0,
                  comments=0, macros=0, closures=0, derives=0, async_blocks=0)
    for port in PORTS:
        if selected and port['rank'] not in selected:
            continue
        rank, module, stem = port['rank'], port['module'], port['stem']
        raw = (source_root / port['path']).read_bytes()
        assert len(raw) == port['bytes'] and raw.count(b'\n') == port['lines']
        assert hashlib.sha256(raw).hexdigest() == port['sha256'], (rank, 'wrong source hash')
        assert git_blob(raw) == port['git_blob'], (rank, 'wrong source Git blob')
        cargo = (source_root / port['cargo']).read_bytes()
        assert git_blob(cargo) == port['cargo_blob'], (rank, 'wrong license manifest')
        assert f'license = "{port["license"]}"'.encode() in cargo

        actual = inventory(source_root / port['path'], True, True, True, True)
        recorded = read_record(stem, 'source_inventory')
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line',
                  'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert list(map(signature, actual['functions'])) == list(map(signature, recorded['functions']))
        assert actual['comments'] == recorded['comments'], (rank, 'comment inventory differs')
        sections = [dict(start_line=start, end_line=end) for start, end in port['sections']]
        assert actual['production_sections'] == recorded['production_sections'] == sections
        functions = actual['functions']
        assert sum(not f['test_only'] and not f.get('declaration_only') for f in functions) == port['bodies']
        assert sum(not f['test_only'] and bool(f.get('declaration_only')) for f in functions) == port['interfaces']
        assert sum(f['test_only'] for f in functions) == port['excluded']
        assert len(actual['comments']) == port['comments']

        upstream = read_record(stem, 'upstream')
        assert upstream['commit'] == COMMIT and upstream['path'] == port['path']
        assert upstream['sha256'] == port['sha256'] and upstream['git_blob'] == port['git_blob']
        assert upstream['license'] == port['license']
        mapping = read_record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == port['path']
        assert mapping['module'] == module
        assert check(module, f'{stem}_translation_map.json', f'{stem}_source_inventory.json',
                     port['bodies'] + port['interfaces'])
        assert check_ranked_comments_and_macros(
            module, stem, Path(port['path']).name, port['comments'],
            port['sections'][-1][1], production_sections=sections)
        declared = declarations(module)
        audit_sites(port, 'functions', mapping['functions'],
                    [f['source_line'] for f in functions], declared, functions)

        production = production_text(raw.decode(), port['sections'])
        masked, _ = mask_rust(production)
        macros = [(masked[:match.start()].count('\n') + 1, match[1] + '!')
                  for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)]
        audit_sites(port, 'macros', mapping.get('macros', []),
                    [line for line, _ in macros], declared, functions)
        assert [name for _, name in macros] == [
            (item.get('rust_name') or item.get('name', '')).rstrip('!') + '!'
            for item in mapping['macros']], (rank, 'macro names differ')
        closures = closure_sites(masked)
        audit_sites(port, 'closures', mapping.get('closures', []),
                    [line for line, _, _ in closures], declared, functions)
        for (_, start, end), item in zip(closures, mapping['closures']):
            if 'source_parameters' in item:
                assert item['source_parameters'] == production[start:end]
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked)]
        audit_sites(port, 'async_blocks', mapping.get('async_blocks', []),
                    async_lines, declared, functions)
        derives = [masked[:match.start()].count('\n') + 1
                   for match in re.finditer(r'#\[derive\([^]]*\)\]', masked)]
        assert derives == sorted({item['source_line'] for item in mapping.get('derives', [])})
        for item in mapping.get('derives', []):
            assert item.get('v_symbols') or item.get('adaptation'), (rank, 'unexplained derive')
            assert all(symbol in declared for symbol in item.get('v_symbols', []))
            assert item.get('v_files') and all((repo_path(ROOT, file)).is_file() for file in item['v_files'])

        ledger = read_record(stem, 'comment_preservation')
        assert [(c['line'], c['text']) for c in actual['comments']] == [
            (c['source_line'], c['text']) for c in ledger['comments']]
        for comment in ledger['comments']:
            original = '// ' + comment['marker'] + '\n' + '\n'.join(
                '// ' + line for line in comment['text'].splitlines())
            files = comment.get('v_files') or [comment['v_file']]
            assert any(original in (repo_path(ROOT, file)).read_text() for file in files)
            symbols = comment.get('implementation_symbols') or (
                [comment['implementation_symbol']] if comment.get('implementation_symbol') else [])
            assert symbols and all(symbol in declared for symbol in symbols), (
                rank, 'comment lacks implementation mapping', comment['marker'])
            translated_file = comment.get('translated_v_file')
            translated_marker = comment.get('translated_marker')
            translated_text = comment.get('translated_comment')
            assert translated_file and translated_text, (rank, 'missing adapted comment', comment['marker'])
            assert Path(translated_file).name != 'source_comments.v'
            if translated_marker:
                adapted = '// ' + translated_marker + '\n' + '\n'.join(
                    ('// ' + line).rstrip() for line in translated_text.splitlines())
            else:
                assert translated_text.lstrip().startswith('//')
                adapted = '\n'.join(line.lstrip() for line in translated_text.splitlines())
            implementation = '\n'.join(line.lstrip() for line in (repo_path(ROOT, translated_file)).read_text().splitlines())
            assert adapted in implementation, (rank, 'adapted comment missing', comment['marker'])

        for source in (repo_path(ROOT, module)).glob('*.v'):
            assert f'// SPDX-License-Identifier: {port["license"]}' in source.read_text()
        totals['production_bodies'] += port['bodies']
        totals['interface_declarations'] += port['interfaces']
        totals['excluded_helpers'] += port['excluded']
        totals['comments'] += port['comments']
        totals['macros'] += sum(not excluded_site(functions, line) for line, _ in macros)
        totals['closures'] += sum(not excluded_site(functions, line) for line, _, _ in closures)
        totals['derives'] += len(derives)
        totals['async_blocks'] += sum(not excluded_site(functions, line) for line in async_lines)
        print(f"rank {rank}: {port['bodies']} bodies, {port['interfaces']} declarations, "
              f"{port['excluded']} excluded helpers, {port['comments']} comments; "
              f'{len(macros)} macros, {len(closures)} closures, {len(derives)} derives, '
              f'{len(async_lines)} async blocks verified')
    print(json.dumps(totals, sort_keys=True))
    return totals


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--rank', type=int, choices=[35, 37, 73], action='append')
    args = parser.parse_args()
    audit(args.source_root, args.rank)
