#!/usr/bin/env python3
"""Generate typed declarations, field merges, codecs and schema from pinned language.rs.

Run from the repository root. Explicit function bodies and ownership wrappers
live in behavior.v; this generator handles Rust derive/macro expansions only.
"""
from pathlib import Path
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent
SOURCE = Path('build/top400_batch9/source/crates/settings_content/src/language.rs')
raw = SOURCE.read_bytes()
assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest() == '4f6f928b74157b262508955d22a73799d461a27d'
s = '\n'.join(raw.decode().splitlines()[:1371])
header = '// SPDX-License-Identifier: GPL-3.0-or-later\n// Derive expansions from pinned language.rs; see generate_types.py.\nmodule languagecontent\n\n'

def snake(x):
    return re.sub(r'(?<!^)(?=[A-Z])', '_', x).lower()

def vn(x):
    return {'default':'default_', 'type':'type_hint', 'none':'none_'}.get(snake(x), snake(x))

def bodies(kind):
    for m in re.finditer(r'pub '+kind+r' (\w+)\s*\{', s):
        depth=1; i=m.end()
        while depth:
            depth += (s[i]=='{')-(s[i]=='}'); i+=1
        yield m[1], s[m.end():i-1]

structs={}
for name,body in bodies('struct'):
    if name=='ConfiguredLanguageServer': continue
    fields=[]
    for m in re.finditer(r'pub (\w+): ([^\n]+),',body):
        field,typ=m.groups(); fields.append((field,typ))
    structs[name]=fields
enums={}
for name,body in bodies('enum'):
    if name in ['Formatter', 'FormatterList', 'LanguageServerFormatterSpecifier']: continue
    variants=[]; default=None; aliases={}; attr=[]; labels={}
    for line in body.splitlines():
        line=line.strip()
        if line.startswith('#['): attr.append(line); continue
        m=re.fullmatch(r'(\w+),',line)
        if not m: continue
        value=m[1]; variants.append(value)
        if '#[default]' in attr: default=value
        for a in attr:
            for alias in re.findall(r'alias = "([^"]+)"',a): aliases[alias]=value
            if hit:=re.search(r'strum\(serialize = "([^"]+)"',a): labels[value]=hit[1]
        attr=[]
    enums[name]=(variants,default,aliases,labels)
# Explicit sibling contracts from settings_content.rs. Their complete enum
# domains are needed here, while no native/GUI service is required by this file.
enums.update({'SemanticTokens':(['Off','Combined','Full'],'Off',{},{}),
              'DocumentFoldingRanges':(['Off','On'],'Off',{},{}),
              'DocumentSymbols':(['Off','On'],'Off',{}, {})})

def vt(t):
    if t.startswith('Option<'): return '?'+vt(t[7:-1])
    if t.startswith('Vec<'): return '[]'+vt(t[4:-1])
    return {'String':'string','char':'rune','usize':'u64',
        'HashMap<String, bool>':'map[string]bool',
        'HashMap<String, String>':'map[string]string',
        'HashMap<String, serde_json::Value>':'map[string]JsonValue',
        'HashSet<String>':'StringSet'}.get(t,t)

code=[header]; enums_code=[header+'import json2\n\n']
for name,(variants,default,aliases,labels) in enums.items():
    order=([default]+[v for v in variants if v!=default]) if default else variants
    code.append('pub enum '+name+' {\n'+'\n'.join('\t'+vn(v) for v in order)+'\n}\n')
    code.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{ value = *other }}\n')
    code.append(f'pub fn {snake(name)}_variants() []{name} {{ return ['+', '.join(name+'.'+vn(v) for v in variants)+'] }\n')
    code.append(f'pub fn {snake(name)}_variant_names() []string {{ return ['+', '.join("'"+labels.get(v,v)+"'" for v in variants)+'] }\n')
    enums_code.append(f'pub fn (value {name}) to_json() string {{ return json2.encode(value.serde_name()) }}\n')
    enums_code.append(f'pub fn (value {name}) serde_name() string {{ return match value {{\n'+''.join(f" .{vn(v)} {{ '{snake(v)}' }}\n" for v in variants)+'} }\n')
    enums_code.append(f'pub fn {snake(name)}_from_json(source &string) !{name} {{\n name := unit_variant(source)!\n return match name {{\n'+''.join(f" '{snake(v)}' {{ .{vn(v)} }}\n" for v in variants)+''.join(f" '{alias}' {{ .{vn(v)} }}\n" for alias,v in aliases.items())+f" else {{ return error('unknown {name} variant') }}\n}} }}\n")
