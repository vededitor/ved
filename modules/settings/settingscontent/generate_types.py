#!/usr/bin/env python3
"""Expand the pinned source's data, serde, schema and MergeFrom declarations.

Explicit methods and unique/shared owner types remain handwritten. External
types use the required sibling codec contract, never guessed setting defaults.
"""
from pathlib import Path
import json,re
OUT = Path(__file__).resolve().parent
meta=json.loads((OUT/'field_metadata.json').read_text()); structs=meta['structs']; enums=meta['enums']
def vs(s):return "'"+s.replace('\\','\\\\').replace("'","\\'").replace('$','\\$').replace('\n','\\n')+"'"
def sn(s):return re.sub(r'(?<!^)(?=[A-Z])','_',s).lower()
def vn(s):return {'none':'none_','default':'default_'}.get(sn(s),sn(s))
themes={'ThemeSettingsContent','FontFamilyName','FontSize','FontWeightContent','ThemeSelection'}
langs={'AllLanguageSettingsContent','CopilotSettingsContent','LanguageSettingsContent'}
special={'PixelSetting','FeatureFlagsMap','AudioInputDeviceName','AudioOutputDeviceName','ProjectSettingsContent'}
def leaves(t):
 return set(re.findall(r'\b[A-Z][A-Za-z0-9]+\b',t))-{'Option','Box','HashMap','IndexMap','BTreeMap','BTreeSet','String','Vec','Arc'}
external=sorted(set().union(*(leaves(f['rust_type']) for s in structs.values() for f in s['fields']))-set(structs)-set(enums)-themes-langs-special)
def ty(t):
 if t.startswith('Option<'):return '?'+ty(t[7:-1])
 if t.startswith('Box<'):return 'Box['+ty(t[4:-1])+']'
 if t.startswith('Vec<'):return '[]'+ty(t[4:-1])
 if 'BTreeSet<RemoteProject>' in t:return 'RemoteProjectSet'
 if t.startswith('IndexMap<'):return 'Profiles'
 if t=='HashMap<String, Arc<str>>':return 'SharedStringMap'
 if t in ['HashMap<String, String>','BTreeMap<String, String>']:return 'map[string]string'
 if t in themes:return 'themecontent.'+t
 if t in langs:return 'languagecontent.'+t
 return {'String':'string','usize':'u64'}.get(t,t)
def basic(t):return t in ['bool','u16','u64','usize','PixelSetting','FontSize','FontWeightContent'] or t in enums
def empty(t):
 if t in enums:return t+'.'+vn(next((x['rust'] for x in enums[t]['members'] if x['default']),enums[t]['members'][0]['rust']))
 return {'String':"''",'bool':'false','u16':'u16(0)','u64':'u64(0)','usize':'u64(0)', 'FontFamilyName':"themecontent.font_family_name('')",'ThemeSelection':"themecontent.default_theme_selection()"}.get(t,ty(t)+'{}')
def decode(t,source='&raw',host='host',ctx='context'):
 if t.startswith('Box<'):return 'decode_box_'+sn(t[4:-1])+'('+source+', '+host+', mut '+ctx+')!'
 if t in structs:return 'decode_'+sn(t)+'('+source+', '+host+', mut '+ctx+')!'
 if t in external:return 'decode_'+sn(t)+'('+source+', '+host+', mut '+ctx+')!'
 if t=='ProjectSettingsContent':return 'decode_project_settings_content('+source+', '+host+', mut '+ctx+')!'
 if t=='AllLanguageSettingsContent':return 'decode_all_language_settings_content('+source+', mut '+ctx+')!'
 if t=='CopilotSettingsContent':return 'decode_copilot_settings_content('+source+', mut '+ctx+')!'
 if t=='ThemeSettingsContent':return 'decode_theme_settings_content('+source+', mut '+ctx+')!'
 if t in themes:return 'themecontent.'+('font_weight' if t=='FontWeightContent' else sn(t))+'_from_json('+source+')!'
 if t.startswith('Vec<'):return 'decode_'+sn(t[4:-1])+'_array('+source+', '+host+', mut '+ctx+')!'
 if 'BTreeSet<RemoteProject>' in t:return 'decode_remote_project_set('+source+', '+host+', mut '+ctx+')!'
 if t.startswith('IndexMap<'):return 'decode_profiles('+source+', '+host+', mut '+ctx+')!'
 if t=='HashMap<String, Arc<str>>':return 'shared_string_map_from_json('+source+')!'
 if t in ['HashMap<String, String>','BTreeMap<String, String>']:return 'string_map_from_json('+source+')!'
 return {'String':'string_from_json','bool':'bool_from_json','u16':'u16_from_json','u64':'u64_from_json','usize':'u64_from_json'}.get(t,sn(t)+'_from_json')+'('+source+')!'
