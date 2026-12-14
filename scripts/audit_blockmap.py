#!/usr/bin/env python3
"""Record pinned rank-36 production function and comment coverage."""
from repository_layout import repo_path
import hashlib, json, pathlib, re, sys
from source_inventory import inventory
ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = 'crates/editor/src/display_map/block_map.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SYMBOLS = {
87:'BlockSnapshot.wrap',96:'CustomBlockId.element_id',117:'BlockPoint.block_row',132:'BlockPointCursor.reset',137:'BlockPointCursor.map',175:'BlockPlacement.start',184:'BlockPlacement.end',193:'BlockPlacement.as_ref',202:'BlockPlacement.map',214:'BlockPlacement.tie_break',226:'placement_anchor_cmp',234:'placement_to_wrap_row',293:'BlockProperties.debug',347:'BlockId.element_id',358:'BlockId.str',399:'Block.id',417:'Block.has_height',427:'Block.height',437:'Block.style',447:'Block.place_above',457:'Block.place_near',467:'Block.place_below',480:'Block.is_replacement',490:'Block.is_header',500:'Block.is_buffer_header',512:'Block.debug',582:'companion_view',598:'CompanionViewMut.into_view',609:'CompanionViewMut.as_ref',630:'companion_view_mut',653:'new_block_map',685:'BlockMap.read',707:'BlockMap.write',760:'BlockMap.insert_block_raw',786:'BlockMap.retain_blocks_raw',800:'BlockMap.blocks_raw',806:'BlockMap.sync',1202:'BlockMap.replace_blocks',1212:'BlockMap.header_and_footer_blocks',1299:'BlockMap.spacer_blocks',1351:'determine_spacer',1571:'sort_blocks',1642:'push_isomorphic',1679:'block_point',1687:'BlockPoint.point',1693:'BlockPoint.set_point',1701:'BlockMapReader.read_snapshot',1707:'BlockMapReader.replace_snapshot',1714:'BlockMapReader.row_for_block',1751:'balancing_block',1798:'companion_view',1811:'BlockMapWriter.insert',1897:'BlockMapWriter.resize',1976:'BlockMapWriter.remove',2056:'BlockMapWriter.remove_intersecting_replace_blocks',2074:'BlockMapWriter.disable_header_for_buffer',2081:'BlockMapWriter.fold_buffers',2091:'BlockMapWriter.unfold_buffers',2101:'BlockMapWriter.fold_or_unfold_buffers',2168:'BlockMapWriter.blocks_intersecting_buffer_range',2203:'BlockSnapshot.has_replacement_blocks',2224:'BlockSnapshot.chunks',2266:'BlockSnapshot.row_infos',2288:'BlockSnapshot.blocks_in_range',2322:'BlockSnapshot.sticky_header_excerpt',2346:'BlockSnapshot.block_for_id',2386:'BlockSnapshot.max_point',2396:'BlockSnapshot.longest_row',2401:'BlockSnapshot.longest_row_in_range',2453:'BlockSnapshot.line_len',2473:'BlockSnapshot.is_block_line',2479:'BlockSnapshot.is_folded_buffer_header',2488:'BlockSnapshot.is_line_replaced',2504:'BlockSnapshot.clip_point',2565:'BlockSnapshot.block_point_cursor',2573:'BlockSnapshot.to_block_point',2595:'BlockSnapshot.to_wrap_point',2627:'BlockSnapshot.replacement_block_input_range',2636:'BlockChunks.advance',2677:'BlockChunks.next',2781:'BlockRows.next',2828:'Transform.summary',2836:'zero_summary',2840:'TransformSummary.add_summary',2852:'zero_wrap_row',2856:'WrapRow.add_summary',2862:'zero_block_row',2866:'BlockRow.add_summary',2874:'BlockContext.app_ref',2880:'BlockContext.append_app_event',2887:'CustomBlock.render',2892:'CustomBlock.start',2897:'CustomBlock.end',2901:'CustomBlock.style',2905:'CustomBlock.properties',2920:'CustomBlock.debug',2931:'offset_for_row'}
def save(name,obj):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(obj,indent=2,ensure_ascii=False)+'\n')
path = pathlib.Path(sys.argv[1]); raw = path.read_bytes()
assert len(raw) == 235425
inv = inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True)
inv['file'] = SOURCE
save('block_map_source_inventory.json',inv)
rx = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',re.M)
locations = {}
for file in (ROOT/'modules/editor/blockmap').glob('*.v'):
    if file.name.endswith('_test.v'): continue
    text = file.read_text()
    for match in rx.finditer(text):
        owner = match[1].split('[',1)[0].split()[-1].lstrip('&') if match[1] else match[2]
        symbol = (owner+'.' if owner else '')+match[3]
        locations[symbol] = {'file':str(file.relative_to(ROOT)),'line':text.count('\n',0,match.start())+1}
