#!/usr/bin/env python3
"""Reproduce explicit V declarations/codecs from the pinned Rust type metadata.
Run from the repository root; this script changes only workspacecontent files.
"""
from pathlib import Path
import re,json,hashlib
SOURCE=Path('../zed-source/crates/settings_content/src/workspace.rs')
ROOT = Path(__file__).resolve().parent
raw=SOURCE.read_bytes()
assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest() == 'ff17532f57d6be3d841c624943e06c09bbe19888', 'workspace.rs does not match the pinned source blob'
s=raw.decode()
def snake(x):return re.sub(r'(?<!^)(?=[A-Z])','_',x).lower().replace('utf8','utf8')
def vn(x):return {'default':'default_'}.get(snake(x),snake(x))
def bodies(kind):
 for m in re.finditer(r'pub '+kind+r' (\w+)\s*\{',s):
  depth=1;i=m.end()
  while depth:
   depth+= (s[i]=='{')-(s[i]=='}');i+=1
  yield m[1],s[m.end():i-1]
structs={}
for name,body in bodies('struct'):
 fields=[]
 for m in re.finditer(r'pub (\w+): ([^\n]+),',body):
  field,typ=m.groups();typ=typ.replace('crate::','');key='experimental.show' if name=='StatusBarSettingsContent' and field=='show' else field
  fields.append((field,typ,key))
 structs[name]=fields
enums={}
for name,body in bodies('enum'):
 if name in ['AutosaveSetting','ProjectPanelTitleTooltipDelay']:continue
 variants=[];default=None;aliases={};attr=[]
 for line in body.splitlines():
  line=line.strip()
  if line.startswith('#['):attr.append(line);continue
  m=re.fullmatch(r'(\w+),',line)
  if not m:continue
  value=m[1];variants.append(value)
  if '#[default]' in attr:default=value
  for a in attr:
   if hit:=re.search(r'alias = "([^"]+)"',a):aliases[hit[1]]=value
  attr=[]
 enums[name]=(variants,default,aliases)
enums.update({'DockPosition':(['Left','Bottom','Right'],None,{}),'DockSide':(['Left','Right'],None,{}),'ShowIndentGuides':(['Always','Never'],None,{}),'ShowScrollbar':(['Auto','System','Always','Never'],'Auto',{})})
header='// SPDX-License-Identifier: GPL-3.0-or-later\n// Generated from pinned workspace.rs by generate_types.py.\nmodule workspacecontent\n\n'
code=[header]
codecs=[header+'import json2\n\n']
for name,(variants,default,aliases) in enums.items():
 order=([default]+[v for v in variants if v!=default]) if default else variants
 code.append('pub enum '+name+' {\n'+'\n'.join('\t'+vn(v) for v in order)+'\n}\n')
 codecs.append(f'pub fn (value {name}) to_json() string {{ return json2.encode(value.serde_name()) }}\n')
 codecs.append(f'pub fn (value {name}) serde_name() string {{ return match value {{\n'+''.join(f" .{vn(v)} {{ '{snake(v)}' }}\n" for v in variants)+'} }\n')
 codecs.append(f'pub fn {snake(name)}_from_json(source &string) !{name} {{\n name := unit_variant(source)!\n return match name {{\n'+''.join(f" '{snake(v)}' {{ .{vn(v)} }}\n" for v in variants)+''.join(f" '{alias}' {{ .{vn(v)} }}\n" for alias,v in aliases.items())+f" else {{ return error('unknown {name} variant') }}\n}} }}\n")
 code.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{ value = *other }}\n')
 code.append(f'pub fn {snake(name)}_variants() []{name} {{ return ['+', '.join(name+'.'+vn(v) for v in variants)+'] }\n')
 labels=variants if name not in ['CliDefaultOpenBehavior','DefaultOpenBehavior'] else ['Add to Existing Window','Open a New Window']
 code.append(f'pub fn {snake(name)}_variant_names() []string {{ return ['+', '.join("'"+v+"'" for v in labels)+'] }\n')

def vt(t):
 if t.startswith('Option<'):return '?'+vt(t[7:-1])
 if t.startswith('Vec<'):return '[]'+vt(t[4:-1])
 return {'String':'string','HashMap<String, CommandAliasTarget>':'map[string]CommandAliasTarget'}.get(t,t)
