#!/usr/bin/env python3
"""Audit ranks 69, 71 and 100 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_69_71_100.py /path/to/pinned/zed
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
from check_translation import check, declarations, check_parallel_port_comments
from audit_ranks_94_96_98 import closure_sites


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [{'rank': 69,
  'module': 'gpuijournal',
  'stem': 'journal',
  'path': 'crates/gpui/src/profiler/journal.rs',
  'sha256': 'f3e4dd3ea6fbb101d1bd1a192345731629782cc42c91bae53caf99a0dc04d77f',
  'git_blob': '4c810f86b3248f44b937ec6f63b828f24a39d139',
  'bytes': 134837,
  'lines': 3544,
  'last': 1513,
  'bodies': 90,
  'interfaces': 3,
  'excluded': 5,
  'comments': 281,
  'excluded_spans': [(803, 806)],
  'cargo': 'crates/gpui/Cargo.toml',
  'cargo_blob': '415400b4738c51f34a23e2e93d84e8fee8707106',
  'license': 'Apache-2.0'},
 {'rank': 71,
  'module': 'actionlog',
  'stem': 'action_log',
  'path': 'crates/action_log/src/action_log.rs',
  'sha256': '6d4f25936516270825545b6fde19d3573cdb5e5d00883e67faf889480b0f411a',
  'git_blob': '0100e7fe28c66d110266f76da2c974b01cf098fd',
  'bytes': 131581,
  'lines': 3544,
  'last': 1305,
  'bodies': 43,
  'interfaces': 0,
  'excluded': 1,
  'comments': 56,
  'cargo': 'crates/action_log/Cargo.toml',
  'cargo_blob': '88a86c9684c964f791bf77d09ba5bc44f7cf8126',
  'license': 'GPL-3.0-or-later'},
 {'rank': 100,
  'module': 'buffercodegen',
  'stem': 'buffer_codegen',
  'path': 'crates/agent_ui/src/buffer_codegen.rs',
  'sha256': '7e0ce8feb696243b7a0047c4e3f4ec92a2ae2407e5f74db1d97cdb8398ddb308',
  'git_blob': '5dd2455d39e97f822fe02aff9fac2608c739cc12',
  'bytes': 104116,
  'lines': 2680,
  'last': 1640,
  'bodies': 43,
  'interfaces': 0,
  'excluded': 2,
  'comments': 26,
  'cargo': 'crates/agent_ui/Cargo.toml',
  'cargo_blob': 'e6be8b373d8a3726dc69dcedf5e25be545cc9911',
  'license': 'GPL-3.0-or-later'}]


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
        ranking = next(line.split() for line in (ROOT / 'translations/rankings/top200.txt').read_text().splitlines()
                       if line.split() and line.split()[0] == str(rank))
        assert ranking == [str(rank), str(port['bytes']), str(port['lines']), port['path']]
        raw = (source_root / port['path']).read_bytes()
        assert len(raw) == port['bytes'] and raw.count(b'\n') == port['lines']
        assert hashlib.sha256(raw).hexdigest() == port['sha256'], f'rank {rank}: wrong source'
        assert git_blob(raw) == port['git_blob'], f'rank {rank}: wrong Git blob'
        cargo = (source_root / port['cargo']).read_bytes()
        assert git_blob(cargo) == port['cargo_blob'], f'rank {rank}: wrong Cargo manifest'
        assert ('license = "'+port["license"]+'"').encode() in cargo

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
        assert upstream['license'] == port['license']
        mapping = read_record(stem, 'translation_map')
        assert mapping['commit'] == COMMIT and mapping['source'] == port['path']
        assert mapping['module'] == module
        assert check(module, f'{stem}_translation_map.json', f'{stem}_source_inventory.json',
                     port['bodies'] + port['interfaces'])
        assert check_parallel_port_comments(module, stem, port['comments'],
                                            port['last'], port['excluded'])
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
            assert '// SPDX-License-Identifier: '+port['license'] in source.read_text()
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
