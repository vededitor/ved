#!/usr/bin/env python3
"""Record the pinned rank-20 production translation; never translate/run tests."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/workspace/src/pane.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'bca4935e0395d072debf5937dc69e297d210818790683e5cab5e670e236ab750'

ADDITIONAL = {
    543: ['Context.new_history', 'Context.install_pane', 'Context.install_project'],
    671: ['Context.begin_next_frame', 'Context.upgrade_focus'],
    733: ['Context.advance', 'Context.cancel_request'],
    913: ['Pane.defer_navigation', 'Context.run_deferred'],
    924: ['Pane.defer_navigation', 'Context.run_deferred'],
    937: ['Pane.defer_navigation', 'Context.run_deferred'],
    955: ['Pane.defer_navigation', 'Context.run_deferred'],
    1054: ['Pane.setup_existing_item', 'Pane.setup_new_item', 'Context.advance_closes'],
    1596: ['Context.run_deferred'],
    1949: ['close_item_before', 'Context.advance_closes', 'Context.finish_close', 'Context.fail_close', 'Context.remove_closed_item'],
    2124: ['Context.item_deactivated', 'Context.on_deactivated_navigation'],
    2235: ['Context.advance_saves', 'SaveJob.native', 'SaveJob.prompt', 'SaveJob.save_dirty', 'Context.finish_save', 'Context.fail_save', 'Context.emit_saved', 'Context.debug_panic'],
    2528: ['Context.advance'],
    2561: ['Context.run_deferred'],
    2648: ['Context.run_deferred'],
    2723: ['Context.run_deferred'],
    2851: ['read_only_toggle', 'build_tab_menu', 'menu_binding', 'add_pin_menu', 'Pane.dispatch_ui', 'Pane.dispatch_menu_operation', 'apply_drag_style', 'resolve_tooltip', 'can_accept_drop'],
    3694: ['Pane.dispatch_ui'],
    3712: ['Pane.dispatch_ui', 'apply_drag_style'],
    3759: ['Pane.dispatch_ui', 'apply_drag_style'],
    3868: ['Context.run_deferred', 'Context.perform_tab_drop', 'Context.advance_drops', 'Context.split_target', 'Context.move_item_external'],
    3967: ['Pane.pin_after_drop', 'Context.run_deferred'],
    4042: ['Context.run_deferred', 'Context.advance_drops'],
    4120: ['Context.advance_drops', 'Context.begin_translation', 'Context.begin_external_open', 'Context.finish_drop', 'Context.fail_drop'],
    4318: ['Pane.dispatch_ui'],
    4417: ['Pane.dispatch_action', 'Pane.reveal_in_project_panel', 'Pane.dispatch_ui', 'Context.run_deferred'],
    5025: ['Context.run_deferred'],
    5050: ['inline_code'],
    5067: ['item_tab_text'],
}


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def primary_symbol(function):
    owner, name = function['rust_owner'], function['rust_name']
    if owner == 'impl Default for ActivatePreviousItem':
        return 'default_activate_previous_item'
    if owner == 'impl Default for ActivateNextItem':
        return 'default_activate_next_item'
    if owner == 'impl fmt::Debug for Event':
        return 'Event.debug_string'
    if owner in ('impl Focusable for Pane', 'impl Render for Pane'):
        return 'Pane.' + name
    if owner == 'impl Render for DraggedTab':
        return 'DraggedTab.render'
    if owner == 'impl Pane':
        if name == 'new':
            return 'new_pane'
        if name == '_remove_item':
            return 'Pane.remove_item_at'
        if name in ('skip_save_on_close', 'file_names_for_prompt', 'save_item', 'autosave_item', 'icon_color'):
            return name
        return 'Pane.' + name
    if owner.startswith('impl '):
        return owner.removeprefix('impl ') + '.' + name
    return name


def record(path):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise ValueError('Expected the pinned rank-20 pane.rs source')
    source = data.decode()
    inv = inventory(path, include_production_suffix=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 5112
    if inv['production_sections'] != [{'start_line': 1, 'end_line': 5112}]:
        raise ValueError('Unexpected pane.rs production sections')
    if len(inv['functions']) != 165 or len(inv['comments']) != 148:
        raise ValueError('Expected 165 production bodies and 148 source comments')
    if any(f['test_only'] for f in inv['functions']):
        raise ValueError('Inline test functions must be excluded')
    write('workspace_pane_source_inventory.json', inv)

    comment_file = 'workspacepane/source_comments.v'
    comment_source = ['// SPDX-License-Identifier: GPL-3.0-or-later',
                      '// Copyright Zed Industries, Inc. Original production comments, verbatim.',
                      'module workspacepane', '',
                      '// Complete indexed ledger for crates/workspace/src/pane.rs.',
                      '// Adapted explanations also accompany the V implementations.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"pane.rs:L{comment['line']}:C{index:03d}"
        comment_source += [f'// {marker}', *['// ' + line for line in comment['text'].splitlines()], '']
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_files': [comment_file]})
    (repo_path(ROOT, comment_file)).write_text('\n'.join(comment_source))
    write('workspace_pane_comment_preservation.json', {'source': SOURCE, 'comments': comments})

    found = declarations('workspacepane')
    mapping = []
    for function in inv['functions']:
        symbols = [primary_symbol(function)] + ADDITIONAL.get(function['source_line'], [])
        missing = [symbol for symbol in symbols if symbol not in found]
        if missing:
            raise ValueError(f"Missing V functions at source line {function['source_line']}: {missing}")
        entry = {key: function[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        mapping.append(entry)

    # Record every production macro invocation, not only the action macros.
    production = ''.join(source.splitlines(keepends=True)[:5112])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        name = match[1] + '!'
        containing = next((f for f in mapping if f['source_line'] <= line <= f['end_line']), None)
        if line in (226, 240):
            symbols = ['split_action_definitions', 'pane_actions']
        elif line == 281:
            symbols = ['unit_action_definitions', 'register_pane_actions']
        elif containing:
            symbols = containing['v_symbols']
        else:
            raise ValueError(f'Unmapped production macro {name} at {line}')
        macro = {'source_line': line, 'rust_name': name, 'status': 'translated',
                 'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}
        if line in (226, 240):
            macro.update(action_count=6, namespace='pane', expansion='SplitLeft/Right/Up/Down/Horizontal/Vertical with ClonePane defaults')
        if line == 281:
            macro.update(action_count=18, namespace='pane')
        macros.append(macro)

    write('workspace_pane_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'workspacepane',
        'functions': mapping, 'macros': macros,
        'ownership_adaptations': {
            'native_entities': 'StrongHandle owns a native lease; NativeWeakLease upgrades are explicit. Numeric identities never retain native resources.',
            'canonical_projections': 'Self handles are downgraded when stored; open pane items remain source-owned. No owning weak-item registry exists.',
            'navigation_history': 'Ordinary NavHistory values share Context history identity; fork makes a new state identity while retaining the shared timestamp clock.',
            'async_continuations': 'SaveJob, CloseJob and DropJob implement every original await, branch, weak update and early return. Absent replies remain pending.',
            'native_future_inputs': 'Every NativeRequest owns strings, paths, typed save arguments and source-strong entity leases; native adapters must own these until completion/cancellation.',
            'operation_order': 'Requests, effects/events and cancellation records carry a common operation_order; deferred and next-frame callbacks remain distinct phases.',
            'ui_callbacks': 'Owned Element/Menu/UiBinding values preserve UI child order and invoke V dispatchers; only native UI primitives and sibling functions are adapters.',
            'external_dependencies': 'ProjectPath reuses the existing workspace DTO; external item/workspace/GPUI operations have typed boundaries with explicit completion.',
        },
    })
    write('workspace_pane_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'clone_depth': 1,
        'rank': 20, 'file': SOURCE, 'bytes': len(data), 'lines': len(data.splitlines()), 'sha256': SHA256,
        'production_sections': inv['production_sections'], 'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'], 'production_function_count': 165,
        'source_comment_count': 148, 'action_count': 36, 'unit_action_macro_count': 18,
        'split_macro_action_count': 6, 'production_macro_invocation_count': len(macros),
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'tests': 'Excluded; none ported, created, or run.',
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/workspace/Cargo.toml',
        'example_entrypoint': 'workspacepane.example_summary',
    })
    print(f'Recorded 165 production bodies, {len(macros)} production macro expansions, 36 action definitions and all 148 comments; inline tests excluded.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
