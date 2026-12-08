// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction_context/src/edit_prediction_context.rs.
module predictioncontextcore
import sync.arc
pub const identifier_line_count = 3
pub const max_context_identifier_count = 32
pub const debounce_duration_ms = i64(100)
pub const max_target_len = 128
pub enum Bias {left right}
pub struct Anchor {pub: id u64 offset int bias Bias}
pub struct AnchorRange {pub: start Anchor end Anchor}
pub struct Point {pub: row int column int}
pub struct PointRange {pub: start Point end Point}
pub struct OffsetRange {pub: start int end int}
pub struct RankedRange {pub: range PointRange rank int}
pub struct RowRange {pub: start int end int order int}
pub struct Identifier implements IClone {pub: name string range AnchorRange}
pub struct ProjectPath implements IClone {pub: worktree_id u64 path string}
pub struct Definition implements IClone {pub: path ProjectPath range PointRange}
pub struct OutlineItem {pub: range OffsetRange body ?OffsetRange}
pub struct Capture implements IClone {pub: range OffsetRange is_identifier bool parent_kind ?string}
pub struct JsxConfig implements IClone {pub: open_tag string close_tag string tag_name string erroneous_close_tag_name ?string erroneous_close_tag ?string jsx_element string}
pub struct Snapshot implements IClone {pub:
 text string version u64 language string file_extension string captures []Capture outlines []OutlineItem jsx ?JsxConfig anchors map[u64]int
 anchor_fn fn (int,Bias) Anchor = literal_anchor
}
fn literal_anchor(offset int,bias Bias) Anchor{return Anchor{offset:offset,bias:bias}}
pub fn (snapshot &Snapshot) offset(anchor Anchor) int {value:=if anchor.id in snapshot.anchors{snapshot.anchors[anchor.id]}else{anchor.offset};return if value<0{0}else if value>snapshot.text.len{snapshot.text.len}else{value}}
pub fn (snapshot &Snapshot) point(offset int) Point {mut row:=0;mut start:=0;limit:=if offset<0{0}else if offset>snapshot.text.len{snapshot.text.len}else{offset};for i in 0..limit{if snapshot.text[i]==`\n`{row++;start=i+1}};return Point{row:row,column:limit-start}}
pub fn (snapshot &Snapshot) offset_point(point Point) int {mut row:=0;mut start:=0;for row<point.row && start<snapshot.text.len{idx:=snapshot.text.index_after('\n',start) or{return snapshot.text.len};row++;start=idx+1};end:=snapshot.text.index_after('\n',start) or{snapshot.text.len};return start+if point.column<0{0}else if point.column>end-start{end-start}else{point.column}}
pub fn (snapshot &Snapshot) max_point() Point{return snapshot.point(snapshot.text.len)}
pub fn (snapshot &Snapshot) line_len(row int) int{return snapshot.offset_point(Point{row:row,column:2147483647})-snapshot.offset_point(Point{row:row})}
pub fn (snapshot &Snapshot) clip_utf16(point Point) int {
 start:=snapshot.offset_point(Point{row:point.row});end:=start+snapshot.line_len(point.row);mut units:=0;mut bytes:=0
 for r in snapshot.text[start..end].runes(){width:=if r>0xffff{2}else{1};if units+width>point.column{break};units+=width;bytes+=r.str().len}
 return start+bytes
}
pub struct NativeLease implements Drop {pub: id u64 release fn (u64) @[required]}
@[markused]
pub fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Handle implements Owned,IClone,Drop {owner arc.Arc[NativeLease] @[required]}
pub fn handle(id u64,release fn (u64)) Handle{return Handle{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (h &Handle) id() u64{return h.owner.get().id}
pub fn (h &Handle) clone() Handle{return Handle{owner:h.owner.clone()}}
@[markused]
pub fn (mut h Handle) drop(){h.owner.drop()}
pub struct DefinitionResult implements Owned {pub: definitions []Definition completed_at_ms i64}
pub struct DefinitionJob implements Owned {pub: owner Handle @[required] await_result fn (&Handle) !DefinitionResult @[required]}
pub struct CachedDefinition implements Owned,IClone {pub: path ProjectPath buffer Handle @[required] anchor_range AnchorRange}
pub struct CacheEntry implements Owned {pub: definitions []CachedDefinition}
pub struct CacheItem implements Owned,IClone {pub: identifier Identifier entry arc.Arc[CacheEntry] @[required] rank int}
pub fn (item &CacheItem) clone() CacheItem{return CacheItem{identifier:item.identifier.clone(),entry:item.entry.clone(),rank:item.rank}}
pub struct RelatedExcerpt implements IClone {pub: start_row int end_row int text string order int context_source string='lsp'}
pub struct RelatedFile implements IClone {pub: path string excerpts []RelatedExcerpt max_row int in_open_source_repo bool}
pub struct CachedRelatedFile implements IClone {pub: excerpts []RelatedExcerpt buffer_version u64}
pub struct RelatedBuffer implements Owned {pub: buffer Handle @[required] path string anchor_ranges []AnchorRange excerpt_orders []int rank int mut: cached_file ?CachedRelatedFile}
pub struct RelatedWithBuffer implements Owned {pub: file RelatedFile buffer Handle @[required]}
pub enum EventKind {started_refresh finished_refresh}
pub struct RefreshEvent {pub: kind EventKind cache_hit_count int cache_miss_count int mean_definition_latency_ms i64 max_definition_latency_ms i64}
pub struct Telemetry implements IClone {pub: lsp_names []string file_extension string latency_ms i64 lsp_fetch_latency_ms i64 returned_excerpt_count int is_via_ssh bool}
// Missing project/buffer/tree-sitter/executor operations are explicit adapters.
// Starting every definition job before awaiting any preserves join_all overlap.
pub struct Host {pub:
 snapshot fn (&Handle) !Snapshot = no_snapshot
 lsp_names fn (&Handle,&Handle) []string = no_lsps
 is_via_ssh fn (&Handle) bool = no_ssh
 start_definitions fn (&Handle,&Handle,Anchor,bool) !DefinitionJob = no_definitions
 open_buffer fn (&Handle,&ProjectPath) !Handle = no_open
 parsing_idle fn (&Handle) ! = no_idle
 root_name fn (&Handle,u64) ?string = no_root
 assemble fn (&Snapshot,[]RankedRange) ![]RowRange = no_assemble
 now_ms fn () i64 = zero_time
 telemetry fn (&Telemetry) = no_telemetry
}
fn no_snapshot(_ &Handle) !Snapshot{return error('missing Buffer.snapshot adapter')}
fn no_lsps(_ &Handle,_ &Handle) []string{return []string{}}
fn no_ssh(_ &Handle) bool{return false}
fn no_definitions(_ &Handle,_ &Handle,_ Anchor,_ bool) !DefinitionJob{return error('missing Project.edit_prediction_definitions adapter')}
fn no_open(_ &Handle,_ &ProjectPath) !Handle{return error('missing Project.open_buffer adapter')}
fn no_idle(_ &Handle) !{}
fn no_root(_ &Handle,_ u64) ?string{return none}
fn no_assemble(_ &Snapshot,ranges []RankedRange) ![]RowRange{drop_owned(ranges);return error('missing assemble_excerpt_ranges adapter')}
fn zero_time() i64{return 0}
fn no_telemetry(_ &Telemetry){}
