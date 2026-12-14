from pathlib import Path
import re,sys,json,hashlib
sys.path.insert(0,str(next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file()) / 'scripts'));from source_inventory import mask_rust,inventory
root=Path(__file__).resolve().parent;source=Path(sys.argv[1]) / 'crates/zed_actions/src/lib.rs';raw=source.read_bytes();assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest() == 'c6e640c3ae562acf21832fa77fc5c53d504ca42d';s=raw.decode();code,comments=mask_rust(s)
pairs={};rev={};stack=[]
for i,ch in enumerate(code):
 if ch in '([{':stack.append(i)
 elif ch in ')]}':
  a=stack.pop();pairs[a]=i;rev[i]=a
mods=[]
for m in re.finditer(r'pub mod (\w+)\s*\{',code):
 a=code.index('{',m.start());mods.append((a,pairs[a],m[1]))
def module_at(pos):return [name for a,b,name in mods if a<pos<b]
def pascal(name):return ''.join(w[0].upper()+w[1:] for w in name.split('_'))
def snake(name):return re.sub(r'(?<!^)(?=[A-Z])','_',name).lower()
def prefix(pos):
 i=pos-1
 while i>=0:
  while i>=0 and code[i].isspace():i-=1
  if i in rev and code[i]==']' and rev[i]>0 and code[rev[i]-1]=='#':i=rev[i]-2
  else:break
 return s[i+1:pos]
def documentation(text):return '\n'.join(m[1].strip() for m in re.finditer(r'^\s*/// ?(.*)$',text,re.M))
def attributes(text):
 attrs=re.findall(r'#\[action\((.*?)\)\]',text,re.S)
 text='\n'.join(attrs)
 ns=re.search(r'namespace\s*=\s*(\w+)',text)
 name=re.search(r'(?<!\w)name\s*=\s*"([^"]+)"',text)
 aliases=re.search(r'deprecated_aliases\s*=\s*\[([^]]*)\]',text,re.S)
 return dict(namespace=ns[1] if ns else '',custom_name=name[1] if name else '',aliases=re.findall(r'"([^"]+)"',aliases[1]) if aliases else [],no_json='no_json' in text,no_register='no_register' in text)
structs=[]
for m in re.finditer(r'pub struct (\w+)\s*([;{])',code):
 name=m[1];path=module_at(m.start());vname=''.join(pascal(n) for n in path)+name
 pre=prefix(m.start());attrs=attributes(pre);fields=[]
 if m[2]=='{':
  a=code.index('{',m.start());b=pairs[a];cursor=a+1
  for f in re.finditer(r'pub (\w+): ([^\n]+),',s[a+1:b]):
   fa=a+1+f.start();fb=a+1+f.end();fp=s[cursor:fa];cursor=fb
   fields.append(dict(name=f[1],type=f[2],default='serde(default' in fp,default_true='default_true' in fp,skip='serde(skip)' in fp,documentation=documentation(fp)))
 structs.append(dict(rust_name=name,module=path,name=vname,fields=fields,action=bool(attrs['namespace']),documentation=documentation(pre),deny_unknown='deny_unknown_fields' in pre,**attrs))
units=[]
for m in re.finditer(r'\bactions!\s*\(',code):
 p=code.index('(',m.start());b=pairs[p];part=s[p+1:b]
 ns=re.match(r'\s*(\w+)\s*,',part)[1];a=code.index('[',p);end=pairs[a]
 cursor=a+1;level=[];segments=[]
 for i in range(a+1,end):
  ch=code[i]
  if ch in '([{':level.append(ch)
  elif ch in ')]}':level.pop()
  elif ch==',' and not level:segments.append((cursor,i));cursor=i+1
 if code[cursor:end].strip():segments.append((cursor,end))
 for a1,b1 in segments:
  text=s[a1:b1];masked=code[a1:b1];hit=re.search(r'(\w+)\s*$',masked)
  if not hit:continue
  name=hit[1];attrs=attributes(text);attrs['namespace']=ns
  units.append(dict(rust_name=name,module=module_at(m.start()),name=pascal(ns)+name,fields=[],action=True,documentation=documentation(text),deny_unknown=False,**attrs))