def encode(t,x):
 if t.startswith('Box<'):return encode(t[4:-1],x+'.as_ref()')
 if t in structs or t in external or t=='ProjectSettingsContent':return x+'.to_json(host)'
 if t.startswith('Vec<'):return sn(t[4:-1])+'_array_to_json(&'+x+', host)'
 if 'BTreeSet<RemoteProject>' in t or t.startswith('IndexMap<'):return x+'.to_json(host)'
 if t in ['HashMap<String, String>','BTreeMap<String, String>']:return 'string_map_to_json(&'+x+', '+str(t.startswith('BTree')).lower()+')'
 if t=='HashMap<String, Arc<str>>':return x+'.to_json()'
 if t in ['String','bool','u16','u64','usize']:return 'json2.encode('+x+')'
 return x+'.to_json()'
def merge(t,target,incoming):
 if t.startswith('Box<'):
  inner=t[4:-1];return ['mut inner := '+target+'.as_ref().clone()']+merge(inner,'inner',incoming+'.as_ref()')+[''+target+' = boxed(inner)']
 if basic(t):return [target+' = '+incoming]
 if t in ['String'] or t.startswith('Vec<'):return [target+' = '+incoming+'.clone()']
 if t in ['HashMap<String, String>','BTreeMap<String, String>']:
  return ['for key, item in &'+incoming+' { '+target+'[key.clone()] = item.clone() }']
 suffix=', host' if t in structs or t in external or t=='ProjectSettingsContent' or 'BTreeSet<RemoteProject>' in t or t.startswith('IndexMap<') else ''
 return [target+'.merge_from('+('' if incoming.endswith('.as_ref()') else '&')+incoming+suffix+')']
head=['// SPDX-License-Identifier: GPL-3.0-or-later','// Generated from pinned settings_content.rs; see generate_types.py.','module settingscontent','import modules.settings.themecontent','import modules.settings.languagecontent','']
types=head.copy(); codecs=head+['import json2','']; merges=['module settingscontent','']; enumcode=['module settingscontent','import json2','']
for name,enum in enums.items():
 members=enum['members'];ordered=sorted(members,key=lambda x:not x['default'])
 types+=['pub enum '+name+' {']+['\t'+vn(x['rust']) for x in ordered]+['}','']
 names=[(x['rust'].lower() if enum['rename_all']=='lowercase' else sn(x['rust']) if enum['rename_all']=='snake_case' else x['rust']) for x in members]
 enumcode+=['pub fn (value '+name+') serde_name() string { return match value {']+['\t.'+vn(x['rust'])+' { '+vs(w)+' }' for x,w in zip(members,names)]+['} }','pub fn (value '+name+') to_json() string { return json2.encode(value.serde_name()) }','pub fn '+sn(name)+'_from_json(source &string) !'+name+' {','\tname := string_from_json(source)!','\treturn match name {']+['\t\t'+vs(w)+' { '+name+'.'+vn(x['rust'])+' }' for x,w in zip(members,names)]+['\t\telse { return error('+vs('unknown '+name+' variant: ')+' + name) }','\t}','}','pub fn '+sn(name)+'_variants() []string { return ['+', '.join(vs(w) for w in names)+'] }','']
 if name=='BaseKeymapContent':enumcode+=['pub fn base_keymap_display_variants() []string { return [\'Zed\', \'VSCode\', \'JetBrains\', \'Sublime Text\', \'Atom\', \'TextMate\', \'Emacs\', \'Cursor\', \'None\'] }']
