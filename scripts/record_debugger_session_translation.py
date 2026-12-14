#!/usr/bin/env python3
"""Record the complete pinned rank88 production translation and lexical sites."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/project/src/debugger/session.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '76d51daf00e8baad8642584c976e4fa0abb391640e308a6f5d22a856fe8af1bd'
FUNCTIONS = {
78:['thread_id_from'],90:['stack_frame_from'],109:['thread_status_label'],129:['thread_from'],180:['client_source'],
196:['running_new','poll_running_new'],233:['running_worktree'],237:['running_unset_breakpoints_from_paths','poll_breakpoints'],
262:['running_send_breakpoints_from_path','breakpoint_path_task','poll_breakpoints'],320:['running_send_exception_breakpoints'],
344:['running_send_source_breakpoints','breakpoint_path_task','poll_breakpoints'],417:['running_initialize_sequence','poll_configuration','configure_exception_filters','report_breakpoint_errors','poll_try_join','poll_initialization','mark_started'],
548:['running_reconnect_for_ssh','poll_startup'],564:['direct_request','poll_command'],582:['state_request_dap','no_adapter_request_error'],595:['state_has_ever_stopped'],603:['state_stopped'],
617:['thread_states_stop_all'],622:['thread_states_exit_all'],627:['thread_states_continue_all'],632:['thread_states_process_stop'],637:['thread_states_process_continue'],642:['thread_states_process_step'],647:['thread_states_status'],652:['thread_states_state'],659:['thread_states_process_exit'],664:['thread_states_any_stopped'],
723:['Command.dyn_eq','cacheable_dyn_eq'],724:['Command.dyn_hash','cacheable_dyn_hash'],725:['Command.as_any_arc','cacheable_as_any_arc'],
732:['cacheable_dyn_eq'],736:['cacheable_dyn_hash'],740:['cacheable_as_any_arc'],748:['request_slot_from'],754:['request_slot_eq'],762:['request_slot_hash'],777:['completions_query_from_buffer'],
829:['new_session','handle_breakpoint_store_event'],899:['task_context'],903:['worktree'],910:['boot','boot_state','poll_boot','poll_messages','running_new'],1004:['session_id'],1008:['child_session_ids'],1012:['add_child_session'],1016:['remove_child_session'],1020:['parent_session_id'],1026:['parent_session'],
1030:['on_app_quit','termination_arguments','poll_session_task'],1061:['capabilities'],1065:['binary'],1072:['adapter'],1076:['label'],1080:['is_terminated'],1084:['console_output','console_output_for','poll_messages'],1111:['is_started'],1118:['is_building'],1122:['update_running'],1129:['as_running'],
1136:['handle_start_debugging_request','poll_terminal_request'],1173:['handle_run_in_terminal_request','poll_terminal_request'],1270:['request_initialize','request_initialize_state','poll_initialize'],1316:['initialize_sequence','initialize_sequence_state'],1332:['run_to_position','poll_session_task'],1369:['has_new_output'],1373:['output'],1391:['respond_to_client','respond_to_client_state','poll_session_task'],1418:['session_state','selected_state'],1424:['push_history','push_history_state'],1437:['historic_snapshots'],1441:['select_history','select_history_state'],1459:['active_snapshot_index'],1463:['handle_stopped_event','handle_stopped_event_state'],1519:['handle_dap_event','handle_dap_event_state'],
1661:['fetch','fetch_state','advance_task'],1714:['request_inner','poll_request_task','request_result'],1750:['request'],1764:['invalidate_command_type','invalidate_type_state'],1768:['invalidate_generic','invalidate_generic_state','clear_running_memory'],1780:['invalidate_state','invalidate_key_state'],1788:['push_output','push_output_state'],1796:['any_stopped'],1800:['thread_status'],1804:['threads','process_response'],1837:['modules','process_response'],1855:['data_access_size','map_optional_task','poll_optional_map'],1879:['memory_reference_of_expr','map_optional_task','poll_optional_map'],1904:['write_memory','process_response','clear_memory'],1924:['read_memory'],1940:['read_single_page_memory','read_single_page_memory_state'],1948:['memory_read_fetch_page_recursive_state','process_response'],
1986:['ignore_breakpoints'],1990:['toggle_ignore_breakpoints'],1997:['set_ignore_breakpoints'],2016:['data_breakpoints'],2020:['exception_breakpoints'],2026:['toggle_exception_breakpoint'],2033:['send_exception_breakpoints','send_exception_breakpoints_state'],2053:['toggle_data_breakpoint'],2060:['send_data_breakpoints','send_data_breakpoints_state'],2072:['create_data_breakpoint'],2092:['loaded_sources','process_response'],2108:['process_response'],2120:['process_response'],2125:['process_response'],2144:['process_response'],2176:['process_response'],2186:['clear_active_debug_line','clear_active_debug_line_state'],2192:['pause_thread'],2203:['restart_stack_frame'],2212:['restart','poll_restart'],2245:['shutdown','shutdown_state','poll_session_task'],2298:['completions','map_optional_task','poll_optional_map'],2314:['continue_program'],2318:['continue_thread'],2330:['continue_execution','continue_execution_state'],2354:['adapter_client'],2361:['has_ever_stopped'],2365:['step_over','step_execution','step_execution_state'],2397:['step_in','step_execution','step_execution_state'],2429:['step_out','step_execution','step_execution_state'],2461:['step_back','step_execution','step_execution_state'],2494:['stack_frames','process_response'],2574:['scopes','process_response'],2617:['variables_by_stack_frame_id'],2641:['watchers'],2645:['add_watcher','add_watcher_state','poll_session_task'],2676:['evaluate_hover_expression','poll_hover'],2714:['load_hover_children','poll_hover'],2755:['normalize_variables'],2787:['refresh_watchers','refresh_watchers_state'],2794:['remove_watcher'],2798:['variables','variables_state','process_response'],2837:['data_breakpoint_info'],2848:['set_variable_value','process_response'],2878:['evaluate','poll_session_task'],2947:['evaluate_variable_value','map_optional_task','poll_optional_map'],2979:['location','process_response'],2997:['is_attached'],3004:['disconnect_client'],3014:['terminate_threads'],3033:['thread_state'],3037:['quirks'],
3041:['launch_browser_for_remote_server','launch_browser_state','poll_launch_browser','create_process_watchers','poll_process_task','poll_companion'],3228:['kill_browser','kill_browser_state','poll_kill_browser'],3267:['spawn_companion','poll_spawn_companion'],3307:['get_or_install_companion','poll_get_companion','poll_scan_companion','select_installed_version','finish_companion_path'],3310:['install_latest_version','poll_install_companion'],
}
DERIVES = {
73:('ThreadId',['Debug','Copy','Clone','Hash','PartialEq','PartialOrd','Ord','Eq'],['thread_id_from','thread_id_debug','thread_id_hash','thread_id_equal','thread_id_compare']),
83:('StackFrame',['Clone','Debug'],['stack_frame_clone','stack_frame_debug']),
98:('ThreadStatus',['Copy','Clone','Debug','Default','PartialEq','Eq'],['thread_status_default','thread_status_debug','thread_status_equal']),
120:('Thread',['Debug','Clone'],['thread_clone','thread_debug']),
139:('Watcher',['Debug','Clone','PartialEq'],['watcher_clone','watcher_debug','watcher_equal']),
147:('DataBreakpointState',['Debug','Clone','PartialEq'],['data_breakpoint_state_clone','data_breakpoint_state_debug','data_breakpoint_state_equal']),
162:('RunningMode',['Clone'],['running_mode_clone']),174:('SessionQuirks',['Clone','Copy','Debug','PartialEq','Eq','Default'],['session_quirks_default','session_quirks_equal','session_quirks_debug']),
610:('ThreadStates',['Default'],['thread_states_default']),675:('SessionSnapshot',['Default'],['session_snapshot_default']),
688:('OutputToken',['Copy','Clone','Default','Debug','PartialEq','PartialOrd','Eq','Ord'],['output_token_default','output_token_debug','output_token_equal','output_token_compare']),
768:('CompletionsQuery',['Debug','Clone','Hash','PartialEq','Eq'],['completions_query_clone','completions_query_debug','completions_query_hash','completions_query_equal']),
792:('SessionEvent',['Debug'],['session_event_debug']),812:('SessionStateEvent',['Clone','Debug','PartialEq','Eq'],['state_event_clone','state_event_debug','state_event_equal']),
3252:('LaunchBrowserInCompanionParams',['Serialize','Deserialize','Debug'],['serialize_launch_browser','parse_launch_browser','launch_browser_debug','json_map_value','ordered_string_keys']),
3261:('KillCompanionBrowserParams',['Serialize','Deserialize','Debug'],['serialize_kill_browser','parse_kill_browser','kill_browser_debug']),
}
CAPTURES = {
196:'The owned message sender is retained by the typed native client callback; parent Session is consumed after obtaining the client Arc; worktree is Weak, and client/executor/sender/binary are retained in RunningMode.',
237:'All direct request children are started before the background join_all collector; it retains every child until every result is ready, logs all errors without short-circuiting, and completes unit without the bulk path-error-map adapter.',
262:'The foreground path continuation owns its DAP child and raw-breakpoint vector and holds a weak breakpoint-store target; verified output is zipped in V, skipping absent IDs.',
344:'Per-path foreground continuations capture each path/raw vector and weak store; the background join_all collector retains all children and builds the error map before native HashMap iteration selection.',
417:'Launch and foreground configuration are independent owned children of a background try_join frame; first error cancels the sibling. Configuration retains the client, initialized receiver, weak DAP store/worktree/session, defaults and filters. A separate foreground continuation sets is_started before propagating failure.',
548:'The reconnect future retains the original client and message-sender owner; its weak/session-independent transport callback forwards messages through the retained sender.',
564:'The background request owns the complete Command Arc, client Arc and eventual receiver, with conversion before/after the await. Cancellation drops the receiver/captures.',
829:'The detached breakpoint subscription owns its store service callback context and weak Session target; its local event switches and ignore/running guards are translated in handle_breakpoint_store_event.',
910:'The message loop owns message receiver and one-shot sender with weak Session. Boot retains binary, worktree, parent/child client construction, initialized receiver and weak DAP store; each startup child is owned through its await.',
1084:'The detached console loop owns its stream receiver and retains callback context, upgrades Session weakly per output, propagates a released-target error from the source update question-mark operator, and deliberately emits no notify.',
1136:'Parsing/emission precedes spawning; the foreground continuation acquires the running response client on its later turn, while response I/O is background.',
1173:'Terminal receiver, sequence, parsed/error payload and weak Session remain in the foreground frame. Response body serialization and source StartDebugging error-command quirk are local.',
1270:'The initialize future retains its immutable Command and current response/reconnect child; retry awaits connection and weakly rereads the running client. Original failure survives failed target access.',
1661:'Cache keys retain concrete command identity and full equality. The foreground FnOnce callback owns its captures; a distinct background Shared wrapper awaits it. Completed entries persist; invalidation drops cache owners and cancels pending receiver/callback captures.',
1714:'Unsupported handling is queued on a later foreground turn. Supported DAP I/O is a separate background child, followed by weak-target foreground processing once. Missing targets yield None.',
1948:'A single memory-page builder owner is captured by the cached request callback, retained across pending DAP work and transferred to the next conceptual page step on success. Failure calls unknown(size) without recursively rescheduling.',
2212:'Restart begins on a later foreground turn, retains arguments and the request child, emits fallback only when required, and clears the Session-owned restart task after awaiting.',
2245:'Shutdown mutates/announces termination synchronously, owns the terminate/disconnect child, and weakly kills the adapter after the child completes; boot cancellation drops the owned build task.',
2645:'The watcher frame owns expression and direct background request; it weakly updates once, returning a target-release error when required.',
2676:'Hover evaluation owns expression/frame and the current child; failure logs then constructs a Variables-context fallback using a fresh weak read.',
2714:'The cache hit clones immediately, including empty vectors. A miss owns the direct request and normalizes/caches/emits in a weak foreground update.',
2878:'evaluate returns an owning cancellation-controlled Task. Input output is appended synchronously; the child DAP result then clears memory, invalidates variables and appends the response/error on a weak foreground turn.',
3041:'Distinct inner launch and outer foreground log futures retain remote/http/node/console owners. Port-forward/process/stderr/status children are owned locally until HTTP launch succeeds, then transferred to Session. Failure cancels local children. TCP attempts and 100ms timers remain distinct awaits.',
3228:'The detached foreground kill future retains its HTTP client and serialized request; transport failure propagates, while HTTP status remains ignored.',
3267:'The foreground spawn future retains node runtime and paths through package selection and listener bind; listener owner is released before synchronous process spawn; three pipe flags are preserved.',
3307:'A background scan owns directory stream/node captures through enumeration and latest-version query. Foreground selection returns installed paths immediately and optionally detaches background installation; only missing installations are awaited.',
3310:'The background install frame owns the temporary directory and NodeRuntime until install, version lookup and rename finish; every error preserves its contextual message.',
}

def write(stem, data):
    (repo_path(ROOT, Path("docs") / ('debugger_session_'+stem+'.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')

def translated_comment_sites(comments):
    """Require every production comment beside its translated V implementation."""
    expected = {comment['line'] for comment in comments}
    sites = {}
    for path in sorted((ROOT/'modules/project/debuggersession').glob('*.v')):
        if path.name == 'source_comments.v' or path.name.endswith('_test.v'):
            continue
        lines = path.read_text().splitlines()
        for index, line in enumerate(lines):
            match = re.fullmatch(r'\s*// (session\.rs:L(\d+)(?:-L(\d+))?)\s*', line)
            if not match:
                continue
            first, last = int(match[2]), int(match[3] or match[2])
            assert first <= last, (path, line)
            translated = []
            for following in lines[index + 1:]:
                comment = re.fullmatch(r'\s*// ?(.*)', following)
                if not comment or comment[1].startswith('session.rs:L'):
                    break
                translated.append(comment[1])
            assert any(translated), f'Missing translated comment after {path}:{index + 1}'
            site = {
                'v_file': str(path.relative_to(ROOT)),
                'v_comment_line': index + 2,
                'translation_marker': match[1],
                'translated_comment': '\n'.join(translated),
            }
            for source_line in range(first, last + 1):
                assert source_line in expected, f'Not a source comment: {source_line}'
                assert source_line not in sites, f'Duplicate translated comment: {source_line}'
                sites[source_line] = site
    assert set(sites) == expected, f'Untranslated source comments: {sorted(expected - sites.keys())}'
    return sites

def lexical_sites(source, masked):
    """Locate exact closure/derive/async sites without ignored build artifacts."""
    closures = []
    closing_pipes = set()
    for match in re.finditer(r'\|', masked):
        start = match.start()
        if start in closing_pipes or (start > 0 and masked[start - 1] == '|'):
            continue
        before = masked[max(0, start - 120):start]
        if not re.search(r'(?:\b(?:async\s+)?move\s*|\basync\s*|[(,=:]\s*(?:&\s*(?:mut\s*)?)?|\breturn\s*|=>\s*)$', before):
            continue
        end = masked.find('|', start + 1)
        if end < 0 or re.search(r'[;{}]', masked[start + 1:end]):
            continue
        closing_pipes.add(end)
        closures.append({'source_line': masked[:start].count('\n') + 1,
                         'source_parameters': source[start:end + 1]})
    return {
        'closures': closures,
        'derives': [masked[:m.start()].count('\n') + 1 for m in re.finditer(r'#\[\s*derive\s*\(', masked)],
        'async_blocks': [masked[:m.start()].count('\n') + 1 for m in re.finditer(r'\basync\s+(?:move\s*)?\{', masked)],
    }

def record(path):
    raw=path.read_bytes(); assert hashlib.sha256(raw).hexdigest()==SHA
    inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
    inv['file']=SOURCE
    assert len(inv['functions'])==147 and len(inv['comments'])==44
    assert not any(f['test_only'] for f in inv['functions'])
    assert inv['production_sections']==[{'start_line':1,'end_line':3381}]
    assert set(FUNCTIONS)=={f['source_line'] for f in inv['functions']}
    write('source_inventory',inv)
    ledger='debuggersession/source_comments.v'
    lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module debuggersession','']
    comments=[]
    translated = translated_comment_sites(inv['comments'])
    for i,c in enumerate(inv['comments'],1):
        marker=f"session.rs:L{c['line']}:C{i:03d}"
        lines+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        site = translated[c['line']]
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,
                         'v_files':[ledger,site['v_file']],**site})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    found=declarations('debuggersession')
    def target(symbols):
        assert all(s in found for s in symbols),[s for s in symbols if s not in found]
        return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
    def enclosing(line):
        candidates=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
        assert candidates,line
        return min(candidates,key=lambda f:f['end_line']-f['source_line'])
    functions=[]
    for f in inv['functions']:
        item={k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}
        item.update(status='translated',declaration_only=f.get('declaration_only',False),**target(FUNCTIONS[f['source_line']]))
        functions.append(item)
    masked,_=mask_rust(raw.decode())
    macros=[]
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*[(\[{]',masked):
        line=masked[:match.start()].count('\n')+1; owner=enclosing(line)
        macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated',**target(FUNCTIONS[owner['source_line']])})
    assert len(macros)==63
    lexical=lexical_sites(raw.decode(),masked)
    assert len(lexical['closures'])==163 and len(lexical['async_blocks'])==12 and lexical['derives']==list(DERIVES)
    closures=[]
    for site in lexical['closures']:
        owner=enclosing(site['source_line']); first=owner['source_line']
        ownership=CAPTURES.get(first,'Local borrowing/filtering/mapping/mutation is implemented by the enclosing mapped V helpers. Owned outputs are cloned independently; captured Session/Native/Command/Task values use the explicit Arc/Weak and TaskState fields rather than bare resource IDs.')
        closures.append({**site,'status':'translated','enclosing_function_line':first,'ownership':ownership,**target(FUNCTIONS[first])})
    async_blocks=[]
    for line in lexical['async_blocks']:
        owner=enclosing(line); first=owner['source_line']
        async_blocks.append({'source_line':line,'status':'translated','ownership':CAPTURES.get(first,'Separate owned Task frames preserve the request and post-request background continuation; await_child reads completion without executing children on a different executor.'),**target(FUNCTIONS[first])})
    derives=[{'source_line':line,'rust_type':kind,'traits':traits,'status':'translated',**target(symbols)} for line,(kind,traits,symbols) in DERIVES.items()]
    owners=['new_native','clone_native','retain_native','retain_reply','call_owned','upgrade_native','downgrade_native','release_native','Session.clone','Task.clone','Command.clone','WeakSession.clone','WeakTask.clone','drop_session_core','drop_task_core','new_task','poll_task','finish_task','await_request','poll_awaited_request','poll_receiver','source_executor','task_executor']
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'debuggersession','functions':functions,'macros':macros,'closures':closures,'async_blocks':async_blocks,'derives':derives,'native_ownership':target(owners),'serde_attributes':[{'source_line':3253,'behavior':'camelCase serverPort/params; flattened other map, exact unsigned u16; JSON Value decoding/encoding are typed standard-library leaves with ordered fields.'},{'source_line':3257,'behavior':'Flatten unknown entries into other; serialize declared serverPort and params before flattened map entries using native HashMap iteration order.'},{'source_line':3262,'behavior':'camelCase launchId with full u64; required field, ignored unknown object fields, and one-element struct sequence support.'}],'ownership_adaptations':{'mode':'Actual pinned V -ownership, recursively owned aggregates, original-identity sync.arc Arc/Weak and retained callback-context parents. No compiler edits or unsafe bypasses.','tasks':'Weak enqueue plus explicit foreground/background Task frames; detached registry owns tasks; child awaits read results only. Cancellation drops receivers and captures; completion clears non-result captures. Native returned owners retain callback context independently.','collections':'Ordered vectors plus maps preserve IndexMap order; sorted keys preserve BTreeMap order. Native exact leaves supply Rust HashMap error/JSON iteration and HashSet output order. Linear cache lookup preserves full Eq/type identity with O(n) lookup instead of hashing.','borrowed_getters':'Owned retained snapshots replace Rust borrowed Option/slice returns where the pinned compiler cannot safely enforce a returned lifetime. No unchecked view escapes locks.','external':'Missing GPUI/DAP/breakpoint/memory/remote/node/http/native standard-library leaves are explicit typed adapters. Source-local decisions and continuation logic remain V. Missing adapters fail.'}})
    write('upstream',{'rank':88,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':'8862ce863a6a399a1be48ba37a640cd0b8791afe','sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':144,'interface_declarations':3,'excluded_cfg_test_helpers':0,'production_comments':44,'production_macros':63,'closures':163,'derives':16,'async_blocks':12,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/project/Cargo.toml','cargo_git_blob':'eb7e0ba9c446d124d11d61084ed033b19fa702b1','cargo_sha256':'05a5e1a07ab8855bd627838c18fabb34de1de296878282dc9156785544aba181','additional_fetched_dependency_definitions':[]})
    assert check('debuggersession','debugger_session_translation_map.json','debugger_session_source_inventory.json',147)
    print('Recorded all 144 production bodies, 3 trait declarations, 44 colocated comments, 63 macros, 163 closures, 16 derives and 12 async blocks.')

if __name__=='__main__':
    record(Path(sys.argv[1]))
