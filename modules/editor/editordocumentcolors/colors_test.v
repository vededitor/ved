module editordocumentcolors

import sync.arc
import modules.project.lspdocumentcolors

#include "@VMODROOT/modules/editor/editordocumentcolors/lease_probe.h"
fn C.editor_colors_probe_reset()
fn C.editor_colors_probe_release(u64)
fn C.editor_colors_probe_count(u64) u32
fn release_native(id u64) { C.editor_colors_probe_release(id) }
fn anchor_range(start u64,end u64) AnchorRange {return AnchorRange{Anchor{id:start,raw_text_anchor:start},Anchor{id:end,raw_text_anchor:end}}}
fn color(red f32) lspdocumentcolors.DocumentColor {return lspdocumentcolors.DocumentColor{color:lspdocumentcolors.Rgba{red:red,alpha:1}}}
fn entry(start u64,id u64) ColorEntry {return ColorEntry{anchor_range(start,start+1),color(1),id}}
fn multi() MultiSnapshot {return MultiSnapshot{arc.new(SnapshotHandle{id:300,release:release_native})}}
fn snapshot_owner() arc.Arc[SnapshotHandle] {return arc.new(SnapshotHandle{id:301,release:release_native})}
struct FakeHost {
mut:
	mode RenderMode=.inlay
	valid map[u64]bool
	jobs []FetchJob
	leases []Lease
	spawns int
	filter ?u64
	notifies int
	removed []u64
	inserted []Inlay
	clip_biases []Bias
	delays []int
	logs []string
	query_exists bool=true
	snapshot_exists bool=true
	can_update bool=true
	query_calls int
	await_calls int
	buffer_id u64=99
	colors lspdocumentcolors.DocumentColors
	color_error bool
	invisible bool
}
fn (host &FakeHost) global_render_mode() RenderMode {return host.mode}
fn (host &FakeHost) anchor_in_excerpt(_ &MultiSnapshot,raw u64) bool {return raw in host.valid}
fn (_ &FakeHost) display_range(_ &DisplaySnapshot,range AnchorRange) DisplayRange {return DisplayRange{DisplayPoint{0,u32(range.start.id)},DisplayPoint{0,u32(range.end.id)}}}
fn (_ &FakeHost) hsla(rgba lspdocumentcolors.Rgba) Hsla {return Hsla{rgba.red,rgba.green,rgba.blue,rgba.alpha}}
fn (_ &FakeHost) lsp_buffers(_ ?u64) []arc.Arc[lspdocumentcolors.Buffer] {return [arc.new(lspdocumentcolors.Buffer{id:9,release:release_native})]}
fn (mut host FakeHost) spawn_lsp_data_tasks(filter ?u64,project arc.Weak[Project],buffers []arc.Arc[lspdocumentcolors.Buffer],factory FetchFactory) {
	mut owned_buffers:=buffers
	defer {for i in 0..owned_buffers.len {owned_buffers[i].drop()}}
	host.spawns++
	host.filter=filter
	for i in 0..owned_buffers.len {host.leases<<factory(project.clone(),owned_buffers[i].clone(),mut host)}
}
fn (mut host FakeHost) schedule_fetch(job FetchJob) Lease {host.jobs<<job;return Lease{id:10,release:release_native}}
fn (_ &FakeHost) debounce_milliseconds() int {return 125}
fn (mut host FakeHost) delay_milliseconds(ms int) {host.delays<<ms}
fn (mut host FakeHost) start_query(_ &Project,buffer arc.Arc[lspdocumentcolors.Buffer]) ?QueryStart {
	mut owned_buffer:=buffer
	defer {owned_buffer.drop()}
	host.query_calls++
	if !host.query_exists {return none}
	assert owned_buffer.get().id==9
	return QueryStart{BufferSnapshot{host.buffer_id,snapshot_owner()},lspdocumentcolors.ColorTask{ready:true,shared:arc.new(lspdocumentcolors.TaskHandle{id:302,release:release_native})}}
}
fn (mut host FakeHost) await_colors(_ &lspdocumentcolors.ColorTask) !lspdocumentcolors.DocumentColors {
	host.await_calls++
	if host.color_error {return error('request failed')}
	return host.colors.clone()
}
fn (host &FakeHost) multi_snapshot() ?MultiSnapshot {if !host.snapshot_exists {return none};return multi()}
fn (mut host FakeHost) clip_utf16(_ &BufferSnapshot,point lspdocumentcolors.PointUtf16,bias Bias) lspdocumentcolors.PointUtf16 {host.clip_biases<<bias;return point}
fn (_ &FakeHost) anchor_range_outside(snapshot &BufferSnapshot,range lspdocumentcolors.Range) BufferAnchorRange {return BufferAnchorRange{snapshot.remote_id,range}}
fn (host &FakeHost) buffer_range_to_multi(_ &MultiSnapshot,range BufferAnchorRange) ?AnchorRange {
	if host.invisible {return none}
	return anchor_range(range.range.start.column,range.range.end.column)
}
fn (_ &FakeHost) compare_anchors(_ &MultiSnapshot,left Anchor,right Anchor) int {return if left.id<right.id {-1} else if left.id>right.id {1} else {0}}
fn (host &FakeHost) can_update_editor() bool {return host.can_update}
fn (mut host FakeHost) splice_inlays(remove &[]u64,insert []Inlay) {host.removed<<*remove;host.inserted<<insert}
fn (mut host FakeHost) notify() {host.notifies++}
fn (mut host FakeHost) log_error(message string) {host.logs<<message}

