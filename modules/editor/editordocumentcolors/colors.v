module editordocumentcolors

import sync.arc
import modules.project.lspdocumentcolors

pub enum RenderMode { none inlay border background }
pub enum Bias { left right }
pub struct Anchor {pub: id u64 raw_text_anchor ?u64}
pub struct AnchorRange {pub: start Anchor end Anchor}
pub struct DisplayPoint {pub: row u32 column u32}
pub struct DisplayRange {pub: start DisplayPoint end DisplayPoint}
pub struct Hsla {pub: h f32 s f32 l f32 a f32}
pub struct Inlay {pub: id u64 anchor Anchor color lspdocumentcolors.Rgba}
pub struct InlaySplice {pub mut: to_remove []u64 to_insert []Inlay}
pub fn (splice &InlaySplice) is_empty() bool {return splice.to_remove.len==0 && splice.to_insert.len==0}
pub struct ColorEntry implements IClone {pub: range AnchorRange color lspdocumentcolors.DocumentColor inlay_id u64}
pub struct PositionedColor implements IClone {pub: range AnchorRange color lspdocumentcolors.DocumentColor}
pub struct Highlight {pub: range DisplayRange color Hsla}
pub struct DisplayHighlights {pub: mode RenderMode highlights []Highlight}
pub struct LspColorData {
pub mut:
	buffer_colors map[u64][]ColorEntry
	render_mode RenderMode
}
pub struct Project implements Drop {pub: id u64 release fn(u64)=no_release}
pub struct SnapshotHandle implements Drop {pub: id u64 release fn(u64)=no_release}
pub struct Lease implements Drop {pub: id u64 release fn(u64)=no_release}
fn no_release(_ u64) {}
pub fn (mut project Project) drop() {project.release(project.id)}
pub fn (mut snapshot SnapshotHandle) drop() {snapshot.release(snapshot.id)}
pub fn (mut lease Lease) drop() {lease.release(lease.id)}
pub struct BufferSnapshot {pub: remote_id u64 owner arc.Arc[SnapshotHandle]}
pub struct MultiSnapshot {pub: owner arc.Arc[SnapshotHandle]}
pub struct DisplaySnapshot {pub: owner arc.Arc[SnapshotHandle]}
pub struct BufferAnchorRange {pub: buffer_id u64 range lspdocumentcolors.Range}
pub struct QueryStart {pub: snapshot BufferSnapshot task lspdocumentcolors.ColorTask}
pub struct FetchJob {pub: project arc.Weak[Project] buffer arc.Arc[lspdocumentcolors.Buffer]}
pub type FetchFactory = fn (arc.Weak[Project], arc.Arc[lspdocumentcolors.Buffer], mut Host) Lease

// The native editor/GPUI/multibuffer operations are explicit adapters. Anchor
// comparison and conversion stay native, so no byte-offset stand-in silently
// replaces persistent anchors. The runtime owns each returned task lease.
pub interface Host {
mut:
	global_render_mode() RenderMode
	anchor_in_excerpt(snapshot &MultiSnapshot, raw_anchor u64) bool
	display_range(snapshot &DisplaySnapshot, range AnchorRange) DisplayRange
	hsla(color lspdocumentcolors.Rgba) Hsla
	lsp_buffers(filter ?u64) []arc.Arc[lspdocumentcolors.Buffer]
	spawn_lsp_data_tasks(filter ?u64, project arc.Weak[Project], buffers []arc.Arc[lspdocumentcolors.Buffer], factory FetchFactory)
	schedule_fetch(job FetchJob) Lease
	debounce_milliseconds() int
	delay_milliseconds(milliseconds int)
	start_query(project &Project, buffer arc.Arc[lspdocumentcolors.Buffer]) ?QueryStart
	await_colors(task &lspdocumentcolors.ColorTask) !lspdocumentcolors.DocumentColors
	multi_snapshot() ?MultiSnapshot
	clip_utf16(snapshot &BufferSnapshot, point lspdocumentcolors.PointUtf16, bias Bias) lspdocumentcolors.PointUtf16
	anchor_range_outside(snapshot &BufferSnapshot, range lspdocumentcolors.Range) BufferAnchorRange
	buffer_range_to_multi(snapshot &MultiSnapshot, range BufferAnchorRange) ?AnchorRange
	compare_anchors(snapshot &MultiSnapshot, left Anchor, right Anchor) int
	can_update_editor() bool
	splice_inlays(remove &[]u64, insert []Inlay)
	notify()
	log_error(message string)
}

