#!/usr/bin/env python3
"""Record every production function, macro and comment in pinned rank 58."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/ui/src/components/context_menu.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '2e8c6eed8a073a54046366d7ec6582be06b9235d48f3fd1ab348e4ea965af69d'
HELPERS = {
    'build_persistent': ['menu_new_inner', 'on_blur', 'on_focus_in'],
    'new_inner': ['on_blur', 'on_focus_in'],
    'rebuild': ['fresh_rebuild_base', 'rebuild_child', 'remap_trigger_bounds', 'run_task_state'],
    'confirm': ['open_keyboard_submenu', 'invoke_handler'],
    'secondary_confirm': ['open_keyboard_submenu', 'invoke_handler'],
    'finish_confirm': ['defer_parent_rebuild', 'run_task_state'],
    'cancel': ['cancel_to_parent'],
    'select_submenu_child': ['open_keyboard_submenu'],
    'select_submenu_parent': ['select_parent_owners', 'select_parent_state'],
    'create_submenu': ['on_submenu_dismiss'],
    'on_action_dispatch': ['run_task', 'run_task_owners', 'run_task_state'],
    'render_menu_item': ['render_custom_entry', 'documentation_wrapper', 'dispatch_element_event', 'dispatch_binding_state', 'measure_geometry'],
    'render_submenu_item_trigger': ['default_submenu_trigger', 'submenu_trigger_hover', 'submenu_trigger_click', 'measure_geometry'],
    'render_submenu_container': ['dispatch_binding_state', 'measure_geometry'],
    'render_menu_entry': ['resolved_entry_icon_color', 'entry_label', 'attach_toggle', 'render_entry_contents', 'render_end_slot', 'root_entry_hover', 'child_entry_hover', 'parent_hover_state', 'replaced_submenu_entry_click', 'dispatch_binding_state'],
    'render': ['render_aside', 'render_menu_container', 'append_wide_aside', 'focus_open_submenu', 'mouse_down_out', 'parent_trigger_contains', 'measure_geometry'],
}

def primary(function):
    owner, name = function['rust_owner'], function['rust_name']
    if owner == 'impl ContextMenuItem': return 'item_' + name
    if owner == 'impl ContextMenuEntry': return 'entry_' + name
    if owner == 'impl ContextMenuSubmenu': return 'submenu_' + name
    if owner == 'impl From<ContextMenuEntry> for ContextMenuItem': return 'item_from_entry'
    if owner == 'impl From<ContextMenuSubmenu> for ContextMenuItem': return 'item_from_submenu'
    if owner == 'impl DocumentationAside': return 'documentation_aside_new'
    if name in ['render_menu_item', 'render_menu_entry', 'render_submenu_item_trigger', 'render_submenu_container']: return name
    return 'menu_' + name

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert len(raw) == 146798 and len(raw.splitlines()) == 3742
    inv = inventory(path, include_production_suffix=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 2546
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2546}]
    assert len(inv['functions']) == 93 and len(inv['comments']) == 67
    assert not any(f['test_only'] for f in inv['functions'])
    write('context_menu_source_inventory.json', inv)
    ledger = 'contextmenu/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original production comments retained verbatim.', 'module contextmenu', '', '// Indexed source comments. V-specific explanations accompany the translated logic.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"context_menu.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], '']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('context_menu_comment_preservation.json', {'source': SOURCE, 'comments': comments})
    found = declarations('contextmenu')
    mapped = []
    for function in inv['functions']:
        symbols = [primary(function), *HELPERS.get(function['rust_name'], [])]
        for symbol in symbols: assert symbol in found, symbol
        entry = {k: function[k] for k in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        mapped.append(entry)
    production = ''.join(raw.decode().splitlines(keepends=True)[:2546])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next(f for f in mapped if f['source_line'] <= line <= f['end_line'])
        symbols = enclosing['v_symbols']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', 'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})})
    assert len(macros) == 14
    write('context_menu_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'contextmenu', 'functions': mapped, 'macros': macros,
        'closure_lowering': 'Native subscriptions, weak entity updates, deferred/50ms tasks, custom render/handler callbacks, canvas measurements and all pointer/key/action listeners use explicit typed owning captures and ordinary V helper functions. The overwritten ListItem click closure is preserved in replaced_submenu_entry_click and is not installed in the final node.',
        'ownership_adaptations': {
            'Entities': 'MenuRef Arc owns shared ContextMenu storage. Open submenu is strong; parent/retained listener/task references are WeakMenu. Final Arc cleanup clears state under its lock.',
            'Closures': 'Immutable Handler/Renderer/Builder records retain native capture leases; cloning duplicates leases and retained action data. Callbacks borrow complete owners for the synchronous call.',
            'Rc_cells': 'Geometry Arc retains separately locked menu/submenu bounds and index-to-bounds maps, so layout callbacks can outlive the menu without retaining it.',
            'Optional_owners': 'Zero-or-one owner arrays; no owning Option/map guard aliases. Option remains for Copy scalar, enum, length and geometry values.',
            'Methods': 'Production APIs are ordinary functions with explicit borrowed/mut/consuming receiver parameters; only mandatory Clone/Drop methods forward to ordinary functions.',
            'Task_executor': 'Host queues retain owned action snapshots and weak menus; run_due_tasks executes existing due tasks on the UI executor, leaving newly enqueued work for the next turn.',
        },
    })
    write('context_menu_upstream.json', {
        'rank': 58, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}', 'sha256': SHA256,
        'git_blob': 'e53e2e883b376f7864d6113826baba0187f03f2c', 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_prefix_lines': 2546, 'production_prefix_bytes': len(production.encode()),
        'production_functions': 93, 'production_comments': 67, 'production_macros': 14,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/ui/Cargo.toml', 'license_source_git_blob': 'e1a9812cec8efef942fffd642581cfe87815b0f2',
        'external_registration': 'RegisterComponent derive and mod preview refer to unported component registry/preview services; no source-local runtime body is omitted.',
        'tests': 'Inline Rust tests excluded per ranking convention. Focused original V behavior, native lifetime, ownership-negative and ASan gates validate the translated production paths.',
    })
    print('Recorded 93 production functions, 67 comments and 14 macros.')

if __name__ == '__main__': record(Path(sys.argv[1]))
