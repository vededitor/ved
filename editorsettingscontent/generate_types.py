#!/usr/bin/env python3
"""Expand the pinned editor settings declarations and Rust derive contracts.

Run from the repository root with the pinned Rust checkout as the first argument.
Explicit production methods are translated by hand in behavior.v. This generator
does not translate arbitrary Rust; its input inventory is pinned and checked.
"""
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent
SOURCE = Path(sys.argv[1]) / 'crates/settings_content/src/editor.rs'
raw = SOURCE.read_bytes()
assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == 'b3822991ede0396af5401da50f31c34db2922e8c'
s = raw.decode()
header = '// SPDX-License-Identifier: GPL-3.0-or-later\n// Pinned editor.rs derive expansion; see generate_types.py.\nmodule editorsettingscontent\n\n'

def snake(name):
    return re.sub(r'(?<!^)(?=[A-Z])', '_', name).lower()

def vn(name):
    name = snake(name)
    return {'none': 'none_', 'default': 'default_', 'auto': 'auto_'}.get(name, name)

def bodies(kind):
    for m in re.finditer(r'pub ' + kind + r' (\w+)\s*\{', s):
        depth, index = 1, m.end()
        # No strings in the declaration bodies contain braces other than paired
        # literal examples. Brace matching therefore also covers their comments.
        while depth:
            depth += (s[index] == '{') - (s[index] == '}')
            index += 1
        yield m[1], s[m.end():index - 1]

structs = {name: re.findall(r'pub (\w+): ([^\n]+),', body)
           for name, body in bodies('struct')}
enums = {}
for name, body in bodies('enum'):
    if name == 'GitGutterWidth':
        continue
    variants, default, aliases, attrs = [], None, {}, []
    for line in body.splitlines():
        line = line.strip()
        if line.startswith('#['):
            attrs.append(line)
            continue
        m = re.fullmatch(r'(\w+),', line)
        if not m:
            continue
        variant = m[1]
        variants.append(variant)
        if '#[default]' in attrs:
            default = variant
        for attr in attrs:
            for alias in re.findall(r'alias = "([^"]+)"', attr):
                aliases[alias] = variant
        attrs = []
    enums[name] = (variants, default, aliases)

# These sibling enum contracts are needed by editor.rs. The owning sibling
# modules do not expose compatible complete codecs; no native service is used.
enums['ShowScrollbar'] = (['Auto', 'System', 'Always', 'Never'], 'Auto', {})
enums['DiagnosticSeverityContent'] = (['Off', 'Error', 'Warning', 'Info', 'Hint', 'All'], None, {})

def vt(typ):
    if typ.startswith('Option<'):
        return '?' + vt(typ[7:-1])
    return {'usize': 'u64', 'num::NonZeroU32': 'NonZeroU32',
            'HashMap<String, String>': 'map[string]string'}.get(typ, typ)

code, enum_code = [header], [header + 'import json2\n\n']
for name, (variants, default, aliases) in enums.items():
    order = ([default] + [v for v in variants if v != default]) if default else variants
    code.append('pub enum ' + name + ' {\n' + ''.join('\t' + vn(v) + '\n' for v in order) + '}\n')
    code.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{ value = *other }}\n')
    code.append(f'pub fn {snake(name)}_variants() []{name} {{ return [' + ', '.join(name + '.' + vn(v) for v in variants) + '] }\n')
    code.append(f'pub fn {snake(name)}_variant_names() []string {{ return [' + ', '.join("'" + v + "'" for v in variants) + '] }\n')
    if default:
        code.append(f'pub fn default_{snake(name)}() {name} {{ return .{vn(default)} }}\n')
    enum_code.append(f'pub fn (value {name}) to_json() string {{ return json2.encode(value.serde_name()) }}\n')
    enum_code.append(f'pub fn (value {name}) serde_name() string {{ return match value {{\n' + ''.join(f" .{vn(v)} {{ '{snake(v)}' }}\n" for v in variants) + '} }\n')
    enum_code.append(f'pub fn {snake(name)}_from_json(source &string) !{name} {{\n name := unit_variant(source)!\n return match name {{\n' + ''.join(f" '{snake(v)}' {{ .{vn(v)} }}\n" for v in variants) + ''.join(f" '{a}' {{ .{vn(v)} }}\n" for a, v in aliases.items()) + f" else {{ return error('unknown {name} variant') }}\n}} }}\n")
for name, fields in structs.items():
    body = dict(bodies('struct'))[name]
    code.append('pub struct ' + name + ' implements Owned, IClone {\npub mut:\n')
    cursor = 0
    for field, typ in fields:
        hit = re.search(r'pub ' + field + r': ', body[cursor:])
        before = body[cursor:cursor + hit.start()]
        code.extend('\t' + line.strip() + '\n' for line in before.splitlines() if line.strip().startswith('//'))
        code.append('\t' + field + ' ' + vt(typ) + '\n')
        cursor += hit.end() + len(typ) + 1
    code.append('}\n')
ROOT.joinpath('types.v').write_text(''.join(code))
ROOT.joinpath('enum_json.v').write_text(''.join(enum_code))
ROOT.joinpath('type_metadata.json').write_text(json.dumps(dict(structs=structs, enums=enums), indent=2) + '\n')

def decode(typ):
    if typ in structs:
        return f'decode_{snake(typ)}(raw, &child_path, mut context)'
    return {'bool': 'bool_json(raw)', 'u32': 'u32_json(raw)', 'usize': 'u64_json(raw)',
            'f32': 'f32_json(raw)', 'num::NonZeroU32': 'non_zero_u32_from_json(raw)',
            'HashMap<String, String>': 'string_map_from_json(raw)'}.get(typ, snake(typ) + '_from_json(raw)')