for name,info in structs.items():
 fields=info['fields'];fallible=info['fallible'];flat=any(f['flatten'] for f in fields)
 types+=['pub struct '+name+' implements IClone {','pub mut:']
 for f in fields:
  t=f['rust_type'];default=''
  if t.startswith('Box<'):default=' = boxed('+ty(t[4:-1])+'{})'
  if t in external:default=' = '+t+'{ value: external_default(.'+sn(t)+') }'
  types+=['\t'+c for c in f['comments']]+['\t'+f['name']+' '+ty(t)+default]
 types+=['}','']
 known=[f['json_name'] for f in fields if not f['flatten']]
 ns=sn(name)
 codecs+=['pub fn '+ns+'_from_json(source &string, host &SiblingCodecs) !'+name+' {','\tjson_validate(source)!','\tmut context := DecodeContext{}','\treturn decode_'+ns+'(source, host, mut context)','}','fn decode_'+ns+'(input &string, host &SiblingCodecs, mut context DecodeContext) !'+name+' {','\tknown := '+('['+', '.join(vs(x) for x in known)+']' if known else '[]string{}')]
 if flat:codecs+=['\tsource := normalize_json(input)!']
 else:
  minlen=max([i+1 for i,f in enumerate(fields) if not f['default'] and not f['rust_type'].startswith('Option<')]+[0])
  codecs+=['\tif input.trim_space().starts_with(\'[\') && json_array_spans(input, json_root_span(input)!)!.len < '+str(minlen)+' { return error(\'not enough positional struct fields\') }','\tsource := json_struct_text(input, &known)!']
 codecs+=['\tmembers := json_members(&source, json_root_span(&source)!)!']
 if not flat:codecs+=['\treject_known_duplicates(&members, &known)!']
 codecs+=['\tfields := raw_fields(&members)','\tmut result := '+name+'{}']
 for f in fields:
  n=f['name'];t=f['rust_type'];optional=t.startswith('Option<');inner=t[7:-1] if optional else t
  if f['flatten']:continue
  codecs+=['\tif span := fields['+vs(f['json_name'])+'] {','\t\traw := source[span.start..span.end]']
  if optional:codecs+=['\t\tif raw != \'null\' {']
  expr=decode(inner)
  if optional and fallible:
   codecs+=['\t\t\tmut accepted := true','\t\t\tparsed := '+expr[:-1]+' or {','\t\t\t\tif !context.recover { return error(err.msg()) }','\t\t\t\tcontext.issues << '+vs(f['json_name']+': ')+' + err.msg()','\t\t\t\taccepted = false','\t\t\t\t'+empty(inner),'\t\t\t}','\t\t\tif accepted { result.'+n+' = parsed }']
  else:codecs+=['\t\t\tresult.'+n+' = '+expr]
  if optional:codecs+=['\t\t}']
  end='\t}'
  if not optional and not f['default']:end+=' else { return error('+vs('missing field '+f['json_name'])+') }'
  codecs+=[end]
 if flat:
  codecs+=['\trest := object_without(&source, &members, &known)']
  for f in fields:
   if f['flatten']:codecs+=['\tresult.'+f['name']+' = '+decode(f['rust_type'],'&rest')]
 codecs+=['\treturn result','}','pub fn (value &'+name+') to_json(host &SiblingCodecs) string {','\tmut fields := []string{}']
 for f in fields:
  n=f['name'];t=f['rust_type'];optional=t.startswith('Option<');inner=t[7:-1] if optional else t;prefix=vs(json.dumps(f['json_name'])+':')
  if f['flatten']:
   codecs+=['\t'+n+'_text := '+encode(t,'value.'+n),'\tif '+n+'_text.len > 2 { fields << '+n+'_text[1..'+n+'_text.len - 1] }'];continue
  if optional:codecs+=['\tif item := value.'+n+' { fields << '+prefix+' + '+encode(inner,'item')+' }'+('' if fallible else ' else { fields << '+vs(json.dumps(f['json_name'])+':null')+' }')]
  else:codecs+=['\tfields << '+prefix+' + '+encode(t,'value.'+n)]
 codecs+=['\treturn \'{\' + fields.join(\',\') + \'}\'','}','']
 merges+=['pub fn (mut value '+name+') merge_from(other &'+name+', host &SiblingCodecs) {']
 for f in fields:
  n=f['name'];t=f['rust_type'];optional=t.startswith('Option<');inner=t[7:-1] if optional else t
  if optional:
   merges+=['\tif incoming := other.'+n+' {']
   if basic(inner):merges+=['\t\tvalue.'+n+' = incoming']
   elif inner=='String' or inner.startswith('Vec<'):merges+=['\t\tvalue.'+n+' = incoming.clone()']
   else:
    merges+=['\t\tif existing := value.'+n+' {','\t\t\tmut merged := existing.clone()']+['\t\t\t'+line for line in merge(inner,'merged','incoming')]+['\t\t\tvalue.'+n+' = merged','\t\t} else { value.'+n+' = incoming.clone() }']
   merges+=['\t}']
  else:merges+=['\t'+line for line in merge(t,'value.'+n,'other.'+n)]
 merges+=['}','']
arraytypes=sorted({f['rust_type'].removeprefix('Option<').removesuffix('>') for info in structs.values() for f in info['fields'] if False})
arraytypes=['String','SshConnection','WslConnection','DevContainerConnection','SshPortForwardOption']
for t in arraytypes:
 ns=sn(t);vt=ty(t)
 codecs+=['fn decode_'+ns+'_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]'+vt+' {','\tmut values := []'+vt+'{}','\tfor span in json_array_spans(source, json_root_span(source)!)! {','\t\traw := (*source)[span.start..span.end]','\t\tvalues << '+decode(t),'\t}','\treturn values','}','fn '+ns+'_array_to_json(values &[]'+vt+', host &SiblingCodecs) string {','\tmut result := []string{}','\tfor item in values { result << '+encode(t,'item')+' }','\treturn \'[\' + result.join(\',\') + \']\'','}']
