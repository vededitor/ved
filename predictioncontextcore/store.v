// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncontextcore
import sync.arc

struct PendingUpdate implements Owned {buffer Handle @[required] position Anchor deadline i64}
pub struct RelatedExcerptStore implements Owned {
 project arc.Weak[NativeLease] @[required]
 host arc.Arc[Host] @[required]
mut:
 related_buffers []RelatedBuffer
 cache []CacheItem
 pending []PendingUpdate
 identifier_lines int = identifier_line_count
 update_closed bool
pub mut:
 events []RefreshEvent
}
pub fn new_store(project &Handle,host arc.Arc[Host]) RelatedExcerptStore{return RelatedExcerptStore{project:project.owner.downgrade(),host:host}}
pub fn (mut store RelatedExcerptStore) set_identifier_line_count(count int){store.identifier_lines=count}
pub fn (mut store RelatedExcerptStore) refresh(buffer Handle,position Anchor,now_ms i64){if store.update_closed{drop_owned(buffer);return};store.pending=[PendingUpdate{buffer:buffer,position:position,deadline:now_ms+debounce_duration_ms}]}
// The native executor calls this timer continuation. Every new update resets the
// deadline; an update present at the deadline wins over the timer, as select_biased.
pub fn (mut store RelatedExcerptStore) poll_refresh(now_ms i64) !bool {
 return poll_refresh_impl(mut store,now_ms)
}
fn poll_refresh_impl(mut store RelatedExcerptStore,now_ms i64) !bool {
 if store.pending.len==0 || now_ms<store.pending[0].deadline{return false}
 update:=store.pending.pop();store.fetch_excerpts(&update.buffer,update.position)!;return true
}
pub fn (mut store RelatedExcerptStore) related_files() ![]RelatedFile {
 mut result:=[]RelatedFile{};for mut related in store.related_buffers{snapshot:=store.host.get().snapshot(&related.buffer)!;result<<related.related_file(&snapshot)};return result
}
pub fn (mut store RelatedExcerptStore) related_files_with_buffers() ![]RelatedWithBuffer {
 mut result:=[]RelatedWithBuffer{};for mut related in store.related_buffers{snapshot:=store.host.get().snapshot(&related.buffer)!;result<<RelatedWithBuffer{file:related.related_file(&snapshot),buffer:related.buffer.clone()}};return result
}
struct Candidate implements Owned,IClone {identifier Identifier distance int mut: rank int}
struct PendingDefinition implements Owned {identifier Identifier rank int job DefinitionJob @[required]}
pub fn (mut store RelatedExcerptStore) fetch_excerpts(buffer &Handle,position Anchor) ! {fetch_excerpts_impl(mut store,buffer,position)!}
fn fetch_excerpts_impl(mut store RelatedExcerptStore,buffer &Handle,position Anchor) ! {
 project_owner:=store.project.upgrade() or{return};mut project:=Handle{owner:project_owner};defer{project.drop()}
 host_owner:=store.host.clone();host:=host_owner.get();snapshot:=host.snapshot(buffer)!
 names:=host.lsp_names(&project,buffer);ssh:=host.is_via_ssh(&project)
 store.events<<RefreshEvent{kind:.started_refresh}
 cursor:=snapshot.offset(position)
 mut candidates:=[]Candidate{}
 // Compute byte distance from cursor to each identifier, then sort by
 // distance so we can assign ordinal ranks. Identifiers at the same
 // distance share the same rank.
 for identifier in identifiers_for_position(&snapshot,position,store.identifier_lines){start:=snapshot.offset(identifier.range.start);end:=snapshot.offset(identifier.range.end);distance:=if cursor<start{start-cursor}else if cursor>end{cursor-end}else{0};candidates<<Candidate{identifier:identifier,distance:distance}}
 // Only the closest `MAX_CONTEXT_IDENTIFIER_COUNT` identifiers are
 // used below, so select that prefix instead of fully sorting.
 candidates.sort_with_compare(fn(a &Candidate,b &Candidate) int{return a.distance-b.distance})
 if candidates.len>max_context_identifier_count{candidates=candidates[..max_context_identifier_count].clone()}
 mut rank:=0;mut previous:=-1
 for i,mut candidate in candidates{if previous!=candidate.distance{rank=i;previous=candidate.distance};candidate.rank=rank}
 start:=host.now_ms()
 mut next_cache:=[]CacheItem{};mut pending:=[]PendingDefinition{}
 mut hits:=0;mut misses:=0;mut total_latency:=i64(0);mut maximum:=i64(0)
 for candidate in candidates{
  mut hit:=-1;for i,item in store.cache{if item.identifier==candidate.identifier{hit=i;break}}
  if hit>=0{next_cache<<CacheItem{identifier:candidate.identifier.clone(),entry:store.cache[hit].entry.clone(),rank:candidate.rank};hits++;continue}
  // tombi LSP for toml will open a scratch buffer with the JSON schema of
  // the toml file when a goto type definition is requested
  include_types:=!is_tombi_lsp_in_toml(&snapshot,&names)
  if job:=host.start_definitions(&project,buffer,candidate.identifier.range.start,include_types){pending<<PendingDefinition{identifier:candidate.identifier.clone(),rank:candidate.rank,job:job}}else{next_cache<<CacheItem{identifier:candidate.identifier.clone(),entry:arc.new(CacheEntry{}),rank:candidate.rank};misses++;latency:=host.now_ms()-start;total_latency+=latency;if latency>maximum{maximum=latency}}
 }
 for item in pending{
  outcome:=item.job.await_result(&item.job.owner) or {DefinitionResult{completed_at_ms:host.now_ms()}}
  latency:=outcome.completed_at_ms-start;misses++;total_latency+=latency;if latency>maximum{maximum=latency}
  mut definitions:=[]CachedDefinition{}
  for definition in outcome.definitions{if processed:=process_definition(&definition,&project,host){definitions<<processed}}
  next_cache<<CacheItem{identifier:item.identifier.clone(),entry:arc.new(CacheEntry{definitions:definitions}),rank:item.rank}
 }
 lsp_latency:=host.now_ms()-start
 rebuilt:=rebuild_related_files(&project,&next_cache,host)!
 mut excerpt_count:=0;for related in rebuilt{excerpt_count+=related.anchor_ranges.len}
 host.telemetry(&Telemetry{lsp_names:names.clone(),file_extension:snapshot.file_extension.clone(),latency_ms:host.now_ms()-start,lsp_fetch_latency_ms:lsp_latency,returned_excerpt_count:excerpt_count,is_via_ssh:ssh})
 store.cache=next_cache;store.related_buffers=rebuilt
 store.events<<RefreshEvent{kind:.finished_refresh,cache_hit_count:hits,cache_miss_count:misses,mean_definition_latency_ms:total_latency/i64(if misses>0{misses}else{1}),max_definition_latency_ms:maximum}
}
struct BufferRanges implements Owned {buffer Handle @[required] snapshot Snapshot path ProjectPath root string mut: ranges []RankedRange rank int}
pub fn rebuild_related_files(project &Handle,entries &[]CacheItem,host &Host) ![]RelatedBuffer {
 mut buffers:=[]BufferRanges{};mut roots:=map[u64]string{}
 for item in *entries{for definition in item.entry.get().definitions{
  mut index:=-1;for i,buffer in buffers{if buffer.buffer.id()==definition.buffer.id(){index=i;break}}
  if index<0{
   host.parsing_idle(&definition.buffer)!
   snapshot:=host.snapshot(&definition.buffer)!
   worktree:=definition.path.worktree_id
   if worktree !in roots{if root:=host.root_name(project,worktree){roots[worktree]=root}}
   if worktree !in roots{continue}
   buffers<<BufferRanges{buffer:definition.buffer.clone(),snapshot:snapshot,path:definition.path.clone(),root:roots[worktree].clone(),rank:item.rank};index=buffers.len-1
  }
  snapshot:=&buffers[index].snapshot
  range:=PointRange{start:snapshot.point(snapshot.offset(definition.anchor_range.start)),end:snapshot.point(snapshot.offset(definition.anchor_range.end))}
  buffers[index].ranges<<RankedRange{range:range,rank:item.rank}
  if item.rank<buffers[index].rank{buffers[index].rank=item.rank}
 }}
 mut related:=[]RelatedBuffer{}
 for buffer in buffers{
  assembled:=host.assemble(&buffer.snapshot,buffer.ranges.clone())!
  mut anchors:=[]AnchorRange{};mut orders:=[]int{}
  for range in assembled{start:=buffer.snapshot.offset_point(Point{row:range.start});end:=buffer.snapshot.offset_point(Point{row:range.end,column:buffer.snapshot.line_len(range.end)});anchors<<AnchorRange{start:buffer.snapshot.anchor_fn(start,.left),end:buffer.snapshot.anchor_fn(end,.right)};orders<<range.order}
  mut value:=RelatedBuffer{buffer:buffer.buffer.clone(),path:buffer.root+'/'+buffer.path.path,anchor_ranges:anchors,excerpt_orders:orders,rank:buffer.rank}
  value.fill_cache(&buffer.snapshot)
  related<<value
 }
 related.sort_with_compare(fn(a &RelatedBuffer,b &RelatedBuffer) int{if a.rank!=b.rank{return a.rank-b.rank};return if a.path==b.path{0}else if a.path<b.path{-1}else{1}})
 return related
}
pub fn (mut related RelatedBuffer) related_file(snapshot &Snapshot) RelatedFile {
 if cached:=related.cached_file{if cached.buffer_version==snapshot.version{return RelatedFile{path:related.path.clone(),excerpts:cached.excerpts.clone(),max_row:snapshot.max_point().row}}}
 related.fill_cache(snapshot)
 cached:=related.cached_file or{panic('cache was not populated')}
 return RelatedFile{path:related.path.clone(),excerpts:cached.excerpts.clone(),max_row:snapshot.max_point().row}
}
pub fn (mut related RelatedBuffer) fill_cache(snapshot &Snapshot) {
 mut excerpts:=[]RelatedExcerpt{}
 length:=if related.anchor_ranges.len<related.excerpt_orders.len{related.anchor_ranges.len}else{related.excerpt_orders.len}
 for i in 0..length{range:=related.anchor_ranges[i];start:=snapshot.offset(range.start);end:=snapshot.offset(range.end);excerpts<<RelatedExcerpt{start_row:snapshot.point(start).row,end_row:snapshot.point(end).row,text:snapshot.text[start..end],order:related.excerpt_orders[i]}}
 related.cached_file=CachedRelatedFile{excerpts:excerpts,buffer_version:snapshot.version}
}
pub fn process_definition(definition &Definition,project &Handle,host &Host) ?CachedDefinition {
 buffer:=host.open_buffer(project,&definition.path) or{return none};snapshot:=host.snapshot(&buffer) or{return none}
 start:=snapshot.clip_utf16(definition.range.start);end:=snapshot.clip_utf16(definition.range.end)
 // If the target range is large, it likely means we requested the definition of an entire module.
 // For individual definitions, the target range should be small as it only covers the symbol.
 if end<start || end-start>max_target_len{return none}
 return CachedDefinition{path:definition.path.clone(),buffer:buffer,anchor_range:AnchorRange{start:snapshot.anchor_fn(start,.right),end:snapshot.anchor_fn(end,.left)}}
}

pub fn (mut store RelatedExcerptStore) close_updates(){store.update_closed=true;store.pending.clear()}
