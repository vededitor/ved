#!/usr/bin/env python3
"""Record the exact pinned rank-45 production functions, comments and provenance."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations
from record_production_macros import record_macros

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/display_map.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'a9ad581e4cfa5e978b252472c939a10db818a9ae3fb8336e1624c67bd7574274'

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-45 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 151
    assert sum(f['test_only'] for f in inv['functions']) == 4
    assert len(inv['comments']) == 159
    assert inv['production_sections'] == [{'start_line':1,'end_line':2772}]
    write('display_map_source_inventory.json', inv)
    write('display_map_upstream.json', {
        'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'rank':45,'rank_file':'top 200.txt',
        'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),
        'sha256':SHA256,'bytes':len(raw),'lines':len(raw.splitlines()),
        'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],
        'production_function_entries':147,'production_functions':146,'trait_declarations':1,'excluded_test_helpers':4,'production_comments':159,
        'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later',
        'license_evidence':f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/editor/Cargo.toml',
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later','// Exact comments in the pinned rank-45 production scope.','// Adapted V explanations accompany the corresponding executable algorithms.','module displaymap','']
    comments=[]
    for index,c in enumerate(inv['comments'],1):
        marker=f"display_map.rs:L{c['line']}:C{index:03d}"
        lines.extend(['// '+marker,*['// '+t for t in c['text'].splitlines()],''])
        comments.append({'source_line':c['line'],'marker':marker,'text':c['text'],'v_file':'displaymap/source_comments.v'})
    (ROOT/'modules/editor/displaymap/source_comments.v').write_text('\n'.join(lines).rstrip()+'\n')
    write('display_map_comment_preservation.json',{'source':SOURCE,'source_commit':COMMIT,'comments':comments})
    found=declarations('displaymap')
    entries=[]
    for item in inv['functions']:
        entry={key:item[key] for key in ['source_line','end_line','rust_owner','rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test',v_symbols=[],v_files=[])
            entries.append(entry);continue
        name=item['rust_name'];owner=item['rust_owner'];symbols=[name]
        if owner=='impl NavigationOverlayKey':symbols=['navigation_overlay_unique']
        elif owner=='pub trait ToDisplayPoint':symbols=['ToDisplayPoint.to_display_point']
        elif owner=='impl Companion':symbols=[{'new':'new_companion','is_rhs':'companion_is_rhs'}.get(name,name)]
        elif 'Index<HighlightStyleId>' in owner:symbols=['style_index']
        elif owner=='impl DisplayMap':
            symbols=[{'new':'new_display_map'}.get(name,name)]
            if name=='set_companion':symbols+=['apply_companion_request']
            if name=='snapshot':symbols+=['capture_snapshot','sync_other_blocks']
            if name=='fold':symbols+=['sync_fold_mutation']
        elif owner=='impl Debug for DisplayPoint':symbols=['DisplayPoint.str']
        elif owner=='impl DisplayPoint':symbols=[{'new':'display_point_new','zero':'display_point_zero'}.get(name,'DisplayPoint.'+name)]
        elif owner=='impl DisplayRow':symbols=['DisplayRow.'+name]
        elif owner=='impl Add for DisplayPoint':symbols=['DisplayPoint.add']
        elif owner=='impl Sub for DisplayPoint':symbols=['DisplayPoint.sub']
        elif owner=='impl Add<DisplayRow> for DisplayRow':symbols=['DisplayRow.add']
        elif owner=='impl Add<u32> for DisplayRow':symbols=['DisplayRow.add_int']
        elif owner=='impl Sub<DisplayRow> for DisplayRow':symbols=['DisplayRow.sub']
        elif owner=='impl Sub<u32> for DisplayRow':symbols=['DisplayRow.sub_int']
        elif owner.startswith('impl ToDisplayPoint for '):symbols=[owner.removeprefix('impl ToDisplayPoint for ')+'.to_display_point']
        elif owner.startswith('impl DisplayPointConverter'):symbols=['converter_'+name]
        for symbol in symbols:assert symbol in found,(entry,symbol)
        entry.update(status='translated',v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
        entries.append(entry)
    write('display_map_translation_map.json',{
        'source':SOURCE,'source_commit':COMMIT,'module':'displaymap',
        'scope':'All 146 production bodies, ToDisplayPoint trait declaration, closures, macros and 159 source comments through line 2772. Four guarded test helpers and trailing test module excluded.',
        'production_function_bodies':146,'functions':entries,
        'ownership_adaptations':{
            'String/Vec/HashMap/IndexSet':'Owning V strings, arrays and maps; moves at consuming parameters and explicit clones for retained snapshots.',
            'Vec<BlockProperties> insertion':'Explicit BlockBatch implements Owned at the public consuming boundary; private block-operation helper borrows the batch and clones renderer-owning entries into its request. This avoids raw-array forwarding and cleanup gaps in the pinned compiler.',
            'Arc text/semantic highlight maps':'sync.arc shared stores and explicit copy-on-write replacement; prior snapshot highlight data is retained.',
            'Entity/WeakEntity':'NativeHandle and WeakHandle own actual sync.arc references; native resources release exactly once at final strong drop.',
            'Borrowed snapshot and point converter':'Cursor state retains no raw reference; each operation explicitly borrows its snapshot and resets on changed snapshot identity. Snapshot getters return independent owning copies, avoiding a verified returned-aggregate borrow-tracking gap.',
            'RefCell/GPUI entity mutation':'Exclusive mutable receiver functions and typed host entity-update dispatch; Companion resource retains shared native identity.',
            'Iterator and Option returns':'Owned result batches; zero-or-one arrays for owning optional results avoid unsupported borrowed optional-owner extraction.',
            'Method cleanup lowering':'Ordinary exported functions with explicit reference/mut receiver parameters keep local owning state in supported compiler code shapes.',
        },
        'macros':[
            {'rust_macro':'assert_eq!','v_symbols':['set_companion'],'adaptation':'V assert preserves RHS-only companion installation/removal'},
            {'rust_macro':'assert!','v_symbols':['convert_point_from_companion'],'adaptation':'V assert preserves empty-buffer split fallback invariant'},
            {'rust_macro':'vec!','v_symbols':['defer_full_refresh'],'adaptation':'Owned V array of complete wrap-row invalidations'},
            {'rust_macro':'matches!','v_symbols':['set_companion','crease_for_buffer_row'],'adaptation':'Enum/array membership predicates'},
            {'rust_macro':'format_args!','v_symbols':['DisplayPoint.str'],'adaptation':'V string interpolation'},
        ],
    })
    record_macros(ROOT, 'display_map', raw, 2772, entries, found, 10)
    print('displaymap: recorded 146 production bodies, 1 trait, 4 excluded helpers and 159 comments')
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: record_display_map_translation.py PATH_TO_EXACT_display_map.rs')
    record(Path(sys.argv[1]))
