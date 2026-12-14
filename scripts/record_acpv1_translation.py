#!/usr/bin/env python3
"""Record the exact rank-15 source, both production sections and V mappings."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys

from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent_servers/src/acp/v1.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '13ad909cbb589290d0014f10bca3379d52f70e870e2b12afc5f99e1e58168406'


def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-15 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 94
    assert sum(not f['test_only'] for f in inv['functions']) == 93
    assert len(inv['comments']) == 55
    assert inv['production_sections'] == [
        {'start_line': 1, 'end_line': 1913},
        {'start_line': 2543, 'end_line': 2543},
        {'start_line': 10189, 'end_line': 10973},
    ]
    write('acpv1_source_inventory.json', inv)
    write('acpv1_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 15, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_function_entries': 93, 'excluded_test_helpers': 1, 'comments': 55,
        'excluded_inline_test_modules': [
            {'name': 'test_support', 'start_line': 1914, 'end_line': 2542},
            {'name': 'tests', 'start_line': 2544, 'end_line': 10188},
        ],
        'license': 'GPL-3.0-or-later',
        'sdk_version': '5.5.1', 'schema_version': '1.21.2',
        'inventory_options': ['--include-production-suffix', '--include-const-fns',
                              '--classify-nested-test-cfg'],
    })

    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Modified V translation of Zed ACP v1; see docs/acpv1_upstream.json.',
             'module acpv1', '',
             '// Every source comment outside the excluded inline test modules is',
             '// retained here. Adapted comments also accompany the executable logic.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"acp/v1.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'marker': marker,
                         'text': comment['text'], 'v_file': 'acpv1/source_comments.v'})
    (ROOT / 'modules/agent/acp/acpv1/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('acpv1_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT,
                                            'comments': comments})

    found = declarations('acpv1')
    key = lambda item: (item['source_line'], item['rust_owner'], item['rust_name'])
    by_key = {}
    for part in ['sessions', 'config', 'handlers']:
        data = json.loads((repo_path(ROOT, f'docs/acpv1_{part}_map.json')).read_text())
        for entry in data['functions']:
            assert key(entry) not in by_key, key(entry)
            by_key[key(entry)] = entry
    root_entries = []
    for item in inv['functions']:
        if key(item) in by_key:
            continue
        entry = {field: item[field] for field in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[])
        else:
            name = ('' if item['rust_owner'] == 'free' else 'AcpConnection.') + item['rust_name']
            symbols = [name]
            if item['rust_name'] == 'stdio':
                symbols += ['StartupTask.progress', 'AcpConnection.apply_initialize_response',
                            'AcpConnection.poll_process', 'AcpConnection.release_connection']
            elif item['rust_name'] in ['authenticate', 'logout', 'prompt', 'refresh_auth_status',
                                       'terminal_auth_task', 'close_session_and_drain']:
                symbols += ['AcpConnection.progress_root_operations']
            elif item['rust_name'] == 'ordered_response':
                symbols += ['RpcRuntime.send_ordered_request', 'RpcRuntime.receive_reply',
                            'RpcRuntime.release_response', 'RpcRuntime.drain_foreground']
            entry.update(status='translated', v_symbols=symbols)
        root_entries.append(entry)
        by_key[key(entry)] = entry
    write('acpv1_root_map.json', {'functions': root_entries})

    entries = []
    for item in inv['functions']:
        entry = dict(by_key.pop(key(item)))
        for symbol in entry['v_symbols']:
            assert symbol in found, (key(item), symbol)
        entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols']})
        entries.append(entry)
    assert not by_key, by_key.keys()
    write('acpv1_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'acpv1',
        'scope': 'All 93 production functions before and after two inline test modules; new_for_test excluded.',
        'functions': entries,
        'ownership_adaptations': {
            'Rc/RefCell': 'One Owned AcpConnection with canonical session/config/mode registries; facade IDs borrow the live owner.',
            'Entity/WeakEntity': 'Explicit thread leases for strong references; weak IDs checked at source upgrade boundaries.',
            'Task/Shared/FnOnce': 'Owned caller tasks and pollable continuations; cancellation and abandoned-session cleanup are explicit.',
            'ordered_response': 'Foreground FIFO barriers and held response gates keep replay history before response application and live updates after it.',
            'serde_json': 'Owned deep JSON copies and raw numeric token decoding preserve null, absence, metadata and full 64-bit integers.',
            'external_apis': 'Typed native process, SDK transport, settings and thread adapter requests remain pending until actual completion.',
        },
    })
    print('Recorded all 93 production functions, one excluded test helper and 55 comments.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
