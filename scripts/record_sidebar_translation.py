#!/usr/bin/env python3
"""Reproduce rank-25 provenance, all production mappings, and exact comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/sidebar/src/sidebar.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '611e35ab053c2b3d431349a23d02c0ec6fc021c5af55ed60d788c3723a175f08'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def struct_fields(source, name):
    masked, _ = mask_rust(source)
    match = re.search(r'\bstruct\s+' + name + r'(?:\s*<[^>]*>)?\s*\{', masked)
    assert match, name
    begin = match.end()
    depth = 1
    end = begin
    while depth:
        if masked[end] == '{': depth += 1
        elif masked[end] == '}': depth -= 1
        end += 1
    return [m[1] for m in re.finditer(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(\w+)\s*:', masked[begin:end-1], re.M)]


def record(path):
    raw = path.read_bytes()
    assert len(raw) == 340717
    assert len(raw.splitlines()) == 8692
    assert hashlib.sha256(raw).hexdigest() == SHA256
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 206
    assert sum(not f['test_only'] for f in inv['functions']) == 204
    assert len(inv['comments']) == 260
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 8692}]
    write('sidebar_source_inventory.json', inv)
    write('sidebar_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'rank': 25, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 204,
        'excluded_test_helpers': 2, 'comments': 260,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'external_test_module': 'sidebar_tests (not in this source file)',
        'license': 'GPL-3.0-or-later',
        'license_source': f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/crates/sidebar/Cargo.toml',
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg'],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Modified translation of Zed sidebar; see docs/sidebar_upstream.json.',
             'module sidebar', '', '// Exact source comments, including docs and production logic notes.',
             '// Executable translations retain their logic in the mapped functions.', '']
    comments = []
    for index, item in enumerate(inv['comments'], 1):
        marker = f"sidebar.rs:L{item['line']}:C{index:03d}"
        lines.extend(['// '+marker, *['// '+line for line in item['text'].splitlines()], ''])
        comments.append({'source_line': item['line'], 'text': item['text'], 'marker': marker,
                         'v_file': 'sidebar/source_comments.v'})
    (ROOT / 'modules/workspace/sidebar/source_comments.v').write_text('\n'.join(lines).rstrip()+'\n')
    write('sidebar_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})

    special = {
        ('impl Sidebar','new'): 'new_sidebar',
        ('impl RenameTarget','from_entry'): 'rename_target_from_entry',
        ('impl ActivatableEntry','from_list_entry'): 'activatable_entry_from_list_entry',
        ('impl From<ThreadEntry> for ListEntry','from'): 'list_entry_from_thread',
        ('impl From<TerminalEntry> for ListEntry','from'): 'list_entry_from_terminal',
    }
    for name in ['display_time','thread_display_time','push_entries_by_display_time',
                 'thread_blocks_worktree_archive','path_is_referenced_by_unarchived_threads_for_archive']:
        special[('impl Sidebar',name)] = name
    extra = {
        'new': ['Sidebar.dispatch_event','Sidebar.run_deferred'],
        'rebuild_contents': ['thread_candidates','terminal_candidates','resolve_workspace','Sidebar.replace_contents'],
        'render': ['sidebar_actions','Sidebar.dispatch_binding','Sidebar.frame','Sidebar.release_frame'],
        'render_new_thread_button': ['Sidebar.open_menu','Sidebar.build_new_thread_menu','Sidebar.build_worktree_creation_submenu'],
        'render_project_header_ellipsis_menu': ['Sidebar.open_menu','Sidebar.build_project_header_menu','Sidebar.run_deferred'],
        'render_thread': ['Sidebar.dispatch_binding'], 'render_terminal': ['Sidebar.dispatch_binding'],
        'toggle_thread_switcher_impl': ['Sidebar.restore_switcher_original','Sidebar.dispatch_event'],
        'regenerate_thread_title': ['Sidebar.complete_request','Sidebar.complete_regeneration','Sidebar.fail_regeneration'],
        'open_thread_from_archive': ['Sidebar.complete_restore','Sidebar.fail_restore','Sidebar.activate_restored_metadata'],
        'remove_workspaces_then': ['Sidebar.complete_remove_then','Sidebar.continue_remove_then','Sidebar.run_removal_finish'],
        'archive_worktree_roots': ['Sidebar.complete_archive_root_step','Sidebar.next_archive_rollback','Sidebar.finish_archive_roots'],
        'open_workspace_for_archive': ['Sidebar.next_archive_barrier','Sidebar.complete_request'],
        'load_agent_thread_in_workspace': ['Sidebar.complete_request','Sidebar.load_agent_thread_in_workspace_at_window'],
        'load_agent_terminal_in_workspace': ['Sidebar.complete_request'],
        'open_closed_native_thread_as_markdown': ['Sidebar.complete_request'],
        'prefetch_worktree_default_branch': ['Sidebar.complete_request'],
        'open_workspace_for_group': ['Sidebar.begin_open','Sidebar.complete_request'],
        'open_workspace_and_create_entry': ['Sidebar.begin_open','Sidebar.complete_request'],
        'open_workspace_and_activate_thread': ['Sidebar.begin_open','Sidebar.complete_request'],
        'open_workspace_and_activate_terminal': ['Sidebar.begin_open','Sidebar.complete_request'],
        'activate_thread_in_other_window': ['Sidebar.apply_remote_activation'],
        'dump_workspace_info': ['Sidebar.complete_request'],
    }
    found = declarations('sidebar')
    entries = []
    for item in inv['functions']:
        entry = {key:item[key] for key in ['source_line','end_line','rust_owner','rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            key = (item['rust_owner'], item['rust_name'])
            symbol = special.get(key)
            if symbol is None:
                owner = item['rust_owner'].split(' for ')[-1].removeprefix('impl ')
                symbol = item['rust_name'] if owner == 'free' else owner+'.'+item['rust_name']
                if symbol not in found and owner == 'free': symbol = 'Sidebar.'+item['rust_name']
            symbols = [symbol, *extra.get(item['rust_name'],[])]
            if symbol+'_impl' in found: symbols.append(symbol+'_impl')
            for target in symbols: assert target in found, (key,target)
            entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[x] for x in symbols}))
        entries.append(entry)
    write('sidebar_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'sidebar',
        'scope': 'All 204 production function bodies across lines 1-8692, all source-local closures and three action declarations. Two cfg(test) helpers in ListEntry are excluded; sidebar_tests is an external module.',
        'functions': entries,
        'macros': [
            {'rust_name':'gpui::actions!', 'source_line':91, 'actions':['NewThreadInGroup','ToggleThreadHistory'], 'v_symbols':['registered_macro_actions','sidebar_actions','Sidebar.dispatch_binding']},
            {'rust_name':'gpui::actions!', 'source_line':101, 'actions':['DumpWorkspaceInfo'], 'v_symbols':['registered_macro_actions','Sidebar.dump_workspace_info']},
        ],
        'ownership_adaptations': {
            'canonical_state': 'Sidebar implements Owned; SidebarState/World are explicit IClone snapshots. Borrowed getters preserve canonical optional payloads and clone nested owned values.',
            'Entity/WeakEntity': 'Canonical state, row bindings, menu entries, switcher snapshots and continuations retain external entity IDs explicitly; subscriptions and sidebar callback owner generations are weak. Frames release every binding and its captured entities.',
            'Task/closures': 'Native futures are pending AdapterRequests with typed Continuation captures. Completion resumes source-local ordering and stage branches. Cancellation erases requests/captures or drives archive rollback; completed records are pruned.',
            'archive_cancellation': 'Persist/remove/rollback are separate awaits. Successful persist IDs roll back in reverse. Metadata-store-owned archive tasks survive Sidebar entity release, and runtime shutdown drops the remaining host work explicitly.',
            'Arc/Rc': 'Rows and immutable metadata values are cloned explicitly. List measurements are preserved through identity/shape prefix/suffix splices.',
            'menu_lifetimes': 'Window-owned popup frames retain their callbacks and workspace handles separately. Weak Sidebar callbacks stop at entity release; standalone Markdown, worktree and MultiWorkspace callbacks keep their original owner checks until the popup is released.',
            'native_operations': 'Unavailable GPUI and sibling operations use typed snapshots, command effects, synchronous adapters, or pending requests. Default synchronous adapters return explicit errors; no fabricated native success.',
        },
    })
    destinations = {'Sidebar':'SidebarState','SerializedSidebar':'SerializedSidebar','ActiveThreadInfo':'ActiveThreadInfo',
                    'ThreadEntry':'ThreadEntry','TerminalEntry':'TerminalEntry','SidebarContents':'SidebarContents'}
    renames = {'Sidebar': {'_thread_switcher_subscriptions':'thread_switcher_subscriptions','_subscriptions':'subscriptions',
                         '_draft_editor_observations':'draft_editor_observations'}}
    constructors = []
    for name,target in destinations.items():
        constructors.append({'rust_struct':name,'v_struct':target,
            'fields':[{'rust_field':field,'status':'translated','v_field':renames.get(name,{}).get(field,field)}
                      for field in struct_fields(raw.decode(),name)]})
    write('sidebar_constructor_fields.json', {'source':SOURCE,'source_commit':COMMIT,'constructors':constructors,
        'notes':['Entity/task fields use canonical handle IDs and task tables instead of pointers to owned mutable entities.',
                 'SidebarView::Archive stores its retained archive_view ID next to view; serialized enum spelling and Archive alias are retained.',
                 'ActiveEntry, ListEntry, EntryShape, ThreadEntryWorkspace, RenameTarget, ActivatableEntry and DefaultBranchCache are tagged records with explicit presence flags/options.']})
    actions = re.findall(r"RegisteredAction\{\s*'([^']+)'\s*,\s*\.(\w+)\s*\}", (ROOT/'modules/workspace/sidebar/render.v').read_text())
    if not actions:
        actions = re.findall(r"RegisteredAction\{\s*name:\s*'([^']+)'\s*kind:\s*\.(\w+)", (ROOT/'modules/workspace/sidebar/render.v').read_text())
    assert len(actions) == 25, actions
    write('sidebar_action_audit.json', {'source':SOURCE,'source_commit':COMMIT,
        'render_action_bindings':[{'source_action':name,'v_dispatch_kind':kind} for name,kind in actions],
        'additional_dispatch': ['Sidebar.dispatch_event','Sidebar.dispatch_binding','Sidebar.open_menu','Sidebar.complete_request','Sidebar.run_deferred'],
        'event_order_contracts': ['ActiveWorkspaceChanged: sync panel, replace archived thread, schedule rebuild.',
          'Filter edit: nonempty query clears selection, replacement update task selects first row after rebuilding.',
          'Open failed/cancelled: connection modal dismissal precedes failure cleanup; clear only matching pending activation.',
          'Workspace removal: wait for removal permission, then each already-started item-close task, then captured finish closure.',
          'Worktree switch menu: first deferred turn dismisses menu, second turn opens picker.',
          'Switcher: install subscriptions and overlay before replaying construction preview; dismissal restores captured active state.',
          'Archive roots: persist, cancellation check, remove; reverse rollback on cancellation/failure.']})
    print('Recorded 204 production functions, 2 excluded test helpers, 260 exact comments, 6 constructor audits and 25 render action bindings.')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
