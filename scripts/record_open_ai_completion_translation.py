#!/usr/bin/env python3
"""Record exact rank-48 production function and comment coverage."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/open_ai/src/completion.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '76f52e5d049a3cd8835501dbbcf999060119bcb6ac8462b1b73571d77c0e0c4a'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-48 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 37
    assert not any(f['test_only'] for f in inv['functions'])
    assert len(inv['comments']) == 29
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1547}]
    write('open_ai_completion_source_inventory.json', inv)
    write('open_ai_completion_upstream.json', {
        'rank': 48, 'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256,
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 37, 'production_comments': 29,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'ownership_reference': 'https://github.com/vlang/v/blob/master/doc/ownership.md',
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// All comments in the pinned rank-48 production source.',
             '// Adapted comments also accompany the executable V logic.',
             'module openaicompletion', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"completion.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_file': 'openaicompletion/source_comments.v'})
    (ROOT / 'modules/llm/providers/openaicompletion/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('open_ai_completion_comment_preservation.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'comments': comments,
    })
    found = declarations('openaicompletion')
    implementations = {
        'into_open_ai': ['convert_chat_request'],
        'into_open_ai_response': ['convert_response_request'],
        'map_event': ['map_event_borrowed'],
        'handle_completion': ['handle_completion_borrowed'],
        'emit_tool_calls_from_output': ['emit_function_call_from_output'],
    }
    functions = []
    for item in inv['functions']:
        name, owner = item['rust_name'], item['rust_owner']
        symbol = ('new_open_ai_response_event_mapper' if name == 'new'
                  else name)
        assert symbol in found, (item, symbol)
        symbols = [symbol]
        symbols.extend(implementations.get(symbol, []))
        if symbol == 'map_event':
            symbols.extend(sorted(value for value in found
                                  if value.startswith(('map_response_', 'register_response_'))))
        assert all(value in found for value in symbols), (item, symbols)
        entry = {key: item[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        entry.update(status='translated', v_symbols=symbols,
                     v_files=sorted(set(found[value] for value in symbols)))
        functions.append(entry)
    write('open_ai_completion_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'openaicompletion',
        'production_function_bodies': 37, 'functions': functions,
        'ownership_adaptations': {
            'String/Vec/HashMap': 'Owning V strings/arrays/maps; request conversions and stream construction consume their inputs.',
            'Arc<str>/Arc<Value>': 'SharedText/SharedJson use sync.arc.Arc; clone retains allocation identity.',
            '&T/&mut T': 'Reference receivers borrow read-only inputs; mut borrows update mapper/replay state.',
            'borrowed_Arc_access': 'Direct &SharedText/&SharedJson borrows with copied accessors. Nested raw get() methods are not exposed because the pinned compiler accepts moving an owner while a method-returned inner borrow is live.',
            'Option<Arc<Value>>': 'Zero-or-one owning []SharedJson fields; both public request converters reject cardinality above one. Other optional owning fields acquire independent ownership through owned_optional before destructuring; borrowed Content snapshots transfer through explicit array.pop().',
            'module_methods': 'Owned-output APIs are ordinary free functions with explicit borrowed/mut receiver parameters, so the pinned compiler preserves return ownership metadata and local cleanup. Only native source traits, scalar count, Arc.clone and Drop remain methods. Custom stream drop cancels, pops and destroys state, then replaces its empty state array.',
            'guarded_owned_locals': 'Event dispatch uses separate branch functions and early absence returns so owned call snapshots have function scope; acquired optional accessor payloads transfer directly to prevent duplicate cleanup of promoted guard locals.',
            'BoxStream/flat_map(move)': 'MappedResponseStream owns mapper, native source and output queue; poll preserves pending/errors; drop cancels the source.',
            'serde_json/serde': 'Validated canonical JsonValue and explicit serialization preserve omitted/null/empty distinctions and provider windows.',
        },
        'sibling_placeholders': ['CompletionAdapters.fix_streamed_json for incomplete JSON prefixes',
                                'WireAdapters.decode_event for the native responses.rs SSE decoder',
                                'ResponseEventSource for the native asynchronous stream'],
    })
    print('openaicompletion: 37 production functions and all 29 production comments recorded.')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_open_ai_completion_translation.py PATH_TO_EXACT_completion.rs')
    record(Path(sys.argv[1]))
