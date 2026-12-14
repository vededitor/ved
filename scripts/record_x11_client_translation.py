#!/usr/bin/env python3
"""Record pinned rank-82 production, comment, macro, closure and derive coverage."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/gpui_linux/src/linux/x11/client.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
DIGEST='15f000a62b675faf67cbad749b9a22e1d955155f1fb2ac6c6380fca2beb97a51'
PRIMARY={90:'window_ref_handle',94:'window_ref_visibility',109:'window_ref_deref',134:'event_handler_error_display',143:'connection_error_from',149:'xim_error_from',248:'get_client',252:'drop_window',277:'update_ime_position',331:'connection_deref',337:'drop_connection',363:'attach',571:'register_sources',648:'has_windows',652:'graphical_environment',656:'process_x11_events',821:'enable_ime',865:'reset_ime',878:'get_window',886:'handle_event',1518:'handle_xim_callback_event',1532:'xim_handle_event',1563:'xim_handle_commit',1575:'xim_handle_preedit',1615:'handle_keyboard_layout_change',1639:'compositor_name',1643:'with_common',1648:'keyboard_layout',1653:'displays',1668:'primary_display',1680:'is_screen_capture_supported',1685:'screen_capture_sources',1693:'open_window',1762:'set_cursor_style',1808:'hide_cursor_until_mouse_moves',1812:'is_cursor_visible',1816:'open_uri',1825:'reveal_path',1834:'write_to_primary',1847:'write_to_clipboard',1861:'read_from_primary',1870:'read_from_clipboard',1887:'active_window',1897:'window_stack',1937:'window_identifier',1951:'has_xim',1955:'take_xim',1970:'restore_xim',1975:'update_refresh_loop',2056:'start_refresh_loop',2096:'get_cursor_icon',2160:'get_or_create_invisible_cursor',2171:'state_hide_cursor_until_mouse_moves',2197:'restore_cursor_after_hide',2228:'mode_refresh_rate',2241:'handle_visibility_changed',2255:'fp3232_to_f32',2259:'detect_compositor_gpu',2282:'check_compositor_present',2351:'check_gtk_frame_extents_supported',2380:'xdnd_is_atom_supported',2389:'xdnd_get_supported_atom',2417:'xdnd_send_finished',2439:'xdnd_send_status',2462:'current_pointer_device_states',2518:'is_pointer_device',2523:'scroll_data_to_axis_state',2534:'reset_all_pointer_device_scroll_positions',2542:'reset_pointer_device_scroll_positions',2547:'get_scroll_delta_and_update_state',2561:'get_axis_scroll_delta_and_update_state',2579:'make_scroll_wheel_event',2602:'create_invisible_cursor',2624:'get_scale_factor',2699:'get_randr_scale_factor',2735:'legacy_get_randr_scale_factor',2836:'get_dpi_factor',2866:'valid_scale_factor',2871:'xkb_state_for_key_event'}
HELPERS={2624:['display_f32'],2228:['mode_refresh_rate_logged'],277:['xim_attributes','spot','rust_f32_to_u32'],337:['Connection.drop','remove_registration'],363:['new_client','register_sources','drop_connection','query','acquire','clone_host'],571:['callback_dispatch','portal_event'],656:['poll_event_batch','flush_pending'],821:['xim_attributes'],886:['handle_client_message','handle_selection','handle_xkb_state','handle_key','handle_button','handle_motion','handle_leave','handle_pinch','rust_lines','event_position','modifiers_from_event','button_from_detail','pressed_button','same_button'],1575:['xim_attributes'],1693:['query','acquire'],1975:['crtc_request','crtc_reply'],2056:['callback_dispatch'],2096:['append_owners','cursor_names_debug','debug_string'],2171:['set_native_cursor'],2197:['set_native_cursor','cursor_style_debug'],2351:['native_u32'],2389:['native_u32'],2561:['valuator_axis_index'],2735:['crtc_request','crtc_reply','output_request','output_reply','rust_collection_order']}
DERIVES={124:['event_handler_error_debug'],154:['default_xdnd','xdnd_debug'],162:['pointer_device_state_debug'],168:['default_scroll_axis_state','scroll_axis_state_debug','debug_f32'],244:['clone_weak_client','WeakClient.clone'],567:['clone_client','Client.clone']}
def write(name,value):(repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n')
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==DIGEST
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE;inv['production_last_line']=2902
 assert len(inv['functions'])==79 and len(inv['comments'])==92
 assert inv['production_sections']==[{'start_line':1,'end_line':2902}]
 write('x11_client_source_inventory.json',inv)
 ledger='x11client/source_comments.v'
 lines=['// SPDX-License-Identifier: Apache-2.0','// Copyright Zed Industries, Inc. Production comments retained verbatim.','module x11client','','// Indexed source-comment ledger. Ownership and native adapter notes accompany the translated bodies.','']
 comments=[]
 for index,c in enumerate(inv['comments'],1):
  marker=f"client.rs:L{c['line']}:C{index:03d}"
  lines+=['// '+marker,*['// '+line for line in c['text'].splitlines()],'']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('x11_client_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found=declarations('x11client');mapped=[]
 for f in inv['functions']:
  symbols=list(dict.fromkeys([PRIMARY[f['source_line']],*HELPERS.get(f['source_line'],[])]))
  for symbol in symbols:assert symbol in found,symbol
  item={k:f[k] for k in ('rust_owner','rust_name','source_line','end_line')}
  item.update(status='translated',v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
  mapped.append(item)
 production=''.join(raw.decode().splitlines(keepends=True)[:2902]);masked,_=mask_rust(production)
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1
  enclosing=next(f for f in mapped if f['source_line']<=line<=f['end_line'])
  symbols=enclosing['v_symbols']
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),**({'log_level':m[1].split('::')[-1]} if m[1].startswith('log::') else {})})
 assert len(macros)==47
 lexical=json.loads((ROOT/'build/integration_82_84_86/lexical_sites.json').read_text())['82']
 closures=[]
 for c in lexical['closures']:
  line=c['source_line'];enclosing=next(f for f in mapped if f['source_line']<=line<=f['end_line'])
  symbols=enclosing['v_symbols']
  capture='Immediate Rust closure lowered to the enclosing V control flow; owned outgoing values are cloned and temporary owners are scoped.'
  if line in [591,605,640,2064,2077]:capture='Deferred event-loop callback owns connection and loop/service leases plus WeakClient. Upgrades are temporary strong owners; dead clients stop refresh timers and otherwise continue idle sources. Presentation signal timestamp is copied.'
  elif line==501:capture='Rc::new_cyclic lowered to Arc[ClientCore] plus explicit WeakClient capture creation when sources/timers/windows register; no strong client cycle.'
  elif line in [304,843,1598]:capture='Immediate IC attribute builder is lowered to xim_attributes with copied saturated/wrapped spot coordinates; native XIM owners remain retained across the request.'
  closures.append({**c,'rust_owner':enclosing['rust_owner'],'rust_function':enclosing['rust_name'],'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),'capture_ownership':capture})
 assert len(closures)==81
 derives=[]
 for d in lexical['derives']:
  symbols=DERIVES[d['source_line']]
  derives.append({**d,'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),'semantics':'Default initializes the source fields; Clone retains the exact Arc/Weak identity; Debug emits source variant/field names and ordering, with native dependency Debug leaves where necessary.'})
 support=[s for s,p in found.items() if not p.endswith('_test.v') and s not in {x for row in mapped for x in row['v_symbols']} and s not in {x for row in derives for x in row['v_symbols']}]
 write('x11_client_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'x11client','functions':mapped,'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],'support_symbols':support,'closure_lowering':'Immediate filtering/mapping/builders are local V loops; source/timer/runnable closures are owned Callback values with retained native contexts and WeakClient. The ready identifier future is a value snapshot; native screen capture returns an owning receiver. Native leaves do not replace source-local event ordering, cursor selection, refresh scheduling, compositor/DPI fallback, clipboard cache, XIM handoff or input algorithms.','ownership_adaptations':{'connection':'Nonclone Connection removes source/refresh registrations, forgets windows outside the state lock, then releases its Client owner. Arc Client clones prolong the connection itself.','native':'Query factory results retain both original returned owner and all borrowed native argument/Host service owners. Child final release occurs before retained context release. Native ID leases, cookie owners and actual resources are distinct adapter responsibilities.','options':'Owning optional state is zero-or-one owned arrays. Copy scalar Options are preserved. Public consuming functions clone independent outgoing fields to avoid measured partial-move cleanup defects.','callbacks':'External executor owns each registered Callback. Each owns connection/loop and WeakClient; common after-runnable is cleared before state release. Timer computes skipped-frame catch-up locally.','locks':'GPUI input, visibility, refresh and IME callbacks run after releasing state locks at the source-defined callback points.'}})
 write('x11_client_upstream.json',{'rank':82,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':DIGEST,'git_blob':'1a5fc8f1b2ab165f76c0fe304ff0aacfd5dbfdfa','bytes':len(raw),'lines':len(raw.splitlines()),'production_prefix_lines':2902,'production_prefix_bytes':len(production.encode()),'production_sections':inv['production_sections'],'production_functions':79,'production_declarations':0,'production_comments':92,'production_macros':47,'production_closures':81,'production_derives':6,'production_async_blocks':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'excluded_test_support_helpers':[],'license':'Apache-2.0','license_source':'crates/gpui_linux/Cargo.toml','license_source_git_blob':'a91818acd0e2a83c17775a7606db663dfb1feee1','license_source_sha256':'d419e8b98de3a9f42a1b20e2e09c4e0cbf4f4a97f9d77c07a430c90cc0ba58f8','tests':'Inline Rust tests 2903–3221 are excluded. Focused V regressions execute production algorithms with owning typed deterministic native adapters and final-release accounting.'})
 print('Recorded 79 production bodies, 92 comments, 47 macros, 81 closures and 6 derive sites.')
if __name__=='__main__':record(Path(sys.argv[1]))
