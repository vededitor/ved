#!/usr/bin/env python3
"""Expand data/serde/merge/schema declarations from the pinned theme.rs source.

Handwritten source-local behavior is in values.v and names.v. This generator is
limited to declarative fields, enum values and derives; it does not invent logic.
"""
from pathlib import Path
import json,re
ROOT=next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file())
s=(ROOT/'build/top400_batch10/source/crates/settings_content/src/theme.rs').read_text()
def vs(x):return "'"+x.replace('\\','\\\\').replace("'","\\'").replace('$','\\$').replace('\n','\\n')+"'"
def sn(x):return re.sub(r'(?<!^)(?=[A-Z])','_',x).lower()
def ty(t):
 if t.startswith('Option<'):return '?'+ty(t[7:-1])
 if t.startswith('Vec<'):return '[]'+ty(t[4:-1])
 if t.startswith('HashMap<'):return 'map[string]ThemeStyleContent'
 if t.startswith('IndexMap<'):return 'SyntaxStyles'
 return t
names=['ThemeSettingsContent','ThemeStyleContent','PlayerColorContent','ThemeColorsContent','HighlightStyleContent','StatusColorsContent']
# The pinned with_fallible_options macro adds default, skip_serializing_if
# and fallible deserialization to every Option field in these source structs.
fallible_structs={'ThemeSettingsContent','ThemeStyleContent','ThemeColorsContent','StatusColorsContent'}
structs={}
for name in names:
 body=re.search(r'pub struct '+name+r'\s*\{(.*?)\n\}',s,re.S)[1];fields=[];pos=0
 for m in re.finditer(r'pub (\w+): (.*),',body):
  name0,t=m[1:3] if False else (m[1],m[2]); prefix=body[pos:m.start()];pos=m.end();rename=re.search(r'#\[serde\(rename = "([^"]+)"',prefix)
  fields.append(dict(name=name0,json_name=rename[1] if rename else name0,type=ty(t),comments=re.findall(r'^\s*(///[^\n]*)',prefix,re.M),skip='skip_serializing)' in prefix,skip_none='skip_serializing_if' in prefix or (name in fallible_structs and t.startswith('Option<')),lenient='treat_error_as_none' in prefix,flatten='flatten' in prefix,raw_type=t))
 structs[name]=fields
out=['// SPDX-License-Identifier: GPL-3.0-or-later','// Generated field/derive expansion from pinned theme.rs; see generate_types.py.','module themecontent','']
for name,fields in structs.items():
 out+=['pub struct '+name+' implements IClone {','pub mut:']
 for f in fields:out+=['\t'+c for c in f['comments']]+['\t'+f['name']+' '+f['type']]
 out+=['}','']
(Path(__file__).resolve().with_name('types.v')).write_text('\n'.join(out))
# Codec fragments invoke explicit converters, keeping optional recovery and field aliases.
def dec(t):
 return {'FontFeaturesContent':'font_features_from_json','ThemeColor':'theme_color_from_json','FontWeightContent':'font_weight_from_json','FontSize':'font_size_from_json','CodeFade':'code_fade_from_json','[]FontFamilyName':'font_family_array_from_json','[]AccentContent':'accents_from_json','[]PlayerColorContent':'players_from_json','SyntaxStyles':'syntax_styles_from_json','map[string]ThemeStyleContent':'theme_style_map_from_json'}.get(t,sn(t)+'_from_json')
def enc(t,expr):
 if t=='[]FontFamilyName':return 'font_family_array_to_json(&'+expr+')'
 if t=='[]AccentContent':return 'accents_to_json(&'+expr+')'
 if t=='[]PlayerColorContent':return 'players_to_json(&'+expr+')'
 if t=='map[string]ThemeStyleContent':return 'theme_style_map_to_json(&'+expr+')'
 return expr+'.to_json()'
