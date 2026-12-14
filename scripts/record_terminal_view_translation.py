#!/usr/bin/env python3
"""Trace every rank-66 production body, macro, closure, and comment."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/terminal_view/src/terminal_view.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'fdc9e83373af4b5d315f13b0ce1f848a02ba07fffba8397072a9a9c7b7476bb8'
HELPERS = {
    'init': ['observed_workspace'],
    'deploy': ['start_deployed_terminal', 'advance_work', 'finish_work'],
    'new': ['new_view', 'subscribe_for_terminal_events', 'blink_allowed', 'terminal_observed', 'terminal_view_focus_in', 'terminal_view_focus_out', 'terminal_view_settings_changed'],
    'set_custom_title': ['unicode_trim'],
    'rename_terminal': ['editor_focus', 'editor_blurred', 'rename_editor_blurred', 'run_rename_blur', 'poll_detached'],
    'finish_renaming': ['unicode_trim'],
    'deploy_context_menu': ['assistant_enabled', 'context_menu_actions', 'context_menu_dismissed'],
    'settings_changed': ['should_blink'],
    'scroll_line_up': ['propagate_if_alt'],
    'scroll_line_down': ['propagate_if_alt'],
    'scroll_page_up': ['propagate_if_alt'],
    'scroll_page_down': ['propagate_if_alt'],
    'scroll_to_top': ['propagate_if_alt'],
    'scroll_to_bottom': ['propagate_if_alt'],
    'rerun_task': ['dispatch_rerun'],
    'rerun_button': ['invoke_ui_binding', 'dispatch_rerun'],
    'subscribe_for_terminal_events': ['handle_terminal_event', 'new_navigation_target', 'apply_hover_result', 'terminal_observed', 'update_scroll'],
    'regex_search_for_query': ['escape_regex'],
    'render': ['render', 'registered_actions', 'right_mouse_down', 'update_scroll', 'take_future_scroll', 'render_block', 'invoke_ui_binding', 'ui_for_views', 'deliver_ui', 'handle_ui', 'dispatch_action'],
    'tab_content': ['title_for_tab', 'take_elements', 'invoke_ui_binding', 'deliver_ui', 'handle_ui', 'dispatch_action'],
    'tab_content_text': ['title_for_tab'],
    'handle_drop': ['drop_with_project', 'resolve_entry_path', 'tab_with_view', 'tab_with_workspace', 'drop_item', 'run_split_drop', 'split_with_panel', 'poll_detached'],
    'clone_on_split': ['clone_with_project', 'advance_work', 'complete_clone', 'finish_work', 'poll_task'],
    'added_to_workspace': ['advance_work', 'finish_work', 'poll_task'],
    'cleanup': ['advance_work', 'finish_work', 'poll_task'],
    'serialize': ['start_serialization', 'start_title_save', 'advance_work', 'finish_work', 'poll_task'],
    'deserialize': ['start_deserialization', 'directory_from_weak', 'complete_deserialize', 'restore_title', 'advance_work', 'finish_work', 'poll_task', 'unicode_trim'],
    'find_matches': ['find_with_search', 'advance_work', 'finish_work', 'poll_task'],
    'active_match_index': ['point_cmp', 'range_contains'],
    'default_working_directory': ['project_for_workspace', 'directory_for_project', 'choose_working_directory', 'current_directory_for_project', 'first_directory_for_project', 'paths_from_reply'],
    'current_project_directory': ['project_for_workspace', 'current_directory_for_project', 'first_directory_for_project'],
    'first_project_directory': ['project_for_workspace', 'first_directory_for_project', 'paths_from_reply'],
}

def primary(function):
    owner, name = function['rust_owner'], function['rust_name']
    if owner == 'free': return 'initialize' if name == 'init' else name
    if owner == 'impl ContentMode': return 'content_mode_is_scrollable'
    if name == 'visibility': return 'scrollbar_visibility'
    return 'terminal_view_' + name

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert len(raw) == 136680 and len(raw.splitlines()) == 3771
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 2302
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2302}]
    assert len(inv['functions']) == 107 and len(inv['comments']) == 84
    assert not any(f['test_only'] or f.get('declaration_only') for f in inv['functions'])
    write('terminal_view_source_inventory.json', inv)
    ledger = 'terminalview/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original production comments retained verbatim.', 'module terminalview', '', '// Indexed source comments. Typed adapter and ownership explanations accompany the V bodies.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"terminal_view.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], '']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('terminal_view_comment_preservation.json', {'source': SOURCE, 'comments': comments})
    found = declarations('terminalview')
    mapped = []
    for function in inv['functions']:
        symbols = list(dict.fromkeys([primary(function), *HELPERS.get(function['rust_name'], [])]))
        for symbol in symbols: assert symbol in found, symbol
        entry = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        mapped.append(entry)
    production = ''.join(raw.decode().splitlines(keepends=True)[:2302])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((f for f in mapped if f['source_line'] <= line <= f['end_line']), None)
        symbols = enclosing['v_symbols'] if enclosing else ['declared_actions', 'registered_actions', 'dispatch_action']
        macro = {'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', 'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}
        if match[1] == 'actions': macro.update(action_count=1, actions=[{'name': 'RerunTask'}])
        macros.append(macro)
    assert len(macros) == 19
    closures = []
    for match in re.finditer(r'(?<!\|)\|[^|\n]*\|(?!\|)', masked):
        # Empty closure parameters share punctuation with logical OR. The latter
        # is preceded by an expression, not a closure-introducing token.
        if match[0] == '||' and not re.search(r'(?:[(,=:]|\bmove)\s*$', masked[:match.start()]):
            continue
        line = masked[:match.start()].count('\n') + 1
        enclosing = next(f for f in mapped if f['source_line'] <= line <= f['end_line'])
        symbols = enclosing['v_symbols']
        closures.append({'source_line': line, 'source_parameters': match[0], 'rust_owner': enclosing['rust_owner'], 'rust_function': enclosing['rust_name'], 'status': 'translated', 'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})})
    write('terminal_view_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'terminalview', 'functions': mapped, 'macros': macros, 'closures': closures,
        'closure_lowering': 'Local closure bodies are ordinary functions or equivalent loops/conditionals in their mapped functions. UiBinding retains WeakView; BlockRef retains supplied renderer captures; AsyncTask retains explicit Work state; native subscriptions receive typed weak identities. begin/create/poll host calls are typed external leaves, never opaque substitutes for local branching or continuation bodies.',
        'action_registrations': {'declared_actions': ['SendText(String)', 'SendKeystroke(String)', 'RerunTask', 'RenameTerminal'], 'render_bindings': 19, 'v_symbols': ['declared_actions', 'registered_actions', 'dispatch_action', 'terminal_view_render']},
        'ownership_adaptations': {
            'Entities': 'ViewRef Arc owns shared TerminalView storage; terminal/focus/blink/scroll/editor/menu/subscription handles are native Arc leases. Project/workspace/self event references are weak. Final ViewCore cleanup clears state.',
            'Tasks': 'AsyncTask Arc owns explicit Work. Clone captures weak view; deserialize captures strong project and weak workspace; deferred pane split retains project/source/current pane, weak workspace/panel. Completion clears captures, pending retains them, and final drop cancels/releases the native receiver.',
            'Render': 'Owned Element tree retains terminal/focus and strong ViewRef as the Rust TerminalElement does. Event bindings retain weak view, rerun captures owned task ID. Independent tree cloning retains the same native leases.',
            'Options': 'Zero-or-one owner arrays. Option remains for Copy indices, IDs, flags, points, bounds and ranges. Native reply fields are projected with clones before their consuming aggregate is destroyed.',
            'Methods': 'All production APIs use free functions with explicit borrowed, mut or consuming receiver parameters. Mandatory IClone/Drop methods only forward.',
            'Paths': 'NativePath preserves raw bytes. Typed quote/expand/is-directory/parent/home adapters implement platform leaf behavior; empty payload preserves source optional failures and filter_map semantics.',
        },
    })
    write('terminal_view_upstream.json', {
        'rank': 66, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}', 'sha256': SHA256,
        'git_blob': '4ba3d75b02294e67fc8074eb9b4cdc199dbde800', 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_prefix_lines': 2302, 'production_prefix_bytes': len(production.encode()),
        'production_sections': inv['production_sections'], 'production_functions': 107, 'production_comments': 84, 'production_macros': 19, 'production_closures': len(closures),
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'excluded_test_support_helpers': [],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/terminal_view/Cargo.toml', 'license_source_git_blob': 'de0b777ee3093fc39eeb7a7b386ce4f52dd7eadf',
        'supplemental_sources': [{'path': 'crates/terminal/src/terminal.rs', 'git_blob': 'a2c7c3f84089bf1f53b5ad0dba661796d7431da3', 'purpose': 'CursorShape, Point/Range, HoveredWord identity, PathLikeTarget working_directory, TaskStatus and terminal backend leaf contracts; not counted as another translated source file.'}],
        'tests': 'Inline Rust tests 2303–3771 excluded per ranking convention. Original V behavior/native-release, ownership misuse and ASan gates exercise the translated production paths without launching shell commands or external I/O.',
    })
    print(f'Recorded 107 production functions, 84 comments, 19 macros and {len(closures)} closures.')

if __name__ == '__main__': record(Path(sys.argv[1]))