for name,fields in structs.items():
 owned=' implements Owned, IClone, Drop' if name=='WorkspaceSettingsContent' else ' implements IClone'
 code.append('pub struct '+name+owned+' {\npub mut:\n'+''.join('\t'+field+' '+vt(typ)+'\n' for field,typ,key in fields)+'}\n')
ROOT.joinpath('types.v').write_text(''.join(code))
ROOT.joinpath('enum_json.v').write_text(''.join(codecs))
ROOT.joinpath('type_metadata.json').write_text(json.dumps(dict(structs=structs,enums=enums),indent=2)+'\n')

def decode(typ,raw='raw',path='child_path'):
 if typ in structs:return f'decode_{snake(typ)}({raw}, &{path}, mut context)'
 if typ=='bool':return f'bool_json({raw})'
 if typ=='u64':return f'unsigned_json({raw})'
 if typ=='f32':return f'float_json({raw})'
 if typ in ['PixelSetting','InactiveOpacity','CenteredPaddingSettings']:return f'{snake(typ)}_from_json({raw})'
 if typ=='NonZeroUsize':return f'nonzero_usize_from_json({raw})'
 if typ=='String':return f'json2.decode[string](*{raw}, strict: true)'
 if typ=='Vec<DockPosition>':return f'dock_positions_from_json({raw})'
 if typ=='HashMap<String, CommandAliasTarget>':return f'aliases_from_json({raw})'
 return f'{snake(typ)}_from_json({raw})'
def encode(typ,var='field_value'):
 if typ=='bool' or typ=='u64':return var+'.str()'
 if typ=='f32':return f'rounded_float_json({var})'
 if typ in ['PixelSetting','InactiveOpacity','CenteredPaddingSettings']:return f'rounded_float_json({var}.value)'
 if typ=='NonZeroUsize':return var+'.get().str()'
 if typ=='String':return f'json2.encode({var})'
 if typ=='Vec<DockPosition>':return f'dock_positions_json(&{var})'
 if typ=='HashMap<String, CommandAliasTarget>':return f'aliases_json(&{var})'
 return var+'.to_json()'
codec=[header+'import json2\n\n'];merge=[header]
for name,fields in structs.items():
 fn=snake(name)
 keys='['+', '.join("'"+key+"'" for field,typ,key in fields)+']'
 codec.append(f'pub fn {fn}_from_json(source &string) !{name} {{\n json_validate(source)!\n mut context := ParseContext{{}}\n path := ""\n return decode_{fn}(source, &path, mut context)\n}}\n')
 codec.append(f'''pub fn parse_{fn}(source &string) ParseResult[{name}] {{
 clean := lenient_json(source) or {{ return ParseResult[{name}]{{status: .failed, issues: [err.msg()]}} }}
 json_validate(&clean) or {{ return ParseResult[{name}]{{status: .failed, issues: [err.msg()]}} }}
 mut context := ParseContext{{recover: true}}
 path := ''
 value := decode_{fn}(&clean, &path, mut context) or {{
  context.issues << err.msg()
  return ParseResult[{name}]{{status: .failed, issues: context.issues}}
 }}
 status := if context.issues.len == 0 {{ ParseStatus.success }} else {{ ParseStatus.failed }}
 return ParseResult[{name}]{{payload: value, status: status, issues: context.issues}}
}}
''')
 codec.append(f'''fn decode_{fn}(source &string, path &string, mut context ParseContext) !{name} {{
 fields := {keys}
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := {name}{{}}
 for member in &members {{
  raw := &normalized[member.value.start..member.value.end]
  child_path := if path.len == 0 {{ member.name.clone() }} else {{ *path + '.' + member.name }}
  match member.name {{
''')
 for field,typ,key in fields:
  if typ.startswith('Option<'):
   inner=typ[7:-1]
   codec.append(f" '{key}' {{\n  if *raw == 'null' {{ continue }}\n  decoded := {decode(inner)} or {{\n   message := child_path + ': ' + err.msg()\n   if !context.recover {{ return error(message) }}\n   context.issues << message\n   continue\n  }}\n  value.{field} = decoded\n }}\n")
  else:codec.append(f" '{key}' {{ value.{field} = {decode(typ)}! }}\n")
 codec.append('else {}\n}\n}\nreturn value\n}\n')
 codec.append(f'pub fn (value &{name}) to_json() string {{\n mut fields := []string{{}}\n')
 for field,typ,key in fields:
  if typ.startswith('Option<'):
   codec.append(f' if field_value := value.{field} {{ fields << \'"{key}":\' + {encode(typ[7:-1])} }}\n')
  else:codec.append(f' fields << \'"{key}":\' + {encode(typ,"value."+field)}\n')
 codec.append("return '{' + fields.join(',') + '}'\n}\n")
 merge.append(f'pub fn (mut value {name}) merge_from(other &{name}) {{\n')
 for field,typ,key in fields:
  if typ.startswith('Option<'):
   inner=typ[7:-1]
   merge.append(f' if incoming := other.{field} {{\n')
   if inner in structs:
    merge.append(f'  if existing := value.{field} {{ mut combined := existing.clone(); combined.merge_from(&incoming); value.{field} = combined }} else {{ value.{field} = incoming.clone() }}\n')
   elif inner=='String' or inner.startswith('Vec<'):merge.append(f'  value.{field} = incoming.clone()\n')
   else:merge.append(f'  value.{field} = incoming\n')
   merge.append(' }\n')
  else:merge.append(f' for key, incoming in &other.{field} {{ value.{field}[key.clone()] = incoming.clone() }}\n')
 merge.append('}\n')