codec=['module themecontent','']
merge=['module themecontent','']
schema=['module themecontent','']
for name,fields in structs.items():
 name_sn=sn(name);fallible=name in fallible_structs
 known=[f['json_name'] for f in fields if not f['flatten']]
 codec+=['pub fn '+name_sn+'_from_json(source &string) !'+name+' {','\tmut context := ParseContext{}','\tjson_validate(source)!','\treturn decode_'+name_sn+'(source, mut context)','}','pub fn '+name_sn+'_from_json_recover(source &string) !ParseResult['+name+'] {','\tmut context := ParseContext{recover: true}','\tjson_validate(source)!','\tvalue := decode_'+name_sn+'(source, mut context)!','\treturn ParseResult['+name+']{value:value, issues:context.issues}','}','fn decode_'+name_sn+'(source &string, mut context ParseContext) !'+name+' {','\tknown := ['+', '.join(vs(x) for x in known)+']','\tmembers := json_members(source, json_root_span(source)!)!','\treject_known_duplicates(&members, &known)!','\tfields := raw_fields(source, &members)','\tmut result := '+name+'{}']
 for f in fields:
  n=f['name'];t=f['type'];isopt=t.startswith('?');t=t.lstrip('?')
  if f['flatten']:
   codec+=['\tresult.'+n+' = decode_'+sn(t)+'(source, mut context)!'];continue
  expr=dec(t)+'(&raw_text)'
  if t in structs:expr='decode_'+sn(t)+'(&raw_text, mut context)'
  codec+=['\tif raw := fields['+vs(f['json_name'])+'] {','\t\traw_text := (*source)[raw.start..raw.end]']
  if isopt:codec+=['\t\tif raw_text != \'null\' {']
  if f['lenient']:codec+=['\t\t\tresult.'+n+' = treat_error_as_none['+t+'](&raw_text, '+dec(t)+')']
  elif isopt and fallible:
   codec+=['\t\t\tmut accepted := true','\t\t\tdecoded := '+expr+' or {','\t\t\t\tif !context.recover { return error(err.msg()) }','\t\t\t\tcontext.issues << '+vs(f['json_name']+': ')+' + err.msg()','\t\t\t\taccepted = false','\t\t\t\t'+ ('[]FontFamilyName{}' if t=='[]FontFamilyName' else {'ThemeSelection':'default_theme_selection()','IconThemeSelection':"icon_theme_static(icon_theme_name(''))",'FontFamilyName':"font_family_name('')",'UiDensity':'UiDensity.default_','WindowBackgroundContent':'WindowBackgroundContent.opaque'}.get(t,t+'{}')),'\t\t\t}','\t\t\tif accepted { result.'+n+' = decoded }']
  else:codec+=['\t\t\tresult.'+n+' = '+expr+'!']
  if isopt:codec+=['\t\t}']
  codec+=['\t}']
 codec+=['\treturn result','}','pub fn (value &'+name+') to_json() string {','\tmut fields := []string{}']
 for f in fields:
  n=f['name'];t=f['type'];opt=t.startswith('?');t=t.lstrip('?')
  if f['skip']:continue
  if f['flatten']:
   codec+=['\t'+n+'_text := value.'+n+'.to_json()','\tif '+n+'_text.len > 2 { fields << '+n+'_text[1..'+n+'_text.len - 1] }'];continue
  prefix=vs(json.dumps(f['json_name'])+':')
  if opt:
   codec+=['\tif field := value.'+n+' { fields << '+prefix+' + '+enc(t,'field')+' }'+('' if f['skip_none'] else ' else { fields << '+vs(json.dumps(f['json_name'])+':null')+' }')]
  else:codec+=['\tfields << '+prefix+' + '+enc(t,'value.'+n)]
 codec+=['\treturn \'{\' + fields.join(\',\') + \'}\'','}','']
 merge+=['pub fn (mut value '+name+') merge_from(other &'+name+') {']
 for f in fields:
  n=f['name'];t=f['type'];opt=t.startswith('?');t=t.lstrip('?');scalar=t in ['FontSize','CodeFade','FontWeightContent','UiDensity','BufferLineHeight','FontStyleContent','WindowBackgroundContent']
  if opt:
   merge+=['\tif incoming := other.'+n+' {']
   if scalar:merge+=['\t\tvalue.'+n+' = incoming']
   elif t in structs or t=='FontFeaturesContent':merge+=['\t\tif current := value.'+n+' { mut merged := current.clone(); merged.merge_from(&incoming); value.'+n+' = merged } else { value.'+n+' = incoming.clone() }']
   else:merge+=['\t\tvalue.'+n+' = incoming.clone()']
   merge+=['\t}']
  elif t.startswith('[]'):merge+=['\tvalue.'+n+' = other.'+n+'.clone()']
  elif t=='map[string]ThemeStyleContent':merge+=['\tfor key, incoming in &other.'+n+' {','\t\tif current := value.'+n+'[key] { mut merged:=current.clone(); merged.merge_from(incoming); value.'+n+'[key.clone()]=merged } else { value.'+n+'[key.clone()]=incoming.clone() }','\t}']
  else:merge+=['\tvalue.'+n+'.merge_from(&other.'+n+')']
 merge+=['}','']
 props={}
 for f in fields:
  if f['flatten'] or f['skip']:continue
  t=f['type'];prop={'$ref':'#/$defs/'+t.lstrip('?').removeprefix('[]')}
  if t.startswith('?'):prop={'anyOf':[prop,{'type':'null'}],'default':None}
  if f['comments']:prop['description']='\n'.join(c.removeprefix('///').lstrip() for c in f['comments'])
  props[f['json_name']]=prop
 doc={'type':'object','title':name,'properties':props}
 schema+=['pub fn '+name_sn+'_json_schema() string { return '+vs(json.dumps(doc,separators=(',',':')))+' }','']
