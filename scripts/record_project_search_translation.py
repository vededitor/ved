#!/usr/bin/env python3
"""Record exact rank-21 provenance, production coverage, and comment preservation."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys

from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/search/src/project_search.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'e0200809091c9f50d1ccaf3138dc4a1c817ca5073d5e524b4748914cd353f431'


def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-21 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 129
    assert sum(not f['test_only'] for f in inv['functions']) == 127
    assert len(inv['comments']) == 63
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 3547}]
    write('project_search_source_inventory.json', inv)
    write('project_search_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 21, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_function_entries': 127, 'excluded_test_helpers': 2, 'comments': 63,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/search/Cargo.toml',
        'rust_toolchain': '1.100.0', 'unicode_version': '18.0.0',
        'unicode_source': 'https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/unicode/unicode_data.rs',
        'unicode_license': 'MIT OR Apache-2.0',
        'unicode_license_notice': 'LICENSES/rust_unicode_MIT.txt',
        'uppercase_ranges': 678, 'uppercase_codepoints': 2026,
        'inventory_options': ['--include-production-suffix', '--include-const-fns',
                              '--classify-nested-test-cfg'],
    })

    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Exact source comments from the rank-21 production scope.',
             '// Adapted V comments also accompany the executable logic.',
             'module projectsearch', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"project_search.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'marker': marker,
                         'text': comment['text'], 'v_file': 'projectsearch/source_comments.v'})
    (ROOT / 'modules/search/projectsearch/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('project_search_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT,
                                                      'comments': comments})

    found = declarations('projectsearch')
    special = {
        ('impl ProjectSearch', 'new'): ['new_project_search'],
        ('impl ProjectSearch', 'clone'): ['ProjectSearch.clone_model'],
        ('impl ReusedResults', 'new'): ['new_reused_results'],
        ('impl ProjectSearchView', 'new'): ['new_project_search_view', 'SearchContext.editor_event',
            'SearchContext.editor_observed', 'SearchContext.search_event', 'SearchContext.focus', 'SearchContext.advance_operation'],
        ('impl ProjectSearchBar', 'new'): ['new_project_search_bar'],
        ('impl Default for ProjectSearchBar', 'default'): ['default_project_search_bar'],
        ('impl Item for ProjectSearchView', 'to_item_events'): ['to_item_events'],
        ('free', 'init'): ['init', 'SearchContext.register_workspace', 'SearchContext.dispatch_workspace_action'],
        ('free', 'consume_search_stream'): ['consume_search_stream', 'SearchContext.push_search_results',
            'task_is_current', 'finish_chunk', 'fail_stream'],
        ('impl ProjectSearchView', 'schedule_search_on_type'): ['ProjectSearchView.schedule_search_on_type', 'SearchContext.advance'],
        ('impl ProjectSearchView', 'prompt_to_save_if_dirty_then_search'): ['ProjectSearchView.prompt_to_save_if_dirty_then_search', 'SearchContext.advance_operation'],
        ('impl ProjectSearchBar', 'toggle_search_option'): ['ProjectSearchBar.toggle_search_option', 'ProjectSearchBar.run_toggle'],
        ('impl ProjectSearchBar', 'toggle_opened_only'): ['ProjectSearchBar.toggle_opened_only', 'ProjectSearchBar.run_toggle'],
        ('impl ProjectSearchBar', 'next_history_query'): ['ProjectSearchBar.next_history_query', 'ProjectSearchBar.navigate_history'],
        ('impl ProjectSearchBar', 'previous_history_query'): ['ProjectSearchBar.previous_history_query', 'ProjectSearchBar.navigate_history'],
        ('impl Render for ProjectSearchBar', 'render'): ['ProjectSearchBar.render', 'SearchContext.dispatch_callback'],
    }
    workspace = {'new_search_with_filter', 'deploy_search', 'search_in_new', 'new_search', 'existing_or_new_search'}
    entries = []
    for item in inv['functions']:
        entry = {field: item[field] for field in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[])
        else:
            owner, name = item['rust_owner'], item['rust_name']
            symbols = special.get((owner, name))
            if symbols is None:
                symbols = [name if owner == 'free' or name in workspace else owner.split()[-1] + '.' + name]
            for symbol in symbols:
                assert symbol in found, (entry, symbol)
            entry.update(status='translated', v_symbols=symbols)
        entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols']})
        entries.append(entry)
    write('project_search_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'projectsearch',
        'scope': 'All 127 production functions and production macros/closures in lines 1–3547; two test helpers and the inline test module excluded.',
        'functions': entries,
        'ownership_adaptations': {
            'Entity/WeakEntity': 'ID value handles borrow one Owned SearchContext; explicit strong leases and weak callback targets.',
            'Clone': 'IClone snapshots copy owned strings/arrays/maps; model splitting creates independent excerpt state and subscriptions.',
            'Task/Future/Stream': 'Pollable task records and typed native completion queues; search generation, cancellation and dead-entity checks.',
            'FuturesOrdered': 'Anchor completions are applied in request order even when native results arrive in another order.',
            'Arc<AtomicBool>': 'A canonical per-model handoff flag; host serialization preserves the source relaxed atomic coordination.',
            'Fn/FnMut/FnOnce': 'Typed callback records and explicit source-local continuations; no borrowed closure escapes its context.',
        },
    })
    write('project_search_action_constructor_audit.json', {
        'source': SOURCE, 'source_commit': COMMIT,
        'action_macro': {'source_lines': [65, 79], 'actions': ['SearchInNew', 'ToggleFocus', 'ToggleFilters', 'ToggleAllSearchResults', 'OpenTextFinder'],
                         'v_symbols': ['Action', 'SearchContext.dispatch_workspace_action', 'ProjectSearchBar.dispatch', 'SearchContext.dispatch_callback']},
        'workspace_registrations': {'source_lines': [112, 244], 'count': 15,
            'bar_actions': ['Deploy', 'FocusSearch', 'ToggleFilters', 'ToggleCaseSensitive', 'ToggleWholeWord', 'ToggleRegex', 'ToggleReplace', 'SelectPreviousMatch', 'SelectNextMatch'],
            'present_search_actions': ['SearchInNew', 'ToggleAllSearchResults', 'Cancel'],
            'unconditional_actions': ['DeploySearch', 'NewSearch', 'NewSearchInDirectory']},
        'constructors_and_retained_callbacks': [
            {'source_lines': [396, 488], 'behavior': 'Model/excerpt allocation, clone independence, deleted-file and removed-workspace-item subscriptions.',
             'v_symbols': ['new_project_search', 'ProjectSearch.clone_model', 'SearchContext.excerpts_file_handle_changed', 'SearchContext.workspace_item_removed']},
            {'source_lines': [1504, 1725], 'behavior': 'All five editors, query smartcase/debounce/empty-clear callbacks, filter edits, result selection/highlight events, focus confirmation, next-frame focus forwarding and detached regex-language load.',
             'v_symbols': ['new_project_search_view', 'SearchContext.editor_event', 'SearchContext.focus', 'SearchContext.advance', 'SearchContext.advance_operation']},
            {'source_lines': [2671, 2676], 'behavior': 'Toolbar starts with no active view or subscription.', 'v_symbols': ['new_project_search_bar']},
            {'source_lines': [3435, 3451], 'behavior': 'Drop previous toolbar subscription and strong view lease, then observe/retain the active project-search view.', 'v_symbols': ['ProjectSearchBar.set_active_pane_item']},
        ],
        'asynchronous_continuations': [
            {'source_lines': [545, 588], 'v_symbols': ['ProjectSearch.search', 'consume_search_stream']},
            {'source_lines': [651, 799], 'v_symbols': ['consume_search_stream', 'finish_chunk']},
            {'source_lines': [874, 1018], 'v_symbols': ['apply_reused_chunk', 'consume_search_stream']},
            {'source_lines': [1915, 1981], 'v_symbols': ['ProjectSearchView.prompt_to_save_if_dirty_then_search', 'SearchContext.advance_operation']},
            {'source_lines': [2034, 2057], 'v_symbols': ['ProjectSearchView.schedule_search_on_type', 'SearchContext.advance']},
            {'source_lines': [2760, 2798], 'v_symbols': ['ProjectSearchBar.toggle_search_option', 'ProjectSearchBar.run_toggle']},
            {'source_lines': [2835, 2868], 'v_symbols': ['ProjectSearchBar.toggle_opened_only', 'ProjectSearchBar.run_toggle']},
        ],
        'render_callbacks': {'source_lines': [[1030, 1117], [2516, 2574], [3038, 3429]],
            'v_symbols': ['render_landing_action_button', 'ProjectSearchView.render', 'ProjectSearchView.landing_text_minor', 'ProjectSearchBar.render', 'SearchContext.activate_element', 'SearchContext.dispatch_callback'],
            'representation': 'Owned declarative Element tree with weak-target callbacks, focus IDs, action capture, disabled/toggled state and source visibility branches.'},
        'other_macros': {'vec!': 'owned V arrays', 'format!': 'V string interpolation', 'log::warn!/tracing::warn!': 'observable log entries',
                         'debug_assert!': 'V assert', 'unreachable!': 'checked save_as failure', 'derive/trait markers': 'IClone records, enums and explicit event/global registries',
                         'ztracing::instrument': 'named V entry point; native tracing may instrument the same boundary'},
    })
    print(f'projectsearch: recorded {len(entries)-2} production functions, 2 excluded helpers and {len(comments)} comments.')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_project_search_translation.py PATH_TO_EXACT_project_search.rs')
    record(Path(sys.argv[1]))
