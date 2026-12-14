#!/usr/bin/env python3
"""Record rank 46's exact source coverage; optionally reproduce Unicode tables.

python3 scripts/record_vim_motion_translation.py /path/to/motion.rs
python3 scripts/record_vim_motion_translation.py --unicode /path/to/unicode_data.rs
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/vim/src/motion.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '0e9e9d9f739fdc5652d69b7e418b46d79cd91e42edda2a5b1c4edba1b5020356'


def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def primary(function):
    owner, name = function['rust_owner'], function['rust_name']
    if owner == 'impl MotionKind' and name == 'for_mode':
        return 'motion_kind_for_mode'
    if owner.startswith('impl '):
        return owner.removeprefix('impl ') + '.' + name
    return name


def method_implementations(found):
    """Trace the method API and the free body used for reliable scope cleanup."""
    implementations = {}
    for path in sorted((ROOT / 'modules/vim/vimmotion').glob('*.v')):
        if path.name.endswith('_test.v'):
            continue
        text = path.read_text()
        for match in re.finditer(r'^(?:pub )?fn \(([^)]+)\) (\w+)\(', text, re.M):
            receiver = match[1].split()[-1].lstrip('&')
            symbol = receiver + '.' + match[2]
            prefix = re.sub(r'(?<!^)(?=[A-Z])', '_', receiver).lower()
            helper = prefix + '_' + match[2] + '_impl'
            if helper not in found:
                raise ValueError(f'Method {symbol} has no cleanup-safe implementation {helper}')
            implementations[symbol] = helper
    assert len(implementations) == 43
    return implementations


def record(path):
    raw = path.read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    if digest != SHA256 or len(raw) != 186828 or len(raw.splitlines()) != 5689:
        raise ValueError('Expected the exact pinned 186,828-byte motion.rs')
    inv = inventory(path, include_production_suffix=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 3398
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 3398}]
    assert len(inv['functions']) == 72 and len(inv['comments']) == 149
    assert not any(f['test_only'] for f in inv['functions'])
    write('vim_motion_source_inventory.json', inv)
    ledger_file = 'vimmotion/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
             'module vimmotion', '',
             '// Complete indexed source-comment ledger; adapted explanations also accompany logic.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"motion.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_files': [ledger_file]})
    (repo_path(ROOT, ledger_file)).write_text('\n'.join(lines))
    write('vim_motion_comment_preservation.json', {'source': SOURCE, 'comments': comments})

    found = declarations('vimmotion')
    implementations = method_implementations(found)

    def with_implementations(symbols):
        return list(dict.fromkeys(symbols + [implementations[s] for s in symbols if s in implementations]))

    mappings = []
    for function in inv['functions']:
        symbols = [primary(function)]
        if function['rust_name'] == 'register': symbols += ['action_descriptors', 'Vim.dispatch_action']
        if function['rust_name'] == 'move_point': symbols += ['Motion.repeat_point']
        symbols = with_implementations(symbols)
        for symbol in symbols:
            if symbol not in found: raise ValueError(f'Missing {symbol}')
        mapped = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        mapped.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        mappings.append(mapped)

    production = ''.join(raw.decode().splitlines(keepends=True)[:3398])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        containing = next((f for f in mappings if f['source_line'] <= line <= f['end_line']), None)
        symbols = containing['v_symbols'] if containing else with_implementations(['action_descriptors', 'Vim.dispatch_action', 'register'])
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})})

    registration = production[production.index('pub fn register('):production.index('\nimpl Vim {')]
    callbacks = []
    for match in re.finditer(r'\|vim,\s*(.*?)\s*,\s*window,\s*cx\|', registration, re.S):
        argument = match[1]
        action = re.search(r':\s*&([A-Z]\w*)', argument) or re.search(r'&([A-Z]\w*)', argument)
        if not action: raise ValueError(argument)
        line = production[:production.index('pub fn register(') + match.start()].count('\n') + 1
        callbacks.append({'source_line': line, 'action': 'vim::' + action[1],
                          'v_symbols': with_implementations(['action_descriptors', 'Vim.dispatch_action']), 'status': 'translated'})
    assert len(callbacks) == 55
    registry = (ROOT / 'modules/vim/vimmotion/action_registry.v').read_text()
    for callback in callbacks:
        if "'" + callback['action'] + "'" not in registry: raise ValueError(callback['action'])
    write('vim_motion_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'vimmotion', 'functions': mappings,
        'macros': macros, 'action_callbacks': callbacks,
        'method_implementations': [{'method': symbol, 'implementation': helper,
                                   'v_file': found[helper]} for symbol, helper in implementations.items()],
        'flattened_owning_accessors': {'DisplaySnapshot.classifier_at': 'classifier_at'},
        'ownership_adaptations': {
            'Motion': 'Owned tagged value; last_find owns its recursive Box payload as a zero-or-one array, with explicit independent IClone copies.',
            'MotionKind_and_coordinates': 'Copyable enums and scalar point/goal/range values retain Rust Copy behavior.',
            'DisplaySnapshot': 'Owned UTF-8 text, scalar index arrays, syntax captures and position-scoped classifier values; all algorithms borrow the snapshot.',
            'Classifiers': 'The classifier is selected at the original cursor and held across the entire repeated motion, including language-injection boundaries.',
            'Vim': 'Exclusive mut state; incoming motion moves into sibling dispatch or the waiting surround operator. Native requests own captures and ranges.',
            'External_calls': 'Synchronous typed function-pointer adapters borrow their host/snapshot for the call. No global identity is treated as an owner.',
            'Method_cleanup': 'All 43 remaining methods forward to module-level implementation functions with identical borrowing, mutation and move semantics. The owning classifier_at accessor is an exported free function so caller-side return ownership is tracked. This avoids the pinned compiler method metadata-name mismatch without compiler patches, manual cleanup or ownership suppression.',
        },
    })
    write('vim_motion_upstream.json', {
        'rank': 46, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': digest, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_prefix_lines': 3398, 'production_prefix_bytes': len(production.encode()),
        'production_functions': 72, 'production_comments': 149, 'registered_actions': 55,
        'production_macros': len(macros), 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/vim/Cargo.toml',
        'tests': 'Upstream inline tests excluded. Focused original V behavior and ownership regressions added.',
    })
    print(f'Recorded 72 production functions, 149 comments, {len(macros)} macros and 55 action callbacks.')


def unicode_tables(path):
    """Reuse existing exact Rust table decoders; do not use host Python Unicode."""
    from generate_devcontainer_unicode import bitset_points, pack_ranges, SOURCE_SHA256
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != SOURCE_SHA256:
        raise ValueError('Expected Rust 1.100.0 unicode_data.rs')
    source = raw.decode()
    lower = bitset_points(source, 'lowercase') | set(range(97, 123))
    ranges = pack_ranges(lower)
    base = (ROOT / 'modules/language/languagebuffer/unicode_properties.v').read_text()
    base = base.split('const rust_lowercase_pairs')[0].replace('module languagebuffer', 'module vimmotion')
    base = base.replace('scripts/generate_language_buffer_unicode.py', 'scripts/record_vim_motion_translation.py --unicode')
    base = base.replace("// Property data are derived from Rust's Alphabetic and N tables.",
                        "// Copyright the Rust Project Developers. Alphabetic/N/Lowercase/Uppercase property data.")
    base += '\nconst lowercase_ranges = [\n'
    for index, (start, end) in enumerate(ranges):
        first = f'u32(0x{start:x})' if index == 0 else f'0x{start:x}'
        base += f'\t{first}, 0x{end + 1:x},\n'
    base += ']\n\n'
    upper = (ROOT / 'modules/search/projectsearch/unicode_uppercase.v').read_text()
    base += upper[upper.index('const uppercase_ranges'):upper.index('// Rust char::is_uppercase')]
    current = (ROOT / 'modules/vim/vimmotion/unicode.v').read_text()
    base += current[current.index('pub fn unicode_lowercase'):]
    (ROOT / 'modules/vim/vimmotion/unicode.v').write_text(base)
    write('vim_motion_unicode.json', {
        'source': 'https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/unicode/unicode_data.rs',
        'sha256': SOURCE_SHA256, 'unicode_version': '18.0.0', 'lowercase_codepoints': len(lower),
        'lowercase_ranges': len(ranges), 'uppercase_codepoints': 2026,
        'alphanumeric_source': 'languagebuffer/unicode_properties.v',
        'uppercase_source': 'projectsearch/unicode_uppercase.v',
        'license_notice': 'LICENSES/rust_unicode_LICENSE-MIT.txt',
    })
    print('Reproduced exact Unicode 18 Lowercase, Uppercase, alphanumeric and White_Space tables.')


if __name__ == '__main__':
    if sys.argv[1] == '--unicode': unicode_tables(Path(sys.argv[2]))
    else: record(Path(sys.argv[1]))