assert len({r['name'] for r in structs+units})==len(structs+units)
meta=dict(structs=structs,units=units)
root.joinpath('action_metadata.json').write_text(json.dumps(meta,indent=2)+'\n')
print(json.dumps({'structs':len(structs),'unit_actions':len(units)}))
header='// SPDX-License-Identifier: GPL-3.0-or-later\n// Pinned zed_actions derive expansion; see action_metadata.json.\nmodule zedactions\n\n'
def vt(typ):
 if typ.startswith('Option<'):return '?'+vt(typ[7:-1])
 if typ.startswith('Vec<'):return '[]'+vt(typ[4:-1])
 return {'Arc<str>':'SharedText','SharedString':'SharedText','String':'string','PathBuf':'string','ConflictContent':'AgentConflictContent','usize':'u64'}.get(typ,typ)
def quote(text):return "'"+text.replace('\\','\\\\').replace("'","\\'").replace('\n','\\n').replace('$','\\$')+"'"
code=[header]
for item in structs+units:
 name=item['name'];fields=item['fields']
 code.append('pub struct '+name+' implements Owned, IClone {\n')
 if fields:code.append('pub mut:\n')
 for f in fields:
  if f['documentation']:code.append(''.join('\t// '+line+'\n' for line in f['documentation'].splitlines()))
  default=' = true' if f['default_true'] else ''
  code.append('\t'+f['name']+' '+vt(f['type'])+default+'\n')
 code.append('}\n')
root.joinpath('types.v').write_text(''.join(code))

def decoder(typ,raw='raw'):
 if typ in ['String','PathBuf']:return f'json2.decode[string](*{raw}, strict: true)'
 if typ in ['Arc<str>','SharedString']:return f'shared_text_from_json({raw})'
 if typ=='bool':return f'bool_json({raw})'
 if typ=='usize':return f'u64_json({raw})'
 if typ=='Vec<String>':return f'strings_from_json({raw})'
 if typ=='Vec<ConflictContent>':return f'conflicts_from_json({raw})'
 return f'{snake(typ)}_from_json({raw})'
def encoder(typ,value):
 if typ in ['String','PathBuf','Vec<String>']:return f'json2.encode({value})'
 if typ in ['bool','usize']:return f'{value}.str()'
 if typ=='Vec<ConflictContent>':return f'conflicts_to_json(&{value})'
 return value+'.to_json()'
code=[header+'import json2\n\n']
for item in structs:
 name=item['name'];fields=[f for f in item['fields'] if not f['skip']];fn=snake(name)
 if not fields:continue
 keys='['+', '.join(quote(f['name']) for f in fields)+']'
 # A missing Option defaults to None in a map, but positional sequence
 # decoding requires its element unless the field has #[serde(default)].
 minimum_sequence_fields=max((i+1 for i,f in enumerate(fields) if not f['default']),default=0)
 code.append(f'pub fn {fn}_from_json(source &string) !{name} {{\n json_validate(source)!\n keys := {keys}\n normalized := json_struct_text(source, &keys, {minimum_sequence_fields})!\n members := json_members(&normalized, json_root_span(&normalized)!)!\n reject_known_duplicates(&members, &keys)!\n mut value := {name}{{}}\n mut seen := map[string]bool{{}}\n for member in &members {{\n raw := &normalized[member.value.start..member.value.end]\n seen[member.name.clone()] = true\n match member.name {{\n')
 for f in fields:
  typ=f['type'];field=f['name'];isopt=typ.startswith('Option<');inner=typ[7:-1] if isopt else typ
  code.append(' '+quote(field)+' {\n')
  if isopt:code.append(" if *raw == 'null' { continue }\n")
  code.append(' value.'+field+' = '+decoder(inner)+'!\n }\n')
 code.append(" else { return error('unknown action field `${member.name}`') }\n" if item['deny_unknown'] else ' else {}\n')
 code.append('}\n}\n')
 for f in fields:
  if not f['type'].startswith('Option<') and not f['default']:
   code.append(' if '+quote(f['name'])+' !in seen { return error('+quote('missing field '+f['name'])+') }\n')
 code.append('return value\n}\n')
 code.append(f'pub fn (value &{name}) to_json() string {{\n mut fields := []string{{}}\n')
 for f in fields:
  typ=f['type'];field=f['name'];key=quote('"'+field+'":')
  if typ.startswith('Option<'):
   code.append(f' if item := value.{field} {{ fields << {key} + {encoder(typ[7:-1],"item")} }} else {{ fields << {quote(chr(34)+field+chr(34)+":null")} }}\n')
  else:code.append(f' fields << {key} + {encoder(typ,"value."+field)}\n')
 code.append(" return '{' + fields.join(',') + '}'\n}\n")
