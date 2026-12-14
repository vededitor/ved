#!/usr/bin/env python3
"""Record every production body/comment/action in pinned rank 50 helix.rs."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/vim/src/helix.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '2702de384a64aaadd42c696a18481f78a4a8f8c405f1e804fe35336dd029fa46'

HELPERS = {
    'register': ['action_descriptors', 'dispatch_action'],
    'helix_select_motion': ['select_motion_head', 'select_next_word_start'],
    'helix_new_selections': ['changed_cursor'],
    'helix_find_range_forward': ['forward_range'],
    'helix_find_range_backward': ['backward_range'],
    'is_boundary_right': ['boundary_matches'],
    'is_boundary_left': ['boundary_matches'],
    'subword_boundary_start': ['boundary_matches'],
    'subword_boundary_end': ['boundary_matches'],
    'helix_move_cursor': ['collapse_special_motion', 'find_character_boundary'],
    'helix_yank': ['yank_editor_selections'],
    'helix_select_regex': ['configure_selection_search', 'poll_search_continuations', 'activate_completed_search'],
    'helix_replace_with_yanked': ['replace_with_register'],
    'helix_replace': ['replace_characters'],
    'do_helix_substitute': ['substitute_editor'],
    'is_monospace_jump_font': ['width_of_char'],
    'build_helix_jump_ui_data': ['width_of'],
}

def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')

def primary(function):
    owner, name = function['rust_owner'], function['rust_name']
    if owner == 'impl JumpLabelFit': return 'jump_label_fit_monospace'
    if owner == 'impl HiddenPrefixFitState':
        return {'new': 'hidden_prefix_fit_state_new', 'needs_more_width': 'hidden_prefix_needs_more_width',
                'extend_to_fit': 'hidden_prefix_extend_to_fit'}[name]
    return name

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert len(raw) == 176341 and len(raw.splitlines()) == 4959
    inv = inventory(path, include_production_suffix=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 1936
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1936}]
    assert len(inv['functions']) == 50 and len(inv['comments']) == 117
    assert not any(f['test_only'] for f in inv['functions'])
    write('vim_helix_source_inventory.json', inv)
    ledger = 'vimhelix/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
             'module vimhelix', '', '// Indexed original source comments; adapted explanations accompany the V logic.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"helix.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('vim_helix_comment_preservation.json', {'source': SOURCE, 'comments': comments})
    found = declarations('vimhelix')
    mapped = []
    for function in inv['functions']:
        symbols = [primary(function), *HELPERS.get(function['rust_name'], [])]
        for symbol in symbols:
            assert symbol in found, symbol
        entry = {k: function[k] for k in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        mapped.append(entry)
    production = ''.join(raw.decode().splitlines(keepends=True)[:1936])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((f for f in mapped if f['source_line'] <= line <= f['end_line']), None)
        symbols = enclosing['v_symbols'] if enclosing else ['action_descriptors', 'register', 'dispatch_action']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})})
    assert len(macros) == 4
    actions = re.findall(r"name:\s*'(vim::\w+)'", (ROOT / 'modules/vim/vimhelix/actions.v').read_text())
    bindings = list(re.finditer(r'Vim::action\s*\(', production))
    assert len(actions) == len(bindings) == 22
    callbacks = [{'source_line': production[:binding.start()].count('\n') + 1,
                  'action': action, 'status': 'translated',
                  'v_symbols': ['action_descriptors', 'dispatch_action']} for binding, action in zip(bindings, actions)]
    write('vim_helix_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'vimhelix', 'functions': mapped,
        'macros': macros, 'action_callbacks': callbacks,
        'ownership_adaptations': {
            'Vim_and_Editor': 'Owned snapshot/state containers; mutations use exclusive mut parameters and readers borrow whole owners.',
            'Motion': 'Consumes the reused vimmotion.Motion at each source owning motion boundary.',
            'Closures': 'Synchronous selection/boundary closures are explicit borrowed contexts; source-local decisions execute in V.',
            'Search': 'Pending continuation owns a native receiver lease and a weak search-bar target. Host drives poll on its UI executor; no detached V thread.',
            'Methods': 'All production logic and owning returns use module-level functions to preserve imported-module cleanup and return metadata.',
            'Optional_owners': 'Zero-or-one arrays and pop transfer for optional native leases, search/append state, registers and jump UI values.',
            'Native_views': 'Callbacks borrow complete snapshot/text/style owners for the synchronous call; retained commands are consumed owning values.',
        },
    })
    write('vim_helix_upstream.json', {
        'rank': 50, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_prefix_lines': 1936, 'production_prefix_bytes': len(production.encode()),
        'production_functions': 50, 'production_comments': 117, 'production_macros': 4,
        'registered_actions': 22, 'explicit_registration_closures': 5,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/vim/Cargo.toml',
        'tests': 'Inline Rust tests excluded per top50; original focused V behavior and ownership tests added.',
    })
    print('Recorded 50 production functions, 117 comments, 4 macros and 22 action registrations.')

if __name__ == '__main__': record(Path(sys.argv[1]))
