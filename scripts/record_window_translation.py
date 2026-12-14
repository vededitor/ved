#!/usr/bin/env python3
"""Reproduce rank-13 provenance, production coverage and exact comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui/src/window.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
# Full digest of the byte-exact pinned source, including its final newline.
SHA256 = '14c517ca5a60c5292c03820d3f7f371ed99716d039de3b917a384030bee7c53e'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-13 source'
    inv = inventory(path, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 448
    assert sum(not f['test_only'] for f in inv['functions']) == 433
    assert sum(bool(f.get('declaration_only')) for f in inv['functions']) == 1
    assert len(inv['comments']) == 1124
    write('window_source_inventory.json', inv)
    write('window_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 13, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_last_line': 8521, 'production_bytes': len(b''.join(raw.splitlines(keepends=True)[:8521])),
        'production_function_entries': 433, 'interface_declarations': 1,
        'excluded_test_helpers': 15, 'comments': 1124,
        'excluded_inline_test_modules': [
            {'name': 'tests', 'start_line': 8522, 'end_line': 11195},
            {'name': 'inspector_tests', 'start_line': 11197, 'end_line': 11357}],
        'license': 'Apache-2.0', 'inventory_options': ['--include-const-fns', '--classify-nested-test-cfg'],
    })
    lines = ['// SPDX-License-Identifier: Apache-2.0',
             '// Modified V translation of the pinned Zed GPUI source; see docs/window_upstream.json.',
             'module gpuiwindow', '',
             '// Complete production-prefix source comment ledger. Adapted ownership and',
             '// callback explanations also accompany the executable V translation.', '']
    ledger = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"window.rs:L{comment['line']}:C{index:04d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        ledger.append({'source_line': comment['line'], 'marker': marker,
                       'text': comment['text'], 'v_file': 'gpuiwindow/source_comments.v'})
    (ROOT / 'modules/gpui/gpuiwindow/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('window_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': ledger})

    found = declarations('gpuiwindow')
    root_entries = []
    for item in inv['functions']:
        if not 1588 <= item['source_line'] < 3537:
            continue
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[])
        else:
            owner = '' if item['rust_owner'] == 'free' else ('ContentMask.' if 'ContentMask' in item['rust_owner'] else 'Window.')
            symbol = owner + ('defer_callback' if item['rust_name'] == 'defer' else item['rust_name'])
            symbols = [symbol]
            if item['rust_name'] == 'new' and owner == 'Window.':
                symbols += ['Window.platform_callback_event', 'Window.request_frame',
                            'PlatformCallbackIngress.receive', 'Window.drain_platform_ingress']
            if item['rust_name'] == 'dispatch_action':
                symbols += ['Window.run_deferred']
            entry.update(status='translated', v_symbols=symbols,
                         v_files=sorted({found[symbol] for symbol in symbols}))
        root_entries.append(entry)
    write('window_root_map.json', {'functions': root_entries})
    by_key = {}
    for part in ['root', 'models', 'render', 'input']:
        document = json.loads((repo_path(ROOT, f'docs/window_{part}_map.json')).read_text())
        for item in document['functions']:
            key = (item['source_line'], item['rust_owner'], item['rust_name'])
            assert key not in by_key, f'Duplicate source ownership: {key}'
            by_key[key] = item
    entries = []
    for source in inv['functions']:
        key = (source['source_line'], source['rust_owner'], source['rust_name'])
        entry = dict(by_key.pop(key))
        if source['test_only']:
            assert entry['status'] == 'excluded_test'
        else:
            for symbol in entry['v_symbols']:
                assert symbol in found, (source['source_line'], symbol)
            entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols']})
        entries.append(entry)
    assert not by_key, f'Unexpected entries: {by_key.keys()}'
    write('window_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'gpuiwindow',
        'scope': '432 production bodies, one Focusable interface declaration, 15 excluded test/test-support helpers; both trailing inline test modules excluded.',
        'functions': entries,
        'ownership_adaptations': {
            'FocusHandle': 'Explicit retained leases, idempotent release, weak registry identity; clone() is nonowning metadata only.',
            'arena': 'UI-thread arena identity and nested scopes; owned one-use clear tokens released after presentation.',
            'callbacks': 'Real V callbacks borrow live Window/App, with retained registry references and explicit FnOnce/frame/subscription release.',
            'native': 'Typed native request/results, ordered external effects and completion continuations; unavailable synchronous adapters error.',
            'shared_cells': 'Canonical App/Window state retains source shared identity; borrowed accessors clone independent owned snapshots.',
        },
    })
    print('Recorded all 433 production entries, 15 excluded test helpers and 1,124 comments.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
