#!/usr/bin/env python3
"""Record rank86 from the exact pinned Rust source, including every lexical closure."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros

ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/terminal_view/src/terminal_element.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA256='a7de97251aa7a5221e752f2a8e3df27a45aca347cf86ed5414db08dc2b2d9a1e'
PRIMARY={60:'display_cursor_from',67:'display_cursor_line',71:'display_cursor_col',83:'layout_point_new',87:'layout_point_line',91:'layout_point_column',107:'batched_text_run_new',124:'batched_can_append',132:'batched_append_char',136:'batched_append_zero_width',142:'batched_append_char_internal',150:'batched_paint',197:'block_rect_new',206:'block_rect_paint',226:'block_rect_line',239:'layout_rect_new',247:'layout_rect_paint',281:'background_region_new',291:'background_region_with_extents',307:'background_can_merge',326:'background_merge',336:'TerminalLayoutCell.point',337:'TerminalLayoutCell.cell',341:'indexed_cell_point',345:'indexed_cell_cell',351:'borrowed_indexed_cell_point',355:'borrowed_indexed_cell_cell',360:'merge_background_regions',407:'interactivity',415:'terminal_element_new',439:'layout_grid',643:'cursor_position',659:'is_decorative_character',685:'is_app_chosen_exact_color',695:'sextant_char_to_filled_bits',710:'quadrant_char_to_filled_bits',728:'block_char_to_rect',752:'shade_char_to_opacity',764:'collect_block_element_regions',829:'push_block_element_region',860:'block_element_regions_to_rects',876:'cell_style',958:'register_mouse_listeners',1096:'rem_size',1121:'element_id',1125:'source_location',1129:'request_layout',1177:'prepaint',1589:'paint',1784:'selected_text_range',1802:'marked_text_range',1810:'text_for_range',1820:'replace_text_in_range',1845:'replace_and_mark_text_in_range',1858:'unmark_text',1864:'bounds_for_range',1879:'apple_press_and_hold_enabled',1883:'character_index_for_point',1893:'is_blank',1913:'to_highlighted_range_lines',1977:'convert_color'}
HELPERS={124:['font_equal','hsla_equal','optional_color_equal','decoration_equal'],150:['shape_line','paint_shaped','length_pixels'],206:['call'],247:['floor32','ceil32'],341:['IndexedCell.point'],345:['IndexedCell.cell'],351:['BorrowedIndexedCell.point'],355:['BorrowedIndexedCell.cell'],415:['create','retain_native','retain_blocks','clone_native','clone_host'],439:['layout_grid_from_interfaces','layout_cells_from_interfaces','flush_batch','cell_style','merge_background_regions','block_element_regions_to_rects'],643:['num_lines','next_up_f32','rust_f32_to_u64'],764:['block_char_to_rect','quadrant_char_to_filled_bits','sextant_char_to_filled_bits','shade_char_to_opacity','push_block_element_region'],876:['contrast_color','font_equal','hsla_equal','range_contains'],958:['dispatch_callback','dispatch_left_down','dispatch_mouse_move','dispatch_mouse_up','dispatch_other_down','dispatch_scroll','downgrade_native','upgrade_native'],1129:['snapshot','call','length_pixels'],1177:['terminal_font','terminal_text_style','terminal_dimensions','viewport_grid','visible_cells','prepaint_cursor','render_block','rust_char_is_whitespace','intersect_bounds','bounds_contains','pixels_cmp','pixels_max','pixels_min','rust_f32_to_i32','rust_f32_to_u64','next_up_f32'],1589:['paint_marked_text','register_mouse_listeners','bind_input','dispatch_modifiers','to_highlighted_range_lines','batched_paint','block_rect_paint','layout_rect_paint'],1820:['upgrade_native','call'],1864:['snapshot'],1913:['saturating_add_i32','num_lines','num_columns','next_up_f32']}
OWNERSHIP={
 107:'Consumes TextRun and clones its outgoing owned font fields before aggregate cleanup. UTF-8 text owns independent storage; cell_count and byte length retain their separate roles.',
 124:'Borrows the batch/style. Font family/features/fallback payload compare by contents, FontWeight uses f32 PartialEq, colors use Hsla total_cmp bit equality, decoration options preserve presence.',
 132:'Mutably borrows the owning batch; ordinary append helper preserves UTF-8 byte lengths and cell count separately.',
 136:'Borrows the zero-width rune slice and mutably borrows the batch. Appending combining characters never increments cell_count.',
 150:'Borrows batch and Host; shaped-line native owner retains its service until final release. Only painting errors are logged, matching log_err.',
 336:'Real V interface declaration; scalar point copies. Both owned IndexedCell and borrowed-wrapper implementations are provided.',
 337:'Real V interface declaration; Rust nested borrow becomes an independent owning Cell snapshot, avoiding the measured returned-nested-borrow enforcement gap.',
 360:'Consumes Regions wrapper; cloned outgoing Copy regions prevent aggregate partial-move cleanup defects. Stable repeated merge order is preserved.',
 407:'Returns a mutable interactivity borrow tied to the caller-owned TerminalElement; underlying native interactivity owns all sibling bindings/style state.',
 415:'Consumes terminal/view/focus/weak workspace/blocks/Host. Shared parent keepers attach to the original Arc allocation, preserving weak entity identity. Focus tracks a strong independent clone; workspace remains weak.',
 439:'Borrows input/style/Host and owns batches, region vectors and the contrast cache. Consecutive source-line chunks enumerate screen rows. Current batch uses a zero-or-one owner array; outgoing batches clone before clearing the old owner.',
 876:'Borrows the cell/style, mutably borrows an owning contrast cache, and returns an independently owned Font/TextRun. Cache keys compare Hsla bits, including signed zero and NaN payloads.',
 958:'Left/down/move/up callbacks retain terminal/focus and relevant view/hitbox owners. Scroll retains only weak view plus strong Host service context. Native registration consumes Callback; dispatch uses original source guards and event-copy rules.',
 1096:'Synchronous settings borrow lowered to an owning snapshot; scalar optional rem size copies.',
 1121:'Returns zero-or-one independent retained ElementId native owner, preserving every opaque ElementId variant.',
 1129:'Mutable element access preserves occlusion state. Global/inspector IDs are forwarded as borrowed scalar identities to the native interactivity operation; local dimensions are computed in V.',
 1177:'Scoped native interactivity, owned snapshots and typed factories surround local font selection, snapping, viewport filtering, hover matching and cursor construction. Layout retains hitbox/shaped cursor/tooltip/block owners. Returned children retain original service parent identities.',
 1589:'Borrows element and mutably borrows layout. Cursor/tooltip/block options are taken once via independent clone-and-clear ownership. Input handler and modifier callback transfer retained captures to native registration. Content mask/interactivity scopes restore in order.',
 1784:'Read-only view snapshot; return is copy-only Option. Alternative-screen mode does not disable the zero-length selection.',
 1810:'Source-defined None/no-op; ignores the range and leaves the caller adjusted-range value unchanged.',
 1820:'Borrows incoming text and owns copies passed to synchronous native mutations. Read-only guard precedes clear/commit. Weak workspace upgrades only after commit, then invalidation precedes remote-project telemetry.',
 1845:'Copies new marked text into the view leaf. Source has no read-only guard and ignores both ranges.',
 1858:'Synchronous clear_marked_text native leaf; view and Host remain owned by the input handler.',
 1864:'Reads terminal bounds before testing optional cursor bounds. Copy-only result shifts X by UTF16 start; end is intentionally unused.',
 1879:'Source-defined false; no invented Apple press-and-hold implementation.',
 1883:'Source-defined None; no invented point-to-character behavior.',
 1893:'Pure borrowed Cell predicate; ALL_UNDERLINES, INVERSE and STRIKEOUT are visible modifiers, while bold/italic/dim alone do not make a default blank visible.',
 1913:'Borrowed layout/range becomes owning HighlightLines wrapper. Uses saturated offset/addition, inclusive bottom row and inclusive final column exactly.',
 1977:'Named color selection remains local. RGB/indexed conversion is a typed sibling leaf, preserving full Theme and active Color payload.'
}
DERIVES={53:('Copy, Clone',['clone_display_cursor']),76:('Copy, Clone, Debug, Default',['clone_layout_point','debug_layout_point','default_layout_point']),97:('Debug',['debug_batched_text_run']),188:('Clone, Debug',['clone_block_rect','debug_block_rect']),231:('Clone, Debug, Default',['clone_layout_rect','debug_layout_rect','default_layout_rect']),271:('Debug, Clone',['debug_background_region','clone_background_region'])}

def write(name,data):
 (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')

def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA256
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE;inv['production_last_line']=2019
 assert len(inv['functions'])==61 and sum(bool(f.get('declaration_only')) for f in inv['functions'])==2
 assert len(inv['comments'])==163 and inv['production_sections']==[{'start_line':1,'end_line':2019}]
 write('terminal_element_source_inventory.json',inv)
 ledger='terminalelement/source_comments.v';lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module terminalelement',''];comments=[]
 for i,c in enumerate(inv['comments'],1):
  marker=f"terminal_element.rs:L{c['line']}:C{i:03d}";lines+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('terminal_element_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found={symbol:path for symbol,path in declarations('terminalelement').items() if not path.endswith('_test.v')}
 def v_record(symbols):
  assert all(s in found for s in symbols),[s for s in symbols if s not in found]
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 mapped=[]
 for f in inv['functions']:
  symbols=[PRIMARY[f['source_line']],*HELPERS.get(f['source_line'],[])]
  mapped.append({key:f[key] for key in ['rust_owner','rust_name','source_line','end_line']}|{'status':'translated','declaration_only':bool(f.get('declaration_only'))}|v_record(symbols))
 def owner_at(line):
  return next(f for f in mapped if f['source_line']<=line<=f['end_line'])
 production=''.join(raw.decode().splitlines(keepends=True)[:2019]);masked,_=mask_rust(production)
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1;owner=owner_at(line)
  macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated'}|v_record(owner['v_symbols']))
 assert len(macros)==8
 closures=[];closing=set()
 for m in re.finditer(r'\|',masked):
  start=m.start()
  if start in closing or (start>0 and masked[start-1]=='|'):continue
  before=masked[max(0,start-120):start]
  if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$',before):continue
  end=masked.find('|',start+1)
  if end<0 or re.search(r'[;{}]',masked[start+1:end]):continue
  closing.add(end);line=masked[:start].count('\n')+1;owner=owner_at(line)
  closures.append({'source_line':line,'source_parameters':production[start:end+1],'status':'translated','ownership':OWNERSHIP.get(owner['source_line'],'Synchronous lexical closure borrows retained snapshots; scalar copies and independently owned return aggregates preserve the source lifetime.')}|v_record(owner['v_symbols']))
 assert len(closures)==42,len(closures)
 derives=[{'source_line':line,'rust_derive':traits,'status':'translated','contract':'Local Rust type names, original field order and original field labels compose derived Debug; dependency string/float/font/TextRun/AbsoluteLength/Hsla Debug is a typed exact native leaf. Clone retains value identity and Default is zero/default source fields.'}|v_record(symbols) for line,(traits,symbols) in DERIVES.items()]
 write('terminal_element_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'terminalelement','functions':mapped,'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],'excluded_macros':[],'ownership_adaptations':OWNERSHIP,'support_symbols':v_record(sorted(found)),'trait_contracts':['TerminalLayoutCell point/cell declarations plus IndexedCell and borrowed wrapper implementations','InteractiveElement mutable interactivity borrow and StatefulInteractiveElement marker through owned native interactivity','Element request_layout/prepaint/paint lifecycle; unit request-layout state is erased','InputHandler source defaults/IME/read-only behavior, retained view and weak workspace','Source Copy/Clone/Debug/Default derives accounted at all6 attribute sites'],'macro_contracts':{'matches!':'Equivalent local discriminator/range predicates with original short-circuit guards.','unreachable!':'Local panic in hidden-cursor arm after visibility guard.','log::debug!':'Exact source format templates, ordered arguments and elapsed monotonic durations are passed to the native logger leaf, which performs its standard level check and duration Debug formatting.'}})
 dependencies=[]
 depfile=ROOT/'build/terminal_element/dependencies/provenance.json'
 if depfile.exists():dependencies=json.loads(depfile.read_text())
 write('terminal_element_upstream.json',{'rank':86,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA256,'git_blob':'fa5285be669a2745706c48fa0d077c0d3b7ab79c','bytes':len(raw),'lines':raw.count(b'\n'),'production_prefix_lines':2019,'production_prefix_bytes':len(production.encode()),'production_bodies':59,'interface_declarations':2,'production_entries':61,'production_comments':163,'production_macros':8,'closure_records':42,'derive_sites':6,'async_blocks':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'excluded_helpers':0,'license':'GPL-3.0-or-later','license_source':'crates/terminal_view/Cargo.toml','cargo_git_blob':'de0b777ee3093fc39eeb7a7b386ce4f52dd7eadf','cargo_sha256':'b3a5a43c335259cada25899017a49056d154434219192ea19b7bf09dea5d2faa','additional_dependencies':dependencies,'tests':'Inline Rust tests2020–3127 are excluded. Focused V regressions exercise local algorithms, native boundaries, original weak identity and exact final release.'})
 assert check('terminalelement','terminal_element_translation_map.json','terminal_element_source_inventory.json',61)
 assert check_ranked_comments_and_macros('terminalelement','terminal_element','terminal_element.rs',163,2019,8)
 print('Recorded59 bodies,2 interface declarations,163 comments,8 macros,42 closures and6 derives.')

if __name__=='__main__':record(Path(sys.argv[1]))