for name,fields in structs.items():
    code.append('pub struct '+name+' implements IClone {\npub mut:\n'+''.join('\t'+f+' '+vt(t)+'\n' for f,t in fields)+'}\n')
ROOT.joinpath('types.v').write_text(''.join(code))
ROOT.joinpath('enum_json.v').write_text(''.join(enums_code))
ROOT.joinpath('type_metadata.json').write_text(json.dumps(dict(structs=structs,enums=enums),indent=2)+'\n')

def decode(t,raw='raw',path='child_path'):
    if t in structs: return f'decode_{snake(t)}({raw}, &{path}, mut context)'
    if t=='bool': return f'bool_json({raw})'
    if t in ['u64','usize']: return f'u64_json({raw})'
    if t=='u32': return f'u32_json({raw})'
    if t=='String': return f'json2.decode[string](*{raw}, strict: true)'
    if t=='char': return f'rune_json({raw})'
    special={'Vec<usize>':'u64s','Vec<String>':'strings','Vec<ConfiguredLanguageServer>':'servers',
             'HashMap<String, bool>':'bool_map','HashMap<String, String>':'string_map',
             'HashMap<String, serde_json::Value>':'json_map','HashSet<String>':'string_set'}
    return f'{special.get(t,snake(t))}_from_json({raw})'

def encode(t,v='field_value'):
    if t in ['bool','u32','u64','usize']: return v+'.str()'
    if t=='String': return f'json2.encode({v})'
    if t=='char': return f'json2.encode({v}.str())'
    if t in ['Vec<usize>','Vec<String>','HashMap<String, bool>','HashMap<String, String>']: return f'json2.encode({v})'
    if t=='Vec<ConfiguredLanguageServer>': return f'servers_to_json(&{v})'
    if t=='HashMap<String, serde_json::Value>': return f'json_map_to_json(&{v})'
    return v+'.to_json()'

