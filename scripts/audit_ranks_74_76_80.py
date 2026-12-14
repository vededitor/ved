#!/usr/bin/env python3
"""Audit ranks 74, 76 and 80 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_74_76_80.py /path/to/pinned/zed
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
PORTS = [{'rank': 74, 'module': 'terminalpanel', 'doc_stem': 'terminal_panel', 'path': 'crates/terminal_view/src/terminal_panel.rs', 'sha256': 'ac64d5a1da4a1483d8a3a44a4b80c5237b8f131f9315fcde115252e29c9ae4bd', 'blob_sha': 'e964f9ce4aded6c387eb406ecf8c97bb2b7bcdc4', 'production_last_line': 1887, 'production_sections': [{'start_line': 1, 'end_line': 1887}], 'production_bodies': 63, 'interface_declarations': 0, 'comments': 18, 'production_macros': 10, 'excluded_helpers': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': 'de0b777ee3093fc39eeb7a7b386ce4f52dd7eadf'}, {'rank': 76, 'module': 'randomizedelementtree', 'doc_stem': 'randomized_element_tree', 'path': 'crates/gpui/src/randomized_element_tree.rs', 'sha256': '927f10a757519349c99c351dc458a4781a1b2338c9436149c60f8cdaff06d3d2', 'blob_sha': '6fa7efa94e986ebd1e2e9ec7324093432ad7dcba', 'production_last_line': 2979, 'production_sections': [{'start_line': 1, 'end_line': 2979}], 'production_bodies': 113, 'interface_declarations': 0, 'comments': 206, 'production_macros': 7, 'excluded_helpers': 9, 'license': 'Apache-2.0', 'license_blob_sha': '415400b4738c51f34a23e2e93d84e8fee8707106'}, {'rank': 80, 'module': 'remoteservers', 'doc_stem': 'remote_servers', 'path': 'crates/recent_projects/src/remote_servers.rs', 'sha256': 'b5c5497e79310caee53bbae8444f725a101c6ad11059d5baa56f59f5b537155d', 'blob_sha': 'da25f9f55860b0504001406b169d9a2d6b82266e', 'production_last_line': 3152, 'production_sections': [{'start_line': 1, 'end_line': 3116}, {'start_line': 3152, 'end_line': 3152}], 'production_bodies': 92, 'interface_declarations': 0, 'comments': 38, 'production_macros': 32, 'excluded_helpers': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '0d8a3fe6cdab57a9083b643727539a2808ff7298'}]


def audit_closure_ledger(rank, production, masked, mapping):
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
        if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$', before):
            continue
        end = masked.find('|', start + 1)
        if end < 0 or re.search(r'[;{}]', masked[start + 1:end]):
            continue
        closing_pipes.add(end)
        closures.append((masked[:start].count('\n') + 1, production[start:end + 1]))
    recorded = mapping.get('closures', [])
    assert len(closures) == {74: 184, 76: 88, 80: 166}[rank]
    assert [line for line, _ in closures] == [item['source_line'] for item in recorded], (
        f'rank {rank}: closure ledger differs from the pinned source')
    for (_, parameters), item in zip(closures, recorded):
        assert item.get('v_symbols'), f'rank {rank}: empty closure mapping'
        if 'source_parameters' in item:
            assert item['source_parameters'] == parameters
        if 'signature' in item:
            assert item['signature'].endswith(parameters)
    print(f'rank {rank}: all {len(closures)} closure ledger sites agree with pinned source')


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
        audit_closure_ledger(rank, production, masked, mapping)
        derive_lines = [masked[:match.start()].count('\n') + 1
                        for match in re.finditer(r'#\[\s*derive\s*\(', masked)]
        mapped_derives = mapping.get('derives', [])
        assert len(derive_lines) == {74: 1, 76: 20, 80: 9}[rank]
        assert derive_lines == [item['source_line'] for item in mapped_derives], (
            f'rank {rank}: derived-trait sites differ')
        assert all(item.get('v_symbols') for item in mapped_derives), (
            f'rank {rank}: empty derived-trait mapping')
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s*)?\{', masked)]
        mapped_async = mapping.get('async_blocks', [])
        assert len(async_lines) == {74: 2, 76: 0, 80: 0}[rank]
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
