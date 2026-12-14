module predictioncontextcore
import sync.arc
#include "@VMODROOT/modules/agent/edit_prediction/predictioncontextcore/fixture.h"
fn C.context_reset()
fn C.context_query(int)
fn C.context_query_count() int
fn C.context_types() int
fn C.context_release(u64)
fn C.context_release_count() int
fn release_test(id u64){C.context_release(id)}
fn no_release(_ u64){}
fn fixture_snapshot(h &Handle) !Snapshot{
 if h.id()==1{return Snapshot{text:'foo foo bar\n'.to_owned(),version:1,language:'TOML',file_extension:'toml',captures:[Capture{range:OffsetRange{start:0,end:3},is_identifier:true},Capture{range:OffsetRange{start:4,end:7},is_identifier:true},Capture{range:OffsetRange{start:8,end:11},is_identifier:true}]}}
 return Snapshot{text:'def item\nx\n'.to_owned(),version:1}
}
fn fixture_lsps(_ &Handle,_ &Handle) []string{return ['ToMbI'.to_owned()]}
fn fixture_await(_ &Handle) !DefinitionResult{return DefinitionResult{definitions:[Definition{path:ProjectPath{worktree_id:1,path:'a.v'},range:PointRange{start:Point{},end:Point{column:3}}}],completed_at_ms:5}}
fn fixture_start(_ &Handle,_ &Handle,_ Anchor,include bool) !DefinitionJob{C.context_query(int(include));return DefinitionJob{owner:handle(21,release_test),await_result:fixture_await}}
fn fixture_open(_ &Handle,_ &ProjectPath) !Handle{return handle(2,release_test)}
fn fixture_root(_ &Handle,_ u64) ?string{return 'root'.to_owned()}
fn fixture_assemble(_ &Snapshot,ranges []RankedRange) ![]RowRange{assert ranges.len>0;mut rank:=ranges[0].rank;for r in ranges{if r.rank<rank{rank=r.rank}};return [RowRange{start:0,end:0,order:rank}]}
fn make_host() arc.Arc[Host]{return arc.new(Host{snapshot:fixture_snapshot,lsp_names:fixture_lsps,start_definitions:fixture_start,open_buffer:fixture_open,root_name:fixture_root,assemble:fixture_assemble})}
fn test_identifier_merging_duplicate_capture_and_outline_headers(){
 text:='outer\nfoo bar\nbody'.to_owned()
 snapshot:=Snapshot{text:text,captures:[Capture{range:OffsetRange{start:0,end:5},is_identifier:true},Capture{range:OffsetRange{start:6,end:9},is_identifier:true},Capture{range:OffsetRange{start:6,end:9},is_identifier:true},Capture{range:OffsetRange{start:10,end:13},is_identifier:true}],outlines:[OutlineItem{range:OffsetRange{start:0,end:18},body:OffsetRange{start:6,end:18}}]}
 identifiers:=identifiers_for_position(&snapshot,Anchor{offset:7},0)
 assert identifiers.len==3
 assert identifiers[0].name=='outer' && identifiers[2].name=='bar'
}
fn test_jsx_lowercase_and_unicode_utf16_clipping(){
 snapshot:=Snapshot{text:'divComponent'.to_owned(),jsx:JsxConfig{open_tag:'open',close_tag:'close',tag_name:'name',jsx_element:'element'}}
 assert is_tsx_tag(&snapshot,&Capture{range:OffsetRange{start:0,end:3},parent_kind:'open'})
 assert !is_tsx_tag(&snapshot,&Capture{range:OffsetRange{start:3,end:12},parent_kind:'open'})
 unicode:=Snapshot{text:'a😀b'.to_owned()}
 assert unicode.clip_utf16(Point{column:2})==1
 assert unicode.clip_utf16(Point{column:3})==5
 assert unicode.point(5).column==5
}
fn test_debounce_cache_statistics_and_tombi_exclusion(){
 C.context_reset()
 project:=handle(10,no_release)
 mut store:=new_store(&project,make_host())
 store.refresh(handle(1,no_release),Anchor{offset:0},0)
 assert !store.poll_refresh(99) or{panic(err)}
 store.refresh(handle(1,no_release),Anchor{offset:9},99)
 assert !store.poll_refresh(100) or{panic(err)}
 assert store.poll_refresh(199) or{panic(err)}
 assert C.context_query_count()==3
 assert C.context_types()==0
 assert store.events[1].cache_miss_count==3
 assert store.events[1].mean_definition_latency_ms==5
 files:=store.related_files() or{panic(err)}
 assert files.len==1 && files[0].path=='root/a.v'
 assert files[0].excerpts[0].text=='def item'
 buffer_again:=handle(1,no_release)
 store.fetch_excerpts(&buffer_again,Anchor{offset:9}) or{panic(err)}
 assert C.context_query_count()==3
 assert store.events[3].cache_hit_count==3
 store.close_updates()
 store.refresh(handle(1,no_release),Anchor{},200)
 assert !store.poll_refresh(999) or{panic(err)}
}
fn expiry_scope() RelatedExcerptStore{project:=handle(10,release_test);return new_store(&project,make_host())}
fn test_expired_project_and_target_length_guard(){
 mut store:=expiry_scope();buffer:=handle(1,no_release)
 store.fetch_excerpts(&buffer,Anchor{}) or{panic(err)}
 assert store.events.len==0
 project:=handle(10,no_release)
 retained_host:=make_host()
 result:=process_definition(&Definition{path:ProjectPath{worktree_id:1,path:'a.v'},range:PointRange{start:Point{},end:Point{column:1000}}},&project,retained_host.get()) or{panic('clipped small definition')}
 assert result.anchor_range.end.offset==8
}