stub=['module settingscontent','', 'pub enum ExternalKind {']+['\t'+sn(t) for t in ['ProjectSettingsContent']+external]+['}','']
for t in external:
 stub+=['pub struct '+t+' implements IClone { pub mut: value ExternalValue = external_default(.'+sn(t)+') }','fn decode_'+sn(t)+'(source &string, host &SiblingCodecs, mut context DecodeContext) !'+t+' {','\tdecoded := host.decode(.'+sn(t)+', source, context.recover)!','\tcontext.issues << decoded.issues.clone()','\treturn '+t+'{ value: decoded.value.clone() }','}','pub fn (value &'+t+') to_json(host &SiblingCodecs) string { return host.encode(&value.value) }','pub fn (mut value '+t+') merge_from(other &'+t+', host &SiblingCodecs) { value.value = host.merge(&value.value, &other.value) }','']
for filename,lines in [('types.v',types),('enum_json.v',enumcode),('struct_json.v',codecs),('merge.v',merges),('sibling_types.v',stub)]: (OUT/filename).write_text('\n'.join(lines)+'\n')
(OUT/'external_types.json').write_text(json.dumps(external,indent=2)+'\n')
print('Generated',len(structs),'structs,',len(enums),'enums,',len(external),'sibling contracts')

def field_schema(t):
 if t.startswith('Option<'):return {'anyOf':[field_schema(t[7:-1]),{'type':'null'}]}
 if t.startswith('Box<'):return field_schema(t[4:-1])
 if t.startswith('Vec<'):return {'type':'array','items':field_schema(t[4:-1])}
 if 'BTreeSet<RemoteProject>' in t:return {'type':'array','items':field_schema('RemoteProject'),'uniqueItems':True}
 if t.startswith('IndexMap<'):return {'type':'object','additionalProperties':field_schema('SettingsProfile')}
 if t in ['HashMap<String, String>','BTreeMap<String, String>','HashMap<String, Arc<str>>']:return {'type':'object','additionalProperties':{'type':'string'}}
 if t=='String':return {'type':'string'}
 if t=='bool':return {'type':'boolean'}
 if t in ['u16','u64','usize']:return {'type':'integer','minimum':0,'maximum':65535 if t=='u16' else 18446744073709551615}
 return {'$ref':'#/$defs/'+t}
defs={
 'PixelSetting':{'type':'number','format':'float'},'FeatureFlagsMap':{'type':'object','additionalProperties':{'type':'string'}},
 'AudioInputDeviceName':{'type':['string','null']},'AudioOutputDeviceName':{'type':['string','null']},
 'SaturatingBool':{'type':'boolean'},'DelayMs':{'type':'integer','minimum':0,'maximum':18446744073709551615},
 'SplicingVec':{'type':'array','items':{'type':'string'}}}
for name,e in enums.items():
 values=[(x['rust'].lower() if e['rename_all']=='lowercase' else sn(x['rust']) if e['rename_all']=='snake_case' else x['rust']) for x in e['members']]
 defs[name]={'type':'string','enum':values}
for name,info in structs.items():
 if name=='ExtensionsSettingsContent':continue
 props={};required=[];flat=[]
 for f in info['fields']:
  if f['flatten']:flat.append(field_schema(f['rust_type']));continue
  prop=field_schema(f['rust_type'])
  if f['comments']:prop['description']='\n'.join(x[3:].lstrip() for x in f['comments'])
  if f['default']:
   prop['default']='user' if f['rust_type']=='ProfileBase' else [] if ('Vec<' in f['rust_type'] or 'Set<' in f['rust_type']) else {}
  if not f['rust_type'].startswith('Option<') and not f['default']:required.append(f['json_name'])
  props[f['json_name']]=prop
 defs[name]={'type':'object','properties':props}
 if required:defs[name]['required']=required
 if flat:defs[name]['allOf']=flat
schema=['module settingscontent','', 'fn local_schema_definitions() string { return '+vs(json.dumps(defs,separators=(',',':')))+' }',
 'fn external_schema_names() []string { return ['+', '.join(vs(x) for x in external)+'] }',
 'fn external_schema_kinds() []ExternalKind { return ['+', '.join('ExternalKind.'+sn(x) for x in external)+'] }']
(OUT/'schema_fields.v').write_text('\n'.join(schema)+'\n')
