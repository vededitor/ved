// vtest vflags: -ownership
module creasemap

import sync.arc

fn fixture_range(start u32,end u32) Range[Anchor] {return Range[Anchor]{start:Anchor{point:Point{row:start}},end:Anchor{point:Point{row:end}}}}
fn snapshot_fixture() MultiBufferSnapshot {return MultiBufferSnapshot{host:FixedSnapshot{}}}
fn crease_fixture(start u32,end u32) Crease[Anchor] {return simple(fixture_range(start,end),FoldPlaceholder{text:'fold'.to_owned()})}

fn test_insert_query_remove_and_snapshot_retention() {
 snapshot:=snapshot_fixture()
 mut creases:=new_map(&snapshot)
 ids:=creases.insert([crease_fixture(1,1),crease_fixture(3,3)],&snapshot)
 assert ids==[u64(0),1]
 before:=creases.snapshot()
 assert before.query_row(1,&snapshot)!=none
 assert before.query_row(2,&snapshot)==none
 assert before.creases().len==2
 removed:=creases.remove([u64(0),0,77],&snapshot)
 assert removed.len==1 && removed[0].id==0
 after:=creases.snapshot()
 assert after.query_row(1,&snapshot)==none
 assert before.query_row(1,&snapshot)!=none
 next:=creases.insert([crease_fixture(5,5)],&snapshot)
 assert next==[u64(2)]
}
fn test_range_end_exclusion_and_invalid_anchor() {
 snapshot:=MultiBufferSnapshot{host:FixedSnapshot{invalid_ids:[u64(99)]}}
 mut creases:=new_map(&snapshot)
 creases.insert([simple(Range[Anchor]{start:Anchor{id:99,point:Point{row:1}},end:Anchor{point:Point{row:1}}},FoldPlaceholder{text:'invalid'}),crease_fixture(1,2),crease_fixture(3,3),crease_fixture(4,6)],&snapshot)
 s:=creases.snapshot()
 found:=s.query_row(1,&snapshot) or {panic('missing valid crease')}
 assert found.bounds.end.point.row==2
 range:=s.creases_in_range(RowRange{start:2,end:5},&snapshot)
 assert range.len==1 && range[0].crease.bounds.start.point.row==3
 assert s.creases_in_range(RowRange{start:7,end:8},&snapshot).len==0
 assert s.crease_items_with_offsets(&snapshot).len==4
}
fn test_equal_start_outer_range_first_and_summary() {
 snapshot:=snapshot_fixture()
 mut creases:=new_map(&snapshot)
 creases.insert([crease_fixture(1,2),crease_fixture(5,5)],&snapshot)
 creases.insert([crease_fixture(1,4)],&snapshot)
 s:=creases.snapshot()
 items:=s.creases()
 assert items[0].id==2 && items[1].id==0 && items[2].id==1
 mut summary:=zero_summary(&snapshot)
 assert summary.range.start.kind==.minimum
 other:=ItemSummary{range:fixture_range(1,4)}
 summary.add_summary(&other,&snapshot)
 assert range_cmp(fixture_range(1,5),&summary,&snapshot)<0
 assert anchor_cmp(Anchor{point:Point{row:2}},&summary,&snapshot)>0
}
struct RenderToggle {}
fn (r &RenderToggle) render(row u32,folded bool,toggle arc.Arc[ToggleHandler],mut window Window,mut app App) Element {_=row;toggle.get().toggle(folded,mut window,mut app);return Element{name:'toggle'}}
struct RenderTrailer {}
fn (r &RenderTrailer) render(row u32,folded bool,mut window Window,mut app App) Element {_=row;_=folded;_=window;_=app;return Element{name:'trailer'}}
struct RenderBlock {}
fn (r &RenderBlock) render(mut window Window,mut app App) Element {_=window;_=app;return Element{name:'block'}}
fn test_metadata_and_shared_renderer_cloning() {
 original:=inline_crease(fixture_range(1,2),FoldPlaceholder{text:'fold'},RenderToggle{},RenderTrailer{})
 cloned:=original.clone()
 a:=original.clone_toggle() or {panic('toggle missing')}
 b:=cloned.clone_toggle() or {panic('clone missing')}
 assert arc.ptr_eq(&a,&b)
 annotated:=original.with_metadata(CreaseMetadata{label:'region',icon_path:'icons/fold'})
 metadata:=annotated.metadata() or {panic('metadata missing')}
 assert metadata.label=='region'
 assert annotated.range().start.point.row==1
 assert annotated.debug().contains('Inline')
 renderer:=arc.new(BlockRenderer(RenderBlock{}))
 blocked:=block(fixture_range(2,4),3,.fixed,renderer)
 ignored:=blocked.with_metadata(CreaseMetadata{label:'ignored'})
 assert ignored.metadata()==none
 assert ignored.debug().contains('height: 3')
}