functions=[]
for item in inv['functions']:
    mapped={k:item[k] for k in ('rust_owner','rust_name','source_line','end_line')}
    if item['test_only']:
        mapped.update(status='excluded_test',v_symbols=[],reason='#[cfg(test)] helper with an intervening tracing attribute.')
    else:
        fields={1693:['BlockPoint.row','BlockPoint.column'],1707:['BlockMapReader.snapshot'],2880:['BlockContext.app']}
        if item['source_line'] in fields:
            mapped.update(status='translated',mapping_kind='field',v_symbols=fields[item['source_line']],v_locations=[{'file':'blockmap/types.v'}],notes='Rust DerefMut lowers to direct V pub mut field access; no synthetic setter is needed.')
        else:
            symbol=SYMBOLS[item['source_line']]; assert symbol in locations,symbol
            mapped.update(status='translated',v_symbols=[symbol],v_locations=[locations[symbol]])
    functions.append(mapped)
assert sum(not f['test_only'] for f in inv['functions']) == 97
assert len(inv['comments']) == 83
save('block_map_translation_map.json',{'source':SOURCE,'commit':COMMIT,'module':'blockmap','production_function_bodies':97,'functions':functions,
 'macros':[{'rust_name':'impl_for_row_types!','source_line':112,'v_symbols':['BlockRow.add','BlockRow.sub','BlockRow.saturating_sub','BlockRow.add_summary','zero_block_row'],
 'notes':'Explicit row arithmetic retains RowDelta units; V supplies scalar equality/order and field access.'}]})
ledger=[]
lines=['// SPDX-License-Identifier: GPL-3.0-or-later','module blockmap','','// Exact production-prefix comments; adapted explanations also accompany the V logic.','']
for index,comment in enumerate(inv['comments'],1):
    marker=f"block_map.rs:L{comment['line']}:C{index:03d}"
    lines += ['// '+marker]+['// '+line for line in comment['text'].splitlines()]+['']
    ledger.append({'source_line':comment['line'],'text':comment['text'],'marker':marker,'v_files':['blockmap/source_comments.v']})
(ROOT/'modules/editor/blockmap/source_comments.v').write_text('\n'.join(lines).rstrip()+'\n')
save('block_map_comment_preservation.json',{'source':SOURCE,'commit':COMMIT,'comments':ledger})
prefix=raw.split(b'#[cfg(test)]\nmod tests',1)[0]
save('block_map_upstream.json',{'rank':36,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
 'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),
 'production_prefix_bytes':len(prefix),'production_prefix_lines':2948,'production_functions':97,'excluded_test_helpers':[{'name':'BlockSnapshot::text','source_line':2209}],
 'production_comments':83,'inline_test_module':{'start_line':2949,'end_line':5819},'license':'GPL-3.0-or-later'})
print('blockmap: 97 production functions, 1 test-only helper excluded, 83 comments, row macro recorded')
