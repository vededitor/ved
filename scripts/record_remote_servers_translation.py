#!/usr/bin/env python3
"""Record exact pinned rank80 production bodies, comments, closures and derives."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/recent_projects/src/remote_servers.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='b5c5497e79310caee53bbae8444f725a101c6ad11059d5baa56f59f5b537155d'
PRIMARY={79:'create_server_new',108:'create_container_new',128:'add_wsl_new',188:'dev_picker_new',204:'dev_picker_name',208:'dev_picker_match_count',212:'dev_picker_selected_index',216:'dev_picker_set_selected_index',225:'dev_picker_placeholder_text',229:'dev_picker_update_matches',257:'dev_picker_confirm',282:'dev_picker_dismissed',290:'dev_picker_render_match',316:'dev_picker_render_footer',355:'edit_nickname_new',377:'project_picker_focus_handle',383:'project_picker_new',563:'project_picker_render',599:'ssh_index_display',608:'wsl_index_display',619:'server_index_ssh',624:'server_index_wsl',647:'display_host',658:'host_alias',672:'entry_connection',696:'default_state_new',764:'filter_sync',788:'options_entries',808:'mode_default',839:'match_selectable',858:'picker_new',878:'picker_reload',894:'rebuild_matches',997:'render_server_header',1051:'render_action_item',1071:'picker_name',1075:'picker_match_count',1079:'picker_selected_index',1083:'picker_set_selected_index',1092:'picker_can_select',1096:'picker_editor_position',1100:'picker_placeholder_text',1104:'picker_no_matches_text',1108:'update_matches',1145:'picker_confirm',1254:'picker_dismissed',1256:'picker_render_match',1349:'picker_render_footer',1396:'new_wsl',1413:'new_modal',1430:'new_dev_container',1471:'popover',1487:'new_inner',1559:'project_picker_modal',1586:'create_ssh_server',1673:'connect_wsl_distro',1744:'view_server_options',1775:'view_in_progress_dev_container',1785:'create_remote_project',1889:'confirm',1926:'cancel',1956:'workspace_flags',1978:'refresh_default_picker',1989:'open_remote_project_entry',2043:'update_settings_file',2058:'delete_ssh_server',2068:'delete_remote_project',2084:'delete_ssh_project',2102:'delete_wsl_project',2120:'delete_wsl_distro',2128:'add_ssh_server',2151:'edit_in_dev_container_json',2211:'init_dev_container_mode',2244:'open_dev_container',2331:'render_create_dev_container',2466:'render_config_selection',2482:'render_create_remote_server',2560:'render_add_wsl_distro',2586:'render_view_options',2686:'render_edit_wsl',2697:'remove_wsl_distro',2751:'render_edit_ssh',2791:'copy_server_address',2846:'remove_ssh_server',2912:'render_edit_nickname',2952:'render_default',2963:'create_host_from_ssh_config',2982:'spawn_ssh_config_watch',3052:'get_text',3057:'on_before_dismiss',3067:'focus_handle',3079:'render'}
HELPERS={
229:['rust_lowercase'],257:['edit_in_dev_container_json','open_dev_container','view_in_progress_dev_container'],
383:['finish_project_paths','navigate_opened_item','apply_settings_edit','task_set_reply'],
696:['sorted_unique','sorted_projects'],878:['rust_trim','filter_sync'],894:['push_server'],
1108:['rust_trim','remove_task_kind','run_retained_task','task_set_reply'],1145:['dispatch_action'],
1256:['dispatch_action','delete_remote_project'],1349:['dispatch_action'],
1430:['setup_config_selection','open_dev_container','view_in_progress_dev_container'],
1487:['settings_changed','refresh_state','poll_modal','spawn_ssh_config_watch'],
1586:['finish_setup','task_prompt','start_request','get_text'],1673:['finish_setup','start_request'],
1785:['begin_create_project','finish_create_project','path_style_name','run_detached_task'],
1989:['finish_open_saved','task_prompt'],2043:['write_settings_for','apply_settings_edit'],
2058:['apply_settings_edit'],2084:['apply_settings_edit','edit_projects'],2102:['apply_settings_edit','edit_projects'],2120:['apply_settings_edit'],2128:['apply_settings_edit'],
2151:['open_config_in_workspace','begin_open_config'],2211:['setup_config_selection'],2244:['finish_container','container_error_target','container_dismiss_target','task_prompt'],
2331:['dispatch_action'],2482:['dispatch_action'],2586:['dispatch_action'],2686:['dispatch_action'],
2697:['begin_remove_server','finish_remove_server'],2751:['dispatch_action'],2846:['begin_remove_server','finish_remove_server'],
2982:['poll_watch','sorted_unique','refresh_state'],3052:['rust_trim'],3079:['dispatch_action']}
DERIVES={
93:('DevContainerCreationProgress',['progress_clone','progress_debug','progress_compare','progress_eq']),
100:('CreateRemoteDevContainer',['container_state_clone']),
596:('SshServerIndex',['ssh_index_clone','ssh_index_debug','ssh_index_eq','scalar_index_hash_words']),
605:('WslServerIndex',['wsl_index_clone','wsl_index_debug','wsl_index_eq','scalar_index_hash_words']),
613:('ServerIndex',['server_index_clone','index_debug','index_eq','index_hash_words']),
629:('ProjectEntry',['project_entry_clone']),634:('RemoteEntry',['remote_entry_clone']),
686:('DefaultState',['default_state_clone']),773:('ViewServerOptionsState',['view_options_clone'])}
def write(name,value): (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')
def ownership(line,body):
 if 2982<=line<=3050:return 'Merged watch owns user/global stream receivers and BOTH background watcher leases. Modal target is weak. Task Drop releases native captures before Host context. User/global sets are owned independent strings.'
 if 2244<=line<=2329:return 'Detached Runtime Task owns context/config/environment/native receivers and Host service context; modal and AppState are Weak. Extension installation and modal dismissal precede the AppState upgrade. Error prompt is awaited before error-state update.'
 if 2697<=line<=2727 or 2846<=line<=2876:return 'Removal confirmation Task strongly retains Modal (source Entity) and Host until prompt completes; only response zero mutates settings. Native receivers release before callback context.'
 if 383<=line<=559:return 'ProjectPicker owns path receiver and project. Continuation keeps weak workspace/target, then retained AppState and window/project handles across path resolution and open; source cancellation reopens default. Returned paths and positions are independent owning snapshots.'
 if 1108<=line<=1143:return 'Modal owns replaceable filter task; replacement immediately destroys old receiver. Task owns immutable query/filter snapshot and Host service context, with weak Modal and generation guard. No stale result can apply.'
 if 1586<=line<=1742:return 'Setup task remains owned by modal mode; owns editor/picker/native receiver/connection data and Host, with Weak Modal. Cancel replaces state and releases receiver; successful client is retained by Modal.'
 if 1785<=line<=1887:return 'Detached Runtime task owns connection options, AppState/project/native receivers and Host; workspace stays Weak. Deferred first step occurs on executor turn, not during workspace construction.'
 if 1989<=line<=2041:return 'Detached open owns connection/project paths/AppState and Host independently of Modal; prompt receiver remains owned through completion.'
 if body.startswith('render') or body in ['picker_render_match','picker_render_footer','dev_picker_render_footer'] or line>=3079:return 'Element owns display text/children/focus leases. Escaping Action owns copied payload and retained Host service context; UI modal/workspace targets remain Weak. Element Drop releases native descendants before service leases.'
 return 'Synchronous callback/iterator borrows the enclosing input for the call. Retained fields/results are independently cloned owning values; settings edits own captured connection/path/text payloads. Native callbacks always retain Host context separately from weak entities.'
def record(path):
 raw=path.read_bytes(); assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE
 assert len(inv['functions'])==92 and len(inv['comments'])==38
 assert inv['production_sections']==[{'start_line':1,'end_line':3116},{'start_line':3152,'end_line':3152}]
 write('remote_servers_source_inventory.json',inv)
 ledger='remoteservers/source_comments.v';lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module remoteservers',''];comments=[]
 for i,c in enumerate(inv['comments'],1):
  marker=f"remote_servers.rs:L{c['line']}:C{i:03d}";lines+=['// '+marker]+['// '+s for s in c['text'].splitlines()]+['']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('remote_servers_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found=declarations('remoteservers');functions=[]
 for f in inv['functions']:
  symbols=[PRIMARY[f['source_line']],*HELPERS.get(f['source_line'],[])]
  assert all(s in found for s in symbols),symbols
  functions.append({k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}|{'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 source=raw.decode();source_lines=source.splitlines(keepends=True)
 # Retain original line positions while excluding both inline Rust test modules.
 production=''.join(line if n<=3116 or n==3152 else '\n' for n,line in enumerate(source_lines,1))
 masked,_=mask_rust(production)
 def mapping_at(line):
  bodies=[f for f in functions if f['source_line']<=line<=f['end_line']]
  return min(bodies,key=lambda f:f['end_line']-f['source_line']) if bodies else {'v_symbols':['mode_default'],'v_files':['remoteservers/ownership.v']}
 macros=[]
 for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:match.start()].count('\n')+1;body=mapping_at(line)
  macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated','v_symbols':body['v_symbols'],'v_files':body['v_files']})
 assert len(macros)==32
 closures=[];closing=set()
 for match in re.finditer(r'\|',masked):
  start=match.start()
  if start in closing or (start>0 and masked[start-1]=='|'):continue
  before=masked[max(0,start-120):start]
  if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$',before):continue
  end=masked.find('|',start+1)
  if end<0 or re.search(r'[;{}]',masked[start+1:end]):continue
  closing.add(end);line=masked[:start].count('\n')+1;body=mapping_at(line)
  closures.append({'source_line':line,'source_parameters':production[start:end+1],'status':'translated','ownership':ownership(line,body['v_symbols'][0]),'v_symbols':body['v_symbols'],'v_files':body['v_files']})
 assert len(closures)==166
 derives=[]
 for line,(name,symbols) in DERIVES.items():
  assert all(s in found for s in symbols)
  derives.append({'source_line':line,'rust_type':name,'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),'ownership':'IClone independently clones text/arrays and retains Arc native resources; Copy indices have scalar-only storage. Debug/order/hash helpers preserve source traits, with exact Rust string Debug as typed native standard-library leaf.'})
 write('remote_servers_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'remoteservers','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],'native_ownership':{'v_symbols':['new_lease','retain_callback_context','retain_reply_context','validate_host','downgrade_lease','upgrade_lease','drop_lease','drop_weak_lease','drop_task','drop_element','Lease.drop','WeakLease.drop','Resource.drop','ModalCore.drop','Task.drop','Element.drop']},'ownership_adaptations':{'native':'Actual sync.arc Arc/Weak. Host callback-context ownership is mandatory unless explicitly static. Numeric IDs never establish lifetime. Task and Element custom Drop release native descendants before context owners.','tasks':'Modal retains and cancels setup/filter/path/watch tasks; detached Runtime owns saved-project/container/create-project/removal/open-config tasks. Removal tasks have strong Modal captures; other targets remain Weak.','unicode':'Rust whitespace set is implemented locally. Full Unicode lowercase and Rust Debug string formatting remain explicit exact native standard-library adapters.','source_boundaries':'Windows production bodies are retained and testable via Host.is_windows; native platform availability must match the Host. Two inline Rust test modules are excluded; no cfg(test) helper body counted as production.','snapshot':'Returned UI/data views own independent clones. No returned borrowed references rely on known checker gaps.','missing_dependencies':'Missing native or sibling leaves return errors; local state transitions/filter flattening/settings edits/cancellation/continuation/error policy remain V.'}})
 write('remote_servers_upstream.json',{'rank':80,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':'da25f9f55860b0504001406b169d9a2d6b82266e','sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':92,'production_comments':38,'production_macros':32,'closures':166,'derives':9,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/recent_projects/Cargo.toml','cargo_git_blob':'0d8a3fe6cdab57a9083b643727539a2808ff7298','cargo_sha256':'4f5726dbeaeb3a9bdc097c6fe39070a889fc7ccc3e834b27728d9d7594db51c4'})
 assert check('remoteservers','remote_servers_translation_map.json','remote_servers_source_inventory.json',92)
 print('Recorded 92 bodies, 38 comments, 32 macros, 166 closures and 9 derived-contract sites.')
if __name__=='__main__':record(Path(sys.argv[1]))