ROOT.joinpath('struct_json.v').write_text(''.join(codec))
ROOT.joinpath('merge.v').write_text(''.join(merge))
# Schemars-compatible validation shapes. Alias strings are accepted only by
# deserialization, not advertised as canonical serialized enum alternatives.
def ref(name):return {'$ref':'#/$defs/'+name}
def shape(typ):
 if typ=='bool':return {'type':'boolean'}
 if typ=='u64':return {'type':'integer','minimum':0,'maximum':18446744073709551615}
 if typ=='f32':return {'type':'number'}
 if typ=='String':return {'type':'string'}
 if typ=='Vec<DockPosition>':return {'type':'array','items':ref('DockPosition')}
 if typ=='HashMap<String, CommandAliasTarget>':return {'type':'object','additionalProperties':ref('CommandAliasTarget'),'default':{}}
 return ref(typ)
defs={name:{'type':'string','enum':[snake(v) for v in data[0]]} for name,data in enums.items()}
defs.update({'PixelSetting':{'type':'number'},'InactiveOpacity':{'type':'number'},'CenteredPaddingSettings':{'type':'number','minimum':0,'maximum':0.4,'default':0.2},'DelayMs':shape('u64'),'NonZeroUsize':{'type':'integer','minimum':1,'maximum':18446744073709551615},'CommandAliasTarget':True})
defs['AutosaveSetting']={'oneOf':[{'type':'string','enum':['off','on_focus_change','on_window_change']},{'type':'object','required':['after_delay'],'properties':{'after_delay':{'type':'object','required':['milliseconds'],'properties':{'milliseconds':ref('DelayMs')}}},'additionalProperties':False}]}
defs['ProjectPanelTitleTooltipDelay']={'oneOf':[{'type':'string','enum':['default','disabled']},{'type':'object','required':['custom'],'properties':{'custom':ref('DelayMs')},'additionalProperties':False}]}
for name,fields in structs.items():
 props={}
 for field,typ,key in fields:
  if typ.startswith('Option<'):props[key]={'anyOf':[shape(typ[7:-1]),{'type':'null'}]}
  else:props[key]=shape(typ)
  if name=='ActivePaneModifiers' and field=='inactive_opacity':props[key]['anyOf'][0]={'type':'number','minimum':0.0,'maximum':1.0}
 defs[name]={'type':'object','properties':props}
schema_code=header+'''import json2

pub fn json_schema(type_name &string) !string {
 known := ['''+', '.join("'"+name+"'" for name in defs)+''']
 if *type_name !in known { return error('unknown workspace settings schema') }
 return '{"$ref":' + json2.encode('#/$defs/' + *type_name) + ',"$defs":' + schema_definitions + '}'
}

const schema_definitions = r\''''+json.dumps(defs,separators=(',',':'))+"'\n"
ROOT.joinpath('schema.v').write_text(schema_code)
