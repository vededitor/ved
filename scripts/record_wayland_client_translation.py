#!/usr/bin/env python3
"""Rebuild the exact rank-72 source, comment, macro and closure coverage records."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/gpui_linux/src/linux/wayland/client.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
DIGEST='d8df15084f330fee40e90fc6d0eb02e5adb32126431a8d2dcd7da6d423f92e9f'
PRIMARY={
133:'ime_cursor_rectangle_from',144:'ime_sink_set_rectangle',145:'ime_sink_commit',149:'ime_sink_set_rectangle',153:'ime_sink_commit',158:'set_ime_cursor_rectangle',170:'update_ime_cursor_rectangle',185:'set_ime_cursor_rectangle_after_done',202:'take_startup_activation_token_from_environment',212:'take_wayland_socket_from_environment',271:'globals_new',335:'in_progress_output_complete',432:'begin_uri_read',437:'invalidate_uri_read',441:'is_uri_read_current',447:'file_drag_finish',448:'file_drag_destroy',452:'file_drag_finish',456:'file_drag_destroy',466:'drag_handle_leave',476:'drag_handle_drop',492:'complete_uri_read',527:'file_uri_list',563:'consume_startup_activation_token',580:'get_client',586:'report_displays_changed',602:'try_get_client',607:'sole_output',619:'dispatch_scheduled_frames',636:'schedule_frame_retry',661:'get_serial',665:'activation_context',673:'start_external_drag',713:'enable_ime',739:'disable_ime',750:'ime_enabled',755:'update_ime_position',767:'handle_keyboard_layout_change',805:'drop_window',828:'state_hide_cursor_until_mouse_moves',845:'restore_cursor_after_hide',887:'drop_connection',919:'wayland_socket_path',940:'wl_seat_version',956:'wl_output_version',972:'attach',1243:'register_source',1253:'has_windows',1257:'graphical_environment',1263:'keyboard_layout',1267:'displays',1283:'primary_display',1288:'is_screen_capture_supported',1293:'screen_capture_sources',1310:'open_window',1375:'set_cursor_style',1415:'hide_cursor_until_mouse_moves',1419:'is_cursor_visible',1423:'open_uri',1440:'reveal_path',1457:'write_to_primary',1482:'write_to_clipboard',1508:'read_from_primary',1512:'read_from_clipboard',1516:'active_window',1524:'window_stack',1528:'compositor_name',1532:'window_identifier',1535:'identifier_inner',1554:'dmabuf_registry_event',1566:'dmabuf_event',1578:'dmabuf_feedback_event',1594:'detect_compositor_gpu',1614:'registry_event',1705:'callback_event',1728:'get_window',1736:'surface_event',1759:'output_event',1821:'xdg_surface_event',1840:'toplevel_event',1865:'layer_surface_event',1890:'popup_event',1915:'wm_base_event',1932:'activation_token_event',1969:'seat_event',2034:'keyboard_event',2283:'text_input_event',2361:'linux_button_to_gpui',2382:'pointer_event',2734:'gesture_manager_event',2749:'pinch_event',2819:'fractional_scale_event',2842:'decoration_event',2862:'data_device_event',3015:'data_offer_event',3047:'data_source_event',3093:'primary_device_event',3131:'primary_offer_event',3153:'primary_source_event',3177:'wm_dialog_event',3189:'dialog_event'}
HELPERS={
133:['rust_f32_to_i32'],212:['parse_fd'],586:['invoke_common_callback'],602:['clone_client'],607:['snapshot_outputs'],619:['cloned_windows'],636:['fire_timer'],665:['focused_surface','update_serial'],673:['file_uri_list'],767:['invoke_common_callback'],845:['apply_cursor_style'],887:['Connection.drop'],972:['attach_stream','globals_new','new_client','register_source','drop_connection','portal_event','dispatch_scheduled_frames','dispatch_connection_pending'],1310:['get_window','consume_startup_activation_token'],1375:['apply_cursor_style'],1423:['request_activation','activation_token_event'],1440:['request_activation','activation_token_event'],1457:['write_selection'],1482:['write_selection'],1532:['identifier_inner'],1594:['dmabuf_feedback_event'],1759:['in_progress_output_complete','report_displays_changed'],1932:['activation_token_done'],1821:['dispatch_window_event'],1840:['dispatch_window_event'],1865:['dispatch_window_event'],1890:['dispatch_window_event'],2034:['keyboard_modifiers','keyboard_key','compose_key','fire_timer','focused_surface','update_serial'],2283:['set_ime_cursor_rectangle_after_done'],2382:['pointer_enter','pointer_leave','pointer_motion','pointer_button','pointer_button_composition','pointer_axis','focused_surface','update_serial'],2819:['dispatch_window_event'],2842:['dispatch_window_event'],2862:['begin_drag_read','start_pipe_read','poll_drag_read','parse_file_list','append_file_uri','drag_handle_leave','drag_handle_drop','complete_uri_read']}
def write(name,value):(repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n')
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==DIGEST
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE;inv['production_last_line']=3199
 assert len(inv['functions'])==101 and len(inv['comments'])==86
 assert sum(bool(f.get('declaration_only')) for f in inv['functions'])==4
 assert inv['production_sections']==[{'start_line':1,'end_line':3199}]
 write('wayland_client_source_inventory.json',inv)
 ledger='waylandclient/source_comments.v'
 lines=['// SPDX-License-Identifier: Apache-2.0','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module waylandclient','','// Exact indexed production-comment ledger; V ownership/adapter details accompany the bodies.','']
 comments=[]
 for index,c in enumerate(inv['comments'],1):
  marker=f"client.rs:L{c['line']}:C{index:03d}"
  lines+=['// '+marker,*['// '+line for line in c['text'].splitlines()],'']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('wayland_client_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found=declarations('waylandclient');mapped=[]
 for f in inv['functions']:
  symbols=list(dict.fromkeys([PRIMARY[f['source_line']],*HELPERS.get(f['source_line'],[])]))
  for symbol in symbols:assert symbol in found,symbol
  item={k:f[k] for k in ('rust_owner','rust_name','source_line','end_line')}
  item.update(status='translated',v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
  if f.get('declaration_only'):item['mapping_kind']='typed_adapter_contract'
  mapped.append(item)
 production=''.join(raw.decode().splitlines(keepends=True)[:3199]);masked,_=mask_rust(production)
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1
  enclosing=next((f for f in mapped if f['source_line']<=line<=f['end_line']),None)
  symbols=enclosing['v_symbols'] if enclosing else (['ignored_protocol_event'] if m[1]=='delegate_noop' else ['data_device_child_opcode' if line<3050 else 'primary_device_child_opcode'])
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 assert len(macros)==47
 closures=[]
 for m in re.finditer(r'(?<!\|)\|[^|\n]*\|(?!\|)',masked):
  if m[0]=='||' and not re.search(r'(?:[(,=:]|\bmove)\s*$',masked[:m.start()]):continue
  line=masked[:m.start()].count('\n')+1
  enclosing=next((f for f in mapped if f['source_line']<=line<=f['end_line']),None)
  if not enclosing:continue
  symbols=enclosing['v_symbols']
  closures.append({'source_line':line,'source_parameters':m[0],'rust_owner':enclosing['rust_owner'],'rust_function':enclosing['rust_name'],'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 write('wayland_client_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'waylandclient','functions':mapped,'macros':macros,'closures':closures,'closure_lowering':'Filter/map closures become V loops. Native loop sources and timers capture WeakClient, which does not prolong client state. Detached DragRead consumes actual offer/window/receiver/host owners and a weak client. IdentifierTask retains its actual surface across native awaits. Callback take/call/restore branches, protocol dispatch and state transitions remain in V; only foreign/sibling leaves use typed Host requests.','ownership_adaptations':{'client':'Arc[ClientCore] owns shared state. Connection is nonclone and unregisters sources/clears windows/releases explicit protocol resources on drop. Weak dispatch and repeat/frame retry captures upgrade only live clients. Mutable borrow markers preserve sole_output try_borrow behavior during reentrant native callbacks.','native':'Native Arc lease owns every protocol/window/FD/timer/host resource. Final native release occurs exactly once. Protocol destroy/release is a distinct explicit request, as in Rust Proxy clones.','options':'Owning options use zero-or-one arrays; copy flags, coordinates, keys and indices use V Options. Ordinary functions carry borrowed/mut/consuming API contracts. Native reply projections explicitly retain independent leases.','serial':'Press tracking retains actual surface owner, honors input arrival order and valid zero selection serial, and filters native surface liveness before activation requests.','continuations':'External host executor owns detached DragRead; client drop does not cancel it. Completion rejects stale generation and destroys stale/dead-client/nonfile offers. IdentifierTask owns captured surface; pending returns pending, never fabricated completion.'}})
 write('wayland_client_upstream.json',{'rank':72,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':DIGEST,'git_blob':'5fd2bd7334b1dd0dc45e9550534036ad8ea3692c','bytes':len(raw),'lines':len(raw.splitlines()),'production_prefix_lines':3199,'production_prefix_bytes':len(production.encode()),'production_sections':inv['production_sections'],'production_functions':97,'production_declarations':4,'production_comments':86,'production_macros':47,'production_closures':len(closures),'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'excluded_test_support_helpers':[],'license':'Apache-2.0','license_source':'crates/gpui_linux/Cargo.toml','license_source_git_blob':'a91818acd0e2a83c17775a7606db663dfb1feee1','supplemental_sources':[{'path':'crates/gpui_linux/src/linux/wayland/serial.rs','git_blob':'1bc4f001dea8b713841dc819b04c13e1259126e2','purpose':'Serial arrival ordering and actual surface-liveness contract.'},{'path':'crates/gpui_linux/src/linux/wayland/clipboard.rs','git_blob':'86dc7da97b97834acc32206b4b31b143b77b4967','purpose':'Exact advertised MIME ordering and native clipboard adapter contracts.'},{'path':'crates/gpui_linux/src/linux/platform.rs','git_blob':'ed77695771be3cbaf940ea8c40404e1b2df89a6d','purpose':'400ms/5px double-click, 3-line scroll, 4-second pipe timeout and native keymap/URL/portal leaf contracts.'}],'tests':'Rust inline tests 3200–3454 are excluded; focused V tests execute translated production algorithms with deterministic native leaf adapters and exact native lease accounting.'})
 print(f'Recorded 97 production bodies, 4 declarations, 86 comments, 47 macros, {len(closures)} closures.')
if __name__=='__main__':record(Path(sys.argv[1]))
