#!/usr/bin/env python3
"""Record/audit rank104's exact production functions and original/adapted comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/settings/src/keymap_file.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
MAP={29:['KeyBindingValidator.action_type_id'],30:['KeyBindingValidator.validate'],101:['KeymapSection.bindings'],117:['KeymapAction.str'],130:['keymap_action_schema_name'],136:['keymap_action_json_schema'],148:['unbind_target_schema_name'],152:['unbind_target_json_schema'],173:['parse'],180:['load_asset'],204:['load_asset_allow_partial_failure'],258:['load'],268:['KeymapFile.load_keymap','load_keymap_impl'],404:['load_keybinding'],414:['load_keybinding_action_value'],451:['load_unbinding'],494:['parse_action_value'],526:['build_keymap_action'],533:['build_keymap_action_value'],588:['action_schema_generator'],596:['generate_json_schema_for_registered_actions'],616:['generate_json_schema_from_inventory'],651:['get_action_schema_by_name'],668:['generate_json_schema'],675:['add_deprecation'],684:['add_deprecation_preferred_name'],688:['add_description'],867:['KeymapFile.sections'],871:['load_keymap_file','KeymapLoadTask.wait','wait_keymap_load'],885:['update_keybinding'],1126:['find_binding'],1174:['find_binding_in_entries'],1225:['action_value_matches_target'],1266:['BindingKind.key_path'],1281:['BindingLocation.is_only_entry_in_section'],1311:['KeybindUpdateOperation.generate_telemetry'],1353:['add_operation'],1367:['KeybindUpdateTarget.action_value'],1383:['KeybindUpdateTarget.keystrokes_unparsed'],1396:['KeybindUpdateTarget.telemetry_string'],1423:['KeybindSource.name'],1433:['KeybindSource.meta'],1443:['source_from_meta'],1455:['source_from'],1461:['meta_from'],1476:['build_sequence'],1505:['sequence_expected_array_error'],1514:['Action.sequence_action_name'],1518:['sequence_name_for_type'],1525:['Action.partial_eq'],1539:['Action.boxed_clone'],1548:['sequence_build'],1555:['sequence_action_json_schema'],1563:['sequence_deprecated_aliases'],1567:['sequence_deprecation_message'],1571:['sequence_documentation']}
MAP[1311] += ['operation_telemetry']
MAP[1353] += ['replace_operation', 'remove_operation', 'snapshot_update_target']
MAP[1367] += ['OwnedKeybindUpdateTarget.action_value', 'target_action_value']
MAP[1383] += ['OwnedKeybindUpdateTarget.keystrokes_unparsed', 'target_keystrokes_unparsed']
MAP[1396] += ['OwnedKeybindUpdateTarget.telemetry_string', 'target_telemetry_string']
OWNERSHIP='Owning JSON trees, action descriptors, bindings, schema generators and outputs move. Rust shared context predicates become sync.arc.Arc; validator and filesystem registries retain real Arc owners. KeybindUpdateTarget keeps named-lifetime borrows only for synchronous input. Returned KeybindUpdateOperation values own independent OwnedKeybindUpdateTarget snapshots of all context/name/argument strings and nested keystrokes, because inline borrowed aggregate constructors did not retain source-owner loans on the compiler. Explicit operation clone deep-clones those targets; update consumes the operation. BindingLocation owns its returned key string instead of a projection into a parsed-keymap array. parse_action_value returns a copyable shape selector while private name/input borrows stay bounded by their caller-owned JSON. Non-consuming methods use &; mutation uses mut. Formatting and consumed operation bodies use ordinary helper functions for ownership cleanup. Independent snapshots use explicit clone/IClone. No compiler modifications, unsafe blocks or ownership suppressions.'

DERIVE_ADAPTATIONS={
58: 'KeymapFile owns its ordered section array with IClone deep cloning. parse supplies transparent-array deserialization; KeymapFile{} supplies the empty default; root_keymap_schema supplies the array schema; V compiler-generated str supplies diagnostic formatting.',
63: 'KeymapSection owns context, ordered binding/unbinding entries and unrecognized field names; IClone deep-clones these fields. parse supplies typed permissive deserialization and explicit defaults, and root_keymap_schema supplies its field schema. V compiler-generated str supplies diagnostic formatting.',
112: 'KeymapAction owns its JsonValue and IClone deep-clones the recursive tree. parse supplies transparent action-value decoding, the default JsonValue is null, and the explicit str implementation preserves the source Display behavior. V diagnostic formatting replaces derived Debug.',
143: 'UnbindTargetAction owns its JsonValue and IClone deep-clones the recursive tree. parse supplies transparent value decoding, the default JsonValue is null, and V compiler-generated str supplies diagnostic formatting.',
157: 'KeymapFileLoadResult uses a LoadStatus discriminant plus owned bindings/error fields. V compiler-generated str supplies diagnostic formatting of the represented result.',
1259: 'BindingKind is a scalar V enum and retains ordinary value copying. Its key_path method preserves the binding/unbind distinction without retaining storage.',
1291: 'KeybindUpdateOperation owns every stored target snapshot. Its explicit clone method deep-clones source, target and from, preserving kind, presence bits and keybind source. V compiler-generated str supplies diagnostic formatting. This replaces the unsafe returned borrowed aggregate, whose inline construction failed to retain input loans on the compiler observed during validation.',
1358: 'KeybindUpdateTarget keeps named-lifetime reference fields for synchronous reads; named target bindings retain compiler-checked source loans. Operation constructors call snapshot_update_target to copy all strings and deep-clone the keystroke array into OwnedKeybindUpdateTarget. Stored snapshots implement IClone. V compiler-generated str supplies diagnostic formatting.',
1407: 'KeybindSource is a scalar V enum in the Rust declaration/discriminant order, so copying and scalar equality/order use V enum semantics. Operation storage explicitly initializes its source field to .defaults, corresponding to the source default variant. name/meta/source_from_meta preserve the named and numeric mappings; V compiler-generated str supplies diagnostic formatting.',
}

def write(suffix,obj):
 (repo_path(ROOT, Path("docs") / (f'keymap_file_{suffix}.json'))).write_text(json.dumps(obj,indent=2,ensure_ascii=False)+'\n')

def record(path):
 raw=path.read_bytes()
 assert len(raw)==100134 and raw.count(b'\n')==2805
 blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
 inv=inventory(path,True,True,True,True); inv['file']=SOURCE
 assert len(inv['functions'])==58 and len(inv['comments'])==98
 assert sum(not f['test_only'] and not f.get('declaration_only',False) for f in inv['functions'])==54
 found=declarations('keymapfile')
 def targets(symbols):
  assert all(s in found for s in symbols),[s for s in symbols if s not in found]
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 def mapping_for_line(line):
  containing=[f for f in inv['functions'] if not f['test_only'] and f['source_line']<=line<=f['end_line']]
  if containing:return MAP[min(containing,key=lambda f:f['end_line']-f['source_line'])['source_line']]
  if line<47:return ['register_validators']
  if line==1473:return ['sequence_registration']
  if line<=97:return ['parse']
  if line<=111:return ['KeymapAction.str']
  if 1292<=line<=1308:return ['replace_operation']
  if 1466<=line<=1474:return ['build_sequence']
  before=[f for f in inv['functions'] if not f['test_only'] and f['source_line']<=line]
  return MAP[before[-1]['source_line']] if before else ['parse']
 functions=[]
 for f in inv['functions']:
  row={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
  if f['test_only']:row.update(status='excluded_test',v_symbols=[],v_files=[])
  else:row.update(status='translated',**targets(MAP[f['source_line']]))
  functions.append(row)
 production=''.join(raw.decode().splitlines(keepends=True)[:1578]);masked,_=mask_rust(production)
 line_at=lambda pos:masked[:pos].count('\n')+1
 macros=[];closures=[];derives=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=line_at(m.start())
  if any(f['test_only'] and f['source_line']<=line<=f['end_line'] for f in inv['functions']):continue
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**targets(mapping_for_line(line))})
 for line,start,end in closure_sites(masked):
  if any(f['test_only'] and f['source_line']<=line<=f['end_line'] for f in inv['functions']):continue
  closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':OWNERSHIP,**targets(mapping_for_line(line))})
 for m in re.finditer(r'#\[derive\(([^]]*)\)\]',masked):
  line=line_at(m.start())
  symbols=mapping_for_line(line)
  if line==1291:symbols=['add_operation','replace_operation','remove_operation','snapshot_update_target','KeybindUpdateOperation.clone','clone_update_operation']
  derives.append({'source_line':line,'rust_derives':[trait.strip() for trait in m[1].split(',')],'status':'translated','adaptation':DERIVE_ADAPTATIONS[line],**targets(symbols)})
 async_functions=[]
 for m in re.finditer(r'\basync\s+fn\s+(\w+)',masked):
  line=line_at(m.start())
  matches=[function for function in functions if function['source_line']==line]
  assert len(matches)==1,(line,matches)
  row=dict(matches[0]);row['ownership']=OWNERSHIP
  assert row['rust_name']==m[1]
  async_functions.append(row)
 assert [entry['source_line'] for entry in async_functions]==[871]
 assert not re.search(r'\basync\s+(?:move\s+)?(?:\{|\|)',masked)
 write('source_inventory',inv)
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'keymapfile','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],'async_closures':[],'async_functions':async_functions,'ownership_adaptations':OWNERSHIP,'integration_boundaries':['GPUI action building, validation and keybinding/keystroke/predicate platform semantics','SettingsAssets and filesystem loading','settings_json comment-preserving replace/append primitives','settings_content ActionName schema generation; registered action schemas include resolved definition data']})
 for file in (ROOT/'modules/settings/keymapfile').glob('*.v'):
  if file.name=='source_comments.v':continue
  text=re.sub(r'^// BEGIN keymap_file adapted L\d+\n.*?^// END keymap_file adapted\n','',file.read_text(),flags=re.M|re.S)
  file.write_text(text)
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module keymapfile',''];comments=[]
 replacements={'`KeymapFile::generate_json_schema`':'`generate_json_schema`','`JsonSchema` impl':'V schema builder','`#[serde(deny_unknown_fields)]`':'the native action schema validation hook','`keystroke.unparse(os)`':'`Host.unparse_keystroke(&stroke, os)`','`keystroke.inner.unparse(os)`':'an inner-only keystroke formatter','`App`':'the borrowed `Host`','deriving `Action`':'the native action registration schema','`Spanned` types':'source span wrappers','`serde_spanned`':'the Rust serde_spanned adapter','`json_spanned_>value`':'the Rust JSON span adapter','Serde should really have builtin support for this.':'The V diagnostic contract likewise keeps validation separate from span-aware decoding.'}
 for i,c in enumerate(inv['comments'],1):
  line=c['line'];marker=f'keymap_file.rs:L{line}:C{i:03d}'
  ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
  symbol=mapping_for_line(line)[0]; filename=found[symbol]
  adapted=re.sub(r'^\s*//[/!]?\s?','',c['text'])
  for a,b in replacements.items():adapted=adapted.replace(a,b)
  if line==49:adapted='The source schemars-0.8 generator rendered newlines as plain text; keep schema descriptions as a single string (see'
  if line==53:adapted='Source TODO retained: once the native schemars generator supports newlines, richer descriptions can be supplied;'
  if line==54:adapted='the source tracking issue is https://github.com/GREsau/schemars/issues/112.'
  block=f'// BEGIN keymap_file adapted L{line}\n'+('// '+adapted).rstrip()+'\n// END keymap_file adapted\n'
  target=repo_path(ROOT, filename); value=target.read_text();name=symbol.split('.')[-1]
  rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'(?:\[[^\n]*?\])?\('
  matches=list(re.finditer(rx,value,re.M))
  if '.' in symbol:
   owner=symbol.split('.')[0];matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(owner)+r'(?:\[[^\n]*?\])?\)',m[0])]
  assert matches,(line,symbol)
  pos=matches[0].start();target.write_text(value[:pos]+block+value[pos:])
  comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'keymapfile/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':[symbol]})
 (ROOT/'modules/settings/keymapfile/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 write('upstream',{'rank':104,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':blob,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],'production_sections':inv['production_sections'],'production_functions':54,'interface_declarations':2,'production_comments':98,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':0,'async_closures':0,'async_functions':len(async_functions),'excluded_test_helpers':2,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/settings/Cargo.toml'})
 assert check('keymapfile','keymap_file_translation_map.json','keymap_file_source_inventory.json',56)
 print(f'Rank104: 54 function bodies, 2 interface declarations, 98 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, 0 async blocks, 0 async closures and {len(async_functions)} async function recorded.')
if __name__=='__main__':record(Path(sys.argv[1]))
