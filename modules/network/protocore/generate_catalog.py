#!/usr/bin/env python3
"""Generate every proto.rs macro binding from its exact pinned source."""
from pathlib import Path
import hashlib, json, re, sys
ROOT = next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file())
SOURCE = ROOT / 'build/upstream-zed/crates/proto/src/proto.rs'
BLOB = 'f7c59fd5df1e90320c8b9a3c9049021bdb9fa43f'
raw = SOURCE.read_bytes()
assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == BLOB
source = raw.decode()
sys.path.insert(0, str(ROOT / 'scripts'))
from source_inventory import inventory, mask_rust
code, _ = mask_rust(source)
def bodies(name):
    for match in re.finditer(r'^' + name + r'!\(', code, re.M):
        start = match.end(); depth = 1; end = start
        while depth:
            if code[end] == '(': depth += 1
            if code[end] == ')': depth -= 1
            end += 1
        yield source[start:end - 1]
def snake(name):
    name = re.sub(r'([A-Z]+)([A-Z][a-z])', r'\1_\2', name)
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', name).lower()
messages = re.findall(r'\(\s*(\w+)\s*,\s*(Foreground|Background)\s*\)', next(bodies('messages')))
requests = re.findall(r'\(\s*(\w+)\s*,\s*(\w+)\s*\)', next(bodies('request_messages')))
lsp = re.findall(r'\(\s*(\w+)\s*,\s*(\w+)\s*,\s*(true|false)\s*\)', next(bodies('lsp_messages')))
entities = {}
for block in bodies('entity_messages'):
    field, entity = re.search(r'\{\s*(\w+)\s*,\s*(\w+)\s*\}', block).groups()
    for name in re.findall(r'\b\w+\b', block.split('}', 1)[1]):
        assert name not in entities
        entities[name] = {'field': field, 'entity': entity}
names = {name for name, _ in messages}
assert len(names) == len(messages)
assert {n for pair in requests for n in pair} <= names
assert {n for a, b, _ in lsp for n in [a, b]} <= names
assert set(entities) <= names
request_map = dict(requests)
lsp_map = {a: (b, dedup == 'true') for a, b, dedup in lsp}
query_body = source[source.index('impl LspQuery {'):source.index('#[cfg(test)]', source.index('impl LspQuery {'))]
query = re.findall(r'Some\(lsp_query::Request::(\w+)\(_\)\)\s*=>\s*\{?\s*\("([^"]+)",\s*(true|false)\)', query_body)
assert {a for a, _, _ in query} == set(lsp_map)
query_map = {a: (name, write == 'true') for a, name, write in query}
header = '// SPDX-License-Identifier: GPL-3.0-or-later\n// Generated from pinned proto.rs by generate_catalog.py.\nmodule protocore\n\n'
lines = [header, 'pub enum MessageKind {', '\tunknown']
lines += ['\tm_' + snake(name) for name, _ in messages]
lines += ['}', '', 'pub fn message_catalog() []MessageDescriptor {', '\treturn [']
records = []
descriptor_fields = {}
for name, priority in messages:
    fields = [f"kind: .m_{snake(name)}", f"name: '{name}'", f"priority: .{priority.lower()}"]
    row = {'name': name, 'priority': priority}
    if name in request_map:
        fields.append(f'response: MessageKind.m_{snake(request_map[name])}')
        row['response'] = request_map[name]
    if name in entities:
        entity = entities[name]
        fields.append('entity: .' + ('project' if entity['field'] == 'project_id' else 'channel'))
        row['entity'] = entity
    if name in lsp_map:
        response, dedup = lsp_map[name]
        fields += ['lsp_request: true', f'lsp_response: MessageKind.m_{snake(response)}', 'stop_previous_requests: ' + str(dedup).lower(), 'requires_write: ' + str(query_map[name][1]).lower()]
        row['lsp'] = {'response': response, 'stop_previous_requests': dedup, 'requires_write': query_map[name][1]}
    lines.append('\t\tMessageDescriptor{ ' + ', '.join(fields) + ' },')
    records.append(row)
    descriptor_fields[name] = ', '.join(fields)
lines += ['\t]', '}', '', 'pub fn message_descriptor(kind MessageKind) ?MessageDescriptor {', '\treturn match kind {']
for name, _ in messages:
    lines.append('\t\t.m_' + snake(name) + ' { MessageDescriptor{ ' + descriptor_fields[name] + ' } }')
lines += ['\t\t.unknown { return none }', '\t}', '}', '', 'pub fn message_kind(name &string) ?MessageKind {', '\treturn match *name {']
for name, _ in messages:
    lines.append("\t\t'" + name + "' { MessageKind.m_" + snake(name) + ' }')
lines += ['\t\telse { return none }', '\t}', '}', '']
(Path(__file__).resolve().with_name('catalog.v')).write_text('\n'.join(lines))
(Path(__file__).resolve().with_name('catalog.json')).write_text(json.dumps({'messages': records, 'message_count': len(messages), 'request_count': len(requests), 'lsp_count': len(lsp), 'entity_count': len(entities)}, indent=2) + '\n')
inv = inventory(SOURCE, True, True, True, True)
comments = inv['comments']
(Path(__file__).resolve().with_name('source_comments.v')).write_text(header + '\n'.join(c['text'] for c in comments) + '\n')
targets = {'decode_from_slice': ('envelope.v', 'decode_from_slice'), 'encode_to_buffer': ('envelope.v', 'encode_to_buffer'), 'encoded_size': ('envelope.v', 'encoded_size'), 'split_worktree_update': ('chunks.v', 'split_worktree_update'), 'split_repository_update': ('chunks.v', 'split_repository_update'), 'query_name_and_write_permissions': ('envelope.v', 'query_name_and_write_permissions')}
from_targets = iter(['timestamp_to_system_time', 'system_time_to_timestamp', 'nonce_from_u128', 'nonce_to_u128'])
mapped = []
for fn in inv['functions']:
    if fn['test_only']: continue
    file, symbol = ('values.v', next(from_targets)) if fn['rust_name'] == 'from' else targets[fn['rust_name']]
    mapped.append({'source_line': fn['source_line'], 'rust': fn['rust_name'], 'file': 'protocore/' + file, 'symbols': [symbol]})
spec = {'rank': 339, 'module': 'protocore', 'source_path': 'crates/proto/src/proto.rs', 'source_revision': '1ee5d079e0c70319134f3579db345be210b808bb', 'source_blob': BLOB, 'production_ranges': [[s['start_line'], s['end_line']] for s in inv['production_sections']], 'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'functions': mapped, 'comments': [{'source_line': c['line'], 'text': c['text']} for c in comments], 'macro_bindings': {'messages': len(messages), 'requests': len(requests), 'lsp_requests': len(lsp), 'entity_messages': len(entities), 'catalog': 'protocore/catalog.json'}, 'license': 'GPL-3.0-or-later', 'validation': {'status': 'covered_by_batch_gate', 'report': 'docs/top400_after300_batch4_validation.json'}}
(ROOT / 'translations/mappings/network/protocore_translation.json').write_text(json.dumps(spec, indent=2) + '\n')
print(f'{len(messages)} messages, {len(requests)} requests, {len(lsp)} LSP bindings, {len(entities)} entity bindings; {len(mapped)} functions, {len(comments)} comments')
