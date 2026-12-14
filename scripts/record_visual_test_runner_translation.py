#!/usr/bin/env python3
"""Record rank-85 pinned source, executable mappings and comment/capture ownership."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/zed/src/visual_test_runner.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='9e5f586256a8971a7f6e38c5cb279925d322b27984158d0128d5e29fc5c59583'
FUNCTIONS={
40:['runner_main'],46:['macos_main'],149:['run_visual_tests','initialize_subsystems','run_group','WindowBuilder.build'],
684:['run_visual_test'],760:['get_baseline_path','rust_parent'],784:['compare_images'],829:['pixels_are_similar'],838:['create_test_files'],966:['init_app_state'],
1015:['run_breakpoint_hover_visual_tests'],1306:['run_settings_ui_subpage_visual_tests'],1475:['run_diff_review_visual_tests'],
1976:['new_stub_agent_server'],1983:['StubAgentServer.logo'],1987:['StubAgentServer.agent_id'],1991:['StubAgentServer.connect'],2000:['StubAgentServer.into_any'],
2006:['run_agent_thread_view_test','collect_tool_events','PromptAction.run'],2316:['run_tool_permissions_visual_tests'],2541:['run_multi_workspace_sidebar_visual_tests','WindowBuilder.build'],
2837:['ErrorWrappingTestView.render'],2886:['ThreadItemBranchNameTestView.render'],3079:['run_thread_item_branch_name_visual_tests','run_view_test'],
3139:['ThreadItemIconDecorationsTestView.render'],3223:['run_thread_item_icon_decorations_visual_tests','run_view_test'],3279:['run_error_wrapping_visual_tests','run_view_test'],
3331:['create_project_with_worktree'],3370:['open_sidebar_test_window','WindowBuilder.build'],3462:['cleanup_sidebar_test_window'],3495:['run_sidebar_duplicate_project_names_visual_tests'],}

def write(suffix,data): (repo_path(ROOT, Path("docs") / (f'visual_test_runner_{suffix}.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
def blob(raw):return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()

def adapted(text,line):
 text=re.sub(r'^\s*//[!/]*\s?', '',text)
 text=text.replace('cargo run -p zed --bin zed-visual-test-runner --features visual-tests','invoke visualtestrunner.runner_main from the native V -ownership launcher')
 for old,new in [('cx.run_until_parked()', 'Context.park()'),('cx.advance_clock','Context.advance'),('block_test','Context.block'),('Arc<AppState>','AppState (shared Arc owner)'),('PathBuf','owned string path')]:text=text.replace(old,new)
 return '\n'.join(part.rstrip() for part in f'// Source L{line}: {text}'.splitlines())

def record(path):
 raw=path.read_bytes(); assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(path,True,True,True,True); inv['file']=SOURCE
 assert len(inv['functions'])==30 and len(inv['comments'])==352
 write('source_inventory',inv)
 declared=declarations('visualtestrunner')
 def targets(symbols):
  assert symbols and all(s in declared for s in symbols),symbols
  return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
 def owner(line):
  enclosing=next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
  if enclosing:return enclosing
  return next((f for f in inv['functions'] if f['source_line']>line),inv['functions'][-1])
 def mapped(line):return {'status':'translated',**targets(FUNCTIONS[owner(line)['source_line']])}
 funcs=[{**{k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')},'status':'translated',**targets(FUNCTIONS[f['source_line']])} for f in inv['functions']]
 # Preserve original comments and put adapted copies beside their implementation.
 ledger='visualtestrunner/source_comments.v'
 lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module visualtestrunner','']
 comments=[]; blocks={}
 for i,c in enumerate(inv['comments'],1):
  marker=f"visual_test_runner.rs:L{c['line']}:C{i:03d}"
  lines+=['// '+marker]+['// '+t for t in c['text'].splitlines()]+['']
  symbols=FUNCTIONS[owner(c['line'])['source_line']];symbol=symbols[0]
  translated=adapted(c['text'],c['line'])
  blocks.setdefault(symbol,[]).append(translated)
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':ledger,'translated_comment':translated,'translated_v_file':declared[symbol],'implementation_symbols':symbols})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip()+'\n')
 for file in sorted({declared[s] for s in blocks}):
  content=(repo_path(ROOT, file)).read_text()
  content=re.sub(r'// BEGIN ADAPTED SOURCE COMMENTS [^\n]*\n.*?// END ADAPTED SOURCE COMMENTS\n','',content,flags=re.S)
  for symbol,block in blocks.items():
   if declared[symbol]!=file:continue
   if '.' in symbol:
    receiver,name=symbol.split('.')
    pattern=rf'(?m)^(?:pub )?fn \([^\n]*\b{re.escape(receiver)}\) {re.escape(name)}\('
   else:pattern=rf'(?m)^(?:pub )?fn {re.escape(symbol)}\('
   match=re.search(pattern,content);assert match,(symbol,file)
   comment='// BEGIN ADAPTED SOURCE COMMENTS '+symbol+'\n'+'\n'.join(block)+'\n// END ADAPTED SOURCE COMMENTS\n'
   content=content[:match.start()]+comment+content[match.start():]
  (repo_path(ROOT, file)).write_text(content)
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 production=raw.decode();masked,_=mask_rust(production)
 ownership=('Immediate GPUI update/read closures become scoped native calls borrowing Context, handles and request arguments. WindowBuilder and PromptAction are concrete Owned, non-cloneable FnOnce payloads consumed by build/run; they retain actual native Host/Handle Arc owners and complete fixture data. Task is unique Owned+Drop, owns Request and strong/weak capture arrays, cancels unfinished work and releases its native ticket exactly once. AppState and native Handle clones share sync.arc allocations; WeakHandle shares an Arc-backed native weak lease, retains no strong entity, and upgrades only through the native weak-entity API. Snapshot data and render trees clone independently through IClone. Native callbacks must not retain borrowed requests; creation results carry one native ownership reference and borrowed lookups require retain_handle. Source control flow, branching, timers, aggregation and UI descriptions remain in V.')
 macros=[{'source_line':masked[:m.start()].count('\n')+1,'rust_name':m[1]+'!',**mapped(masked[:m.start()].count('\n')+1)} for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
 closures=[{'source_line':line,'source_parameters':production[a:b],'ownership':ownership,**mapped(line)} for line,a,b in closure_sites(masked)]
 asyncs=[{'source_line':masked[:m.start()].count('\n')+1,'ownership':ownership,**mapped(masked[:m.start()].count('\n')+1)} for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
 derives=[{'source_line':masked[:m.start()].count('\n')+1,'status':'translated','adaptation':'StubAgentServer.clone_value translates the struct Clone derive with a cloned connection; clone shares the Rc-equivalent Arc allocation, and into_any moves that same allocation.','v_files':['visualtestrunner/agent_scenario.v']} for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'visualtestrunner','functions':funcs,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,'ownership_adaptations':{'mode':'Unmodified V -ownership; no unsafe or ownership-checker bypasses.','captures':ownership},'external_boundaries':'Native GPUI/Metal/assets, image codec, source sibling APIs, native resource ownership and executor. No native renderer is claimed to run in headless checks.'})
 write('upstream',{'rank':85,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA,'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':30,'interface_declarations':0,'production_comments':352,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/zed/Cargo.toml'})
 assert check('visualtestrunner','visual_test_runner_translation_map.json','visual_test_runner_source_inventory.json',30)
 print(f'visualtestrunner: 30 functions, 352 comments, {len(macros)} macros, {len(closures)} closures recorded')
if __name__=='__main__':
 path=Path(sys.argv[1]);record(path/SOURCE if path.is_dir() else path)
