// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub struct BufferProto implements IClone {
pub:
	id u64
	file ?[]u8
	base_text string
	line_ending ?LineEnding
	saved_version Version
	saved_mtime ?i64
}

pub fn new_tree_sitter_data(snapshot &TextSnapshot,adapters &SnapshotAdapters) TreeSitterData {
	chunks:=adapters.row_chunks(snapshot,max_rows_in_a_chunk)
	shared cache:=HighlightCache{}
	return TreeSitterData{version_value:snapshot.version.clone(),chunks:chunks.chunks,max_bytes_per_chunk:4*chunks.max_bytes_to_query,cache:cache}
}
pub fn (mut data TreeSitterData) clear(snapshot &TextSnapshot,adapters &SnapshotAdapters) {data=new_tree_sitter_data(snapshot,adapters)}
pub fn (data &^a TreeSitterData) version[^a]() &^a Version {return &data.version_value}
fn (mut buffer Buffer) invalidate_tree_sitter_data() {
	// Replacing the Arc also preserves every older snapshot's immutable cache.
	buffer.tree_sitter_data=arc.new(new_tree_sitter_data(&buffer.text.snapshot,&buffer.adapters))
}

pub fn local(base_text string,id u64,mut cx Context) !Buffer {return build(cx.adapters.text.create(local_replica,id,base_text,.lf,false)!,none,.read_write,mut cx)}
pub fn local_normalized(base_text string,line_ending LineEnding,id u64,mut cx Context) !Buffer {return build(cx.adapters.text.create(local_replica,id,base_text,line_ending,true)!,none,.read_write,mut cx)}
pub fn remote(id u64,replica u32,capability Capability,base_text string,mut cx Context) !Buffer {return build(cx.adapters.text.create(replica,id,base_text,.lf,false)!,none,capability,mut cx)}
pub fn from_proto(replica u32,capability Capability,message BufferProto,file ?FileHandle,mut cx Context) !Buffer {
	if message.id==0{return error('Could not deserialize buffer_id')}
	ending:=message.line_ending or{return error('missing line_ending')}
	mut buffer:=build(cx.adapters.text.create(replica,message.id,message.base_text,.lf,false)!,file,capability,mut cx)
	buffer.text.snapshot=buffer.text.snapshot.with_line_ending(ending)
	buffer.saved_version_value=message.saved_version
	buffer.saved_mtime_value=message.saved_mtime
	return buffer
}
pub fn (buffer &Buffer) to_proto() BufferProto {
	mut file:=?[]u8(none)
	if value:=buffer.file_value{file=value.to_proto()}
	return BufferProto{id:buffer.text.snapshot.id,file:file,base_text:buffer.text.snapshot.base_text.get().clone(),line_ending:buffer.text.snapshot.line_ending,saved_version:buffer.saved_version_value.clone(),saved_mtime:buffer.saved_mtime_value}
}
pub fn build(text TextState,file ?FileHandle,capability Capability,mut cx Context) Buffer {
	$if !ownership ? {$compile_error('languagebuffer requires V -ownership')}
	mut mtime:=?i64(none)
	if f:=clone_optional_file(&file) {mtime=f.disk_state().mtime()}
	cache:=arc.new(new_tree_sitter_data(&text.snapshot,&cx.adapters.snapshot))
	mut buffer:=Buffer{text:text,file_value:file,capability_value:capability,saved_mtime_value:mtime,tree_sitter_data:cache,parse_watch:ParseWatch{value:arc.new(arc.new_atomic(int(0)))},adapters:cx.adapters.snapshot}
	buffer.saved_version_value=buffer.text.snapshot.version.clone()
	buffer.preview_version=buffer.text.snapshot.version.clone()
	buffer.settings_observer=cx.adapters.subscribe_settings(buffer.text.snapshot.id)
	buffer.settings_value=buffer.compute_resolved_settings(&cx)
	return buffer
}
pub fn (buffer Buffer) with_language_async(language Language,mut cx Context) Buffer {mut result:=buffer;result.set_language_async(language,mut cx);return result}
pub fn (buffer Buffer) with_language(language Language,mut cx Context) Buffer {mut result:=buffer;result.set_language(language,mut cx);return result}
pub fn (buffer &Buffer) capability() Capability {return buffer.capability_value}
pub fn (buffer &Buffer) read_only() bool {return !buffer.capability_value.editable()}
fn (buffer &Buffer) compute_resolved_settings(cx &Context) ?arc.Arc[LanguageSettings] {if !cx.adapters.settings_available{return none};return arc.new(cx.adapters.resolve_settings(buffer))}
fn settings_equal(a ?arc.Arc[LanguageSettings],b ?arc.Arc[LanguageSettings]) bool {
	if x:=a {if y:=b{return x.get().hard_tabs==y.get().hard_tabs&&x.get().tab_size==y.get().tab_size&&x.get().syntax_indent==y.get().syntax_indent&&x.get().settings_key==y.get().settings_key};return false};return b==none
}
pub fn (mut buffer Buffer) refresh_resolved_settings(mut cx Context) {
	resolved:=buffer.compute_resolved_settings(&cx)
	if !settings_equal(buffer.resolved_settings(),clone_optional_settings(&resolved)) {buffer.settings_value=resolved;buffer.non_text_updates++;buffer.was_changed();cx.emit(BufferEvent{kind:.settings_changed});cx.notify()}
}
pub fn (buffer &Buffer) resolved_settings() ?arc.Arc[LanguageSettings] {if value:=buffer.settings_value{return value.clone()};return none}
pub fn (buffer &Buffer) snapshot() BufferSnapshot {
	text:=buffer.text.snapshot.clone()
	syntax:=buffer.adapters.interpolate(&buffer.syntax,&text)
	cache:=if text.version.equals(buffer.tree_sitter_data.get().version()) {buffer.tree_sitter_data.clone()}else{arc.new(new_tree_sitter_data(&text,&buffer.adapters))}
	return BufferSnapshot{text:text,syntax:syntax,tree_sitter_data:cache,diagnostics:buffer.diagnostics.clone(),remote_selections:buffer.remote_selections.clone(),language_value:buffer.language(),file_value:buffer.file(),non_text_updates:buffer.non_text_updates,capability_value:buffer.capability_value,modeline_value:buffer.modeline(),settings_value:buffer.resolved_settings(),adapters:buffer.adapters}
}
pub struct BuildSnapshotWork {
 text string
 id u64
 language_value ?Language
 registry ?LanguageRegistry
 modeline ?ModelineSettings
 adapters NativeAdapters
}
// The host can move this owning continuation to its background executor.
pub fn build_snapshot(text string,id u64,language_value ?Language,registry ?LanguageRegistry,modeline ?ModelineSettings,mut cx Context) BuildSnapshotWork {
 return BuildSnapshotWork{text:text,id:id,language_value:language_value,registry:registry,modeline:modeline,adapters:cx.adapters}
}
pub fn (work BuildSnapshotWork) run() !BufferSnapshot {
 language_owner:=work.language_owner()
 state:=work.adapters.text.create(local_replica,work.id,work.text,.lf,true)!
 mut syntax:=SyntaxSnapshot{}
 if lang:=language_owner {result:=work.adapters.snapshot.parse(ParseInput{text:state.snapshot.clone(),syntax:syntax,language:lang,registry:work.registry})!;if !result.complete{return error('languagebuffer: build_snapshot parser incomplete')};syntax=result.syntax}
 mut modeline_owner:=?arc.Arc[ModelineSettings](none)
 if value:=work.modeline{modeline_owner=arc.new(value)}
 return BufferSnapshot{text:state.snapshot.clone(),syntax:syntax,tree_sitter_data:arc.new(new_tree_sitter_data(&state.snapshot,&work.adapters.snapshot)),language_value:work.language_value,capability_value:.read_only,modeline_value:modeline_owner,adapters:work.adapters.snapshot}
}
pub fn (mut buffer Buffer) branch(base BufferEntity,mut cx Context) !Buffer {
	mut branch:=build(cx.adapters.text.branch(&buffer.text)!,buffer.file(),buffer.capability_value,mut cx)
	branch.branch_state=BufferBranchState{base_buffer:base.clone()}
	branch.language_value=buffer.language()
	branch.content_language_detection=buffer.content_language_detection
	branch.conflict=buffer.conflict
	branch.subscriptions<<cx.adapters.subscribe_base(base.resource.owner.get().id,branch.text.snapshot.id)
	branch.registry=buffer.language_registry()
	branch.reparse(true,mut cx)
	return branch
}
pub fn (buffer &Buffer) base_buffer() ?BufferEntity {if state:=buffer.branch_state{return state.base_buffer.clone()};return none}
pub fn (mut buffer Buffer) merge_into_base(ranges []OffsetRange,mut cx Context) {
	base:=buffer.base_buffer() or{panic('not a branch buffer')}
	base_snapshot:=base.read(&base)
	mut selection:=ranges
	if selection.len==0{selection<<OffsetRange{0,2147483647}}
	mut index:=0;mut edits:=[]TextEdit{}
	for edit in buffer.text.snapshot.edits_since(&buffer.text.snapshot,&base_snapshot.text.version) {
		for index<selection.len&&selection[index].end<edit.new.start{index++}
		if index<selection.len&&selection[index].start<=edit.new.end{edits<<TextEdit{range:edit.old,text:buffer.text.snapshot.view(edit.new).clone()}}
	}
	if operation:=base.edit(&base,edits) {
		if mut state:=buffer.branch_state {state.merged_operations<<operation;buffer.branch_state=state}
	}
	_ = cx
}
pub fn (mut buffer Buffer) on_base_buffer_event(event &BufferEvent,mut cx Context) {
	if event.kind!=.operation{return}
	operation:=event.operation or{return}
	mut undo:=?Timestamp(none)
	if mut state:=buffer.branch_state {
		if operation.kind==.buffer&&operation.text.is_edit {
			for i,timestamp in state.merged_operations {if timestamp==operation.text.timestamp{state.merged_operations.delete(i);undo=timestamp;break}}
		}
		buffer.branch_state=state
	}else{return}
	buffer.apply_ops([operation.clone()],mut cx)
	if timestamp:=undo{buffer.undo_operations([UndoCount{timestamp:timestamp,count:u32(0xffffffff)}],mut cx)}
}
pub fn (buffer &^a Buffer) as_text_snapshot[^a]() &^a TextSnapshot {return &buffer.text.snapshot}
pub fn (buffer &Buffer) text_snapshot() TextSnapshot {return buffer.text.snapshot.clone()}
pub fn (buffer &^a Buffer) deref[^a]() &^a TextState {return &buffer.text}
pub fn (buffer &Buffer) file() ?FileHandle {if value:=buffer.file_value{return value.clone()};return none}
pub fn (buffer &^a Buffer) saved_version[^a]() &^a Version {return &buffer.saved_version_value}
pub fn (buffer &Buffer) saved_mtime() ?i64 {return buffer.saved_mtime_value}
pub fn (buffer &^a Buffer) encoding[^a]() &^a string {return &buffer.encoding_value}
pub fn (mut buffer Buffer) set_encoding(encoding string){buffer.encoding_value=encoding}
pub fn (buffer &Buffer) has_bom() bool{return buffer.bom}
pub fn (mut buffer Buffer) set_has_bom(value bool){buffer.bom=value}
pub fn (mut buffer Buffer) set_content_language_detection_enabled(value bool){buffer.content_language_detection=value}
pub fn (buffer &Buffer) content_language_detection_enabled() bool{return buffer.content_language_detection}
pub fn (mut buffer Buffer) set_language_async(value ?Language,mut cx Context){buffer.set_language_internal(value,false,mut cx)}
pub fn (mut buffer Buffer) set_language(value ?Language,mut cx Context){buffer.set_language_internal(value,true,mut cx)}
fn language_equal(a ?Language,b ?Language) bool {if x:=a {if y:=b{return same_language(&x,&y)};return false};return b==none}
fn (mut buffer Buffer) set_language_internal(value ?Language,may_block bool,mut cx Context){
	if language_equal(buffer.language(),clone_optional_language(&value)){return}
	buffer.non_text_updates++;buffer.syntax=SyntaxSnapshot{};buffer.invalidate_tree_sitter_data()
	old:=buffer.language_value;buffer.language_value=value
	buffer.refresh_resolved_settings(mut cx);buffer.was_changed();buffer.reparse(may_block,mut cx)
	mut fresh:=buffer.language_value!=none
	if previous:=old{fresh=fresh&&previous.get().plain_text}
	cx.emit(BufferEvent{kind:.language_changed,fresh_language:fresh})
}
pub fn (mut buffer Buffer) set_language_registry(value LanguageRegistry){buffer.registry=value}
pub fn (buffer &Buffer) language_registry() ?LanguageRegistry{if value:=buffer.registry{return value.clone()};return none}
pub fn (mut buffer Buffer) set_line_ending(value LineEnding,mut cx Context){buffer.text.snapshot=buffer.text.snapshot.with_line_ending(value);timestamp:=buffer.text.tick();buffer.send_operation(Operation{kind:.line_ending,line_ending:value,timestamp:timestamp},true,mut cx)}
pub fn (mut buffer Buffer) set_modeline(value ?ModelineSettings,mut cx Context) bool {
	mut equal:=value==none&&buffer.modeline_value==none
	if a:=clone_optional_modeline(&value) {if b:=buffer.modeline(){equal=a.values==b.get().values}}
	if equal{return false}
	buffer.modeline_value=if v:=value{?arc.Arc[ModelineSettings](arc.new(v.clone()))}else{none}
	buffer.refresh_resolved_settings(mut cx);return true
}
pub fn (buffer &Buffer) modeline() ?arc.Arc[ModelineSettings] {if value:=buffer.modeline_value{return value.clone()};return none}
pub fn (mut buffer Buffer) set_capability(value Capability,mut cx Context){if buffer.capability_value!=value{buffer.capability_value=value;buffer.was_changed();cx.emit(BufferEvent{kind:.capability_changed})}}
pub fn (mut buffer Buffer) did_save(version Version,mtime ?i64,mut cx Context){buffer.saved_version_value=version;buffer.conflict=false;buffer.saved_mtime_value=mtime;buffer.was_changed();cx.emit(BufferEvent{kind:.saved});cx.notify()}
pub fn (mut buffer Buffer) did_reload(version Version,ending LineEnding,mtime ?i64,mut cx Context){buffer.saved_version_value=version;buffer.text.snapshot=buffer.text.snapshot.with_line_ending(ending);buffer.saved_mtime_value=mtime;buffer.was_changed();cx.emit(BufferEvent{kind:.reloaded});cx.notify()}
pub fn (buffer &Buffer) language() ?Language {if value:=buffer.language_value{return value.clone()};return none}
pub fn (buffer &Buffer) language_at(offset int) ?Language {snapshot:=buffer.snapshot();return snapshot.language_at(offset)}
pub fn (buffer &Buffer) languages_at(offset int) []Language {
	snapshot:=buffer.snapshot();mut result:=[]Language{}
	for index in snapshot.layer_indices(OffsetRange{offset,offset},false){layer:=&snapshot.syntax.layers[index];if ranges:=layer.included_sub_ranges{if !offset_in_sub_ranges(&ranges,offset,&snapshot.text){continue}};result<<layer.language.clone()}
	if result.len==0 {if value:=buffer.language_value{result<<value.clone()}}
	return result
}
pub fn (buffer &Buffer) non_text_state_update_count() u64{return buffer.non_text_updates}
pub fn (buffer &Buffer) contains_unknown_injections() bool{return buffer.syntax.unknown_injections}
pub fn (mut buffer Buffer) set_sync_parse_timeout(value ?u64){buffer.sync_parse_timeout=value}
pub fn (buffer &Buffer) has_unsaved_edits() bool{return buffer.text.snapshot.edits_since(&buffer.text.snapshot,&buffer.saved_version_value).len>0}
pub fn (buffer &Buffer) is_dirty() bool{
	if buffer.capability_value==.read_only{return false};if buffer.conflict{return true}
	if file:=buffer.file_value{if file.disk_state().kind in [.new_file,.deleted]{return buffer.text.snapshot.len()>0&&buffer.has_unsaved_edits()}}
	return buffer.has_unsaved_edits()
}
pub fn (mut buffer Buffer) set_conflict(){buffer.conflict=true;buffer.was_changed()}
pub fn (buffer &Buffer) has_conflict() bool{
	if buffer.conflict{return true};file:=buffer.file_value or{return false};state:=file.disk_state()
	if state.kind==.present{if saved:=buffer.saved_mtime_value{return state.modified_ns>saved&&buffer.has_unsaved_edits()};return true};return false
}
pub fn (mut buffer Buffer) record_changes(set &ChangedBuffers){
	for i in 0..buffer.changed_buffer_sets.len {if mut existing:=buffer.changed_buffer_sets[i].upgrade(){same:=arc.ptr_eq(&existing,&set.owner);existing.drop();if same{return}}}
	buffer.changed_buffer_sets<<set.owner.downgrade()
}
fn (mut buffer Buffer) was_changed(){
	mut i:=0
	for i<buffer.changed_buffer_sets.len {
		if mut owner:=buffer.changed_buffer_sets[i].upgrade(){cell:=owner.get();lock cell.values{cell.values.buffer_ids[buffer.text.snapshot.id]=true};owner.drop();i++}else{buffer.changed_buffer_sets.delete(i)}
	}
}
pub fn (mut buffer Buffer) file_updated(file FileHandle,mut cx Context){
	was_dirty:=buffer.is_dirty();mut changed:=false
	if old:=buffer.file() {changed=file.get().path!=old.get().path;if old.disk_state()!=file.disk_state(){changed=true;if !was_dirty&&file.disk_state().exists(){cx.emit(BufferEvent{kind:.reload_needed})}}}else{changed=true}
	buffer.file_value=file
	if changed{buffer.refresh_resolved_settings(mut cx);buffer.was_changed();buffer.non_text_updates++;if was_dirty!=buffer.is_dirty(){cx.emit(BufferEvent{kind:.dirty_changed})};cx.emit(BufferEvent{kind:.file_handle_changed});cx.notify()}
}
pub fn (mut buffer Buffer) refresh_preview(){buffer.preview_version=buffer.text.snapshot.version.clone()}
pub fn (buffer &Buffer) preserve_preview() bool{return buffer.text.snapshot.edits_since(&buffer.text.snapshot,&buffer.preview_version).len==0}
pub fn (mut buffer Buffer) set_group_interval(interval u64){buffer.text.group_interval_us=interval}

fn (work &BuildSnapshotWork) language_owner() ?Language {if value:=work.language_value{return value.clone()};return none}

fn (buffer &Buffer) has_language() bool {return buffer.language_value!=none}