codec=[header+'import json2\n\n']; merge=[header]
for name,fields in structs.items():
    fn=snake(name)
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
''')
    if name=='AllLanguageSettingsContent': continue  # flattened macro implemented explicitly
    ordinary=[(f,t) for f,t in fields if not (name=='PrettierSettingsContent' and f=='options')]
    keys='['+', '.join("'"+f+"'" for f,t in ordinary)+']'
    codec.append(f'''fn decode_{fn}(source &string, path &string, mut context ParseContext) !{name} {{
 fields := {keys}
 normalized := {"source.clone()" if name == "PrettierSettingsContent" else "json_struct_text(source, &fields)!"}
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := {name}{{}}
''')
    if name=='PrettierSettingsContent': codec.append(' mut options := map[string]JsonValue{}\n')
    codec.append(' for member in &members {\n raw := &normalized[member.value.start..member.value.end]\n')
    if name != 'ModifiersContent':
        codec.append(' child_path := if path.len == 0 { member.name.clone() } else { *path + \'.\' + member.name }\n')
    codec.append(' match member.name {\n')
    for field,typ in ordinary:
        if typ.startswith('Option<'):
            codec.append(f" '{field}' {{\n if *raw == 'null' {{ continue }}\n decoded := {decode(typ[7:-1])} or {{\n message := child_path + ': ' + err.msg()\n if !context.recover {{ return error(message) }}\n context.issues << message\n continue\n }}\n value.{field} = decoded\n }}\n")
        else: codec.append(f" '{field}' {{ value.{field} = {decode(typ)}! }}\n")
    codec.append("else { options[member.name.clone()] = json_value_from_json(raw)! }\n" if name=='PrettierSettingsContent' else 'else {}\n')
    codec.append('}\n}\n')
    if name=='PrettierSettingsContent': codec.append('value.options = options\n')
    codec.append('return value\n}\n')
    codec.append(f'pub fn (value &{name}) to_json() string {{\n mut fields := []string{{}}\n')
    for field,typ in ordinary:
        if typ.startswith('Option<'):
            codec.append(f' if field_value := value.{field} {{ fields << \'"{field}":\' + {encode(typ[7:-1])} }}\n')
        else: codec.append(f' fields << \'"{field}":\' + {encode(typ,"value."+field)}\n')
    if name=='PrettierSettingsContent': codec.append('if options := value.options { for key, item in &options { fields << json2.encode(key) + \':\' + item.to_json() } }\n')
    codec.append("return '{' + fields.join(',') + '}'\n}\n")
    merge.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{\n')
    for field,typ in fields:
        if not typ.startswith('Option<'):
            merge.append(f' value.{field} = other.{field}\n'); continue
        inner=typ[7:-1]
        merge.append(f' if incoming := other.{field} {{\n')
        recursive=inner in structs or inner in ['SplicingVec','HashSet<String>'] or inner.startswith('HashMap<')
        if recursive:
            merge.append(f' if existing := value.{field} {{\n mut combined := existing.clone()\n')
            if inner.startswith('HashMap<'):
                merge.append(' for key, item in &incoming {\n')
                if inner=='HashMap<String, serde_json::Value>':
                    merge.append(' if previous := combined[key] { mut merged := previous.clone(); merged.merge_from(item); combined[key.clone()] = merged } else { combined[key.clone()] = item.clone() }\n')
                else: merge.append(' combined[key.clone()] = '+('item.clone()' if inner.endswith('String>') else 'item')+'\n')
                merge.append(' }\n')
            else: merge.append(' combined.merge_from(&incoming)\n')
            merge.append(f' value.{field} = combined\n }} else {{ value.{field} = incoming.clone() }}\n')
        elif inner in enums or inner in ['bool','u32','u64','usize','char','NonZeroU32','DelayMs']:
            merge.append(f' value.{field} = incoming\n')
        else: merge.append(f' value.{field} = incoming.clone()\n')
        merge.append(' }\n')
    merge.append('}\n')
ROOT.joinpath('struct_json.v').write_text(''.join(codec))
ROOT.joinpath('merge.v').write_text(''.join(merge))

def ref(name): return {'$ref':'#/$defs/'+name}
def shape(t):
    if t=='bool': return {'type':'boolean'}
    if t in ['u32','u64','usize']: return {'type':'integer','minimum':0,'maximum':2**(32 if t=='u32' else 64)-1}
    if t in ['String','char']: return dict(type='string',**({'minLength':1,'maxLength':1} if t=='char' else {}))
    if t.startswith('Vec<'): return {'type':'array','items':shape(t[4:-1])}
    if t.startswith('HashMap<String, '): return {'type':'object','additionalProperties':shape(t[16:-1])}
    if t=='HashSet<String>': return {'type':'array','items':{'type':'string'},'uniqueItems':True}
    if t=='serde_json::Value': return True
    return ref(t)
defs={n:{'type':'string','enum':[snake(v) for v in data[0]]} for n,data in enums.items()}
defs.update({'NonZeroU32':{'type':'integer','minimum':1,'maximum':2**32-1},'DelayMs':shape('u64'),
 'OllamaModelName':shape('String'),'ConfiguredLanguageServer':shape('String'),
 'SplicingVec':shape('Vec<String>'),'ExtendingSet':shape('HashSet<String>'),
 'FileTypeMap':{'type':'object','additionalProperties':ref('ExtendingSet')},
 'LanguageToSettingsMap':{'type':'object','additionalProperties':ref('LanguageSettingsContent')}})
defs['LanguageServerFormatterSpecifier']={'anyOf':[{'const':'language_server'}, {'type':'object','required':['language_server'],'properties':{'language_server':{'type':'object','properties':{'name':{'anyOf':[shape('String'),{'type':'null'}]}}}}}]}
defs['Formatter']={'anyOf':[{'enum':['auto','none','prettier']},ref('LanguageServerFormatterSpecifier'),
 {'type':'object','required':['code_action'],'properties':{'code_action':shape('String')}},
 {'type':'object','required':['external'],'properties':{'external':{'type':'object','required':['command'],'properties':{'command':shape('String'),'arguments':{'anyOf':[shape('Vec<String>'),{'type':'null'}]}}}}}]}
defs['FormatterList']={'anyOf':[ref('Formatter'),{'type':'array','items':ref('Formatter')}]}
for name,fields in structs.items():
    props={}
    for field,typ in fields:
        if name=='AllLanguageSettingsContent' and field=='defaults': continue
        if name=='PrettierSettingsContent' and field=='options': continue
        props[field]={'anyOf':[shape(typ[7:-1]),{'type':'null'}]} if typ.startswith('Option<') else shape(typ)
    if name=='LanguageSettingsContent': props['tab_size']['anyOf'][0]={'type':'integer','minimum':1,'maximum':128}
    defs[name]={'type':'object','properties':props}
defs['AllLanguageSettingsContent']['properties'].update(defs['LanguageSettingsContent']['properties'])
ROOT.joinpath('schema.v').write_text(header+'''import json2
pub fn json_schema(type_name &string) !string {
 known := ['''+', '.join("'"+n+"'" for n in defs)+''']
 if *type_name !in known { return error('unknown language settings schema') }
 return '{"$ref":' + json2.encode('#/$defs/' + *type_name) + ',"$defs":' + schema_definitions + '}'
}
const schema_definitions = r\''''+json.dumps(defs,separators=(',',':'))+"'\n")