pub fn new(mut host Host) LspColorData {return LspColorData{render_mode:host.global_render_mode()}}
pub fn (mut data LspColorData) render_mode_updated(mode RenderMode) ?InlaySplice {
	old := data.render_mode
	if old==mode {return none}
	data.render_mode=mode
	mut splice:=InlaySplice{}
	if old==.inlay {for _,entries in data.buffer_colors {for entry in entries {splice.to_remove<<entry.inlay_id}}}
	match mode {
		.inlay {for _,entries in data.buffer_colors {for entry in entries {splice.to_insert<<Inlay{entry.inlay_id,entry.range.start,entry.color.color}}}}
		.none {data.buffer_colors.clear()}
		else {}
	}
	return splice
}
fn entries_equal(left &[]ColorEntry,right &[]ColorEntry) bool {
	if left.len!=right.len {return false}
	for i,entry in *left {
		other:=&(*right)[i]
		if entry.range!=other.range || entry.inlay_id!=other.inlay_id || !lspdocumentcolors.same_color(&entry.color,&other.color) {return false}
	}
	return true
}
fn (data &LspColorData) same_entries(buffer u64, entries &[]ColorEntry) bool {
	if buffer !in data.buffer_colors {return entries.len==0}
	cached:=data.buffer_colors[buffer]
	return entries_equal(&cached,entries)
}
pub fn (mut data LspColorData) set_colors(buffer u64, entries []ColorEntry) bool {
	if buffer !in data.buffer_colors {data.buffer_colors[buffer]=[]ColorEntry{}}
	if data.same_entries(buffer,&entries) {return false}
	data.buffer_colors[buffer]=entries
	return true
}
fn (data &LspColorData) entries(buffer u64) []ColorEntry {
	if buffer !in data.buffer_colors {return []ColorEntry{}}
	return data.buffer_colors[buffer].clone()
}
fn valid_anchor(anchor Anchor,snapshot &MultiSnapshot,mut host Host) bool {
	if raw:=anchor.raw_text_anchor {return host.anchor_in_excerpt(snapshot,raw)}
	return true
}
pub fn (mut data LspColorData) remove_invalid_colors(buffer u64,buffers_removed bool,snapshot &MultiSnapshot,mut host Host) []u64 {
	if buffer !in data.buffer_colors {return []u64{}}
	entries:=data.entries(buffer)
	mut valid:=[]ColorEntry{}
	mut invalid:=[]u64{}
	for entry in entries {
		if !buffers_removed && valid_anchor(entry.range.start,snapshot,mut host) && valid_anchor(entry.range.end,snapshot,mut host) {valid<<entry.clone()}
		else {invalid<<entry.inlay_id}
	}
	if invalid.len==0 {return invalid}
	if valid.len==0 {data.buffer_colors.delete(buffer)} else {data.set_colors(buffer,valid)}
	return invalid
}
pub fn (data &LspColorData) editor_display_highlights(snapshot &DisplaySnapshot,mut host Host) DisplayHighlights {
	mut highlights:=[]Highlight{}
	if data.render_mode !in [.none,.inlay] {
		for _,entries in data.buffer_colors {for entry in entries {
			highlights<<Highlight{host.display_range(snapshot,entry.range),host.hsla(entry.color.color)}
		}}
	}
	return DisplayHighlights{data.render_mode,highlights}
}
pub struct Editor {
pub mut:
	lsp_enabled bool=true
	project ?arc.Arc[Project]
	has_colors bool
	colors LspColorData
	next_color_inlay_id u64
}
fn (editor &Editor) project_weak() ?arc.Weak[Project] {
	if project:=editor.project {return project.downgrade()}
	return none
}
pub fn (mut editor Editor) refresh_document_colors(buffer ?u64,mut host Host) {
	if !editor.lsp_enabled || editor.project==none {return}
	if !editor.has_colors || editor.colors.render_mode==.none {return}
	project:=editor.project_weak() or {return}
	buffers:=host.lsp_buffers(buffer)
	host.spawn_lsp_data_tasks(buffer,project,buffers,fetch_document_colors)
}
pub fn (mut editor Editor) remove_invalid_document_colors(buffers &[]u64,buffers_removed bool,snapshot &MultiSnapshot,mut host Host) {
	if !editor.has_colors {return}
	mut invalid:=[]u64{}
	for buffer in *buffers {invalid<<editor.colors.remove_invalid_colors(buffer,buffers_removed,snapshot,mut host)}
	if invalid.len==0 {return}
	if editor.colors.render_mode==.inlay {host.splice_inlays(&invalid,[]Inlay{})}
	host.notify()
}
pub fn fetch_document_colors(project arc.Weak[Project],buffer arc.Arc[lspdocumentcolors.Buffer],mut host Host) Lease {
	return host.schedule_fetch(FetchJob{project,buffer})
}
fn begin_query(job &FetchJob,mut host Host) ?QueryStart {
	mut project:=job.project.upgrade() or {return none}
	defer {project.drop()}
	return host.start_query(project.get(),job.buffer.clone())
}
fn compare_ranges(snapshot &MultiSnapshot,left AnchorRange,right AnchorRange,mut host Host) int {
	first:=host.compare_anchors(snapshot,left.start,right.start)
	return if first!=0 {first} else {host.compare_anchors(snapshot,left.end,right.end)}
}
fn insertion_index(values &[]PositionedColor,range AnchorRange,snapshot &MultiSnapshot,mut host Host) int {
	mut low:=0;mut high:=values.len
	for low<high {
		middle:=low+(high-low)/2
		order:=compare_ranges(snapshot,(*values)[middle].range,range,mut host)
		if order==0 {return middle}
		if order<0 {low=middle+1} else {high=middle}
	}
	return low
}
pub fn run_fetch(job FetchJob,mut editor Editor,mut host Host) {
	host.delay_milliseconds(host.debounce_milliseconds())
	mut query:=begin_query(&job,mut host) or {return}
	defer {query.snapshot.owner.drop();query.task.shared.drop()}
	mut failed:=false
	mut failure:=''
	colors:=host.await_colors(&query.task) or {failed=true;failure=err.msg().clone();lspdocumentcolors.DocumentColors{}}
	mut snapshot:=host.multi_snapshot() or {return}
	defer {snapshot.owner.drop()}
	mut incoming:=map[u64][]PositionedColor{}
	if failed {host.log_error('Failed to retrieve document colors: '+failure)}
	else if colors.colors.len==0 {incoming[query.snapshot.remote_id]=[]PositionedColor{}}
	else {
		for color in colors.colors {
			start:=host.clip_utf16(&query.snapshot,color.lsp_range.start,.left)
			end:=host.clip_utf16(&query.snapshot,color.lsp_range.end,.right)
			outside:=host.anchor_range_outside(&query.snapshot,lspdocumentcolors.Range{start,end})
			range:=host.buffer_range_to_multi(&snapshot,outside) or {continue}
			mut entries:=if query.snapshot.remote_id in incoming {incoming[query.snapshot.remote_id].clone()} else {[]PositionedColor{}}
			index:=insertion_index(&entries,range,&snapshot,mut host)
			entries.insert(index,PositionedColor{range,color.clone()})
			incoming[query.snapshot.remote_id]=entries
		}
	}
	if host.can_update_editor() {apply_fetched_colors(mut editor,incoming,&snapshot,mut host)}
}
fn insert_color(range AnchorRange,color lspdocumentcolors.DocumentColor,mut editor Editor,mut splice InlaySplice) ColorEntry {
	id:=editor.next_color_inlay_id
	editor.next_color_inlay_id++
	splice.to_insert<<Inlay{id,range.start,color.color}
	return ColorEntry{range,color,id}
}
pub fn apply_fetched_colors(mut editor Editor,incoming map[u64][]PositionedColor,snapshot &MultiSnapshot,mut host Host) {
	if !editor.has_colors {return}
	mut splice:=InlaySplice{}
	mut updated:=false
	for buffer,colors in incoming {
		if buffer !in editor.colors.buffer_colors {editor.colors.buffer_colors[buffer]=[]ColorEntry{}}
		existing:=editor.colors.entries(buffer)
		mut index:=0
		mut replacement:=[]ColorEntry{}
		for color in colors {
			for {
				if index>=existing.len {replacement<<insert_color(color.range,color.color.clone(),mut editor,mut splice);break}
				old:=&existing[index]
				order:=compare_ranges(snapshot,old.range,color.range,mut host)
				if order<0 {splice.to_remove<<old.inlay_id;index++;continue}
				if order==0 {
					if lspdocumentcolors.same_color(&old.color,&color.color) {replacement<<ColorEntry{color.range,color.color.clone(),old.inlay_id}}
					else {splice.to_remove<<old.inlay_id;replacement<<insert_color(color.range,color.color.clone(),mut editor,mut splice)}
					index++
					break
				}
				replacement<<insert_color(color.range,color.color.clone(),mut editor,mut splice)
				break
			}
		}
		for index<existing.len {splice.to_remove<<existing[index].inlay_id;index++}
		changed:=editor.colors.set_colors(buffer,replacement)
		updated=updated||changed
	}
	if editor.colors.render_mode==.inlay && !splice.is_empty() {host.splice_inlays(&splice.to_remove,splice.to_insert);updated=true}
	if updated {host.notify()}
}
