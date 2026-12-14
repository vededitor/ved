#!/usr/bin/env python3
"""Expand pinned editor Action declarations into typed V records and adapters."""
import hashlib
import json
from pathlib import Path
import re
import sys
from source_inventory import inventory, mask_rust

ROOT = Path(__file__).resolve().parents[1]
source = Path(sys.argv[1])/'crates/editor/src/actions.rs'
raw = source.read_bytes()
blob = hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
assert blob == next(row['source_blob'] for row in json.loads((ROOT/'translations/reports/top400_after300_batch2_selection.json').read_text())['modules'] if row['module']=='editoractions')
text = raw.decode()
code, _ = mask_rust(text)
data = inventory(source, True, True, True, True)

def vstr(value):
    return "'"+value.replace('\\','\\\\').replace("'","\\'").replace('$','\\$').replace('\n','\\n').replace('\r','\\r').replace('\t','\\t')+"'"

def snake(value):
    return re.sub(r'(?<!^)(?=[A-Z])','_',value).lower()

def body_at(start):
    depth, end = 1, start
    while depth:
        if code[end] == '{': depth += 1
        elif code[end] == '}': depth -= 1
        end += 1
    return text[start:end-1], end

types = {'bool':'bool','u32':'u32','usize':'u64','String':'string','Option<usize>':'?u64','Option<String>':'?string','Option<OpenResultsIn>':'?OpenResultsIn','task::RevealStrategy':'RevealStrategy','GoToDiagnosticSeverityFilter':'DiagnosticSeverityFilter','Option<CodeActionSource>':'?CodeActionSource','Entity<Editor>':'arc.Arc[EditorHandle]'}
kinds = {'bool':'boolean','u32':'uint32','usize':'uint64','String':'text','Option<usize>':'optional_uint64','Option<String>':'optional_text','Option<OpenResultsIn>':'optional_results','task::RevealStrategy':'reveal','GoToDiagnosticSeverityFilter':'severity','Option<CodeActionSource>':'native_only','Entity<Editor>':'native_only'}
actions = []
for match in re.finditer(r'(?m)^pub struct (\w+)\s*([({;])',text):
    name, shape = match.groups()
    line_start = text.rfind('\n\n',0,match.start())+2
    attributes = text[line_start:match.start()]
    namespace_match = re.search(r'namespace\s*=\s*(\w+)', attributes)
    namespace = namespace_match[1] if namespace_match else ''
    fields = []
    if shape == '{':
        body, _ = body_at(match.end())
        for field in re.finditer(r'((?:(?!\bpub\b)[\s\S])*?)pub(?:\(super\))?\s+(\w+):\s*([^,]+),',body):
            attrs, key, rust_type = field.groups()
            rust_type = rust_type.strip()
            assert rust_type in types, (name,key,rust_type)
            skipped = '#[serde(skip)]' in attrs
            default = 'null' if rust_type.startswith('Option<') else ''
            if re.search(r'#\[serde\(default(?:\s*=\s*"default_true")?\)\]',attrs):
                default = 'true' if 'default_true' in attrs else {'bool':'false','u32':'0','usize':'0','task::RevealStrategy':'"always"','GoToDiagnosticSeverityFilter':'{"min":"hint","max":"error"}'}.get(rust_type,'null')
            fields.append(dict(name=key,rust_type=rust_type,v_type=types[rust_type],kind=kinds[rust_type],default=default,skipped=skipped))
    elif shape == '(':
        rust_type = re.match(r'pub\s+(\w+)\);',text[match.end():])[1]
        fields = [dict(name='value',rust_type=rust_type,v_type=types[rust_type],kind=kinds[rust_type],default='',skipped=False)]
    action_name = (namespace+'::' if namespace else '')+name
    docs = '\n'.join(re.findall(r'(?m)^/// ?(.*)',attributes))
    actions.append(dict(name=name,tag=snake(name),action_name=action_name,fields=fields,shape={'{':'record','(':'newtype',';':'unit'}[shape],registered='no_register' not in attributes,json='no_json' not in attributes,deny='deny_unknown_fields' in attributes,derived_default=bool(re.search(r'\bDefault\b',attributes)),documentation=docs,aliases=[]))