fn test_render_modes_reuse_ids_remove_inlays_and_clear_disabled_cache() {
	mut host:=FakeHost{mode:.border}
	mut data:=new(mut host)
	assert data.render_mode==.border
	assert !data.set_colors(42,[]) && 42 in data.buffer_colors
	assert data.set_colors(42,[entry(1,70)])
	assert !data.set_colors(42,[entry(1,70)])
	assert data.render_mode_updated(.border)==none
	insert:=data.render_mode_updated(.inlay) or {panic('missing transition')}
	assert insert.to_remove.len==0 && insert.to_insert.len==1 && insert.to_insert[0].id==70
	remove:=data.render_mode_updated(.background) or {panic('missing transition')}
	assert remove.to_remove==[u64(70)] && remove.to_insert.len==0
	snapshot:=DisplaySnapshot{snapshot_owner()}
	highlights:=data.editor_display_highlights(&snapshot,mut host)
	assert highlights.mode==.background && highlights.highlights.len==1 && highlights.highlights[0].range.start.column==1
	_:=data.render_mode_updated(.none)
	assert data.buffer_colors.len==0 && data.editor_display_highlights(&snapshot,mut host).highlights.len==0
}
fn test_invalid_anchor_partition_keeps_sentinels_and_notifies_outside_inlay_mode() {
	mut host:=FakeHost{valid:{u64(1):true,u64(2):true}}
	mut editor:=Editor{has_colors:true,colors:LspColorData{render_mode:.border}}
	editor.colors.set_colors(1,[entry(1,10),entry(3,11),ColorEntry{AnchorRange{Anchor{id:0},Anchor{id:20}},color(1),12}])
	snapshot:=multi()
	editor.remove_invalid_document_colors(&[u64(1)],false,&snapshot,mut host)
	assert editor.colors.buffer_colors[1].len==2 && host.notifies==1 && host.removed.len==0
	editor.colors.render_mode=.inlay
	editor.remove_invalid_document_colors(&[u64(1)],true,&snapshot,mut host)
	assert 1 !in editor.colors.buffer_colors && host.notifies==2 && host.removed==[u64(10),12]
	editor.remove_invalid_document_colors(&[u64(1)],true,&snapshot,mut host)
	assert host.notifies==2
}
fn test_reconciliation_reuses_equal_colors_and_replaces_only_changed_ranges() {
	mut host:=FakeHost{}
	mut editor:=Editor{has_colors:true,colors:LspColorData{render_mode:.inlay},next_color_inlay_id:50}
	editor.colors.set_colors(1,[entry(1,10),entry(3,11),entry(5,12),entry(9,13)])
	snapshot:=multi()
	new_colors:={u64(1):[PositionedColor{anchor_range(3,4),color(1)},PositionedColor{anchor_range(5,6),color(0.5)},PositionedColor{anchor_range(7,8),color(1)}]}
	apply_fetched_colors(mut editor,new_colors.clone(),&snapshot,mut host)
	assert editor.colors.buffer_colors[1].map(it.inlay_id)==[u64(11),50,51]
	assert host.removed==[u64(10),12,13] && host.inserted.map(it.id)==[u64(50),51]
	assert host.notifies==1 && editor.next_color_inlay_id==52
	apply_fetched_colors(mut editor,new_colors,&snapshot,mut host)
	assert host.notifies==1 && editor.next_color_inlay_id==52
	apply_fetched_colors(mut editor,{u64(1):[]PositionedColor{}},&snapshot,mut host)
	assert editor.colors.buffer_colors[1].len==0 && host.notifies==2
}
fn test_refresh_guards_and_weak_capture_preserve_task_cancellation() {
	C.editor_colors_probe_reset()
	weak:=schedule_then_destroy()
	assert weak.upgrade()==none
	assert C.editor_colors_probe_count(1)==1, 'project ${C.editor_colors_probe_count(1)}'
	assert C.editor_colors_probe_count(9)==1, 'buffer ${C.editor_colors_probe_count(9)}'
	assert C.editor_colors_probe_count(10)==1, 'task ${C.editor_colors_probe_count(10)}'
}
fn schedule_then_destroy() arc.Weak[Project] {
	mut host:=FakeHost{}
	project:=arc.new(Project{id:1,release:release_native})
	weak:=project.downgrade()
	mut editor:=Editor{project:project,has_colors:true,colors:LspColorData{render_mode:.inlay}}
	editor.lsp_enabled=false
	editor.refresh_document_colors(none,mut host)
	assert host.spawns==0
	editor.lsp_enabled=true
	editor.colors.render_mode=.none
	editor.refresh_document_colors(none,mut host)
	assert host.spawns==0
	editor.colors.render_mode=.inlay
	editor.refresh_document_colors(u64(9),mut host)
	assert host.spawns==1 && host.jobs.len==1 && (host.filter or {panic('filter')})==9
	host.jobs.clear()
	host.leases.clear()
	return weak
}
fn fetch_job(project &arc.Arc[Project]) FetchJob {return FetchJob{project.downgrade(),arc.new(lspdocumentcolors.Buffer{id:9,release:release_native})}}
fn test_fetch_clips_biases_sorts_ranges_and_distinguishes_empty_from_invisible() {
	mut host:=FakeHost{colors:lspdocumentcolors.DocumentColors{colors:[
		lspdocumentcolors.DocumentColor{lsp_range:lspdocumentcolors.Range{lspdocumentcolors.PointUtf16{0,9},lspdocumentcolors.PointUtf16{0,10}}},
		lspdocumentcolors.DocumentColor{lsp_range:lspdocumentcolors.Range{lspdocumentcolors.PointUtf16{0,1},lspdocumentcolors.PointUtf16{0,2}}}
	]}}
	mut editor:=Editor{has_colors:true,colors:LspColorData{render_mode:.border}}
	project:=arc.new(Project{})
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert host.delays==[125] && host.clip_biases==[Bias.left,.right,.left,.right]
	assert editor.colors.buffer_colors[99].map(it.range.start.id)==[u64(1),9]
	assert host.notifies==1 && host.inserted.len==0
	host.invisible=true
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert editor.colors.buffer_colors[99].len==2 && host.notifies==1
	host.colors=lspdocumentcolors.DocumentColors{}
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert editor.colors.buffer_colors[99].len==0 && host.notifies==2
}
fn dead_project_job() FetchJob {project:=arc.new(Project{id:1,release:release_native});return fetch_job(&project)}
fn test_fetch_lifetime_exits_and_errors_preserve_existing_cache() {
	C.editor_colors_probe_reset()
	mut host:=FakeHost{color_error:true}
	mut editor:=Editor{has_colors:true,colors:LspColorData{render_mode:.inlay}}
	editor.colors.set_colors(99,[entry(1,3)])
	run_fetch(dead_project_job(),mut editor,mut host)
	assert host.query_calls==0 && C.editor_colors_probe_count(1)==1 && C.editor_colors_probe_count(9)==1
	project:=arc.new(Project{})
	host.query_exists=false
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert host.await_calls==0
	host.query_exists=true
	host.snapshot_exists=false
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert host.await_calls==1 && host.logs.len==0
	host.snapshot_exists=true
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert host.logs==['Failed to retrieve document colors: request failed'] && host.notifies==0 && editor.colors.buffer_colors[99].len==1
	assert C.editor_colors_probe_count(301)==2 && C.editor_colors_probe_count(302)==2 && C.editor_colors_probe_count(300)==1
}
fn queried_project() arc.Weak[Project] {
	mut host:=FakeHost{}
	mut editor:=Editor{has_colors:true,colors:LspColorData{render_mode:.border}}
	project:=arc.new(Project{id:80,release:release_native})
	weak:=project.downgrade()
	run_fetch(fetch_job(&project),mut editor,mut host)
	assert project.strong_count()==1
	return weak
}
fn test_query_upgrade_releases_project_after_native_update() {
	C.editor_colors_probe_reset()
	weak:=queried_project()
	assert weak.upgrade()==none && C.editor_colors_probe_count(80)==1
}
