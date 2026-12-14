#!/usr/bin/env python3
"""Record all production functions, comments and macros in pinned rank 47."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/markdown_preview/src/markdown_preview_view.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '5ff7028c4b2675213827aca7f4218e79776173c551921f0a25afe88918449c6d'
HELPERS = {
    'new': ['markdown_observed', 'on_editor_event'],
    'activate_or_add_preview': ['finish_pane_activation'],
    'register': ['on_item_added', 'dispatch_workspace_action'],
    'open_for_project_path': ['complete_open_for_project_path'],
    'schedule_markdown_update': ['complete_markdown_update', 'fail_markdown_update'],
    'set_editor': ['on_editor_event', 'attach_editor_subscription'],
    'close_and_return_to_editor': ['complete_close_and_return_to_editor', 'editor_released'],
    'render_markdown_element': ['source_clicked', 'checkbox_toggled', 'url_hovered', 'source_clicked_from_render', 'checkbox_toggled_from_render', 'refresh_render_preview', 'handle_render_url_click'],
    'render': ['view_hovered', 'activate_menu_entry', 'dispatch_action', 'context_menu'],
    'handle_url_click': ['complete_heading_click'],
    'open_markdown_link_in_preview': ['complete_resolve_markdown_target', 'complete_open_markdown_buffer', 'fail_link'],
    'open_preview_path_with_position': ['complete_open_path_with_position'],
    'find_matches': ['execute_search'],
    'deserialize': ['complete_deserialize'],
    'serialize': ['execute_serialize'],
}

def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert len(raw) == 182055 and len(raw.splitlines()) == 5031
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 2357
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2357}]
    assert len(inv['functions']) == 97 and len(inv['comments']) == 38
    assert not any(f['test_only'] for f in inv['functions'])
    write('markdown_preview_source_inventory.json', inv)
    ledger = 'markdownpreview/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Indexed original production comments.',
             '// Adapted explanations also accompany the translated executable logic.',
             'module markdownpreview', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"markdown_preview_view.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('markdown_preview_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('markdownpreview')
    entries = []
    for function in inv['functions']:
        name = function['rust_name']
        symbols = ['new_preview' if name == 'new' else name, *HELPERS.get(name, [])]
        for symbol in symbols:
            assert symbol in found, symbol
        entry = {k: function[k] for k in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        entries.append(entry)
    production = ''.join(raw.decode().splitlines(keepends=True)[:2357])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((entry for entry in entries if entry['source_line'] <= line <= entry['end_line']), None)
        symbols = enclosing['v_symbols'] if enclosing else ['save_preview', 'get_preview']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols}),
                       **({'data': ['database_domain', 'database_dependencies', 'migration_sql', 'save_preview_sql', 'get_preview_sql']} if line >= 2317 else {})})
    assert len(macros) == 17
    write('markdown_preview_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'markdownpreview',
        'scope': 'All 97 production functions, callbacks, 38 comments and 17 macros through line 2357; inline tests excluded.',
        'functions': entries, 'macros': macros,
        'ownership_adaptations': {
            'Entity_and_Arc': 'NativeHandle wraps sync.arc.Arc with exactly-once native release; clone retains the same resource.',
            'WeakEntity': 'WeakHandle wraps sync.arc.Weak; asynchronous and render callbacks check live identity before applying completions.',
            'Borrowed_receivers': 'Ordinary module functions borrow &MarkdownPreviewView or exclusively borrow mut state; owning values and returns move in -ownership mode.',
            'Tasks': 'Owned requests capture native leases. Pending update senders cancel receivers on replacement or scope exit; IDs reject stale completions.',
            'Optional_owners': 'Zero-or-one arrays with explicit clone or consuming pop preserve Option ownership. workspace_updated consumes an explicit Owned EditorInput, enforcing payload moves at the public API boundary. Read-only returned context menus, theme choices and drained request/effect batches use explicit Owned wrappers to preserve caller cleanup.',
            'SharedString_Path_Vec': 'Owned V strings and arrays; independent snapshots clone their owned descendants explicitly.',
            'Native_calls': 'Typed Host callbacks borrow complete inputs; callbacks retaining data or native handles must clone them.',
        },
    })
    write('markdown_preview_upstream.json', {
        'rank': 47, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_functions': 97,
        'production_comments': 38, 'production_macros': 17,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'excluded_test_helpers': 0,
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/markdown_preview/Cargo.toml',
        'tests': 'Inline Rust tests excluded per top50 scope; focused original V behavior and ownership regressions validate the port.',
    })
    print('markdownpreview: 97 production functions, 38 comments, 17 macros recorded')

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: record_markdown_preview_translation.py PATH_TO_PINNED_markdown_preview_view.rs')
    record(Path(sys.argv[1]))
