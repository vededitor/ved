#!/usr/bin/env python3
"""Audit ranks 63, 65 and 67 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_63_65_67.py /path/to/pinned/zed
This checks source coverage, declarations, comments, macros, closures, derives and async blocks, not behavioral equivalence.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, check_ranked_comments_and_macros


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [{'rank': 63, 'module': 'terminaltool', 'doc_stem': 'terminal_tool', 'path': 'crates/agent/src/tools/terminal_tool.rs', 'blob_sha': '0f0fc8279825feac317e5db28819077303a2669b', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/terminal_tool.rs', 'bytes': 139881, 'lines': 3527, 'sha256': '049669c949269d6f300f3764285702867813c5e7ffcca96cb67c0692e0f14e94', 'production_sections': [{'start_line': 1, 'end_line': 1108}], 'production_last_line': 1108, 'production_bodies': 23, 'interface_declarations': 0, 'excluded_helpers': 0, 'comments': 206, 'production_macros': 32, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '89b61be668c3d757124c147003104a53bb361ece', 'closures': 32, 'derive_sites': 4, 'async_blocks': 2, 'excluded_closures': 0, 'production_closures': 32}, {'rank': 65, 'module': 'pythonlang', 'doc_stem': 'python', 'path': 'crates/languages/src/python.rs', 'blob_sha': 'e63983de9c295c3da15c6053d7bfad15c819ae64', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/languages/src/python.rs', 'bytes': 137043, 'lines': 3810, 'sha256': '21da33e9c5e5e07606002c6263c2513a687e50116d8f540764d79627ddded97d', 'production_sections': [{'start_line': 1, 'end_line': 3023}], 'production_last_line': 3023, 'production_bodies': 108, 'interface_declarations': 0, 'excluded_helpers': 0, 'comments': 77, 'production_macros': 137, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '0040b2356222ed13047df5946e6260dbe20f7b52', 'closures': 110, 'derive_sites': 2, 'async_blocks': 13, 'excluded_closures': 0, 'production_closures': 110}, {'rank': 67, 'module': 'vimobject', 'doc_stem': 'vim_object', 'path': 'crates/vim/src/object.rs', 'blob_sha': '400004bf75fec516cd236b4697477ef43d52c652', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/object.rs', 'bytes': 136366, 'lines': 4113, 'sha256': 'ab0931715651345721f3a700104adee10c0eb80b58a8f15fc69819b4d3695cdb', 'production_sections': [{'start_line': 1, 'end_line': 1944}], 'production_last_line': 1944, 'production_bodies': 44, 'interface_declarations': 0, 'excluded_helpers': 0, 'comments': 100, 'production_macros': 19, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '601c7c5149e937e7c435db100764cb161a53d6a3', 'closures': 76, 'derive_sites': 11, 'async_blocks': 0, 'excluded_closures': 0, 'production_closures': 76}]


def audit_closure_ledger(rank, production, masked, mapping, functions):
    """Compare expression-position closure sites in these exact pinned files.

    This lexical scan masks literals/comments, accepts multiline parameters and
    excludes boolean/bitwise OR positions. Source-level review establishes the
    lowering semantics; this check prevents omitted or relocated ledger entries.
    """
    closures = []
    closing_pipes = set()
    for match in re.finditer(r'\|', masked):
        start = match.start()
        if start in closing_pipes or (start > 0 and masked[start - 1] == '|'):
            continue
        before = masked[max(0, start - 120):start]
        if not re.search(r'(?:\b(?:async\s+)?move\s*|\basync\s*|[(,=:]\s*(?:&\s*(?:mut\s*)?)?|\breturn\s*|=>\s*)$', before):
            continue
        end = masked.find('|', start + 1)
        if end < 0 or re.search(r'[;{}]', masked[start + 1:end]):
            continue
        closing_pipes.add(end)
        closures.append((masked[:start].count('\n') + 1, production[start:end + 1]))
    recorded = mapping.get('closures', [])
    assert len(closures) == {63: 32, 65: 110, 67: 76}[rank]
    assert [line for line, _ in closures] == [item['source_line'] for item in recorded], (
        f'rank {rank}: closure ledger differs from the pinned source')
    excluded_count = 0
    for (line, parameters), item in zip(closures, recorded):
        excluded = any(function['test_only'] and function['source_line'] <= line <= function['end_line']
                       for function in functions)
        assert (item.get('status') == 'excluded_test') == excluded, (
            f'rank {rank}: incorrect test exclusion for closure at line {line}')
        if excluded:
            excluded_count += 1
            assert not item.get('v_symbols'), f'rank {rank}: test closure has production mappings'
        else:
            assert item.get('v_symbols'), f'rank {rank}: empty production closure mapping'
        if 'source_parameters' in item:
            assert item['source_parameters'] == parameters
        if 'signature' in item:
            assert item['signature'].endswith(parameters)
    assert excluded_count == {63: 0, 65: 0, 67: 0}[rank]
    print(f'rank {rank}: all {len(closures)} closure ledger sites agree with pinned source '
          f'({len(closures) - excluded_count} production, {excluded_count} test-only)')


def audit(source_root):
    for port in PORTS:
        rank, module, prefix, relative = (port[key] for key in ('rank', 'module', 'doc_stem', 'path'))
        digest, bodies, declarations, comments, last_line, excluded, macros = (port[key] for key in (
            'sha256', 'production_bodies', 'interface_declarations', 'comments',
            'production_last_line', 'excluded_helpers', 'production_macros'))
        source = source_root / relative
        assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, (
            f'rank {rank}: expected {relative} from Zed {COMMIT}')
        actual = inventory(source, include_production_suffix=True,
                           include_const_fns=True, classify_nested_test_cfg=True,
                           include_qualified_fns=True)
        recorded = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only', 'declaration_only')
        signature = lambda item: tuple(item.get(field) for field in fields)
        assert [signature(item) for item in actual['functions']] == [
            signature(item) for item in recorded['functions']
        ], f'rank {rank}: function inventory differs from the pinned Rust source'
        assert actual['comments'] == recorded['comments'], (
            f'rank {rank}: comment inventory differs from the pinned Rust source')
        assert actual['production_sections'] == port['production_sections']
        production_entries = [item for item in actual['functions'] if not item['test_only']]
        assert sum(not item.get('declaration_only', False) for item in production_entries) == bodies
        assert sum(bool(item.get('declaration_only')) for item in production_entries) == declarations
        assert sum(bool(item['test_only']) for item in actual['functions']) == excluded
        assert len(actual['comments']) == comments

        mapping = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_translation_map.json'))).read_text())
        key = lambda item: (item['source_line'], item['rust_owner'], item['rust_name'])
        mapped_entries = {key(item): item for item in mapping['functions']}
        for item in actual['functions']:
            mapped = mapped_entries.get(key(item))
            assert mapped is not None, f'rank {rank}: missing function {key(item)}'
            assert (mapped['status'] == 'excluded_test') == bool(item['test_only']), (
                f'rank {rank}: incorrect test exclusion for {key(item)}')
            if not item['test_only']:
                assert mapped.get('v_symbols'), f'rank {rank}: empty production mapping for {key(item)}'

        # Preserve physical line numbers while excluding every inline test module.
        production = ''.join(line if any(section['start_line'] <= line_no <= section['end_line']
            for section in port['production_sections']) else '\n'
            for line_no, line in enumerate(source.read_text().splitlines(keepends=True), 1))
        masked, _ = mask_rust(production)
        source_macros, source_excluded_macros = [], []
        for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
            line = masked[:match.start()].count('\n') + 1
            target = source_excluded_macros if any(
                item['test_only'] and item['source_line'] <= line <= item['end_line']
                for item in actual['functions']) else source_macros
            target.append((line, match[1] + '!'))
        macro_key = lambda item: (item['source_line'],
                                  (item.get('rust_name') or item['name']).rstrip('!') + '!')
        mapped_macros = [macro_key(item) for item in mapping.get('macros', [])
                         if item.get('status') != 'excluded_test']
        mapped_excluded_macros = [macro_key(item) for item in mapping.get('macros', [])
                                  if item.get('status') == 'excluded_test']
        mapped_excluded_macros += [macro_key(item) for item in mapping.get('excluded_macros', [])]
        assert all(item.get('v_symbols') for item in mapping.get('macros', [])
                   if item.get('status') != 'excluded_test'), f'rank {rank}: empty production macro mapping'
        assert sorted(source_macros) == sorted(mapped_macros), (
            f'rank {rank}: macro inventory differs from the pinned Rust source')
        assert sorted(source_excluded_macros) == sorted(mapped_excluded_macros), (
            f'rank {rank}: excluded macro inventory differs from the pinned Rust source')
        assert len(source_macros) == macros
        audit_closure_ledger(rank, production, masked, mapping, actual['functions'])
        derive_lines = [masked[:match.start()].count('\n') + 1
                        for match in re.finditer(r'#\[\s*derive\s*\(', masked)]
        mapped_derives = mapping.get('derives', [])
        assert len(derive_lines) == {63: 4, 65: 2, 67: 11}[rank]
        assert derive_lines == [item['source_line'] for item in mapped_derives], (
            f'rank {rank}: derived-trait sites differ')
        assert all(item.get('v_symbols') for item in mapped_derives), (
            f'rank {rank}: empty derived-trait mapping')
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s*)?\{', masked)]
        mapped_async = mapping.get('async_blocks', [])
        assert len(async_lines) == {63: 2, 65: 13, 67: 0}[rank]
        assert async_lines == [item['source_line'] for item in mapped_async], (
            f'rank {rank}: async-block sites differ')
        assert all(item.get('v_symbols') for item in mapped_async), (
            f'rank {rank}: empty async-block mapping')
        print(f'rank {rank}: all {len(derive_lines)} derive and {len(async_lines)} async-block sites mapped')
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=bodies + declarations)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line, minimum_macros=macros,
                                               production_sections=port['production_sections'])
        print(f'rank {rank}: exact pinned source, {bodies} bodies, {declarations} interface declarations, comments and macros agree')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