root.joinpath('codecs.v').write_text(''.join(code))

def schema_shape(typ):
 if typ.startswith('Option<'):return {'anyOf':[schema_shape(typ[7:-1]),{'type':'null'}]}
 if typ.startswith('Vec<'):return {'type':'array','items':schema_shape(typ[4:-1])}
 if typ in ['String','PathBuf','Arc<str>','SharedString']:return {'type':'string'}
 if typ=='bool':return {'type':'boolean'}
 if typ=='usize':return {'type':'integer','minimum':0,'maximum':2**64-1}
 return {'$ref':'#/$defs/'+vt(typ)}
defs={}
for item in structs:
 fields=[f for f in item['fields'] if not f['skip']]
 props={f['name']:dict(schema_shape(f['type']),**({'description':f['documentation']} if f['documentation'] else {})) for f in fields}
 for f in fields:
  if f['default']:props[f['name']]['default']=True if f['default_true'] else (None if f['type'].startswith('Option<') else False)
 defs[item['name']]={'type':'object','properties':props}
 required=[f['name'] for f in fields if not f['type'].startswith('Option<') and not f['default']]
 if required:defs[item['name']]['required']=required
 if item['deny_unknown']:defs[item['name']]['additionalProperties']=False
 if item['documentation']:defs[item['name']]['description']=item['documentation']
