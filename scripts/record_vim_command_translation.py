#!/usr/bin/env python3
"""Record exact pinned rank70 production bodies, comments, macros, closures and command order."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/vim/src/command.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA256='13ec6dffb72a9f707c44edaedcde268d8e6a173a7c1b159f099c3f3c6f020f50'
PRIMARY={97:'option_possible_commands',126:'option_possibilities',150:'option_from',179:'option_to_string',269:'wrapped_action_eq',275:'wrapped_action_clone',282:'wrapped_action_deref',287:'register',576:'invalid_marks',1008:'command_new',1017:'command_str',1027:'command_bang',1032:'command_args',1041:'command_filename',1052:'command_range',1060:'command_default_range',1065:'generate_filename_completions',1137:'get_parsed_query',1158:'parse_command',1197:'parse_range',1251:'parse_position',1287:'parse_offset',1301:'parse_u32',1321:'position_buffer_row',1384:'range_head',1388:'command_buffer_range',1409:'range_as_count',1421:'buffer_range_all',1430:'generate_commands',1784:'commands',1791:'act_on_range',1802:'select_range',1813:'wrap_count',1823:'command_interceptor',2027:'generate_positions',2060:'parse_matching_lines',2122:'run_matching_lines',2284:'cancel_running_command',2294:'prepare_shell_command',2338:'shell_command_motion',2382:'shell_command_object',2423:'parse_shell',2441:'run_shell'}
HELPERS={
287:['action_descriptors','dispatch_action','run_options','run_save','run_save_range','finish_save','save_active','run_split','run_edit','run_delete_marks','parse_delete_marks','delete_one_mark','run_read','finish_read','run_normal','finish_normal','run_goto','run_yank','run_with_range','finish_deferred','palette','prompt','switch_normal','apply_native_reply','dispatch_native'],
1065:['join_path','relative_path','poll_interceptor','pending_from_reply','pending_poll'],
1158:['apply_arguments','apply_range'],
1287:['saturating_i32_add'],1301:['saturating_u32_add'],
1321:['add_signed','anchor_point','max_row'],
1430:['apply_arguments','apply_range','act_on_range','select_range','wrap_count'],
1823:['set_interceptor','immediate_intercept','ready_intercept','poll_interceptor','generate_filename_completions'],
2060:['unicode_space'],
2122:['compile_regex','matching_line_offsets','finish_global_match','finish_deferred','target_alive'],
2441:['finish_shell_prepare','finish_shell_output','finish_terminal_status','finish_stdin_write','utf8_lossy','poll_runtime','poll_one','task_cancelled','pending_poll','pending_from_reply']}
ACTION_SYMBOLS={'VimSet':['run_options'],'VisualCommand':['palette'],'ShellCommand':['palette'],'ArgumentRequired':['prompt'],'VimSave':['run_save','run_save_range','save_active','finish_save'],'VimSplit':['run_split'],'DeleteMarks':['run_delete_marks','parse_delete_marks','invalid_marks','delete_one_mark'],'VimEdit':['run_edit'],'VimRead':['run_read','finish_read'],'VimNorm':['run_normal','finish_normal'],'CountCommand':['dispatch_action','palette'],'GoToLine':['run_goto'],'YankCommand':['run_yank'],'WithCount':['dispatch_action','dispatch_native'],'WithRange':['run_with_range','finish_deferred'],'OnMatchingLines':['run_matching_lines'],'ShellExec':['run_shell']}
CAPTURES={
146:('closure',['option_possibilities'],['query borrow'],'Synchronous iterator predicate borrows the query while collecting owned option values.'),
445:('async_closure',['run_save_range','finish_save'],['prompt receiver','filename','text snapshot','path style','line ending','encoding','BOM flag','weak worktree'],'Continuation owns copied text and metadata, the optional native receiver, and the Host executor; worktree upgrade is weak and prompt cancellation skips the write.'),
524:('async_closure',['run_save','finish_save'],['prompt receiver','project','project path','weak editor'],'Continuation owns project/worktree leases and path, but only a Weak editor; a cancelled/error prompt or dead editor cannot start save-as.'),
733:('async_closure',['run_read','finish_read'],['load receiver','text prefix','edit anchors','EOF flag','weak editor'],'Continuation owns text and the pending receiver; its Weak editor does not prolong editor lifetime. A load failure logs and continues the source edit flow.'),
817:('async_closure',['run_normal','finish_normal'],['keystroke receiver','range/override flags','weak Vim'],'The keystroke receiver and Host executor are retained until completion; Vim is weak and editor updates precede mode and history postprocessing.'),
954:('deferred_closure',['run_with_range','finish_deferred'],['saved selection anchors','range','weak Vim'],'Deferred owning continuation runs on a later executor turn after dispatch and restores saved anchors or the range start.'),
1116:('async_block',['generate_filename_completions','poll_interceptor'],['directory receiver','relative parent path'],'InterceptTask owns the native directory receiver and parent path while the Host executor remains live; workspace is only upgraded for starting listing.'),
1971:('async_closure',['command_interceptor','poll_interceptor'],['filename receiver','initial results','parsed query','display text','highlight positions','command index','App executor'],'InterceptTask retains independent owned results, query, registry and Host executor through directory and fuzzy phases, then reparses each result in source order.'),
2194:('async_closure',['run_matching_lines','finish_global_match'],['snapshot','regexes','inner action','range','weak editor'],'Continuation owns snapshot, regex leases and action across the background phase; editor remains weak and returned anchors are validity-filtered before dispatch.'),
2196:('async_block',['matching_line_offsets','finish_global_match'],['snapshot','point range','row','compiled regexes'],'Owned snapshot and regex owners feed the chunk accumulator and synthetic newline; matching anchors retain snapshot revision for later resolution.'),
2252:('deferred_closure',['finish_global_match','finish_deferred'],['weak editor'],'A later executor turn collapses to the newest selection and closes the transaction after dispatch.'),
2477:('async_block',['run_shell','finish_terminal_status'],['terminal status receiver'],'The terminal status continuation owns its native receiver and Host executor independently of the originating Vim/workspace lifetime.'),
2541:('async_closure',['run_shell','finish_shell_prepare','finish_shell_output'],['process factory receiver','snapshot','edit anchors','read/EOF flags','weak Vim'],'Vim retains cancellation control; output continuations retain only Weak control and Weak Vim, plus owning native receiver/process captures. Cancelled control prevents stale edits.'),
2566:('async_block',['finish_shell_prepare','finish_stdin_write'],['stdin','snapshot','point range'],'Detached stdin continuation independently owns stdin, text snapshot and Host executor through write and flush, even after the outer command is cancelled.')}
def write(name,obj): (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(obj,indent=2,ensure_ascii=False)+'\n')
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA256
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE;inv['production_last_line']=2620
 assert len(inv['functions'])==43 and len(inv['comments'])==46
 assert inv['production_sections']==[{'start_line':1,'end_line':2620}]
 write('vim_command_source_inventory.json',inv)
 ledger='vimcommand/source_comments.v';lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module vimcommand',''];comments=[]
 for i,c in enumerate(inv['comments'],1):
  marker=f"command.rs:L{c['line']}:C{i:03d}";lines+=['// '+marker]+['// '+s for s in c['text'].splitlines()]+['']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('vim_command_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found=declarations('vimcommand');mapped=[]
 for f in inv['functions']:
  symbols=[PRIMARY[f['source_line']],*HELPERS.get(f['source_line'],[])]
  assert all(s in found for s in symbols),symbols
  mapped.append({k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}|{'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 production=''.join(raw.decode().splitlines(keepends=True)[:2620]);masked,_=mask_rust(production)
 registrations=[]
 for m in re.finditer(r'Vim::action\(editor,\s*cx,\s*\|[^|]*:\s*&(\w+)\s*,[^|]*\|',production):
  name=m[1];line=production[:m.start()].count('\n')+1
  registrations.append({'source_line':line,'action':name,'status':'translated','v_symbols':ACTION_SYMBOLS[name]})
 assert len(registrations)==17
 def symbols_at(line):
  if 287<=line<=985:
   prior=[r for r in registrations if r['source_line']<=line]
   if prior:return prior[-1]['v_symbols']
  matches=[f for f in mapped if f['source_line']<=line<=f['end_line']]
  return min(matches,key=lambda f:f['end_line']-f['source_line'])['v_symbols'] if matches else ['action_descriptors','register']
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1;symbols=symbols_at(line)
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 assert len(macros)==33
 closures=[]
 # Only closure-introducing expression positions; excludes boolean OR and match alternatives.
 rx=re.compile(r'(?:\b(?:async\s+)?move\s+|(?<=[(,=])\s*|\breturn\s+)(\|[^|\n]*\|)')
 for m in rx.finditer(masked):
  line=masked[:m.start(1)].count('\n')+1;symbols=symbols_at(line)
  signature=production[m.start():m.end()].strip()
  closures.append({'source_line':line,'signature':signature,'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 captures=[]
 for m in re.finditer(r'\b(?:(async)\s+)?move\s*(\{|\|)',masked):
  line=masked[:m.start()].count('\n')+1
  kind,symbols,captured,lifetime=CAPTURES[line]
  assert all(s in found for s in symbols)
  captures.append({'source_line':line,'kind':kind,'status':'translated','captures':captured,'ownership':lifetime,'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 assert {x['source_line'] for x in captures}==set(CAPTURES)
 async_blocks=[x for x in captures if x['kind']=='async_block']
 assert len(async_blocks)==4
 registry=[]
 for m in re.finditer(r'VimCommand::(new|str)\(\s*\(\s*"([^"]*)"\s*,\s*"([^"]*)"\s*\)',production):
  registry.append({'source_line':production[:m.start()].count('\n')+1,'kind':m[1],'prefix':m[2],'suffix':m[3],'v_order':len(registry),'v_symbols':['generate_commands']})
 assert len(registry)==79
 vtable=(ROOT/'modules/vim/vimcommand/registry.v').read_text()
 actual=[(m[1],m[2], 'str' if 'action_name:' in m[3] else 'new') for m in re.finditer(r"Command\{\s*prefix:\s*'([^']*)',\s*suffix:\s*'([^']*)',([^\n]*)",vtable)]
 assert actual==[(x['prefix'],x['suffix'],x['kind']) for x in registry]
 write('vim_command_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'vimcommand','functions':mapped,'macros':macros,'action_callbacks':registrations,'closures':closures,'async_blocks':async_blocks,'move_capture_ownership':captures,'command_registry':registry,'ownership_adaptations':{
  'private_builders':'Consuming Command values; independent outgoing clones avoid partial-transfer cleanup defects.',
  'actions':'Owned flattened wrapper chains; exhaustive local payloads and delegated dynamic App action construction.',
  'borrows':'Readers borrow whole owners; source mutations use exclusive mut parameters.',
  'tasks':'Runtime and InterceptTask own every continuation capture and an Arc-retained Host executor. Entity targets remain Weak leases. Pending native task receivers are owning values.',
  'cancellation':'Vim owns shell task control; replacing/clearing it releases control, and pending output continuation checks its weak control before editing. Detached stdin owns its snapshot and handle separately.',
  'optional_owners':'Zero-or-one owner arrays and explicit owned aggregate wrappers.',
  'compiled_regexes':'Arc native resources owned until global-match continuation finishes; no unowned numeric handles.',
  'native_dependency_policy':'Unimplemented sibling/native services return explicit errors. Successful native replies must obey documented ownership, pending and metadata contracts.'}})
 write('vim_command_upstream.json',{'rank':70,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA256,'git_blob':'fcee0fe35fd9ca8de1ce364a2b74520c2afece84','bytes':len(raw),'lines':raw.count(b'\n'),'production_prefix_lines':2620,'production_prefix_bytes':len(production.encode()),'production_functions':43,'production_comments':46,'production_macros':33,'action_callbacks':17,'closure_records':len(closures),'async_blocks':len(async_blocks),'move_capture_records':len(captures),'command_definitions':79,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/vim/Cargo.toml','tests':'Inline Rust tests2621–3790 are excluded from translated production; independent V behavior and ownership fixtures exercise algorithms and lifetime paths.'})
 assert check('vimcommand','vim_command_translation_map.json','vim_command_source_inventory.json',43)
 assert check_ranked_comments_and_macros('vimcommand','vim_command','command.rs',46,2620,33)
 print(f'Recorded 43 bodies, 46 comments, 33 macros, 17 action callbacks, {len(closures)} closure records, 4 async blocks, 14 move-capture ownership records and 79 ordered commands.')
if __name__=='__main__':record(Path(sys.argv[1]))
