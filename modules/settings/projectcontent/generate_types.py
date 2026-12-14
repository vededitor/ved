#!/usr/bin/env python3
"""Generate project settings declarations, serde codecs and merge implementations.

Only the pinned source's data declarations are generated; handwritten methods
and the untagged/flattened cases live in behavior.v and adapters.v.
"""
from pathlib import Path
import hashlib, json, re, sys

ROOT = next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file())
SOURCE = ROOT / 'build/upstream-zed/crates/settings_content/src/project.rs'
DEST = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / 'scripts'))
from source_inventory import mask_rust, inventory

raw = SOURCE.read_bytes()
assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == 'dadad238ba1976175d4bfbcb657b3f6c9f347d23'
source = raw.decode().split('#[cfg(test)]')[0]
masked, _ = mask_rust(source)
header = '// SPDX-License-Identifier: GPL-3.0-or-later\n// Generated from pinned project.rs by generate_types.py.\nmodule projectcontent\n\n'

def snake(name):
    return re.sub(r'(?<!^)(?=[A-Z])', '_', name).lower()

def bodies(kind):
    for m in re.finditer(r'pub ' + kind + r' (\w+)\s*\{', masked):
        i, depth = m.end(), 1
        while depth:
            depth += (masked[i] == '{') - (masked[i] == '}')
            i += 1
        yield m[1], source[m.end():i - 1]

structs = {}
for name, body in bodies('struct'):
    fields = []
    for m in re.finditer(r'pub (\w+): ([^\n]+),', body):
        field, typ = m.groups()
        key = 'command' if name == 'ContextServerCommand' and field == 'path' else field
        fields.append((field, typ, key))
    structs[name] = fields

enums = {}
for name, body in bodies('enum'):
    if name in ['ContextServerSettingsContent', 'SemanticTokenColorOverride']:
        continue
    variants, default, attributes = [], None, []
    for line in body.splitlines():
        line = line.strip()
        if line.startswith('#['): attributes.append(line); continue
        m = re.fullmatch(r'(\w+),', line)
        if not m: continue
        variants.append(m[1])
        if '#[default]' in attributes: default = m[1]
        attributes = []
    enums[name] = (variants, default)

def vt(t):
    if t.startswith('Option<'): return '?' + vt(t[7:-1])
    if t.startswith('Vec<'): return '[]' + vt(t[4:-1])
    if t.startswith('ExtendingVec<'): return 'ExtendingVec[' + vt(t[13:-1]) + ']'
    if t.startswith(('HashMap<', 'BTreeMap<')):
        return 'map[string]' + vt(t.split(', ', 1)[1][:-1])
    return {'String':'string', 'PathBuf':'string', 'serde_json::Value':'JsonValue'}.get(t, t)

types, codecs, merges = [header], [header + 'import json2\n\n'], [header]
for name, (variants, default) in enums.items():
    order = [default] + [x for x in variants if x != default] if default else variants
    types.append('pub enum ' + name + ' {\n' + '\n'.join('\t' + snake(x) for x in order) + '\n}\n')
    codecs.append(f'pub fn (value {name}) to_json() string {{ return json2.encode(value.serde_name()) }}\n')
    codecs.append(f'pub fn (value {name}) serde_name() string {{ return match value {{\n' + ''.join(f".{snake(x)} {{ '{snake(x)}' }}\n" for x in variants) + '} }\n')
    codecs.append(f'pub fn {snake(name)}_from_json(source &string) !{name} {{ name := unit_variant(source)!\nreturn match name {{\n' + ''.join(f"'{snake(x)}' {{ .{snake(x)} }}\n" for x in variants) + f"else {{ return error('unknown {name} variant') }}\n}} }}\n")
    merges.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{ value = *other }}\n')
    types.append(f'pub fn {snake(name)}_variants() []{name} {{ return [' + ', '.join(name + '.' + snake(x) for x in variants) + '] }\n')
    types.append(f'pub fn {snake(name)}_variant_names() []string {{ return [' + ', '.join("'" + x + "'" for x in variants) + '] }\n')

for name, fields in structs.items():
    types.append('pub struct ' + name + ' implements IClone {\npub mut:\n')
    for field, typ, key in fields:
        default = ' = true' if name == 'LspSettings' and field == 'enable_lsp_tasks' else ''
        types.append('\t' + field + ' ' + vt(typ) + default + '\n')
    types.append('}\n')