(Path(__file__).resolve().with_name('struct_json.v')).write_text('\n'.join(codec))
(Path(__file__).resolve().with_name('merge.v')).write_text('\n'.join(merge))
(Path(__file__).resolve().with_name('schema.v')).write_text('\n'.join(schema))
(Path(__file__).resolve().with_name('field_metadata.json')).write_text(json.dumps(structs,indent=2)+'\n')
# Complete self-contained JSON-schema definitions, including flattened members.
def scalar_schema(t):
 if t.startswith('[]'):return {'type':'array','items':scalar_schema(t[2:])}
 if t=='map[string]ThemeStyleContent':return {'type':'object','additionalProperties':{'$ref':'#/$defs/ThemeStyleContent'}}
 return {'$ref':'#/$defs/'+t}
defs={
 'ThemeColor':{'type':'string','pattern':'^#([0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$','format':'color'},
 'FontFeaturesContent':{'type':'object','patternProperties':{'[0-9a-zA-Z]{4}$':{'type':['boolean','integer'],'minimum':0,'multipleOf':1}},'additionalProperties':False},
 'FontSize':{'type':'number','format':'float'},'CodeFade':{'type':'number','format':'float'},
 'FontWeightContent':{'type':'number','minimum':100,'maximum':900,'default':400,'description':'Font weight value between 100 (thin) and 900 (black)'},
 'FontFamilyName':{'type':'string'},'ThemeName':{'type':'string'},'IconThemeName':{'type':'string'},
 'ThemeAppearanceMode':{'type':'string','enum':['light','dark','system'],'default':'system'},
 'UiDensity':{'type':'string','enum':['compact','default','comfortable'],'default':'default'},
 'FontStyleContent':{'type':'string','enum':['normal','italic','oblique']},
 'WindowBackgroundContent':{'type':'string','enum':['opaque','transparent','blurred','mica_backdrop','mica_alt_backdrop']},
 'BufferLineHeight':{'oneOf':[{'type':'string','enum':['comfortable','standard']},{'type':'object','properties':{'custom':{'type':'number','format':'float'}},'required':['custom'],'additionalProperties':False}]},
 'AccentContent':{'anyOf':[{'$ref':'#/$defs/ThemeColor'},{'type':'null'}]},
 'SyntaxStyles':{'type':'object','additionalProperties':{'$ref':'#/$defs/HighlightStyleContent'}}}
for name in ['ThemeSelection','IconThemeSelection']:
 defs[name]={'anyOf':[{'type':'string'},{'type':'object','properties':{'mode':{'$ref':'#/$defs/ThemeAppearanceMode','default':'system'},'light':{'type':'string'},'dark':{'type':'string'}},'required':['light','dark']}]}
for name,fields in structs.items():
 props={}
 for f in fields:
  if f['flatten'] or f['skip']:continue
  t=f['type'];prop=scalar_schema(t.lstrip('?'))
  if t.startswith('?'):prop={'anyOf':[prop,{'type':'null'}],'default':None}
  if f['comments']:prop['description']='\n'.join(c.removeprefix('///').lstrip() for c in f['comments'])
  if f['name'] in ['ui_font_features','buffer_font_features']:prop['default']={}
  if f['name']=='ui_font_fallbacks':prop['default']=[]
  if f['name'] in ['ui_font_fallbacks','buffer_font_fallbacks']:prop['uniqueItems']=True
  if f['name'] in ['ui_font_weight','buffer_font_weight']:prop['default']=400
  if f['name']=='unnecessary_code_fade':prop.update(minimum=0,maximum=0.9)
  props[f['json_name']]=prop
 defs[name]={'type':'object','title':name,'properties':props}
for group in ['ThemeColorsContent','StatusColorsContent']:defs['ThemeStyleContent']['properties'].update(defs[group]['properties'])
schema=['module themecontent','import json2','', 'fn schema_definitions() string { return '+vs(json.dumps(defs,separators=(',',':')))+' }','pub fn schema_document(name &string) string { return \'{"$ref":\' + json2.encode(\'#/$defs/\' + *name) + \',"$defs":\' + schema_definitions() + \'}\' }']
for name in structs:schema+=['pub fn '+sn(name)+'_json_schema() string { name := '+vs(name)+'; return schema_document(&name) }']
(Path(__file__).resolve().with_name('schema.v')).write_text('\n'.join(schema)+'\n')
