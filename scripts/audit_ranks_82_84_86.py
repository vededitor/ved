#!/usr/bin/env python3
"""Audit ranks 82, 84 and 86 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_82_84_86.py /path/to/pinned/zed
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
PORTS = [{'rank': 82, 'module': 'x11client', 'doc_stem': 'x11_client', 'path': 'crates/gpui_linux/src/linux/x11/client.rs', 'sha256': '15f000a62b675faf67cbad749b9a22e1d955155f1fb2ac6c6380fca2beb97a51', 'blob_sha': '1a5fc8f1b2ab165f76c0fe304ff0aacfd5dbfdfa', 'bytes': 125513, 'lines': 3221, 'production_sections': [{'start_line': 1, 'end_line': 2902}], 'production_last_line': 2902, 'production_bodies': 79, 'interface_declarations': 0, 'excluded_helpers': 0, 'comments': 92, 'production_macros': 47, 'excluded_macros': 0, 'license': 'Apache-2.0', 'license_blob_sha': 'a91818acd0e2a83c17775a7606db663dfb1feee1'}, {'rank': 84, 'module': 'editfiletool', 'doc_stem': 'edit_file_tool', 'path': 'crates/agent/src/tools/edit_file_tool.rs', 'sha256': '46eff9bb5f845c475202f0c77f15daf2a5b0f90c13d6bfb2e7c45f48c7b70667', 'blob_sha': 'a7eb225cc6ec662c910401be2e61099dbf7d2b57', 'bytes': 123713, 'lines': 3302, 'production_sections': [{'start_line': 1, 'end_line': 285}], 'production_last_line': 285, 'production_bodies': 7, 'interface_declarations': 0, 'excluded_helpers': 1, 'comments': 35, 'production_macros': 6, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '89b61be668c3d757124c147003104a53bb361ece'}, {'rank': 86, 'module': 'terminalelement', 'doc_stem': 'terminal_element', 'path': 'crates/terminal_view/src/terminal_element.rs', 'sha256': 'a7de97251aa7a5221e752f2a8e3df27a45aca347cf86ed5414db08dc2b2d9a1e', 'blob_sha': 'fa5285be669a2745706c48fa0d077c0d3b7ab79c', 'bytes': 119808, 'lines': 3127, 'production_sections': [{'start_line': 1, 'end_line': 2019}], 'production_last_line': 2019, 'production_bodies': 59, 'interface_declarations': 2, 'excluded_helpers': 0, 'comments': 163, 'production_macros': 8, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': 'de0b777ee3093fc39eeb7a7b386ce4f52dd7eadf'}]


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
    assert len(closures) == {82: 81, 84: 2, 86: 42}[rank]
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
        assert len(derive_lines) == {82: 6, 84: 2, 86: 6}[rank]
        assert derive_lines == [item['source_line'] for item in mapped_derives], (
            f'rank {rank}: derived-trait sites differ')
        assert all(item.get('v_symbols') for item in mapped_derives), (
            f'rank {rank}: empty derived-trait mapping')
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s*)?\{', masked)]
        mapped_async = mapping.get('async_blocks', [])
        assert len(async_lines) == {82: 0, 84: 0, 86: 0}[rank]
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