defs['ExtensionCategoryFilter']={'type':'string','enum':['themes','icon_themes','languages','grammars','language_servers','context_servers','snippets','debug_adapters']}
defs['RevealTarget']={'type':'string','enum':['center','dock']}
defs['OpenSettingsAtTarget']={'oneOf':[{'const':'user'},{'type':'object','properties':{'project':{'type':'object','properties':{'worktree_id':schema_shape('usize')},'required':['worktree_id']}},'required':['project'],'additionalProperties':False}]}
defs['NewWorktreeBranchTarget']={'oneOf':[{'type':'object','properties':{'kind':{'const':'current_branch'}},'required':['kind']},{'type':'object','properties':{'kind':{'const':'existing_branch'},'name':{'type':'string'}},'required':['kind','name']},{'type':'object','properties':{'kind':{'const':'remote_branch'},'remote_name':{'type':'string'},'branch_name':{'type':'string'}},'required':['kind','remote_name','branch_name']}]}
defs['Spawn']={'anyOf':[{'type':'object','properties':{'task_name':{'type':'string'},'reveal_target':schema_shape('Option<RevealTarget>')},'required':['task_name']},{'type':'object','properties':{'task_tag':{'type':'string'},'reveal_target':schema_shape('Option<RevealTarget>')},'required':['task_tag']},{'type':'object','properties':{'reveal_target':schema_shape('Option<RevealTarget>')}}]}
root.joinpath('schema.v').write_text(header+'''import json2
pub fn schema_for_type(type_name &string) !string {
 known := ['''+', '.join(quote(k) for k in defs)+''']
 if *type_name !in known { return error('unknown action schema type') }
 return '{"$ref":' + json2.encode('#/$defs/' + *type_name) + ',"$defs":' + schema_definitions + '}'
}
const schema_definitions = '''+quote(json.dumps(defs,separators=(',',':')))+'\n')
spawn=dict(name='Spawn',rust_name='Spawn',action=True,module=[],fields=[{}],namespace='task',custom_name='',aliases=[],no_json=False,no_register=False,documentation='Spawns a task with name or opens tasks modal.')
actions=[x for x in structs+units if x['action']]+[spawn]
code=[header+'import modules.gpui.gpuiactions\nimport json2\n\n']
factories=[]
for item in actions:
 name=item['name'];fn=snake(name);qualified=item['namespace']+'::'+(item['custom_name'] or item['rust_name']);item['qualified_name']=qualified
 code.append(f'pub fn (action &{name}) boxed_clone() gpuiactions.Action {{ return action.clone() }}\n')
 if name=='Spawn':
  equality='action.kind == other.kind && action.reveal_target == other.reveal_target && match action.kind { .by_name { action.task_name == other.task_name } .by_tag { action.task_tag == other.task_tag } .via_modal { true } }'
 else:
  equality=' && '.join('action.'+f['name']+' == other.'+f['name'] for f in item['fields']) or 'true'
 code.append(f'pub fn (action &{name}) partial_eq(other &gpuiactions.Action) bool {{\n if other is {name} {{ return {equality} }}\n return false\n}}\n')
 code.append(f'pub fn (action &{name}) name() string {{ return {quote(qualified)} }}\n')
 code.append(f'pub fn (action &{name}) type_key() string {{ return {quote("zedactions."+name)} }}\n')
 code.append(f'fn build_{fn}(value json2.Any) !gpuiactions.Action {{\n')
 if item['no_json']:code.append(f' drop_owned(value)\n return error({quote(qualified+" cannot be built from JSON")})\n')
 elif not item['fields']:code.append(f' drop_owned(value)\n return {name}{{}}\n')
 else:code.append(f' text := json2.encode(value)\n return {fn}_from_json(&text)!\n')
 code.append('}\n')
 code.append(f'fn schema_{fn}(mut _ gpuiactions.SchemaGenerator) ?string {{\n')
 if item['no_json'] or not item['fields']:code.append(' return none\n')
 else:code.append(f' type_name := {quote(name)}\n return schema_for_type(&type_name) or {{ panic(err) }}\n')
 code.append('}\n')
 aliases='['+', '.join(quote(a) for a in item['aliases'])+']' if item['aliases'] else '[]string{}'
 doc='?string('+quote(item['documentation'])+')' if item['documentation'] else 'none'
 code.append(f'fn metadata_{fn}() gpuiactions.MacroActionData {{ return gpuiactions.MacroActionData{{name: {quote(qualified)}, type_id: {quote("zedactions."+name)}, builder: build_{fn}, schema: schema_{fn}, aliases: {aliases}, doc: {doc}}} }}\n')
 if not item['no_register']:factories.append((fn,'wsl_actions' in item['module']))
code.append('pub fn action_builders(options BuildOptions) []gpuiactions.MacroActionBuilder {\n mut result := []gpuiactions.MacroActionBuilder{}\n')
for fn,iswsl in factories:
 line=f' result << gpuiactions.MacroActionBuilder{{factory: metadata_{fn}}}\n'
 if iswsl:code.append(' if options.debug_assertions || options.target_windows {\n'+line+' }\n')
 else:code.append(line)
code.append('return result\n}\n')
code.append('pub fn register_actions(mut registry gpuiactions.ActionRegistry, options BuildOptions) { builders := action_builders(options); registry.load_actions(&builders) }\n')
root.joinpath('actions.v').write_text(''.join(code))
inv=inventory(source,True,True,True,True,True,True)
root.joinpath('source_comments.v').write_text(header+'\n'.join('// zed_actions/src/lib.rs:'+str(c['line'])+'\n'+c['text'] for c in inv['comments'])+'\n')
root.joinpath('action_metadata.json').write_text(json.dumps(dict(structs=structs,units=units,actions=actions),indent=2)+'\n')
print({'generated_actions':len(actions),'registered':len(factories),'conditionally_registered':sum(w for _,w in factories)})
