#!/usr/bin/env python3
"""Audit ranks 68, 70 and 72 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_68_70_72.py /path/to/pinned/zed
This checks source coverage, declarations, comments, macros, closures and derives, not behavioral equivalence.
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
PORTS = [(68, 'utilpaths', 'util_paths', 'crates/util/src/paths.rs', 'f7ba910428c32de4eb4c16d05ccfc353e4d8d6d0e520578eaa6aabe7d343b779', 68, 6, 294, 1604, 0, 25), (70, 'vimcommand', 'vim_command', 'crates/vim/src/command.rs', '13ec6dffb72a9f707c44edaedcde268d8e6a173a7c1b159f099c3f3c6f020f50', 43, 0, 46, 2620, 0, 33), (72, 'waylandclient', 'wayland_client', 'crates/gpui_linux/src/linux/wayland/client.rs', 'd8df15084f330fee40e90fc6d0eb02e5adb32126431a8d2dcd7da6d423f92e9f', 97, 4, 86, 3199, 0, 47)]

def audit_vim_registry(source_root):
    """Independently compare command precedence and static/dynamic construction."""
    source = (source_root / 'crates/vim/src/command.rs').read_text()
    source = source[source.index('fn generate_commands('):source.index('struct VimCommands(')]
    expected = [(m[1], m[2], m[3]) for m in re.finditer(
        r'VimCommand::(new|str)\(\s*\("([^"]*)",\s*"([^"]*)"\)', source)]
    translated = (ROOT / 'modules/vim/vimcommand/registry.v').read_text()
    # Mask V strings and comments while keeping brace offsets into the original.
    masked = re.sub(r"'(?:\\.|[^'\\])*'|//[^\n]*", lambda m: ' ' * len(m[0]), translated)
    actual = []
    for match in re.finditer(r'out\.values\s*<<\s*Command\s*\{', masked):
        begin = masked.index('{', match.start())
        depth = 1
        end = begin + 1
        while depth:
            depth += (masked[end] == '{') - (masked[end] == '}')
            end += 1
        body = translated[begin:end]
        prefix = re.search(r"\bprefix\s*:\s*'([^']*)'", body)[1]
        suffix = re.search(r"\bsuffix\s*:\s*'([^']*)'", body)
        # V omits empty string fields when a default is used explicitly.
        suffix = suffix[1] if suffix else ''
        kind = 'str' if re.search(r'\baction_name\s*:', body) else 'new'
        actual.append((kind, prefix, suffix))
    assert len(expected) == 79, 'unexpected pinned Vim registry length'
    assert actual == expected, 'Vim command precedence or dynamic-action mapping differs'
    print('rank 70: all 79 ordered command patterns and static/dynamic constructors agree')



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
    assert len(closures) == {68: 44, 70: 171, 72: 40}[rank]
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
    for rank, module, prefix, relative, digest, bodies, declarations, comments, last_line, excluded, macros in PORTS:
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
        assert actual['production_sections'] == [{'start_line': 1, 'end_line': last_line}]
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

        production = ''.join(source.read_text().splitlines(keepends=True)[:last_line])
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
        if rank == 68:
            derive_lines = [masked[:match.start()].count('\n') + 1
                            for match in re.finditer(r'#\[\s*derive\s*\(', masked)]
            mapped_derives = mapping.get('derives', [])
            assert len(derive_lines) == 8
            assert derive_lines == [item['source_line'] for item in mapped_derives], 'rank 68: derived-trait sites differ'
            assert all(item.get('v_symbols') for item in mapped_derives), 'rank 68: empty derived-trait mapping'
            print('rank 68: all 8 derived-trait sites have explicit mappings')
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=bodies + declarations)
        assert check_ranked_comments_and_macros(module, prefix, Path(relative).name,
                                               comments, last_line, minimum_macros=macros)
        print(f'rank {rank}: exact pinned source, {bodies} bodies, {declarations} interface declarations, comments and macros agree')
    audit_vim_registry(source_root)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
