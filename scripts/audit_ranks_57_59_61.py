#!/usr/bin/env python3
"""Audit ranks 57, 59 and 61 against the exact pinned Rust sources.

Usage: python3 scripts/audit_ranks_57_59_61.py /path/to/pinned/zed

This is an independent source-coverage audit, not proof of behavioral equivalence.
Runtime regressions and ownership rejection checks provide separate evidence.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import check, check_ranked_comments_and_macros, declarations


ROOT = Path(__file__).resolve().parents[1]
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
PORTS = [
    {
        'rank': 57, 'module': 'gpuiapp', 'doc_stem': 'gpui_app',
        'path': 'crates/gpui/src/app.rs',
        'sha256': '93b8e684ba0bd64dfeaa090667d72805d1aa3b29f9f6c03ad3fff842b4aa5af5',
        'blob_sha': 'e017195ef58410717baeb25f6d8719e32678d1d3',
        'production_sections': [{'start_line': 1, 'end_line': 3836}],
        'production_bodies': 266, 'interface_declarations': 0, 'comments': 585,
        'excluded_helpers': 3, 'production_macros': 43, 'excluded_macros': 0,
        'closures': 156, 'derive_sites': 12, 'async_blocks': 4,
    },
    {
        'rank': 59, 'module': 'collabrpc', 'doc_stem': 'collab_rpc',
        'path': 'crates/collab/src/rpc.rs',
        'sha256': '54087c8bd2502a815d9879445bfb36840ff123296d10998af2921af4a4111a5c',
        'blob_sha': '80f364f2b909d3ba1fd1868cb5b2c348c61fd23a',
        'production_sections': [{'start_line': 1, 'end_line': 4256}],
        'production_bodies': 134, 'interface_declarations': 2, 'comments': 112,
        'excluded_helpers': 2, 'production_macros': 80, 'excluded_macros': 0,
        'closures': 81, 'derive_sites': 4, 'async_blocks': 11,
    },
    {
        'rank': 61, 'module': 'gpuiplatform', 'doc_stem': 'gpui_platform',
        'path': 'crates/gpui/src/platform.rs',
        'sha256': 'b5b96bdf1a6a8d9b0180de52ce2a495e7a5cf0beb9a8147321e3582a70e3f736',
        'blob_sha': 'ae10f6da44709b66f152f6892b28e904be5af81c',
        'production_sections': [
            {'start_line': 1, 'end_line': 3687},
            {'start_line': 3757, 'end_line': 3757},
            {'start_line': 3875, 'end_line': 3875},
            {'start_line': 3920, 'end_line': 3920},
        ],
        'production_bodies': 261, 'interface_declarations': 136, 'comments': 897,
        'excluded_helpers': 4, 'production_macros': 21, 'excluded_macros': 2,
        'closures': 32, 'derive_sites': 57, 'async_blocks': 0,
    },
]


def source_inventory(path):
    actual = inventory(path, include_production_suffix=True, include_const_fns=True,
                       classify_nested_test_cfg=True, include_qualified_fns=True)
    # platform.rs contains format_side inside the #[cfg(test)] format helper.
    # It inherits that guard despite having no attribute of its own.
    for item in actual['functions']:
        if any(parent['test_only'] and
               parent['source_line'] <= item['source_line'] <= parent['end_line']
               for parent in actual['functions']):
            item['test_only'] = True
    return actual


def production_text(text, sections):
    """Retain physical source lines while removing all inline test modules."""
    return ''.join(line if any(section['start_line'] <= number <= section['end_line']
                              for section in sections) else '\n'
                   for number, line in enumerate(text.splitlines(keepends=True), 1))


def closure_sites(text, masked, test_only):
    """Find expression-position closures, including multiline argument lists.

    Literals and comments are masked first; boolean and bitwise OR positions
    are excluded. Review of the pinned sources establishes the lowering itself.
    """
    found = []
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
        line = masked[:start].count('\n') + 1
        if not test_only(line):
            found.append((line, text[start:end + 1]))
    return found


def audit_sites(port, text, actual, mapping):
    rank = port['rank']
    production = production_text(text, actual['production_sections'])
    masked, _ = mask_rust(production)

    def test_only(line):
        return any(item['test_only'] and item['source_line'] <= line <= item['end_line']
                   for item in actual['functions'])

    macros, excluded = [], []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        (excluded if test_only(line) else macros).append((line, match[1] + '!'))

    def macro_key(item):
        return (item['source_line'], (item.get('rust_name') or item['name']).rstrip('!') + '!')

    mapped = [macro_key(item) for item in mapping.get('macros', [])
              if item.get('status') != 'excluded_test']
    mapped_excluded = [macro_key(item) for item in mapping.get('macros', [])
                       if item.get('status') == 'excluded_test']
    mapped_excluded += [macro_key(item) for item in mapping.get('excluded_macros', [])]
    assert len(macros) == port['production_macros']
    assert len(excluded) == port['excluded_macros']
    assert sorted(macros) == sorted(mapped), f'rank {rank}: production macro sites differ'
    assert sorted(excluded) == sorted(mapped_excluded), f'rank {rank}: excluded macro sites differ'

    closures = closure_sites(production, masked, test_only)
    assert len(closures) == port['closures']
    assert [line for line, _ in closures] == [item['source_line']
        for item in mapping.get('closures', [])], f'rank {rank}: closure sites differ'
    for (_, parameters), item in zip(closures, mapping.get('closures', [])):
        if 'source_parameters' in item:
            assert item['source_parameters'] == parameters

    for field, pattern, count_name in [
        ('derives', r'#\[\s*derive\s*\(', 'derive_sites'),
        ('async_blocks', r'\basync\s+(?:move\s*)?\{', 'async_blocks'),
    ]:
        lines = [masked[:match.start()].count('\n') + 1
                 for match in re.finditer(pattern, masked)]
        lines = [line for line in lines if not test_only(line)]
        assert len(lines) == port[count_name]
        assert lines == [item['source_line'] for item in mapping.get(field, [])], (
            f'rank {rank}: {field} sites differ')

    found = declarations(port['module'])
    declared_types = set()
    for path in (repo_path(ROOT, port['module'])).glob('*.v'):
        if path.name.endswith('_test.v'):
            continue
        declared_types.update(re.findall(
            r'^(?:pub\s+)?(?:struct|enum|type|interface)\s+(\w+)\b', path.read_text(), re.M))
    for field in ('macros', 'closures', 'derives', 'async_blocks'):
        for item in mapping.get(field, []):
            if item.get('status') == 'excluded_test':
                continue
            assert item.get('v_symbols'), f'rank {rank}: empty {field} mapping'
            for symbol in item['v_symbols']:
                if field == 'derives' and symbol.endswith('{}'):
                    v_type = symbol[:-2]
                    assert v_type in declared_types and v_type in item.get('v_types', []), (
                        f'rank {rank}: derived representation lacks its real V type {v_type}')
                    continue
                assert symbol in found, f'rank {rank}: missing {field} symbol {symbol}'
    print(f"rank {rank}: {len(macros)} macros, {len(closures)} closures, "
          f"{port['derive_sites']} derives and {port['async_blocks']} async blocks mapped")


def audit_rpc_registrations(source):
    """Compare protocol names, handler policies, ordering and dispatch targets."""
    expected = []
    pattern = (r'\.add_(request_stream|request|message)_handler\s*\(\s*(\w+)'
               r'(?:\s*::\s*<\s*proto::(\w+)\s*>)?\s*,?\s*\)')
    for match in re.finditer(pattern, source):
        kind, handler, message = match.groups()
        if message is None:
            signature = re.search(r'\basync\s+fn\s+' + handler +
                                  r'\s*\(\s*\w+\s*:\s*proto::(\w+)', source)
            assert signature, f'RPC handler lacks a concrete first parameter: {handler}'
            message = signature[1]
        kind = {'request_stream': 'stream', 'request': 'request', 'message': 'message'}[kind]
        expected.append((message, handler, kind))
    assert len(expected) == 176
    assert len({message for message, _, _ in expected}) == 176
    translated = (ROOT / 'modules/collaboration/collabrpc' / 'registrations.v').read_text()
    actual = []
    for match in re.finditer(r'Registration\s*\{([^}]+)\}', translated):
        message = re.search(r"message\s*:\s*'([^']+)'", match[1])
        handler = re.search(r"handler\s*:\s*'([^']+)'", match[1])
        kind = re.search(r'kind\s*:\s*\.(\w+)', match[1])
        if message and handler and kind:
            actual.append((message[1], handler[1], kind[1]))
    assert expected == actual, 'RPC registration order, protocol type, handler or policy differs'
    for kind in ('request', 'message', 'stream'):
        # Registrations dispatch to the actual translated body, including the
        # disallowed-guest and read-only/mutating forwarding policy functions.
        handlers = {handler for _, handler, entry_kind in expected if entry_kind == kind}
        for handler in handlers:
            if kind == 'stream':
                # Both source stream registrations share the same policy body;
                # run_handler invokes it directly after classifying the packet.
                dispatch = (ROOT / 'modules/collaboration/collabrpc' / 'server.v').read_text()
                assert re.search(r'if\s+kind\s*==\s*\.stream\s*\{[\s\S]*?\b' +
                                 handler + r'\(', dispatch), (
                    f'RPC stream dispatch does not invoke {handler}')
            else:
                assert re.search(r"'" + handler + r"'\s*\{\s*" + handler + r'\(', translated), (
                    f'RPC dispatch does not invoke {handler}')
    print('rank 59: all 176 ordered RPC registrations and dispatch targets agree '
          '(141 requests, 33 messages, 2 streams)')


def audit(source_root):
    for port in PORTS:
        rank, module, prefix = port['rank'], port['module'], port['doc_stem']
        path = source_root / port['path']
        raw = path.read_bytes()
        assert hashlib.sha256(raw).hexdigest() == port['sha256'], (
            f"rank {rank}: expected {port['path']} from Zed {COMMIT}")
        assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == port['blob_sha']
        actual = source_inventory(path)
        recorded = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
        fields = ('rust_owner', 'rust_name', 'source_line', 'end_line', 'test_only', 'declaration_only')

        def signature(item):
            return tuple(bool(item.get(field)) if field in ('test_only', 'declaration_only')
                         else item.get(field) for field in fields)

        assert [signature(item) for item in actual['functions']] == [
            signature(item) for item in recorded['functions']
        ], f'rank {rank}: function inventory differs from exact source'
        assert actual['comments'] == recorded['comments'], f'rank {rank}: comment inventory differs'
        assert actual['production_sections'] == port['production_sections']
        assert recorded['production_sections'] == port['production_sections']
        production = [item for item in actual['functions'] if not item['test_only']]
        assert sum(not item.get('declaration_only', False) for item in production) == port['production_bodies']
        assert sum(bool(item.get('declaration_only')) for item in production) == port['interface_declarations']
        assert sum(bool(item['test_only']) for item in actual['functions']) == port['excluded_helpers']
        assert len(actual['comments']) == port['comments']

        mapping = json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_translation_map.json'))).read_text())
        key = lambda item: (item['source_line'], item['rust_owner'], item['rust_name'])
        mapped_entries = {key(item): item for item in mapping['functions']}
        for item in actual['functions']:
            mapped = mapped_entries.get(key(item))
            assert mapped is not None, f'rank {rank}: missing function {key(item)}'
            assert (mapped['status'] == 'excluded_test') == bool(item['test_only'])
            if not item['test_only']:
                assert mapped.get('v_symbols'), f'rank {rank}: empty function mapping {key(item)}'

        audit_sites(port, raw.decode(), actual, mapping)
        if rank == 59:
            audit_rpc_registrations(raw.decode())
        total = port['production_bodies'] + port['interface_declarations']
        assert check(module, f'{prefix}_translation_map.json',
                     f'{prefix}_source_inventory.json', expected_production_count=total)
        assert check_ranked_comments_and_macros(
            module, prefix, Path(port['path']).name, port['comments'],
            port['production_sections'][-1]['end_line'],
            minimum_macros=port['production_macros'],
            production_sections=port['production_sections'])
        print(f"rank {rank}: exact source, {port['production_bodies']} bodies, "
              f"{port['interface_declarations']} declarations and {port['comments']} comments agree")


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit(Path(sys.argv[1]).resolve())
