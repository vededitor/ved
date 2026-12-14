#!/usr/bin/env python3
"""Record the pinned rank-22 ACP v2 production translation; never execute tests."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent_servers/src/acp/v2.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'b6057ac02dc72bee3fa28f8361ab88a086fad1fd8c71059e24ecec1a652db807'


def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-22 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 84
    assert all(not item['test_only'] for item in inv['functions'])
    assert len(inv['comments']) == 30
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2118}]
    assert inv['production_bytes'] == 81631
    write('acpv2_source_inventory.json', inv)
    write('acpv2_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 22, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_function_entries': 84, 'comments': 30,
        'excluded_inline_test_modules': [{'name': 'tests', 'start_line': 2119, 'end_line': 8606}],
        'tests': 'No tests ported, written, or run; excluded by explicit user instruction.',
        'license': 'GPL-3.0-or-later',
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg'],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Modified V translation of Zed ACP v2; see docs/acpv2_upstream.json.',
             'module acpv2', '',
             '// Every production source comment is retained verbatim in this ledger.',
             '// Adapted comments also accompany the executable continuations.', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"acp/v2.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_files': ['acpv2/source_comments.v']})
    (ROOT / 'modules/agent/acp/acpv2/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('acpv2_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})

    found = declarations('acpv2')
    free_methods = {'register_request', 'finish_request', 'cancel_request_elicitations',
                    'begin_session_creation', 'finish_session_creation'}
    extras = {
        'stdio': ['AcpV2Connection.progress_startup', 'AcpV2Connection.complete_initialize', 'AcpV2Connection.release_runtime'],
        'connect': ['AcpV2Connection.configure_connection', 'AcpV2Connection.progress_startup', 'initialize_request'],
        'scoped_request': ['AcpV2Connection.publish_operation', 'AcpV2Connection.progress_reply', 'AcpV2Connection.abandon_task'],
        'ordered_prepared_response': ['AcpV2Connection.publish_operation', 'AcpV2Connection.progress_reply', 'AcpV2Connection.acknowledge_operation', 'AcpV2Connection.progress_abandoned_response'],
        'apply_ordered_response': ['AcpV2Connection.acknowledge_operation', 'AcpV2Connection.progress_operation'],
        'create_session_thread': ['AcpV2Connection.install_thread', 'AcpV2Connection.release_thread'],
        'open_session': ['AcpV2Connection.start_open_operation', 'AcpV2Connection.progress_created_thread', 'AcpV2Connection.complete_open_response', 'AcpV2Connection.progress_failed_session'],
        'new_session': ['AcpV2Connection.progress_pending_notifications', 'AcpV2Connection.progress_notifications', 'AcpV2Connection.after_acknowledgement', 'AcpV2Connection.progress_defaults'],
        'close_session': ['AcpV2Connection.preflight', 'AcpV2Connection.progress_failed_session', 'AcpV2Connection.observe_close'],
        'apply_new_session_defaults': ['AcpV2Connection.progress_defaults', 'AcpV2Connection.fail_defaults'],
        'set_config_option': ['AcpV2Connection.preflight', 'AcpV2Connection.complete_config_response'],
        'list_sessions': ['session_list_response', 'AcpV2Connection.finish_operation'],
        'delete_session': ['AcpV2Connection.progress_reply'],
        'refresh_auth_status': ['AcpV2Connection.progress_reply', 'AcpV2Connection.receive_auth_status'],
        'request': ['AcpV2Connection.preflight', 'AcpV2Connection.progress_reply', 'AcpV2Connection.acknowledge_receipt'],
    }
    entries = []
    for item in inv['functions']:
        name, owner = item['rust_name'], item['rust_owner']
        if owner == 'free':
            symbol = ('AcpV2Connection.' if name in free_methods else '') + name
        else:
            receiver = owner.split(' for ')[-1] if ' for ' in owner else owner.removeprefix('impl ')
            symbol = receiver + '.' + name
        if owner == 'impl AgentConnection for AcpV2Connection' and name == 'logout':
            symbol = 'AcpV2Connection.logout_agent'
        if owner == 'impl AgentConnection for AcpV2Connection' and name == 'request_elicitations':
            symbol = 'AcpV2Connection.optional_request_elicitations'
        symbols = list(dict.fromkeys([symbol] + extras.get(name, [])))
        for value in symbols:
            assert value in found, (item['source_line'], value)
        entry = {field: item[field] for field in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[value] for value in symbols}))
        entries.append(entry)
    write('acpv2_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'acpv2',
        'scope': 'All 84 production functions in lines 1–2118; the entire inline test module is excluded.',
        'functions': entries, 'macros': [],
        'ownership_adaptations': {
            'Rc/RefCell': 'One Owned AcpV2Connection contains canonical session, owner, option, request, task and lease registries; facades borrow it.',
            'Entity/WeakEntity': 'Host-provided nonzero strong native lease tokens back thread/project/elicitation captures. Local reference counts preserve retained Entities; callbacks recheck weak thread and owner identity.',
            'Task/Shared/FnOnce': 'Owned caller handles and pollable operations preserve lazy publication, shared initialization/close, cancellation, abandoned response cleanup and application acknowledgements.',
            'ordered_response': 'Reusable acpv1.RpcRuntime supplies SDK-independent FIFO response gates; distinct v2 continuations apply, acknowledge, cancel, register cleanup and drain before gate release.',
            'serde_json': 'Deep owned protocol snapshots preserve metadata, absent/null distinctions and full integer tokens through acpv1.decode_protocol.',
            'native/sibling dependencies': 'Typed NativeAdapter and TransportAdapter requests wait for supplied real results. Source-local sessions/config/auth/list/receipt decisions execute in V.',
        },
    })
    source = raw.decode()
    constructors = []
    field_states = {
        'SessionInitialization': {'task': 'Operation and caller TaskRecord registry', 'request_id': 'request_id', 'cancellation': 'RpcRuntime request cancellation record'},
        'SessionContext': {'cwd': 'cwd', 'additional_directories': 'additional_directories', 'mcp_servers': 'mcp_servers'},
        'SessionOwner': {'thread': 'thread_id and canonical ThreadState native lease', 'project_entity_id': 'project_entity_id', 'context': 'context', 'history_loaded': 'history_loaded', 'initialization': 'initialization', 'closing': 'closing'},
        'AcpV2Connection': {'id': 'id', 'connection': 'rpc and runtime.connection_handle', 'initialize_request': 'initialize_request_value', 'initialize_response': 'initialize_response_value', 'auth_status': 'auth_status_enabled/value/revision/generation', 'agent_server_store': 'agent_server_store_id (weak)', 'request_elicitations': 'elicitation_store_id/native_lease/strong_refs', 'debug_log': 'debug_messages', 'dispatch_tx': 'rpc FIFO gates and native requests', 'sessions': 'sessions', 'pending_session_updates': 'pending_creation_scopes and sibling NativeAdapter pending operations', 'session_owners': 'session_owners', 'runtime': 'runtime'},
        'ConnectionRuntime': {'_client': 'client_runtime', '_stderr_task': 'stderr_task', '_wait_task': 'wait_task', '_child': 'child and installation_lease', '_quit_subscription': 'quit_subscription'},
        'StdioStartup': {'child': 'child', 'stderr_task': 'stderr_task', 'runtime': 'runtime', 'drain': 'drain_sender'},
        'V2SessionList': {'connection': 'borrowed canonical connection and rpc', 'dispatch_tx': 'borrowed canonical rpc/native queues', 'sessions': 'borrowed canonical sessions', 'supports_delete': 'delete_supported'},
        'V2SessionConfigOptions': {'session_id': 'session_id', 'thread': 'thread_id (weak)', 'sessions': 'borrowed canonical sessions', 'owners': 'borrowed canonical session_owners', 'options': 'cell_id in canonical config_cells', 'connection': 'borrowed canonical rpc', 'dispatch_tx': 'borrowed canonical rpc/native queues'},
        'V2SessionSubmissions': {'session_id': 'session_id', 'sessions': 'borrowed canonical sessions', 'owners': 'borrowed canonical session_owners', 'capabilities': 'capabilities', 'connection': 'borrowed canonical rpc', 'dispatch_tx': 'borrowed canonical rpc/native queues'},
    }
    prefix = '\n'.join(source.splitlines()[:2118])
    for rust_struct, states in field_states.items():
        match = re.search(r'(?:pub\s+)?struct\s+' + rust_struct + r'\s*\{(.*?)^\}', prefix, re.M | re.S)
        assert match, rust_struct
        fields = re.findall(r'^\s+(\w+):', match[1], re.M)
        assert set(fields) == set(states), (rust_struct, fields, list(states))
        constructors.append({'rust_struct': rust_struct, 'fields': [{'rust_field': field, 'v_state': states[field]} for field in fields]})
    write('acpv2_constructor_fields.json', {'source': SOURCE, 'source_commit': COMMIT, 'constructors': constructors,
        'additional_native_constructors': ['ActionLog::new', 'AcpThread::new', 'ClientContext', 'ElicitationStore::default', 'Client.v2().name("zed-v2")'],
        'constructor_adapter': 'NativeKind.create_thread and TransportKind.start_client preserve all source constructor inputs and return actual owned native captures.'})
    print('Recorded all 84 production functions, all 30 comments and all 9 source struct field inventories. No tests executed.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