for block in re.finditer(r'actions!\(\s*(\w+),\s*\[([\s\S]*?)\]\s*\);',text):
    namespace, body = block.groups()
    docs, attributes = [], ''
    for line in body.splitlines():
        stripped = line.strip()
        if not stripped: continue
        if stripped.startswith('///'):
            docs.append(stripped[3:].lstrip()); continue
        if stripped.startswith('#['):
            attributes += stripped; continue
        matched = re.fullmatch(r'(\w+),?',stripped)
        assert matched, stripped
        name = matched[1]
        override = re.search(r'name\s*=\s*"([^"]+)"',attributes)
        alias_match = re.search(r'deprecated_aliases\s*=\s*\[([^]]*)\]',attributes)
        aliases = re.findall(r'"([^"]+)"',alias_match[1]) if alias_match else []
        actions.append(dict(name=name,tag=snake(name),action_name=namespace+'::'+(override[1] if override else name),fields=[],shape='unit',registered=True,json=True,deny=False,derived_default=True,documentation='\n'.join(docs),aliases=aliases))
        docs, attributes = [], ''
assert len({a['name'] for a in actions}) == len(actions)
assert len(actions) > 200, len(actions)
header = '// SPDX-License-Identifier: GPL-3.0-or-later\nmodule editoractions\n\n'
out = header+'import sync.arc\n\n// Generated from the pinned declarations; native defaults differ from JSON defaults.\n'
out += 'pub enum ActionKind {\n'+''.join('\t'+a['tag']+'\n' for a in actions)+'}\n\n'
for action in actions:
    name = action['name']
    owned = any(f['rust_type'] in ['String','Option<String>','Entity<Editor>'] for f in action['fields'])
    out += 'pub struct '+name+(' implements Owned, IClone' if owned else '')+' {\n'
    if action['fields']: out += 'pub mut:\n'
    for field in action['fields']:
        native_default = ' = true' if (name,field['name']) in [('ToggleComments','comment_empty_lines'),('FindAllReferences','always_open_multibuffer')] else ''
        out += '\t'+field['name']+' '+field['v_type']+native_default+'\n'
    out += '}\n\n'
    out += f'pub fn (action &{name}) name() string {{ return {vstr(action["action_name"])} }}\n\n'
    if name == 'ToggleCodeActions':
        out += 'pub fn (action &ToggleCodeActions) partial_eq(other &ToggleCodeActions) bool { return action.quick_launch == other.quick_launch && code_action_sources_equal(action.deployed_from, other.deployed_from) }\n\n'
    elif name != 'DiffClipboardWithSelectionData':
        out += f'pub fn (action &{name}) partial_eq(other &{name}) bool {{ return *action == *other }}\n\n'
    if action['derived_default']:
        out += f'pub fn default_{action["tag"]}() {name} {{ return {name}{{}} }}\n\n'

out += 'pub fn default_toggle_comments() ToggleComments { return ToggleComments{advance_downwards: false, ignore_indent: false, comment_empty_lines: true} }\n\n'
out += 'pub fn default_find_all_references() FindAllReferences { return FindAllReferences{always_open_multibuffer: true, open_results_in: none} }\n'

metadata = header+'// Action macro expansion: names, aliases, registration, docs and serde field rules.\n'
metadata += 'pub fn all_action_definitions() []ActionDefinition {\n\treturn [\n'
for action in actions:
    metadata += '\t\tActionDefinition{\n'
    metadata += f'\t\t\tkind: .{action["tag"]}\n\t\t\trust_type: {vstr(action["name"])}\n\t\t\tname: {vstr(action["action_name"])}\n'
    for field in ['registered','json','deny']:
        metadata += f'\t\t\t{field}: {str(action[field]).lower()}\n'
    metadata += f'\t\t\tshape: .{action["shape"]}\n\t\t\tdocumentation: {vstr(action["documentation"])}\n'
    if action['aliases']: metadata += '\t\t\taliases: ['+', '.join(vstr(x) for x in action['aliases'])+']\n'
    if action['fields']:
        metadata += '\t\t\tfields: [\n'
        for field in action['fields']:
            metadata += '\t\t\t\tActionField{name: '+vstr(field['name'])+', kind: .'+field['kind']+', default_json: '+vstr(field['default'])+', skipped: '+str(field['skipped']).lower()+'}\n'
        metadata += '\t\t\t]\n'
    metadata += '\t\t}\n'
