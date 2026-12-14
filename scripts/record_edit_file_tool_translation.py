#!/usr/bin/env python3
"""Record the exact rank 84 production, comment, macro and derive inventory."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent/src/tools/edit_file_tool.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '46eff9bb5f845c475202f0c77f15daf2a5b0f90c13d6bfb2e7c45f48c7b70667'
FUNCTIONS = {
    80: ['new_tool'],
    107: ['process_streaming_edits', 'select_next', 'await_request', 'poll_receiver', 'accept_payload', 'accept_partial', 'process_partial', 'create_session', 'session_path', 'finalize_session', 'fail_stream', 'drop_stream_frame', 'log_error'],
    230: ['supports_input_streaming'],
    234: ['kind'],
    238: ['initial_title', 'partial_path', 'title_from_path', 'rust_trim', 'rust_whitespace'],
    258: ['run', 'poll_run', 'process_streaming_edits', 'validate_output'],
    275: ['replay', 'validate_output'],
}
OWNERS = ['new_native', 'native_count', 'downgrade_native', 'upgrade_native', 'retain_native', 'retain_weak', 'validate_host', 'context_snapshot', 'tool_count', 'new_shared_text', 'shared_text', 'shared_text_count', 'release_native', 'drop_native', 'drop_weak', 'drop_context', 'drop_task', 'retain_reply', 'call', 'missing_request', 'missing_poll', 'NativeResource.drop', 'Native.drop', 'WeakNative.drop', 'Context.drop', 'Task.drop']


def write(stem, value):
    (repo_path(ROOT, Path("docs") / ('edit_file_tool_' + stem + '.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 8 and len(inv['comments']) == 35
    assert sum(not f['test_only'] for f in inv['functions']) == 7
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 285}]
    write('source_inventory', inv)
    ledger = 'editfiletool/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original production comments retained verbatim.', 'module editfiletool', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"edit_file_tool.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + text for text in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    found = declarations('editfiletool')

    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}

    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        if function['test_only']:
            item.update(status='excluded_test', reason='Explicit #[cfg(test)] authorize helper; trailing inline test module excluded independently.', v_symbols=[], v_files=[])
        else:
            item.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        functions.append(item)
    production = ''.join(raw.decode().splitlines(keepends=True)[:285])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        symbols = ['select_next', 'await_request', 'poll_receiver', 'accept_payload'] if match[1] == 'futures::select' else ['log_error']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **target(symbols)})
    assert [(m['source_line'], m['rust_name']) for m in macros] == [(117, 'futures::select!'), (144, 'log::error!'), (156, 'log::error!'), (177, 'log::error!'), (189, 'log::error!'), (198, 'log::error!')]
    closures = [
        {'source_line': 251, 'source_parameters': '|partial|', 'status': 'translated', 'ownership': 'Borrows PartialInput for the synchronous selector call and returns an independently cloned optional path.', **target(['partial_path', 'initial_title'])},
        {'source_line': 264, 'source_parameters': '|cx: &mut AsyncApp|', 'status': 'translated', 'async_move': True, 'ownership': 'run consumes Tool (Arc context), input stream and event stream into Task. poll_run retains all captures through process_streaming_edits and the subsequent run_session await. Drop releases receivers and sessions before captures and Host callback service parents.', **target(['run', 'poll_run', 'await_request', 'drop_task'])},
    ]
    assert all(raw.decode().splitlines()[site['source_line'] - 1].find(site['source_parameters']) >= 0 for site in closures)
    derives = [
        {'source_line': 36, 'rust_type': 'EditFileToolInput', 'traits': ['Clone', 'Debug', 'Serialize', 'Deserialize', 'JsonSchema'], 'status': 'translated', **target(['input_clone', 'input_debug', 'input_debug_pretty', 'input_serialize', 'input_deserialize', 'input_deserialize_value', 'input_from_value', 'input_schema', 'full_edits', 'edit_from_value', 'maybe_stringified_edits', 'debug_string', 'debug_path', 'decode_json', 'json_object', 'required_field', 'string_value', 'clone_json', 'reject_duplicate_fields', 'pretty_edit', 'pretty_sequence', 'debug_indent'])},
        {'source_line': 67, 'rust_type': 'EditFileToolPartialInput', 'traits': ['Clone', 'Default', 'Debug', 'Deserialize'], 'status': 'translated', **target(['partial_clone', 'partial_default', 'partial_debug', 'partial_debug_pretty', 'partial_deserialize', 'partial_deserialize_direct', 'partial_from_value', 'partial_edits', 'partial_edit_from_value', 'maybe_stringified_partial_edits', 'debug_optional', 'optional_string', 'optional_string_value', 'pretty_optional', 'pretty_partial_edit'])},
    ]
    write('translation_map', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'editfiletool', 'functions': functions,
        'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': [],
        'native_ownership': target(OWNERS),
        'serde_attributes': [
            {'source_line': 63, 'behavior': 'edits accepts a JSON array or a string containing one JSON array; fallback decoding occurs exactly once.', **target(['maybe_stringified_edits'])},
            {'source_line': 69, 'behavior': 'Missing or null path defaults to None.', **target(['optional_string', 'partial_default'])},
            {'source_line': 71, 'behavior': 'Missing, null and stringified null edits are None; arrays and stringified arrays preserve partial old/new field presence.', **target(['maybe_stringified_partial_edits', 'partial_default'])},
        ],
        'ownership_adaptations': {
            'ownership_mode': 'Actual V -ownership with recursively inferred owning aggregates; Native and WeakNative use sync.arc Arc/Weak, with explicit Drop and mandatory Host context ownership unless explicitly static.',
            'callbacks': 'new_tool attaches service parents to stored captures; context snapshots, sessions and receivers retain callback contexts independently of their dispatch IDs. Child release precedes parent service release.',
            'options': 'Presence booleans plus independently owned values and zero-or-one owner arrays replace owning Option storage. Missing and present-empty are distinct.',
            'async': 'Explicit foreground Task phases preserve ready continuation order and all pending awaits. Only select_next selects cancellation; simultaneous-ready winner is supplied by an unbiased native futures::select! leaf. An unselected input is not consumed.',
            'source_boundaries': 'Permission/project/buffer edit/save/diff work remains in the missing sibling EditSession service. The V module preserves its call order, arguments, ownership and every local branch. Missing adapters return explicit errors.',
            'standard_library': 'JSON grammar is json2 with local serde shape/default/stringified rules. Rust String Debug and native PathBuf/OsStr Debug are separate exact typed standard-library leaves. Native paths preserve platform bytes; serialization rejects non-UTF-8 paths. Unicode White_Space trimming is local.',
            'schema': 'Typed Schema records the exact JsonSchema graph and all input/field descriptions; downstream schema generator chooses draft/reference presentation.',
        },
    })
    write('upstream', {
        'rank': 84, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': 'a7eb225cc6ec662c910401be2e61099dbf7d2b57', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': 7, 'excluded_cfg_test_helpers': 1, 'production_comments': 35,
        'production_macros': 6, 'closures': 2, 'derives': 2,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/agent/Cargo.toml',
        'cargo_git_blob': '89b61be668c3d757124c147003104a53bb361ece',
        'cargo_sha256': 'f68329e57abf93a858c12b686c11a9f39f64a7ec734dba05a01479a185b90661',
        'dependency_contracts': [
            {'path': 'crates/agent/src/tools/edit_session.rs', 'git_blob': '7637e815544b081a8bcbc1449eaccf60cfba957f', 'sha256': '0d5c59993b98a6efbcfc5323836be2631539b6f5bbebc3385f78b8de670f7a38'},
            {'path': 'crates/agent/src/tools.rs', 'git_blob': '9b37432bfa8542abafc2ac54d2f659dc401fde63', 'sha256': '8a97683407b4a4c42303220fc37dc6729913bb5fa9200cfedb90a212b38c0967'},
        ],
    })
    assert check('editfiletool', 'edit_file_tool_translation_map.json', 'edit_file_tool_source_inventory.json', 7)
    print('Recorded 7 production bodies, 1 excluded cfg(test) helper, 35 comments, 6 macros, 2 closures and 2 derives.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
