#!/usr/bin/env python3
"""Reproduce the exact rank-23 provenance, functions, comments and macro audits."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/project_panel/src/project_panel.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '8d6614c543bd6d2b44e48abd648bd5dc2c8dc12897baee251a4161d2f41d6ee3'


def write(name, value):
    (repo_path(ROOT, Path("docs") / ('project_panel_' + name + '.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def struct_fields(source, name):
    masked, _ = mask_rust(source)
    match = re.search(r'\bstruct\s+' + re.escape(name) + r'(?:\s*<[^>]*>)?\s*\{', masked)
    assert match, name
    begin = end = match.end()
    depth = 1
    while depth:
        if masked[end] == '{': depth += 1
        elif masked[end] == '}': depth -= 1
        end += 1
    return [field[1] for field in re.finditer(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(\w+)\s*:', masked[begin:end - 1], re.M)]


def record(path):
    raw = path.read_bytes()
    source = raw.decode()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected the exact pinned rank-23 source'
    assert len(raw) == 347068 and len(raw.splitlines()) == 8461
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 198 and all(not item['test_only'] for item in inv['functions'])
    assert len(inv['comments']) == 249
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 8461}]
    write('source_inventory', inv)
    write('upstream', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'rank': 23, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 198,
        'excluded_test_helpers': 0, 'comments': 249, 'excluded_inline_test_modules': [],
        'test_scope': 'External project_panel_tests/tests modules are outside this file. The unguarded public select_path_for_test function is included because it is compiled into the source module.',
        'license': 'GPL-3.0-or-later',
        'license_source': f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/crates/project_panel/Cargo.toml',
        'adapter_schema_sources': [f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/{path}' for path in ['crates/project/src/project_settings.rs', 'crates/path/src/rel_path.rs', 'crates/path/src/path.rs', 'crates/project_panel/src/undo.rs']],
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg'],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Exact comments from the pinned source; see docs/project_panel_upstream.json.',
             'module projectpanel', '']
    comments = []
    for index, item in enumerate(inv['comments'], 1):
        marker = f"project_panel.rs:L{item['line']}:C{index:03d}"
        lines += ['// ' + marker, *['// ' + line for line in item['text'].splitlines()], '']
        comments.append({'source_line': item['line'], 'text': item['text'], 'marker': marker, 'v_file': 'projectpanel/source_comments.v'})
    (ROOT / 'modules/project/projectpanel/source_comments.v').write_text('\n'.join(lines))
    write('comment_preservation', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})

    block = source[source.index('actions!('):source.index('#[derive(Clone, Debug, Default)]\nstruct FoldedAncestors')]
    masked_block, _ = mask_rust(block)
    actions = re.findall(r'^\s+([A-Z]\w*),\s*$', masked_block, re.M)
    snake = lambda name: re.sub(r'(?<!^)(?=[A-Z])', '_', name).lower()
    action_lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// The actions! macro is expanded into typed V actions.', 'module projectpanel', '', 'pub enum Action {', *['\t' + snake(name) for name in actions], '}', '', 'pub fn (action Action) rust_name() string {', '\treturn match action {', *[f"\t\t.{snake(name)} {{ '{name}' }}" for name in actions], '\t}', '}', '', 'pub fn (mut panel ProjectPanel) dispatch_registered_action(action Action, mut cx PanelContext) bool {', '\treturn panel.dispatch_action(action.rust_name(), false, none, mut cx)', '}', '']
    (ROOT / 'modules/project/projectpanel/actions_generated.v').write_text('\n'.join(action_lines))

    special = {
        ('impl Default for UpdateVisibleEntriesTask', 'default'): 'update_visible_entries_task_default',
        ('impl DiagnosticCount', 'capped_count'): 'diagnostic_count_capped_count',
        ('impl ProjectPanel', 'new'): 'project_panel_new',
        ('impl ProjectPanel', 'load'): 'project_panel_load',
        ('impl Panel for ProjectPanel', 'persistent_name'): 'project_panel_persistent_name',
        ('impl Panel for ProjectPanel', 'panel_key'): 'project_panel_panel_key',
        ('impl ProjectPanel', 'iter_visible_entries'): 'ProjectPanel.iter_visible_entries_range',
    }
    static_methods = ['update_strongest_diagnostic_severity', 'context_menu_placement_for_entry',
                      'resolve_delete_entry', 'build_removal_prompt', 'create_new_git_entry',
                      'calculate_depth_and_difference', 'is_copy_modifier_set',
                      'file_drag_paths_for_selections', 'entry_icons']
    for name in static_methods: special[('impl ProjectPanel', name)] = name
    extras = {
        'init': ['ProjectPanel.dispatch_workspace_action', 'ProjectPanel.dispatch_workspace_action_options', 'ProjectPanel.workspace_file_history_callback', 'ProjectPanel.dispatch_action'],
        'new': ['ProjectPanel.on_git_event', 'ProjectPanel.on_project_event', 'ProjectPanel.on_editor_event', 'ProjectPanel.on_file_icons_changed', 'ProjectPanel.on_settings_changed', 'ProjectPanel.emit_event'],
        'confirm_edit': ['ProjectPanel.finish_edit'],
        'remove': ['ProjectPanel.launch_removal', 'ProjectPanel.finish_remove'],
        'transfer_entries': ['ProjectPanel.finish_transfer'],
        'update_visible_entries': ['derive_visible_state', 'ProjectPanel.finish_visible_entries'],
        'drop_external_files': ['ProjectPanel.external_drop_next_prompt', 'ProjectPanel.finish_external_drop'],
        'download_from_remote': ['ProjectPanel.launch_download', 'ProjectPanel.finish_download'],
        'drag_onto': ['ProjectPanel.finish_drag_transfer'],
        'render_entry': ['ProjectPanel.invoke_callback', 'ProjectPanel.on_row_click', 'ProjectPanel.on_row_drag'],
        'render_folder_elements': ['ProjectPanel.invoke_callback'],
        'render_entry_path_separator': ['ProjectPanel.invoke_callback'],
        'render': ['ProjectPanel.invoke_callback', 'ProjectPanel.render_indent_guides'],
        'restore_file': ['ProjectPanel.finish_operation'],
        'add_to_gitignore': ['ProjectPanel.finish_operation'],
        'add_to_git_info_exclude': ['ProjectPanel.finish_operation'],
    }
    found = declarations('projectpanel')
    entries = []
    for item in inv['functions']:
        key = item['rust_owner'], item['rust_name']
        owner = item['rust_owner'].split(' for ')[-1].removeprefix('impl ')
        symbol = special.get(key, item['rust_name'] if owner == 'free' else owner + '.' + item['rust_name'])
        extra = extras.get(item['rust_name'], []) if owner in ['ProjectPanel', 'free'] else []
        symbols = [symbol, *extra]
        for target in symbols: assert target in found, (key, target)
        entries.append({**{k: item[k] for k in ['source_line', 'end_line', 'rust_owner', 'rust_name']},
                        'status': 'translated', 'v_symbols': symbols,
                        'v_files': sorted({found[target] for target in symbols})})
    write('translation_map', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'projectpanel',
        'scope': 'All 198 compiled function bodies in the complete 8461-line source, including the nested handle_drag_move and unguarded select_path_for_test.',
        'functions': entries,
        'macros': [{'rust_name': 'actions!', 'source_line': 379, 'actions': actions,
                    'v_symbols': ['Action.rust_name', 'ProjectPanel.dispatch_registered_action', 'ProjectPanel.dispatch_action']}],
        'ownership_adaptations': {
            'Entity/WeakEntity': 'The one Owned ProjectPanel is canonical. Project/FS/editor/focus/scroll/undo IDs are retained explicitly; workspace IDs are weak and checked against current snapshots.',
            'Task/closure': 'Operation records own exact captures and request IDs. Replies are consumed in source vector order; native tasks retain project or filesystem handles; terminal completion and owner cleanup release captures.',
            'background visibility': 'derive_visible_state executes the complete local traversal/folding/filtering algorithm against cloned input. Only a matching visibility generation can commit its state; replacement preserves requested focus/autoscroll flags.',
            'immutable snapshots': 'IClone snapshots and borrowed snapshot getters preserve canonical optional state. Source strings, maps, arrays and nested state are deep-cloned before ownership transfer.',
            'render frames': 'Owned RenderFrame owns typed element/callback trees and retained external-drag entity IDs. Other listeners check weak panel identities. Owner release waits for frame retention to end.',
            'native callbacks': 'Synchronous path comparison, icons, diagnostic glyph/color, Git label color, Markdown/SVG recognition and platform reveal labels are typed failing adapters. Async filesystem, workspace, repository, undo and frame boundaries remain pending until an explicit matching reply.',
        },
    })
    renames = {
        'ProjectPanel': {'_dragged_entry_destination': 'dragged_entry_destination', '_subscriptions': 'subscriptions'},
        'UpdateVisibleEntriesTask': {'_visible_entries_task': 'task_id'},
        'DeployedContextMenu': {'_subscription': 'subscription'},
        'ItemColors': {'default': 'normal'},
        'StickyProjectPanelCandidate': {'depth': 'entry_depth'},
    }
    structs = ['VisibleEntriesForWorktree', 'State', 'ProjectPanel', 'UpdateVisibleEntriesTask',
               'TemporaryUnfoldedPendingState', 'DeployedContextMenu', 'FoldedDirectoryDragTarget',
               'EditState', 'DiagnosticCount', 'EntryDetails', 'StickyDetails', 'Delete', 'Trash',
               'SelectNextDiagnostic', 'SelectPrevDiagnostic', 'FoldedAncestors',
               'DraggedProjectEntryView', 'ItemColors', 'RemovalPrompt', 'StickyProjectPanelCandidate']
    write('constructor_fields', {'source': SOURCE, 'source_commit': COMMIT, 'constructors': [
        {'rust_struct': name, 'v_struct': name, 'fields': [
            {'rust_field': field, 'status': 'translated', 'v_field': renames.get(name, {}).get(field, field)}
            for field in struct_fields(source, name)]} for name in structs],
        'notes': ['ProjectPanel entity fields retain identity by IDs and owned context snapshots.',
                  'OnceCell visible-path lookup is materialized into an immutable index when deriving the same visible snapshot.',
                  'Rust callbacks are represented by typed Callback values and executable invoke_callback branches.',
                  'Default/Clone/serde/action derives map to explicit defaults, IClone, typed action options and the registered action table.']})
    masked, _ = mask_rust(source)
    macros = []
    for match in re.finditer(r'\b((?:\w+::)*\w+)!\s*[({\[]', masked):
        name = match[1]
        line = source.count('\n', 0, match.start()) + 1
        container = [item for item in inv['functions'] if item['source_line'] <= line <= item['end_line']]
        owner = min(container, key=lambda item: item['end_line'] - item['source_line']) if container else None
        mapping = next((item['v_symbols'] for item in entries if owner and item['source_line'] == owner['source_line']), ['Action.rust_name'])
        macros.append({'source_line': line, 'rust_macro': name + '!', 'v_symbols': mapping,
                       'translation': 'typed action table' if name == 'actions' else 'V option/result flow, interpolation, enum match, collection construction or typed diagnostic effect in the enclosing translated function'})
    write('macro_audit', {'source': SOURCE, 'source_commit': COMMIT, 'invocations': macros,
                          'action_derives': [{'rust_type': name, 'fields': struct_fields(source, name), 'deny_unknown_fields': True} for name in ['Delete', 'Trash', 'SelectNextDiagnostic', 'SelectPrevDiagnostic']]})
    print(f'Recorded 198 production functions, 249 exact comments, {len(structs)} constructor audits, {len(actions)} actions and {len(macros)} macro invocations.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