def encode(typ, field):
    if typ in ['bool', 'u32', 'usize']:
        return 'field_value.str()'
    if typ == 'f32':
        return 'float_json(field_value)' if field == 'minimum_split_diff_width' else 'two_decimal_json(field_value)'
    if typ == 'HashMap<String, String>':
        return 'json2.encode(field_value)'
    return 'field_value.to_json()'

codec, merges = [header + 'import json2\n\n'], [header]
for name, fields in structs.items():
    fn = snake(name)
    codec.append(f'''pub fn {fn}_from_json(source &string) !{name} {{
 json_validate(source)!
 mut context := ParseContext{{}}
 path := ''
 return decode_{fn}(source, &path, mut context)
}}
pub fn parse_{fn}(source &string) ParseResult[{name}] {{
 clean := lenient_json(source) or {{ return ParseResult[{name}]{{issues: [err.msg()]}} }}
 json_validate(&clean) or {{ return ParseResult[{name}]{{issues: [err.msg()]}} }}
 mut context := ParseContext{{recover: true}}
 path := ''
 value := decode_{fn}(&clean, &path, mut context) or {{
  context.issues << err.msg()
  return ParseResult[{name}]{{issues: context.issues}}
 }}
 success := context.issues.len == 0
 return ParseResult[{name}]{{payload: value, success: success, issues: context.issues}}
}}
fn decode_{fn}(source &string, path &string, mut context ParseContext) !{name} {{
 fields := [''' + ', '.join("'" + field + "'" for field, _ in fields) + f''']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := {name}{{}}
 for member in &members {{
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 {{ member.name.clone() }} else {{ *path + '.' + member.name }}
 match member.name {{
''')
    for field, typ in fields:
        assert typ.startswith('Option<'), (field, typ)
        inner = typ[7:-1]
        codec.append(f" '{field}' {{\n if *raw == 'null' {{ continue }}\n decoded := {decode(inner)} or {{\n message := child_path + ': ' + err.msg()\n if !context.recover {{ return error(message) }}\n context.issues << message\n continue\n }}\n value.{field} = decoded\n }}\n")
    codec.append('else {}\n}\n}\nreturn value\n}\n')
    codec.append(f'pub fn (value &{name}) to_json() string {{\n mut fields := []string{{}}\n')
    for field, typ in fields:
        codec.append(f' if field_value := value.{field} {{ fields << \'"{field}":\' + {encode(typ[7:-1], field)} }}\n')
    codec.append("return '{' + fields.join(',') + '}'\n}\n")
    merges.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{\n')
    for field, typ in fields:
        inner = typ[7:-1]
        merges.append(f' if incoming := other.{field} {{\n')
        if inner in structs or inner.startswith('HashMap<'):
            merges.append(f' if existing := value.{field} {{\n mut combined := existing.clone()\n')
            if inner.startswith('HashMap<'):
                merges.append(' for key, item in &incoming { combined[key.clone()] = item.clone() }\n')
            else:
                merges.append(' combined.merge_from(&incoming)\n')
            merges.append(f' value.{field} = combined\n }} else {{ value.{field} = incoming.clone() }}\n')
        else:
            merges.append(f' value.{field} = incoming\n')
        merges.append(' }\n')
    merges.append('}\n')
ROOT.joinpath('struct_json.v').write_text(''.join(codec))
ROOT.joinpath('merge.v').write_text(''.join(merges))

def shape(typ):
    if typ == 'bool': return {'type': 'boolean'}
    if typ in ['u32', 'usize', 'DelayMs']: return {'type': 'integer', 'minimum': 0, 'maximum': 2 ** (32 if typ == 'u32' else 64) - 1}
    if typ == 'f32': return {'type': 'number', 'format': 'float'}
    if typ == 'HashMap<String, String>': return {'type': 'object', 'additionalProperties': {'type': 'string'}}
    if typ == 'num::NonZeroU32': return {'type': 'integer', 'minimum': 1, 'maximum': 2**32 - 1}
    return {'$ref': '#/$defs/' + typ}

defs = {name: {'type': 'string', 'enum': [snake(v) for v in variants]} for name, (variants, _, _) in enums.items()}
defs.update({name: {'type': 'number', 'format': 'float'} for name in ['MinimumContrast', 'InactiveOpacity', 'PixelSetting']})
defs['CenteredPaddingSettings'] = {'type': 'number', 'minimum': 0.0, 'maximum': 0.4, 'default': 0.2, 'description': 'Centered layout related setting (left/right).'}
defs['GitGutterWidth'] = {'oneOf': [{'const': 'default'}, {'type': 'object', 'required': ['custom'], 'properties': {'custom': {'$ref': '#/$defs/PixelSetting'}}, 'additionalProperties': False}]}
for name, fields in structs.items():
    props = {field: {'anyOf': [shape(typ[7:-1]), {'type': 'null'}]} for field, typ in fields}
    if name == 'EditorSettingsContent':
        props['minimum_contrast_for_highlights']['anyOf'][0] = {'type': 'number', 'minimum': 0, 'maximum': 106}
    defs[name] = {'type': 'object', 'properties': props}
ROOT.joinpath('schema.v').write_text(header + '''import json2
pub fn json_schema(type_name &string) !string {
 known := [''' + ', '.join("'" + name + "'" for name in defs) + ''']
 if *type_name !in known { return error('unknown editor settings schema') }
 return '{"$ref":' + json2.encode('#/$defs/' + *type_name) + ',"$defs":' + schema_definitions + '}'
}
const schema_definitions = r\'''' + json.dumps(defs, separators=(',', ':')) + "'\n")
print(json.dumps({'structs': len(structs), 'fields': sum(map(len, structs.values())), 'enums': len(enums)}))