metadata += '\t]\n}\n'

builders = header+'// Typed GPUI Action::build adapters. Unit actions ignore their input Value.\n'
helpers = {'bool':'read_bool','u32':'read_u32','usize':'read_u64','String':'read_string','Option<usize>':'read_optional_u64','Option<String>':'read_optional_string','Option<OpenResultsIn>':'read_optional_results','task::RevealStrategy':'read_reveal','GoToDiagnosticSeverityFilter':'read_severity'}
for action in actions:
    name, tag = action['name'],action['tag']
    if not action['json']:
        builders += f'pub fn build_{tag}(input &string) !{name} {{ return error({vstr(action["action_name"]+" cannot be built from JSON")}) }}\n\n'
        continue
    if action['shape']=='unit':
        builders += f'pub fn build_{tag}(input &string) !{name} {{\n\tvalidate_json(input)!\n\treturn {name}{{}}\n}}\n\n'
        continue
    builders += f'pub fn build_{tag}(input &string) !{name} {{\n\tdefinition := definition_for_kind(.{tag})\n\tnormalized := normalize_input(&definition, input)!\n'
    if action['shape']=='newtype':
        builders += '\tvalue := parse_json_value(&normalized)!\n'
    elif any(not f['skipped'] for f in action['fields']):
        builders += '\tdecoded := parse_json_value(&normalized)!\n'
        for field in action['fields']:
            if not field['skipped']:
                builders += '\traw_'+field['name']+' := decoded.object['+vstr(field['name'])+"] or { return error('normalized field missing') }\n"
    else:
        builders += '\t_ = normalized\n'
    builders += '\treturn '+name+'{\n'
    for field in action['fields']:
        if field['skipped']: continue
        value = '&value' if action['shape']=='newtype' else '&raw_'+field['name']
        builders += f'\t\t{field["name"]}: {helpers[field["rust_type"]]}({value})'+("" if field["rust_type"].startswith("Option<") else "!")+"\n"
    builders += '\t}\n}\n\n'

module = ROOT/'modules/editor/editoractions'; module.mkdir(exist_ok=True)
(module/'types.v').write_text(out)
(module/'metadata.v').write_text(metadata)
(module/'builders.v').write_text(builders)
comments = data['comments']
(module/'source_comments.v').write_text(header+'// Original production comments retained by source line.\n'+''.join(f'// Rust line {c["line"]}\n'+c['text']+'\n' for c in comments))
symbols = ['default_toggle_comments','default_find_all_references']
spec = dict(rank=367,module='editoractions',source_path='crates/editor/src/actions.rs',source_revision='1ee5d079e0c70319134f3579db345be210b808bb',source_blob=blob,production_ranges=[[1,len(text.splitlines())]],excluded_inline_test_modules=[],functions=[dict(source_line=f['source_line'],rust=f['rust_name'],file='editoractions/types.v',symbols=[symbols[i]]) for i,f in enumerate(data['functions'])],comments=[dict(source_line=c['line'],text=c['text']) for c in comments],declarations=dict(actions=len(actions),unit_actions=sum(a['shape']=='unit' for a in actions),registered_actions=sum(a['registered'] for a in actions),aliases=sum(len(a['aliases']) for a in actions)))
(ROOT/'translations/mappings/editor/editoractions_translation.json').write_text(json.dumps(spec,indent=2)+'\n')
print(spec['declarations'])
