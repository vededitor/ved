#!/usr/bin/env python3
"""Audit ranks 88, 90 and 92 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_88_90_92.py /path/to/pinned/zed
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
PORTS = [{'rank': 88, 'module': 'debuggersession', 'doc_stem': 'debugger_session', 'path': 'crates/project/src/debugger/session.rs', 'blob_sha': '8862ce863a6a399a1be48ba37a640cd0b8791afe', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/debugger/session.rs', 'bytes': 117273, 'lines': 3381, 'sha256': '76d51daf00e8baad8642584c976e4fa0abb391640e308a6f5d22a856fe8af1bd', 'production_sections': [{'start_line': 1, 'end_line': 3381}], 'production_last_line': 3381, 'production_bodies': 144, 'interface_declarations': 3, 'excluded_helpers': 0, 'comments': 44, 'production_macros': 63, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': 'eb7e0ba9c446d124d11d61084ed033b19fa702b1', 'closures': 163, 'derive_sites': 16, 'async_blocks': 12, 'excluded_closures': 0, 'production_closures': 163}, {'rank': 90, 'module': 'editorgit', 'doc_stem': 'editor_git', 'path': 'crates/editor/src/git.rs', 'blob_sha': 'e15d981553e0f44c1bfb899d8694502ee55eb6f7', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/git.rs', 'bytes': 116366, 'lines': 3255, 'sha256': '89635c7591437138076012b4d4dba579686fec7f128a076c90ddfc74c20f85c7', 'production_sections': [{'start_line': 1, 'end_line': 3255}], 'production_last_line': 3255, 'production_bodies': 117, 'interface_declarations': 1, 'excluded_helpers': 2, 'comments': 146, 'production_macros': 20, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '4aeb91daea2fa983ff38c281d55885e783920ff9', 'closures': 183, 'derive_sites': 8, 'async_blocks': 0, 'excluded_closures': 2, 'production_closures': 181}, {'rank': 92, 'module': 'semantictokens', 'doc_stem': 'semantic_tokens', 'path': 'crates/editor/src/semantic_tokens.rs', 'blob_sha': '34f955760da5f3fcc54ecc405da1b9cd85b32b36', 'display_url': 'https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/semantic_tokens.rs', 'bytes': 115615, 'lines': 2942, 'sha256': '994bd60433d9dfcda697641cf8deb751c8a6d439ac909da75adca64040ee0f5a', 'production_sections': [{'start_line': 1, 'end_line': 507}], 'production_last_line': 507, 'production_bodies': 13, 'interface_declarations': 0, 'excluded_helpers': 1, 'comments': 3, 'production_macros': 8, 'excluded_macros': 0, 'license': 'GPL-3.0-or-later', 'license_blob_sha': '4aeb91daea2fa983ff38c281d55885e783920ff9', 'closures': 43, 'derive_sites': 0, 'async_blocks': 1, 'excluded_closures': 0, 'production_closures': 43}]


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
    assert len(closures) == {88: 163, 90: 183, 92: 43}[rank]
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
    assert excluded_count == {88: 0, 90: 2, 92: 0}[rank]
    print(f'rank {rank}: all {len(closures)} closure ledger sites agree with pinned source '
          f'({len(closures) - excluded_count} production, {excluded_count} test-only)')


def audit_colocated_comments(rank, comments):
    """Check translated explanations beside the implementation, beyond the ledger."""
    if rank == 88:
        from record_debugger_session_translation import translated_comment_sites
        sites = translated_comment_sites(comments)
        recorded = json.loads((ROOT / 'translations/mappings/project/debugger_session_comment_preservation.json').read_text())
        for comment in recorded['comments']:
            site = sites[comment['source_line']]
            assert all(comment.get(key) == value for key, value in site.items()), (
                'rank 88: translated comment location or explanation changed; regenerate its record')
        print('rank 88: all 44 comments accompany their translated V implementation')
    elif rank == 90:
        from check_editor_git_comments import check as check_inline_comments
        check_inline_comments()
    else:
        implementation = (ROOT / 'modules/editor/semantictokens/style.v').read_text()
        comment_block = '\n'.join('\t' + comment['text'] for comment in comments)
        assert comment_block + '\n\tbase :=' in implementation, (
            'rank 92: server precedence rationale must remain beside its translated calculation')
        print('rank 92: all 3 comments accompany the translated precedence calculation')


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
        assert len(derive_lines) == {88: 16, 90: 8, 92: 0}[rank]
        assert derive_lines == [item['source_line'] for item in mapped_derives], (
            f'rank {rank}: derived-trait sites differ')
        assert all(item.get('v_symbols') for item in mapped_derives), (
            f'rank {rank}: empty derived-trait mapping')
        async_lines = [masked[:match.start()].count('\n') + 1
                       for match in re.finditer(r'\basync\s+(?:move\s*)?\{', masked)]
        mapped_async = mapping.get('async_blocks', [])
        assert len(async_lines) == {88: 12, 90: 0, 92: 1}[rank]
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
        audit_colocated_comments(rank, actual['comments'])
        print(f'rank {rank}: exact pinned source, {bodies} bodies, {declarations} interface declarations, comments and macros agree')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
