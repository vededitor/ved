#!/usr/bin/env python3
"""Record the exact pinned rank-44 production functions and comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/search/src/buffer_search.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'cd79da82b70b9c0d8635d03a4855e1d104e4498bee38fad3aac40ca06441bf6a'

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-44 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 71 and not any(f['test_only'] for f in inv['functions'])
    assert len(inv['comments']) == 24
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1914}]
    write('buffer_search_source_inventory.json', inv)
    write('buffer_search_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 44, 'rank_file': 'top 200.txt',
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 71, 'production_functions': 71,
        'excluded_test_helpers': 0, 'production_comments': 24,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/search/Cargo.toml',
        'unicode_data': 'Reuses projectsearch Unicode Uppercase table from Rust 1.100.0 / Unicode 18.0.0; MIT OR Apache-2.0 notice retained.',
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// All exact comments in the pinned rank-44 production scope.',
             '// Adapted V explanations also accompany the executable logic.', 'module buffersearch', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"buffer_search.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'marker': marker, 'text': comment['text'], 'v_file': 'buffersearch/source_comments.v'})
    (ROOT / 'modules/search/buffersearch/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('buffer_search_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('buffersearch')
    special = {
        'init': ['init', 'Registry.workspace_created'],
        'new': ['new_buffer_search_bar', 'complete_regex_language', 'fail_regex_language'],
        'register': ['register', 'dispatch_registered'],
        'render': ['render', 'activate_element', 'dispatch_action'],
        'set_active_pane_item': ['set_active_pane_item', 'active_item_focused', 'complete_find_pasteboard', 'split_editor_observed'],
        'update_matches': ['update_matches', 'complete_search', 'cancel_pending_search', 'compiled_query'],
        'search_suggested': ['search_suggested', 'after_search'],
        'on_query_editor_event': ['on_query_editor_event', 'after_search'],
    }
    entries = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        symbols = special.get(item['rust_name'], [item['rust_name']])
        for symbol in symbols: assert symbol in found, (entry, symbol)
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[symbol] for symbol in symbols}))
        entries.append(entry)
    write('buffer_search_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'buffersearch',
        'scope': 'All 71 production function bodies, registrations, closures and 24 comments in lines 1–1914; inline test module excluded.',
        'production_function_bodies': 71, 'functions': entries,
        'ownership_adaptations': {
            'String/Vec/HashMap/Box': 'Owned V strings, arrays, maps and typed interface snapshots; explicit & parameters borrow and mut parameters update.',
            'Entity/Arc/WeakEntity': 'sync.arc Arc/Weak retain native identity; last owner calls the registered resource destructor.',
            'Arc<SearchQuery>': 'One shared compiled query retained by the active search and native request; replacement creates an independent query with a shared compiled resource.',
            'Task/oneshot': 'PendingSearch owns a completion guard; replacement, errors and drop close its receiver, and request IDs reject stale completions.',
            'Captured native operations': 'Owned requests/effects/render nodes retain native leases until the host consumes them; completion callbacks use weak identity.',
            'Immediate GPUI calls': 'Host.apply_effect runs synchronously; recorded effects distinguish dispatched effects from missing-adapter work.',
            'Method cleanup lowering': 'Bar operations are ordinary functions with explicit borrowed/mutable receiver parameters; the pinned compiler omits ownership cleanup for affected imported-module methods.',
            'Optional and map owner lowering': 'Zero-or-one owning arrays transfer through pop; owning map lookup checks membership and clones the indexed value. See docs/buffer_search_compiler_limitations.md.',
        },
        'macros': [{'rust_macro': 'format!', 'v_symbols': ['render'], 'adaptation': 'V string interpolation'}, {'rust_macro': 'vec!', 'v_symbols': ['cycle_field'], 'adaptation': 'Owned V arrays'}, {'rust_macro': 'cfg(target_os = macos)', 'v_symbols': ['complete_find_pasteboard', 'update_find_pasteboard'], 'adaptation': 'Explicit platform setting validates both branches'}],
        'registration_count': 19,
    })
    print('buffersearch: recorded all 71 production functions and 24 comments')

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: record_buffer_search_translation.py PATH_TO_EXACT_buffer_search.rs')
    record(Path(sys.argv[1]))
