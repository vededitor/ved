#!/usr/bin/env python3
"""Record rank 81's pinned production implementation and comment provenance."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/agent_ui/src/completion_provider.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
BLOB='2f5ecb7d424ce18fc362e75933d0e6501e221df9'
MAP={
58:['AgentContextSource.read_selection'],83:['context_from_focused'],111:['context_from_active'],125:['AgentContextSource.exists'],134:['terminal_panel_dock_is_open'],149:['PromptContextEntry.keyword'],174:['PromptContextAction.keyword'],180:['PromptContextAction.label'],186:['PromptContextAction.icon'],205:['PromptLocalCommand.keyword'],212:['PromptLocalCommand.label'],219:['PromptLocalCommand.description'],230:['PromptLocalCommand.icon'],241:['parse_context_type'],256:['PromptContextType.keyword'],268:['PromptContextType.label'],280:['PromptContextType.icon'],310:['Match.score'],335:['session_title'],352:['skill_completion_icon_path'],364:['skill_completion_icon_color'],368:['skill_completion_documentation'],388:['AvailableCommand.category_order'],396:['AvailableCommand.group'],418:['SlashCompletionCandidate.name'],427:['slash_completion_group_key'],439:['group_by_relevance'],452:['Delegate.supports_context'],455:['Delegate.supported_modes'],456:['Delegate.supports_images'],458:['Delegate.available_commands'],459:['Delegate.available_skills'],463:['Delegate.available_local_commands'],467:['Delegate.run_local_command'],469:['Delegate.confirm_command'],471:['Delegate.slash_autocomplete_invoked'],486:['new_provider'],500:['PromptCompletionProvider.completion_for_entry'],543:['PromptCompletionProvider.completion_for_thread'],594:['PromptCompletionProvider.completion_for_skill'],643:['PromptCompletionProvider.completion_for_path'],711:['PromptCompletionProvider.completion_for_symbol'],778:['PromptCompletionProvider.completion_for_fetch'],820:['PromptCompletionProvider.completion_for_action'],869:['PromptCompletionProvider.completion_for_diagnostics'],923:['PromptCompletionProvider.build_diagnostics_completion'],968:['PromptCompletionProvider.build_branch_diff_completion'],1011:['PromptCompletionProvider.search_slash_commands','SearchTask.poll'],1071:['PromptCompletionProvider.fetch_branch_diff_match','NativeTask.branch'],1092:['PromptCompletionProvider.search_mentions','SearchTask.poll_mixed'],1276:['PromptCompletionProvider.recent_context_picker_entries'],1359:['PromptCompletionProvider.available_context_picker_entries'],1413:['PromptCompletionProvider.completions','CompletionTask.poll','CompletionTask.slash_completion','CompletionTask.match_completion','label_max_chars'],1892:['PromptCompletionProvider.is_completion_trigger'],1929:['PromptCompletionProvider.sort_completions'],1933:['PromptCompletionProvider.filter_completions'],1938:['confirm_completion_callback','Confirm.invoke','Deferred.run'],1988:['PromptCompletion.source_range'],1995:['parse_prompt'],2019:['parse_slash_command'],2078:['parse_mention'],2158:['diagnostics_label'],2196:['diagnostics_submenu_label'],2223:['diagnostics_crease_label'],2231:['pluralize'],2239:['search_files','SearchTask.poll'],2344:['search_symbols','SearchTask.poll_symbols_search','symbol_match_before','symbol_query'],2425:['collect_session_matches'],2447:['filter_sessions_by_query'],2462:['filter_sessions','SearchTask.poll'],2494:['search_skills','SearchTask.poll'],2536:['extract_file_name_and_directory'],2557:['build_slash_command_label'],2564:['build_slash_item_label'],2592:['build_code_label_for_path'],2624:['terminal_view_selection'],2635:['editor_selection_ranges'],2706:['completion_text_for_editor_selections','Deferred.run'],2761:['completion_text_for_terminal_selections','Deferred.run','rust_line_count']}

def write(suffix,value):
 (repo_path(ROOT, Path("docs") / (f'completion_provider_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def record(path):
 raw=path.read_bytes();blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
 assert blob==BLOB,(blob,BLOB)
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==79 and len(inv['comments'])==87
 assert inv['production_sections']==[{'start_line':1,'end_line':2843}]
 write('source_inventory',inv)
 found=declarations('completionprovider')
 def targets(symbols):
  assert all(x in found for x in symbols),[x for x in symbols if x not in found]
  return {'v_symbols':symbols,'v_files':sorted({found[x] for x in symbols})}
 def fn_for(line):
  return next(f for f in inv['functions'] if f['source_line']<=line<=f['end_line'])
 functions=[]
 for function in inv['functions']:
  item={k:function[k] for k in ('source_line','end_line','rust_owner','rust_name')}
  item.update(status='translated',**targets(MAP[function['source_line']]))
  functions.append(item)
 production=''.join(raw.decode().splitlines(keepends=True)[:2843]);masked,_=mask_rust(production)
 macros=[];closures=[];asyncs=[];derives=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**targets(MAP[fn_for(line)['source_line']])})
 ownership='Read-only inputs borrow with &; returned and captured records own their strings/arrays. SearchTask and CompletionTask own resumable continuations, native futures and cancellation owners. Confirm retains immutable callback data through Arc; Deferred retains the callback until invocation. Native weak leases preserve identity/generation without owning the native entity; upgrade adopts a retained native strong owner. All explicit clones either preserve shared owners or make independent data copies.'
 for line,start,end in closure_sites(masked):
  closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':ownership,**targets(MAP[fn_for(line)['source_line']])})
 for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
  line=masked[:m.start()].count('\n')+1
  asyncs.append({'source_line':line,'status':'translated','ownership':ownership,**targets(MAP[fn_for(line)['source_line']])})
 for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
  line=masked[:m.start()].count('\n')+1
  derives.append({'source_line':line,'status':'translated','v_files':['completionprovider/types.v','completionprovider/ownership.v'],'adaptation':'Scalar enums and ranges retain value equality/copy semantics. Owned data records implement IClone for independent strings/arrays; Handle, WeakHandle, Delegate and Confirm clone their Arc owners. Empty optional payloads represent Default; native weak entity identity is preserved by generation-checked upgrade adapters.'})
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'completionprovider','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':asyncs,'ownership_adaptations':{'mode':'Unmodified V -ownership, without suppression; all module functions checked with -no-skip-unused.','borrow':'Rust borrowed strings, slices, entities and snapshots use &; mutable task continuations use mut.','shared':'Real sync.arc owners for native leases, immutable delegates and confirmation captures; native weak tokens can outlive a V strong wrapper and never retain the native entity.','tasks':'NativeTask is unique and its Drop releases/cancels exactly once. SearchTask and CompletionTask preserve pending polls; Deferred is an owning event-queue value.','callbacks':ownership}})
 # Keep an exact ledger and place adapted comments by the matching V function.
 for target in (ROOT/'modules/agent/completionprovider').glob('*.v'):
  text=re.sub(r'^// BEGIN completion_provider adapted L\d+\n.*?^// END completion_provider adapted\n','',target.read_text(),flags=re.M|re.S)
  target.write_text(text)
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module completionprovider','']
 comments=[]
 for i,comment in enumerate(inv['comments'],1):
  line=comment['line'];marker=f'completion_provider.rs:L{line}:C{i:03d}'
  ledger+=['// '+marker]+['// '+t for t in comment['text'].splitlines()]+['']
  if line<205:symbol='PromptLocalCommand.keyword'
  elif 345<=line<=346:symbol='PromptCompletionProvider.completion_for_skill'
  elif 382<=line<=383:symbol='AvailableCommand.category_order'
  elif 1450<=line<=1453 or 1514<=line<=1521:symbol='CompletionTask.poll'
  elif 1622<=line<=1624:symbol='CompletionTask.slash_completion'
  elif 1698<=line<=1719:symbol='label_max_chars'
  elif 1767<=line<=1768:symbol='CompletionTask.match_completion'
  elif 1883<=line<=1884:symbol='CompletionTask.poll'
  elif 2373<=line<=2381:symbol='SearchTask.poll_symbols_search'
  else:symbol=MAP[fn_for(line)['source_line']][0]
  filename=found[symbol];target=repo_path(ROOT, filename)
  text=target.read_text();name=symbol.split('.')[-1]
  rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'\('
  matches=list(re.finditer(rx,text,re.M))
  if '.' in symbol:
   owner=symbol.split('.')[0]
   matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(owner)+r'\)',m[0])]
  assert matches,(symbol,filename)
  position=matches[0].start()
  adapted=re.sub(r'^\s*//[/!]?\s?','',comment['text']).replace('`None`','the ACP category').replace('truncate_and_remove_front','truncate_front').replace('`slash_candidates`','the slash candidates').replace('[`group_by_relevance`]','`group_by_relevance`')
  if line==439:adapted='Return an owned reordered list of items (already relevance-ranked, best'
  if line==861:adapted='Selection entries use the supplied deferred action callback; mode entries'
  if line==862:adapted='keep the completion menu visible after inserting @category. The original'
  if line==863:adapted='on_action callback itself returns false after queuing the selection work.'
  block=f'// BEGIN completion_provider adapted L{line}\n// {adapted}\n// END completion_provider adapted\n'
  target.write_text(text[:position]+block+text[position:])
  comments.append({'source_line':line,'text':comment['text'],'marker':marker,'v_file':'completionprovider/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':[symbol]})
 (ROOT/'modules/agent/completionprovider/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 write('upstream',{'rank':81,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':75,'interface_declarations':4,'production_comments':87,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/agent_ui/Cargo.toml'})
 assert check('completionprovider','completion_provider_translation_map.json','completion_provider_source_inventory.json',79)
 print(f'Recorded rank 81: 75 bodies, 4 interfaces, 87 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(asyncs)} async blocks.')
if __name__=='__main__':record(Path(sys.argv[1]))
