#!/usr/bin/env python3
"""Record/audit rank106's production logic and original/adapted comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/editor/src/edit_prediction.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
EXTRAS={152:['set_provider_impl','provider_changed'],231:['refresh_impl'],295:['update_settings_impl'],325:['enabled_at_cursor_impl'],356:['accept_partial_impl','partial_insertion_text'],627:['provider_handle_impl'],631:['preview_keystroke_impl'],647:['keybind_display_impl'],727:['discard_impl'],748:['take_active_impl'],767:['update_preview_impl'],813:['update_visible_impl'],1215:['Editor.render_compact_cursor_popover','cursor_keycell'],1429:['accept_keystroke_impl'],1457:['modifiers_held_impl'],1492:['cursor_prefers_preview_impl'],1539:['disabled_scope_impl','scope_disabled'],1560:['settings_at_impl','consume_prediction_settings'],1602:['enabled_buffer_impl','consume_file_enabled'],1626:['report_event_impl'],1663:['OpenEditorTask.wait','wait_open_editor'],2381:['first_line_preview']}
FREE_LINES={3,128,1229,1663,2359,2365,2390,2559,2586}
OWNERSHIP='Editor and native resources move. Rust Arc<str> and shared providers/snapshots map to sync.arc.Arc, observer targets to Weak, and delayed open tasks retain an owning workspace/native future. Borrowed reads use & and mutations use mut. Independent snapshot/render trees use IClone; native style and immutable display-snapshot owners remain retained in deferred plans. The provider accessor returns a fresh owning ?Arc, never a projected/borrowed array. Scope-setting results are consumed in free helpers so their resource owners are destroyed on every return. No unsafe, manualfree, compiler patches or ownership suppressions.'

def write(suffix,obj):
 (repo_path(ROOT, Path("docs") / (f'editor_edit_prediction_{suffix}.json'))).write_text(json.dumps(obj,indent=2,ensure_ascii=False)+'\n')

def record(path):
 raw=path.read_bytes();assert len(raw)==98523 and raw.count(b'\n')==2612
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==61 and len(inv['comments'])==26
 assert sum(not f['test_only'] for f in inv['functions'])==60
 found=declarations('editoreditprediction');mapping={}
 for f in inv['functions']:
  if f['test_only']:continue
  line=f['source_line'];name=f['rust_name']
  if line==2528:symbol='render_missing_edit_prediction_keybinding_tooltip'
  elif line in FREE_LINES:symbol=name
  elif line in (102,109):symbol='PredictionPreview.'+name
  else:symbol='Editor.'+name
  mapping[line]=[symbol]+EXTRAS.get(line,[])
 def targets(symbols):
  assert all(s in found for s in symbols),[s for s in symbols if s not in found]
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 def source_targets(line):
  containing=[f for f in inv['functions'] if not f['test_only'] and f['source_line']<=line<=f['end_line']]
  if containing:return mapping[min(containing,key=lambda f:f['end_line']-f['source_line'])['source_line']]
  if line<102:return ['Editor.accept_partial_edit_prediction'] if line<68 else ['PredictionPreview.released_too_fast']
  previous=[f for f in inv['functions'] if not f['test_only'] and f['source_line']<=line]
  return mapping[previous[-1]['source_line']]
 def test_only(line):return any(f['test_only'] and f['source_line']<=line<=f['end_line'] for f in inv['functions'])
 functions=[]
 for f in inv['functions']:
  row={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
  row.update(status='excluded_test',v_symbols=[],v_files=[]) if f['test_only'] else row.update(status='translated',**targets(mapping[f['source_line']]))
  functions.append(row)
 production=raw.decode();masked,_=mask_rust(production);line_at=lambda pos:masked[:pos].count('\n')+1
 macros=[];closures=[];derives=[];async_blocks=[];async_closures=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=line_at(m.start())
  if not test_only(line):macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**targets(source_targets(line))})
 for line,start,end in closure_sites(masked):
  if not test_only(line):closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':OWNERSHIP,**targets(source_targets(line))})
 for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
  line=line_at(m.start());derives.append({'source_line':line,'status':'translated','adaptation':'V Copy for scalar selections, anchors, modes and settings; IClone for owning predictions, styles and render trees; enum defaults preserve source initial states. GPUI events/actions remain typed adapter boundaries.',**targets(source_targets(line))})
 for m in re.finditer(r'\basync\s+move\s*\|',masked):
  line=line_at(m.start());async_closures.append({'source_line':line,'status':'translated','adaptation':'OpenEditorTask owns its native future and workspace Arc. wait consumes the task and executes the awaited Editor navigation continuation; cancellation drops native work. detach_task transfers ownership to the native foreground executor.',**targets(source_targets(line))})
 write('source_inventory',inv)
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'editoreditprediction','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':async_blocks,'async_closures':async_closures,'ownership_adaptations':OWNERSHIP,'integration_boundaries':['CRDT/multibuffer anchor resolution, Editor and Buffer mutation, transactions, selection-history snapshots','Provider, settings, GPUI subscription/context/action bindings and telemetry primitives','Native window/paint/font measurement and retained deferred draw commands','Workspace/project path lookup, native Path Debug formatting and open/navigation task scheduling','Unicode Alphabetic and White_Space properties']})
 for file in (ROOT/'modules/editor/editoreditprediction').glob('*.v'):
  if file.name=='source_comments.v' or file.name.endswith('_test.v'):continue
  text=re.sub(r'^// BEGIN editor_edit_prediction adapted L\d+\n.*?^// END editor_edit_prediction adapted\n','',file.read_text(),flags=re.M|re.S)
  file.write_text(text)
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module editoreditprediction',''];comments=[]
 type_targets={24:'Edit',26:'PredictedCursor',27:'PredictedCursor',28:'PredictedCursor',34:'PredictionKind',39:'PredictionKind',68:'PredictionPreview',70:'PredictionPreview'}
 for i,c in enumerate(inv['comments'],1):
  line=c['line'];marker=f'edit_prediction.rs:L{line}:C{i:03d}'
  ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
  symbols=source_targets(line);symbol=symbols[-1] if line in (400,449,450,467,469,829) else symbols[0]
  if line in (400,449,450,467,469):symbol='accept_partial_impl'
  if line==829:symbol='update_visible_impl'
  filename='editoreditprediction/types.v' if line in type_targets else found[symbol]
  adapted=re.sub(r'^\s*//[/!]?\s?','',c['text'])
  adapted=adapted.replace('language::Anchor','the native buffer Anchor identity').replace('`when_holding_modifier`','`preview_requires_modifier`')
  if line==68:adapted='Inactive preview: the modifier is not pressed.'
  if line==70:adapted='Active preview: the modifier is pressed.'
  if line==2146:adapted='Return no popover because the consumed draw plan has already been scheduled by RenderHost.defer_draw.'
  block=f'// BEGIN editor_edit_prediction adapted L{line}\n'+('// '+adapted).rstrip()+'\n// END editor_edit_prediction adapted\n'
  target=repo_path(ROOT, filename);value=target.read_text()
  if line in type_targets:
   rx=r'^pub (?:struct|enum) '+type_targets[line]+r'\b';matches=list(re.finditer(rx,value,re.M))
  else:
   name=symbol.split('.')[-1];rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'(?:\[[^\n]*?\])?\(';matches=list(re.finditer(rx,value,re.M))
   if '.' in symbol:
    owner=symbol.split('.')[0];matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(owner)+r'(?:\[[^\n]*?\])?\)',m[0])]
  assert matches,(line,symbol)
  pos=matches[0].start();target.write_text(value[:pos]+block+value[pos:])
  comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'editoreditprediction/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':symbols})
 (ROOT/'modules/editor/editoreditprediction/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 write('upstream',{'rank':106,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],'production_sections':inv['production_sections'],'production_functions':60,'interface_declarations':0,'production_comments':26,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'async_blocks':len(async_blocks),'async_closures':len(async_closures),'excluded_test_helpers':1,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/editor/Cargo.toml','supplementary_sources':[{'path':'crates/language/src/buffer.rs','git_blob':'ff49ade0827a1560a3f8e450ae1c8bf90d07e7e9','symbol':'HighlightedText::first_line_preview','lines':[664,700]},{'path':'crates/edit_prediction_types/src/edit_prediction_types.rs','git_blob':'ec782018c0bfa016cf1b720746389c3ca8112746','symbol':'default provider icons'},{'path':'crates/gpui/src/color.rs','git_blob':'3bd893f99357051e1936f52e22c4c40d6dd24887','symbol':'Hsla::opacity'},{'path':'crates/multi_buffer/src/multi_buffer.rs','git_blob':'00653888e45ce45a3513884a52ff8afac0543310','symbol':'DEFAULT_TITLE'}]})
 assert check('editoreditprediction','editor_edit_prediction_translation_map.json','editor_edit_prediction_source_inventory.json',60)
 print(f'Rank106: 60 production bodies, 26 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives and {len(async_closures)} async closure recorded.')

if __name__=='__main__':record(Path(sys.argv[1]))