maps = {'String', 'LspSettings', 'DapSettingsContent', 'ContextServerSettingsContent'}
arrays = {'String', 'SemanticTokenRule', 'GitHostingProviderConfig'}

def decode(typ, raw='raw'):
    if typ in ['String', 'PathBuf']: return f'json2.decode[string](*{raw}, strict: true)'
    if typ in ['u64', 'u32', 'bool']: return f'{typ}_json({raw})'
    if typ in structs or typ == 'ContextServerSettingsContent': return f'decode_{snake(typ)}({raw}, &child_path, mut context)'
    if typ.startswith(('HashMap<', 'BTreeMap<')):
        return f'{snake(typ.split(", ", 1)[1][:-1])}_map_from_json({raw}, &child_path, mut context)'
    if typ.startswith('Vec<'): return f'{snake(typ[4:-1])}_array_from_json({raw}, &child_path, mut context)'
    if typ.startswith('ExtendingVec<'): return f'extending_{snake(typ[13:-1])}_from_json({raw}, &child_path, mut context)'
    return f'{snake(typ.replace("serde_json::Value", "JsonValue"))}_from_json({raw})'

def encode(typ, var='field_value'):
    if typ in ['String', 'PathBuf']: return f'json2.encode({var})'
    if typ in ['u64', 'u32', 'bool']: return var + '.str()'
    if typ.startswith(('HashMap<', 'BTreeMap<')): return f'{snake(typ.split(", ", 1)[1][:-1])}_map_json(&{var})'
    if typ.startswith('Vec<'): return f'{snake(typ[4:-1])}_array_json(&{var})'
    return var + '.to_json()'

def merge_field(typ, target, incoming):
    if typ in ['String', 'PathBuf'] or typ.startswith('Vec<'):
        return f'{target} = {incoming}.clone()'
    if typ in ['u64', 'u32', 'bool']:
        return f'{target} = {incoming}'
    if typ.startswith(('HashMap<', 'BTreeMap<')):
        inner = typ.split(', ', 1)[1][:-1]
        if inner == 'String': return f'for key, item in &{incoming} {{ {target}[key.clone()] = item.clone() }}'
        return f'for key, item in &{incoming} {{ if prior := {target}[key] {{ mut combined := prior.clone(); combined.merge_from(item); {target}[key.clone()] = combined }} else {{ {target}[key.clone()] = item.clone() }} }}'
    return f'{target}.merge_from(&{incoming})'

