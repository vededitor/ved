#!/usr/bin/env python3
"""Reproduce rank 67 provenance, function/comment/macro/closure/derive ledgers."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_ranked_comments_and_macros

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/vim/src/object.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'ab0931715651345721f3a700104adee10c0eb80b58a8f15fc69819b4d3695cdb'
HELPERS = {
    'cover_or_next': [],
    'innermost_surrounding_pair_impl': ['mapped_input', 'map_result', 'is_surround_pair_delimiter'],
    'find_mini_delimiters': ['cover_or_next', 'mapped_input', 'map_result'],
    'register': ['action_descriptors', 'action_registry', 'Vim.dispatch_action'],
    'range': ['find_any_pair', 'movement_right'],
    'in_word': ['classify', 'boundary_matches', 'following_boundary', 'preceding_boundary'],
    'in_subword': ['boundary_matches', 'following_boundary', 'preceding_boundary'],
    'around_subword': ['boundary_matches', 'following_boundary', 'preceding_boundary'],
    'around_next_word': ['boundary_matches', 'following_boundary', 'preceding_boundary'],
    'surrounding_html_tag': ['read_tag', 'open_tag', 'close_tag', 'syntax_layer_at', 'first_child_for_byte', 'mapped_input', 'map_result'],
    'argument': ['comma_delimited_range_at', 'mapped_input', 'map_result'],
    'comma_delimited_range_at': ['syntax_layer_at', 'first_child_for_byte', 'sibling'],
    'text_object': ['around_target', 'object_overlaps', 'mapped_input', 'map_result'],
    'paragraph': ['line_is_blank'],
    'start_of_paragraph': ['line_is_blank'],
    'end_of_paragraph': ['line_is_blank'],
}


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 1944
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1944}]
    assert len(inv['functions']) == 44 and len(inv['comments']) == 100
    assert not any(f['test_only'] for f in inv['functions'])
    write('vim_object_source_inventory.json', inv)
    ledger = 'vimobject/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Exact production comments retained verbatim.',
             'module vimobject', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"object.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], '']
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('vim_object_comment_preservation.json', {'source': SOURCE, 'comments': comments})
    found = {name: file for name, file in declarations('vimobject').items() if not file.endswith('_test.v')}

    def mapped(symbols):
        assert all(symbol in found for symbol in symbols), [s for s in symbols if s not in found]
        return {'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}

    functions = []
    for function in inv['functions']:
        name = function['rust_name']
        primary = function['rust_owner'].removeprefix('impl ') + '.' + name if function['rust_owner'].startswith('impl ') else name
        symbols = [primary, *HELPERS.get(name, [])]
        functions.append({key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
                         | {'status': 'translated'} | mapped(symbols))

    def owner(line):
        candidates = [f for f in functions if f['source_line'] <= line <= f['end_line']]
        return min(candidates, key=lambda f: f['end_line'] - f['source_line']) if candidates else None

    production = ''.join(raw.decode().splitlines(keepends=True)[:1944])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        function = owner(line)
        symbols = function['v_symbols'] if function else ['action_descriptors', 'register', 'Vim.dispatch_action']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated'} | mapped(symbols))
    assert len(macros) == 19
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
        line = masked[:start].count('\n') + 1
        function = owner(line)
        assert function
        closures.append({'source_line': line, 'source_parameters': production[start:end + 1],
                         'status': 'translated',
                         'ownership': 'Synchronous predicate/iterator closures borrow immutable snapshot owners; mutable scanner state uses exclusive mut parameters. Scalar coordinates and enum payloads copy. No capture escapes or asynchronous lifetime is introduced. GPUI handlers are retained as owned action descriptors and dispatched by Vim.dispatch_action.'}
                        | mapped(function['v_symbols']))
    assert len(closures) == 76
    action_derive = ['clone_action', 'action_equal', 'decode_action_fields', 'action_descriptors']
    derive_symbols = [
        ['clone_object', 'object_equal', 'object_debug', 'decode_object_fields', 'object_schemas'],
        action_derive, action_derive, action_derive,
        ['clone_candidate_range', 'debug_candidate_range'],
        ['clone_candidate_with_ranges', 'debug_candidate_with_ranges'],
        action_derive, action_derive, action_derive, action_derive,
        ['clone_pair_match_mode'],
    ]
    derives = []
    for index, match in enumerate(re.finditer(r'#\[\s*derive\(([^]]*)\)\]', masked)):
        derives.append({'source_line': masked[:match.start()].count('\n') + 1,
                        'rust_derive': match[1], 'status': 'translated',
                        'contract': 'Copy/Clone use scalar value copies; equality compares only active enum/action payloads. Object Debug retains Rust variant spelling. Typed serde/schema contracts preserve snake_case tags, required Object booleans, default-false action fields and deny_unknown_fields. Candidate Debug delegates DisplayPoint formatting to the explicitly missing sibling adapter.'}
                       | mapped(derive_symbols[index]))
    assert len(derives) == 11
    write('vim_object_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'vimobject',
        'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': [],
        'ownership_adaptations': {
            'Object_and_coordinates': 'Rust Copy enums, booleans, offsets, ranges and selection coordinates remain copyable V scalar records.',
            'snapshot': 'Snapshot and SyntaxBuffer own UTF-8 text, classifiers, syntax nodes, bracket/text-object captures and excerpt maps. Explicit IClone copies retain independent storage.',
            'borrows': 'All algorithms accept &Snapshot or &SyntaxBuffer. Node indices never escape their owner; bounded synchronous cursor traversal borrows node arrays.',
            'predicates': 'Fn/FnMut predicates lower to typed function parameters, immutable classifier borrows and exclusive mutable scalar scanner state.',
            'actions': 'Registration transfers owning descriptors to the host. Vim mutably borrows its state; every synchronous host call borrows Host and copies its scalar request.',
            'syntax': 'Tree-sitter and MultiBuffer dependencies provide exact immutable snapshots; all source-local tag, argument, capture, pair and excerpt selection decisions execute in V.',
            'no_suppression': 'No unsafe block, manual free, ownership opt-out or compiler patch is used.',
        },
        'action_registrations': 25,
        'macro_contracts': {'actions!': 'Source-order action registration, including the duplicate BackQuotes entry.', 'vec!': 'Owning V snapshot/result arrays, or Copy optional scalar results when only one range is needed.', 'matches!': 'Equivalent explicit scalar/type predicates.'},
    })
    cargo = path.parents[1] / 'Cargo.toml'
    write('vim_object_upstream.json', {
        'rank': 67, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256, 'git_blob': '400004bf75fec516cd236b4697477ef43d52c652',
        'bytes': len(raw), 'lines': len(raw.splitlines()), 'production_prefix_lines': 1944,
        'production_prefix_bytes': len(production.encode()), 'production_bodies': 44,
        'production_functions': 44, 'production_comments': 100, 'production_macros': 19,
        'production_closures': 76, 'derive_sites': 11, 'async_blocks': 0,
        'action_registrations': 25, 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/vim/Cargo.toml',
        'cargo_git_blob': '601c7c5149e937e7c435db100764cb161a53d6a3',
        'cargo_sha256': hashlib.sha256(cargo.read_bytes()).hexdigest() if cargo.exists() else None,
        'dependencies': {'vimmotion': 'Existing pinned UTF-8 coordinates, projection adapter, Unicode 18 tables, and subword predicates.',
                         'surrounds_constants_blob': 'e60500443ba38ef0698195e31ee83ae11d0d84bd'},
        'tests': 'Upstream inline test module excluded; focused original V behavior and ownership regressions are provided.',
    })
    assert check('vimobject', 'vim_object_translation_map.json', 'vim_object_source_inventory.json', 44)
    assert check_ranked_comments_and_macros('vimobject', 'vim_object', 'object.rs', 100, 1944, 19,
                                          production_sections=[{'start_line': 1, 'end_line': 1944}])
    print('Recorded 44 bodies, 100 comments, 19 macros, 76 closures, 11 derives, 25 action registrations.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
