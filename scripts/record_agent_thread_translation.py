#!/usr/bin/env python3
"""Record the pinned rank-17 thread source, comments, and native V symbols."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent/src/thread.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'ab7f2f096b7bcecdb76a350926eccd04caf14ed786c6dc5dfa89347ddae524ca'

ALIASES = {
    136: 'NoModelConfiguredError.str', 172: 'new_prompt_id', 178: 'PromptId.str',
    1262: 'new_thread_settings', 1293: 'ThreadModel.to_db_model',
    1398: 'prompt_capabilities', 1405: 'new_subagent', 1443: 'new_thread', 1462: 'new_thread_internal',
    1770: 'is_canceled_tool_result', 1782: 'tool_result_content_for_replay', 1819: 'thread_from_db',
    2431: 'profile_for_restricted_workspace', 2741: 'resolve_profile_model',
    2754: 'user_configured_model_selection', 2768: 'resolve_model_from_selection',
    4998: 'retry_strategy_for', 5335: 'new_running_turn',
    5547: 'tool_input_ready', 5556: 'tool_input_invalid_json', 5625: 'tool_input_channel',
    5751: 'agent_tool_output_from_error', 5903: 'new_thread_event_stream', 5943: 'initial_tool_call',
    7249: 'user_message_content_from_str', 7255: 'user_message_content_from_string',
    7261: 'validate_content_block', 7276: 'user_message_content_from_content_block', 7329: 'UserMessageContent.to_content_block',
}
CONTINUATIONS = {
    2050: ['project_snapshot_from_telemetry', 'Thread.complete_project_telemetry_snapshot'],
    1988: ['ThreadRuntime.poll_save', 'ThreadRuntime.complete_snapshot_saves'],
    2538: ['Thread.drive_ready_tool_results', 'Thread.acknowledge_stream_release'],
    3102: ['Thread.feed_completion', 'Thread.finish_iteration', 'Thread.finish_turn', 'Thread.drive_ready_tool_results'],
    3502: ['Thread.complete_retry_timer'],
    3567: ['Thread.feed_compaction', 'Thread.acknowledge_stream_release'],
    4056: ['Thread.complete_tool'],
    4295: ['Thread.feed_title', 'ThreadRuntime.feed_title_task'],
    4392: ['Thread.feed_title', 'ThreadRuntime.feed_title_task'],
    5492: ['ThreadRuntime.feed_title_task'],
}

def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')

def symbol_for(item):
    line = item['source_line']
    if line in ALIASES:
        return ALIASES[line]
    owner, name = item['rust_owner'], item['rust_name']
    if owner == 'free':
        return name
    if owner.startswith('pub trait ThreadEnvironment') and not item.get('declaration_only'):
        return 'ThreadEnvironmentDefaults.' + name
    if owner.startswith('pub trait AgentTool') and not item.get('declaration_only'):
        return 'AgentToolDefaults.' + name
    if owner.startswith('pub trait AnyAgentTool') and not item.get('declaration_only'):
        return 'AgentToolDefaults.' + name
    if 'AnyAgentTool for Erased' in owner:
        return 'ErasedTool.' + name
    if 'ToolInput<T>' in owner:
        return 'ToolInput.' + name
    typ = owner.replace('pub trait ', '').replace('impl ', '').split()[0]
    return typ + '.' + name

def record(path):
    source = path.read_bytes()
    assert hashlib.sha256(source).hexdigest() == SHA256, 'Expected exact pinned rank-17 thread.rs'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 309
    assert len(inv['comments']) == 569
    assert sum(not item.get('test_only') for item in inv['functions']) == 291
    assert sum(bool(item.get('declaration_only')) for item in inv['functions']) == 20
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 7345}]
    write('agent_thread_source_inventory.json', inv)
    found = declarations('agentthread')
    partition = json.loads((ROOT / 'translations/mappings/agent/agent_thread_permissions_map.json').read_text())
    permissions = {item['source_line']: item for item in partition['functions']}
    functions = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        if item.get('test_only'):
            entry.update(status='excluded_test', v_symbols=[])
        else:
            if item['source_line'] in permissions:
                part = permissions[item['source_line']]
                symbols = part.get('v_symbols') or [part['v_symbol']]
            else:
                symbols = [symbol_for(item)]
                symbols.extend(CONTINUATIONS.get(item['source_line'], []))
            entry.update(status='interface_declaration' if item.get('declaration_only') else 'translated', v_symbols=symbols)
        entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols'] if symbol in found})
        functions.append(entry)
    missing = [(entry['source_line'], symbol) for entry in functions for symbol in entry['v_symbols'] if symbol not in found]
    if missing:
        print('Missing translated symbols:', missing)
        return False
    write('agent_thread_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'agentthread', 'functions': functions,
        'ownership_adaptations': {
            'Thread_and_runtime': 'Owned canonical owners; read-only methods borrow; cloneable records are independent snapshots or stable channel/task handles.',
            'Arc_messages': 'Owned message snapshots preserve frozen history; late tool completions validate prompt, user owner, message index, and raw tool ID before replacement.',
            'Rc_RefCell_and_watch': 'Canonical runtime cells retain shared event stream, input channel, sandbox grant, cancellation, and permission-operation identity.',
            'weak_entities': 'Distinct live generations prevent stale completions or permissions from targeting a reopened persisted thread ID.',
            'native_async': 'Typed requests, completion entry points, retry timers, stream-release acknowledgements, tool futures, and separate canceled-turn continuations.',
            'serde_json': 'Lossless encoded owned JSON strings, with acpv1.decode_protocol and recursive clone when inspecting a tree; large integers are preserved.',
            'external_services': 'Typed synchronous dependency interfaces and asynchronous HostEffect records; missing services fail explicitly.',
        },
    })
    comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module agentthread', '',
                '// Complete indexed production-source comment ledger for thread.rs.',
                '// Source-local logic and ownership/continuation adaptations are implemented in the other module files.', '']
    ledger = []
    for ix, comment in enumerate(inv['comments'], 1):
        marker = f"thread.rs:L{comment['line']}:C{ix:03d}"
        comments.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        ledger.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                       'v_file': 'agentthread/source_comments.v', 'v_files': ['agentthread/source_comments.v']})
    (ROOT / 'modules/agent/agentthread/source_comments.v').write_text('\n'.join(comments))
    write('agent_thread_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    git_blob = hashlib.sha1(b'blob ' + str(len(source)).encode() + b'\0' + source).hexdigest()
    write('agent_thread_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'rank': 17,
        'file': SOURCE, 'bytes': len(source), 'lines': len(source.splitlines()), 'sha256': SHA256, 'git_blob_sha1': git_blob,
        'production_sections': inv['production_sections'], 'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'], 'production_function_count': 271, 'trait_declaration_count': 20,
        'production_entry_count': 291, 'source_comment_count': 569,
        'excluded_test_modules': [[7346, 10577]],
        'excluded_test_helpers': [{key: entry[key] for key in ('source_line','end_line','rust_owner','rust_name')} for entry in inv['functions'] if entry.get('test_only')],
        'ranking_file': 'top 200.txt', 'license': 'GPL-3.0-or-later',
        'prompt_dependencies': ['crates/agent_settings/src/prompts/summarize_thread_prompt.txt', 'crates/agent_settings/src/prompts/summarize_thread_detailed_prompt.txt', 'crates/agent_settings/src/prompts/compaction_prompt.txt'],
        'supplemental_type_references': ['crates/language_model_core/src/request.rs', 'crates/language_model_core/src/language_model_core.rs', 'crates/language_model_core/src/provider.rs'],
    })
    print('Recorded 271 production bodies, 20 interface declarations, 18 excluded test helpers, and all 569 comments.')
    return True

if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