required = {'ContextServerCommand': {'path'}, 'OAuthClientSettings': {'client_id'}, 'GitHostingProviderConfig': {'provider','base_url','name'}}
manual = {'ProjectSettingsContent', 'SemanticTokenRules'}
for name, fields in structs.items():
    fn = snake(name)
    if name not in manual:
        known_keys = [key for _, _, key in fields if not (name == 'GitSettings' and key == 'enabled')]
        if name == 'GitSettings': known_keys += ['disable_git','enable_status','enable_diff']
        known = '[' + ', '.join("'" + key + "'" for key in known_keys) + ']'
        codecs.append(f'pub fn {fn}_from_json(source &string) !{name} {{ json_validate(source)!\n mut context := ParseContext{{}}\n path := ""\n return decode_{fn}(source, &path, mut context) }}\n')
        codecs.append(f'fn decode_{fn}(source &string, path &string, mut context ParseContext) !{name} {{\n fields := {known}\n normalized := json_struct_text(source, &fields)!\n members := json_members(&normalized, json_root_span(&normalized)!)!\n reject_known_duplicates(&members, &fields)!\n mut value := {name}{{}}\n mut present := map[string]bool{{}}\n for member in &members {{\n present[member.name.clone()] = true\n raw := &normalized[member.value.start..member.value.end]\n child_path := if path.len == 0 {{ member.name.clone() }} else {{ *path + "." + member.name }}\n _ = child_path.len\n match member.name {{\n')
        for field, typ, key in fields:
            if name == 'GitSettings' and field == 'enabled': continue
            if typ.startswith('Option<'):
                inner = typ[7:-1]
                recover = name not in ['SemanticTokenRule', 'OAuthClientSettings']
                codecs.append(f"'{key}' {{ if *raw == 'null' {{ continue }}\n decoded := {decode(inner)} or {{\n message := child_path + ': ' + err.msg()\n if !context.recover || {str(not recover).lower()} {{ return error(message) }}\n context.issues << message\n continue }}\n value.{field} = decoded }}\n")
            else:
                codecs.append(f"'{key}' {{ value.{field} = {decode(typ)}! }}\n")
        codecs.append('else {}\n}\n}\n')
        for field in sorted(required.get(name, [])):
            key = next(k for f,t,k in fields if f == field)
            codecs.append(f"if '{key}' !in present {{ return error('missing field {key}') }}\n")
        if name == 'GitSettings':
            codecs.append("if 'disable_git' in present || 'enable_status' in present || 'enable_diff' in present { value.enabled = decode_git_enabled_settings(source, path, mut context)! }\n")
        codecs.append('return value\n}\n')
        codecs.append(f'pub fn (value &{name}) to_json() string {{\n mut fields := []string{{}}\n')
        for field, typ, key in fields:
            if name == 'GitSettings' and field == 'enabled':
                codecs.append("if enabled := value.enabled { nested := enabled.to_json(); if nested.len > 2 { fields << nested[1..nested.len-1] } }\n")
                continue
            if typ.startswith('Option<'):
                codecs.append(f'if field_value := value.{field} {{ fields << \'"{key}":\' + {encode(typ[7:-1])} }}')
                if name == 'SemanticTokenRule': codecs.append(f' else {{ fields << \'"{key}":null\' }}')
                codecs.append('\n')
            else:
                codecs.append(f'fields << \'"{key}":\' + {encode(typ, "value." + field)}\n')
        codecs.append("return '{' + fields.join(',') + '}'\n}\n")
    if name == 'SemanticTokenRules': continue
    merges.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{\n')
    for field, typ, key in fields:
        if typ.startswith('Option<'):
            inner = typ[7:-1]
            merges.append(f'if incoming := other.{field} {{\n')
            if inner in ['String','PathBuf'] or inner.startswith('Vec<'):
                merges.append(f'value.{field} = incoming.clone()\n')
            elif inner in ['u32','u64','bool'] or inner in enums:
                merges.append(f'value.{field} = incoming\n')
            else:
                merges.append(f'if existing := value.{field} {{\n mut combined := existing.clone()\n {merge_field(inner, "combined", "incoming")}\n value.{field} = combined\n }} else {{ value.{field} = incoming.clone() }}\n')
            merges.append('}\n')
        else:
            merges.append(merge_field(typ, 'value.' + field, 'other.' + field) + '\n')
    merges.append('}\n')

for inner in sorted(maps):
    typ, fn = vt(inner), snake(inner)
    codecs.append(f'fn {fn}_map_from_json(source &string, path &string, mut context ParseContext) !map[string]{typ} {{\n mut out := map[string]{typ}{{}}\n for member in json_members(source, json_root_span(source)!)! {{\n raw := &(*source)[member.value.start..member.value.end]\n child_path := *path + "." + member.name\n _ = child_path.len\n out[member.name.clone()] = {decode(inner)}!\n }}\n return out\n}}\n')
    codecs.append(f'fn {fn}_map_json(values &map[string]{typ}) string {{\n mut parts := []string{{}}\n for key, value in values {{ parts << json2.encode(key) + ":" + {encode(inner, "value")} }}\n return "{{" + parts.join(",") + "}}"\n}}\n')
for inner in sorted(arrays):
    typ, fn = vt(inner), snake(inner)
    codecs.append(f'fn {fn}_array_from_json(source &string, path &string, mut context ParseContext) ![]{typ} {{\n mut out := []{typ}{{}}\n for index, span in json_array_spans(source, json_root_span(source)!)! {{\n raw := &(*source)[span.start..span.end]\n child_path := *path + "." + index.str()\n _ = child_path.len\n out << {decode(inner)}!\n }}\n return out\n}}\n')
    codecs.append(f'fn {fn}_array_json(values &[]{typ}) string {{ mut parts := []string{{}}\n for value in values {{ parts << {encode(inner,"value")} }}\n return "[" + parts.join(",") + "]"\n}}\n')
    if inner != 'SemanticTokenRule':
        codecs.append(f'fn extending_{fn}_from_json(source &string, path &string, mut context ParseContext) !ExtendingVec[{typ}] {{ return ExtendingVec[{typ}]{{ values: {fn}_array_from_json(source, path, mut context)! }} }}\n')

for filename, content in [('types.v',types), ('codec.v',codecs), ('merge.v',merges)]:
    DEST.joinpath(filename).write_text(''.join(content))
DEST.joinpath('type_metadata.json').write_text(json.dumps(dict(structs=structs,enums=enums),indent=2) + '\n')
comments = inventory(SOURCE, True, True, True, True)['comments']
DEST.joinpath('source_comments.v').write_text(header + '// Source documentation and logic comments, in original source order.\n' + '\n'.join(c['text'] for c in comments) + '\n')

def shape(typ):
    if typ.startswith('Option<'): return {'anyOf':[shape(typ[7:-1]), {'type':'null'}]}
    if typ in ['String','PathBuf']: return {'type':'string'}
    if typ == 'bool': return {'type':'boolean'}
    if typ in ['u32','u64']: return {'type':'integer','minimum':0,'maximum':2**(32 if typ=='u32' else 64)-1}
    if typ.startswith('Vec<'): return {'type':'array','items':shape(typ[4:-1])}
    if typ.startswith('ExtendingVec<'): return {'type':'array','items':shape(typ[13:-1])}
    if typ.startswith(('HashMap<','BTreeMap<')): return {'type':'object','additionalProperties':shape(typ.split(', ',1)[1][:-1])}
    if typ == 'serde_json::Value': return True
    return {'$ref':'#/$defs/'+typ}
defs = {n:{'type':'string','enum':[snake(x) for x in vs]} for n,(vs,d) in enums.items()}
for name, fields in structs.items():
    defs[name] = {'type':'object','properties':{k:shape(t) for f,t,k in fields}}
    if name in required: defs[name]['required'] = [k for f,t,k in fields if f in required[name]]
defs.update({'DelayMs':shape('u64'),'SaturatingBool':shape('bool'),'SplicingVec':shape('Vec<String>'),'AllLanguageSettingsContent':{'type':'object'},'ProjectTerminalSettingsContent':{'type':'object'},'Rgba':{'type':'string','pattern':'^#([0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$'},'SemanticTokenColorOverride':{'anyOf':[shape('bool'),shape('Rgba')]},'LspSettingsMap':shape('HashMap<String, LspSettings>')})
defs['SemanticTokenRules'] = shape('Vec<SemanticTokenRule>')
defs['GlobalLspSettingsContent']['properties']['max_buffer_line_length']['anyOf'][0]['minimum'] = 1
defs['ContextServerSettingsContent'] = {'anyOf':[{'type':'object','required':['command'],'properties':{'enabled':shape('bool'),'remote':shape('bool'),'command':shape('String'),'args':shape('Vec<String>'),'env':shape('Option<HashMap<String, String>>'),'timeout':shape('Option<u64>')}},{'type':'object','required':['url'],'properties':{'enabled':shape('bool'),'url':shape('String'),'headers':shape('HashMap<String, String>'),'timeout':shape('Option<u64>'),'oauth':shape('Option<OAuthClientSettings>')}},{'type':'object','properties':{'enabled':shape('bool'),'remote':shape('bool'),'settings':True}}]}
for field,typ,key in structs['WorktreeSettingsContent']: defs['ProjectSettingsContent']['properties'][key] = shape(typ)
for key in ['all_languages','worktree']: del defs['ProjectSettingsContent']['properties'][key]
del defs['GitSettings']['properties']['enabled']
defs['GitSettings']['properties'].update(defs['GitEnabledSettings']['properties'])
DEST.joinpath('schema.v').write_text(header + 'import json2\n\npub fn json_schema(type_name &string) !string {\n known := [' + ', '.join("'"+x+"'" for x in defs) + ']\n if *type_name !in known { return error("unknown project settings schema") }\n return \'{"$ref":\' + json2.encode("#/$defs/" + *type_name) + \',"$defs":\' + schema_definitions + "}"\n}\nconst schema_definitions = r\'' + json.dumps(defs,separators=(',',':')) + "'\n")
print('Generated',len(structs),'structs and',len(enums),'unit enums.')
