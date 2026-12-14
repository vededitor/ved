#!/usr/bin/env python3
"""Record rank76 exact production scope, comments, closures, derives and native mappings."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/gpui/src/randomized_element_tree.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA256='927f10a757519349c99c351dc458a4781a1b2338c9436149c60f8cdaff06d3d2'
PRIMARY=dict((int(line),symbol) for line,symbol in (row.split() for row in '''
43 topology_is_tall
51 topology_from_seed
76 config_new
91 config_with_cached_views
97 config_with_animation_density
104 config_with_hover_styles
111 config_with_paths
119 config_with_topology
125 config_with_entity_density
131 config_with_handler_density
137 config_seed
142 config_element_count
147 config_topology
152 config_entity_density
157 config_handler_density
177 bounds_new
187 bounds_with_topologies
199 bounds_with_entity_density
206 bounds_with_handler_density
213 bounds_sample
226 sample_range
253 record_root_render
260 record_entity_render
268 record_element_render
324 snapshot_descendant_count
335 snapshot_max_depth
352 snapshot_element_ids
360 snapshot_entity_count
371 snapshot_handler_count
382 snapshot_rebuild_element_paths
389 snapshot_node
643 tree_new
650 tree_new_with_config
657 tree_from_config
707 tree_from_snapshot
721 tree_from_snapshot_with_entities
731 tree_snapshot
748 tree_mutate
759 tree_apply_random_mutation
770 tree_apply_mutation
784 tree_random_element_id
791 tree_alternate_element_color
817 tree_churn_element_ids
825 tree_insert_child
833 tree_remove_child
842 apply_mutation_without_notification
951 insert_child_internal
973 remove_child_internal
1014 tree_recolor_children
1082 mutate_random_child
1169 reorder_child
1221 tree_synchronize_entities
1263 tree_notify_owner
1275 tree_render
1368 entity_render
1399 applied_root
1418 node_random
1438 node_element_count
1448 node_is_keyed
1462 features_random
1471 features_handler_count
1531 rich_layout_default
1577 popup_random
1589 popup_mutate
1605 rich_random
1624 rich_randomize_layout
1659 rich_mutate_one_layout_field
1759 rich_randomize_measured
1803 rich_mutate_measured
1874 rich_mutate_popup
1883 random_align_items
1893 random_justify_content
1903 random_align_self
1913 random_align_content
1940 text_style_default
1959 text_randomize
1986 text_mutate
2027 random_text_overflow
2036 random_line_clamp
2044 random_text_align
2052 random_text_kind
2060 apply_text_style
2124 rem_scope_id
2128 rem_scope_source_location
2132 rem_scope_request_layout
2145 rem_scope_prepaint
2159 rem_scope_paint
2186 measured_leaf_id
2190 measured_leaf_source_location
2194 measured_leaf_request_layout
2229 measured_leaf_prepaint
2240 measured_leaf_paint
2265 style_random_root
2285 style_random_child
2305 style_randomize_border
2311 style_mutate_layout
2347 render_node
2380 render_rich_text
2426 render_node_body
2825 insert_node
2844 random_parent_path
2850 random_node_path
2862 random_leaf_path
2879 parent_paths_with_multiple_children
2890 node_paths
2910 node_at_path
2918 node_at_path_mut
2926 children_at_path
2936 children_at_path_mut
2946 nearest_entity_id
2959 normalized_density
2967 random_color
2976 random_opacity
'''.strip().splitlines()))
HELPERS={657:['seed_rng','data_new','registry_new'],707:['seed_rng','data_new','registry_new'],731:['data_snapshot','snapshot_clone'],791:['color_equal'],842:['mutate_snapshot','data_replace','purge_removed_scroll_handles'],973:['purge_removed_scroll_handles'],1014:['path_starts_with','owner_value','owner_option'],1221:['clone_data','downgrade_registry','host_create','clone_entity'],1263:['registry_get','host_call'],1368:['upgrade_registry','data_snapshot'],1624:['optional_f32','random_pair','random_inset'],1659:['toggle_float'],2132:['host_child_phase'],2145:['host_child_phase'],2159:['host_child_phase'],2194:['measured_leaf_measure'],2380:['styled_highlights','interactive_hover_handler'],2426:['scroll_handle','attach_scroll','uniform_list_handle','render_uniform_list','list_handle','render_list','list_scroll','uniform_list_rows','list_row','spinner_opacity','canvas_paths','canvas_paint','canvas_prepaint','action_handler','click_handler'],2967:['random_f32']}
DERIVES={22:['action_clone','action_default','action_equal','action_metadata'],27:['topology_clone','topology_equal','topology_debug'],62:['config_clone','config_equal','config_debug'],168:['bounds_clone','bounds_equal','bounds_debug'],238:['work_counters_clone','work_counters_default','work_counters_equal','work_counters_debug'],314:['snapshot_clone','snapshot_equal','snapshot_debug'],410:['mutation_kind_clone','mutation_kind_equal','mutation_kind_debug'],498:['mutation_clone','mutation_equal','mutation_debug'],610:['locality_clone','locality_equal','locality_debug'],622:['recolored_clone','recolored_equal','recolored_debug'],1348:['render_options_clone','render_options_equal','render_options_debug'],1408:['node_clone','node_equal','node_debug'],1453:['features_clone','features_equal','features_debug'],1476:['style_clone','style_equal','style_debug'],1498:['rich_clone','rich_equal','rich_debug'],1565:['popup_clone','popup_equal','popup_debug'],1923:['text_clone','text_equal','text_debug'],2079:['text_kind_clone','text_kind_equal','text_kind_debug'],2086:['measured_clone','measured_equal','measured_debug'],2330:['child_mutation_clone']}
CLOSURES={1250:['tree_synchronize_entities','clone_data','downgrade_registry','clone_host'],1267:['tree_notify_owner','host_call'],2139:['rem_scope_request_layout','host_child_phase'],2154:['rem_scope_prepaint','host_child_phase'],2169:['rem_scope_paint','host_child_phase'],2202:['measured_leaf_measure'],2386:['styled_highlights'],2420:['interactive_hover_handler'],2573:['action_handler'],2592:['spinner_opacity'],2636:['uniform_list_handle'],2663:['uniform_list_rows'],2665:['list_row'],2683:['list_handle','list_scroll'],2706:['list_row'],2740:['canvas_prepaint'],2741:['canvas_paths','canvas_paint'],2770:['render_node'],2799:['attach_scroll','scroll_handle'],2807:['click_handler']}
CAPTURES={1250:'EntityCore owns shared snapshot/cache state and Host, with a Weak registry link; registry owns child entities without a strong cycle.',2202:'MeasuredLeaf copies intrinsic Size; the layout leaf must retain this scalar measurement capture.',2592:'RenderSpec owns copied spinner color,800ms repeat metadata and unchanged node ID; spinner_opacity evaluates the callback locally.',2663:'RenderSpec owns item dimensions/color; RenderPlan retains the native uniform-list handle with its Host parent.',2706:'RenderSpec owns item dimensions/color; RenderPlan retains the native ListState with its Host parent.',2741:'RenderSpec owns paths flag,border color/width and bend; six path geometries are generated in V and dispatched to typed tessellation/paint leaves.'}
def write(name,value):(repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA256
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True);inv['file']=SOURCE
 assert inv['production_sections']==[{'start_line':1,'end_line':2979}]
 assert len(inv['functions'])==122 and sum(not f['test_only'] for f in inv['functions'])==113 and len(inv['comments'])==206
 write('randomized_element_tree_source_inventory.json',inv)
 ledger='randomizedelementtree/source_comments.v';lines=['// SPDX-License-Identifier: Apache-2.0','// Original production comments from Zed Industries, Inc., preserved verbatim.','module randomizedelementtree',''];comments=[]
 for index,item in enumerate(inv['comments'],1):
  marker=f"randomized_element_tree.rs:L{item['line']}:C{index:03d}";lines+=['// '+marker]+['// '+text for text in item['text'].splitlines()]+[''];comments.append({'source_line':item['line'],'text':item['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines));write('randomized_element_tree_comment_preservation.json',{'source':SOURCE,'comments':comments})
 found=declarations('randomizedelementtree');functions=[]
 for original in inv['functions']:
  item={k:original[k] for k in ['rust_owner','rust_name','source_line','end_line']}
  if original['test_only']:item.update(status='excluded_test',v_symbols=[],v_files=[],reason='Explicit cfg(test) helper; comments preserved.')
  else:
   symbols=[PRIMARY[original['source_line']],*HELPERS.get(original['source_line'],[])];assert all(s in found for s in symbols),symbols;item.update(status='translated',v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
  functions.append(item)
 production=''.join(raw.decode().splitlines(keepends=True)[:2979]);masked,_=mask_rust(production)
 def at(line):return min([f for f in functions if f['source_line']<=line<=f['end_line'] and f['status']=='translated'],key=lambda f:f['end_line']-f['source_line'])['v_symbols']
 macros=[]
 for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:match.start()].count('\n')+1;symbols=at(line);macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 assert len(macros)==7
 closures=[]
 for match in re.finditer(r'(?:\b(?:async\s+)?move\s+|(?<=[(,=])\s*|\breturn\s+|=>\s*)(\|[^|]*\|)',masked):
  line=masked[:match.start(1)].count('\n')+1;symbols=CLOSURES.get(line,at(line));closures.append({'source_line':line,'source_parameters':production[match.start(1):match.end(1)],'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),'ownership':CAPTURES.get(line,'Synchronous closure lowered to explicit local branches/loops over borrowed state or copied values; no escaping borrowed capture.')})
 assert len(closures)==88,len(closures)
 derives=[]
 for match in re.finditer(r'#\[derive\((.*?)\)\]',masked,re.S):
  line=masked[:match.start()].count('\n')+1;symbols=DERIVES[line];assert all(s in found for s in symbols),symbols;derives.append({'source_line':line,'source_traits':match[1].strip(),'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 assert len(derives)==20
 captures=[]
 for match in re.finditer(r'\bmove\s*\|',masked):
  line=masked[:match.end()-1].count('\n')+1;symbols=CLOSURES[line];captures.append({'source_line':line,'status':'translated','ownership':CAPTURES[line],'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 write('randomized_element_tree_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'randomizedelementtree','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],'move_capture_ownership':captures,'ownership_adaptations':{'snapshot':'Owned live-node arena,ordered roots/children and retained getters; checked indices replace escaping mutable borrows.','shared_state':'Arc-owned shared snapshot/caches; registry strongly owns entities and entities hold Weak registry links. Drop explicitly clears shared owned descendants.','native_context':'seed_rng/host_create retain resource and parent context; resource final release runs before dropping its parent owner.','render_captures':'RenderPlan owns concrete specifications,native leases and entities; callbacks retain copied scalar/string captures and resource Host parents.','rng':'No replacement PRNG in production: owning exact rand::StdRng seed and typed distribution leaves preserve conditional call order and ranges.','derive':'Local Rust variant/field/option/tuple/recursive Debug composition plus exact numeric Debug leaf. Hsla equality uses f32 bits and cascades through containing comparisons.','recursion':'Explicit traversal stacks replace optional stacksafe recursion.','counters':'Production WorkCounters and three record functions are source-defined no-ops; nine cfg(test) helpers excluded.'}})
 write('randomized_element_tree_upstream.json',{'rank':76,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA256,'git_blob':'6fa7efa94e986ebd1e2e9ec7324093432ad7dcba','bytes':len(raw),'lines':raw.count(b'\n'),'production_prefix_lines':2979,'production_prefix_bytes':len(production.encode()),'production_functions':113,'excluded_cfg_test_helpers':9,'production_comments':206,'production_macros':7,'closure_records':88,'derive_records':20,'move_capture_records':len(captures),'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'Apache-2.0','license_source':'crates/gpui/Cargo.toml','tests':'Inline Rust tests2980–3495 and nine cfg(test) helpers excluded. Every production benchmark-support body is translated; independent V behavior and ownership regressions exercise local semantics and lifetime boundaries.'})
 assert check('randomizedelementtree','randomized_element_tree_translation_map.json','randomized_element_tree_source_inventory.json',113)
 assert check_ranked_comments_and_macros('randomizedelementtree','randomized_element_tree','randomized_element_tree.rs',206,2979,7)
 print(f'Recorded113 bodies,9 excluded helpers,206 comments,7 macros,88 closures,20 derives,{len(captures)} move captures.')
if __name__=='__main__':record(Path(sys.argv[1]))
