// SPDX-License-Identifier: GPL-3.0-or-later
// Compileable placeholders for external modules. Override in a linked Host.
module editorfold

import modules.project.lsplogstore as native

pub struct Adapter {}

pub fn (mut adapter Adapter) snapshot(editor &Editor, kind SnapshotKind) Snapshot {
	panic('unlinked editorfold host: snapshot')
}

pub fn (mut adapter Adapter) crease(snapshot &Snapshot, row u32, explicit_only bool) ?Crease {
	panic('unlinked editorfold host: crease')
}

pub fn (mut adapter Adapter) is_line_folded(snapshot &Snapshot, row u32) bool {
	panic('unlinked editorfold host: is_line_folded')
}

pub fn (mut adapter Adapter) starts_indent(snapshot &Snapshot, row u32) bool {
	panic('unlinked editorfold host: starts_indent')
}

pub fn (mut adapter Adapter) line_length(snapshot &Snapshot, row u32, display bool) u32 {
	panic('unlinked editorfold host: line_length')
}

pub fn (mut adapter Adapter) line_blank(snapshot &Snapshot, row u32) bool {
	panic('unlinked editorfold host: line_blank')
}

pub fn (mut adapter Adapter) raw_indent(snapshot &Snapshot, row u32) u32 {
	panic('unlinked editorfold host: raw_indent')
}

pub fn (mut adapter Adapter) to_display(snapshot &Snapshot, point Point) Point {
	panic('unlinked editorfold host: to_display')
}

pub fn (mut adapter Adapter) to_buffer(snapshot &Snapshot, point Point) Point {
	panic('unlinked editorfold host: to_buffer')
}

pub fn (mut adapter Adapter) range_to_points(snapshot &Snapshot, range TextRange) PointRange {
	panic('unlinked editorfold host: range_to_points')
}

pub fn (mut adapter Adapter) range_to_offsets(snapshot &Snapshot, range TextRange) OffsetRange {
	panic('unlinked editorfold host: range_to_offsets')
}

pub fn (mut adapter Adapter) anchor(snapshot &Snapshot, offset u64, bias Bias) Anchor {
	panic('unlinked editorfold host: anchor')
}

pub fn (mut adapter Adapter) buffer_ids_for_range(snapshot &Snapshot, range AnchorRange) []u64 {
	panic('unlinked editorfold host: buffer_ids_for_range')
}

pub fn (mut adapter Adapter) folds_in_range(snapshot &Snapshot, range TextRange) []Fold {
	panic('unlinked editorfold host: folds_in_range')
}

pub fn (mut adapter Adapter) folded_buffers(display &native.Entity) FoldedBuffers {
	panic('unlinked editorfold host: folded_buffers')
}

pub fn (mut adapter Adapter) map_fold(display &native.Entity, creases []Crease) {
	panic('unlinked editorfold host: map_fold')
}

pub fn (mut adapter Adapter) map_unfold(display &native.Entity, ranges []TextRange, inclusive bool) {
	panic('unlinked editorfold host: map_unfold')
}

pub fn (mut adapter Adapter) map_remove_type(display &native.Entity, ranges []TextRange, type_tag string) {
	panic('unlinked editorfold host: map_remove_type')
}

pub fn (mut adapter Adapter) map_fold_buffers(display &native.Entity, ids []u64) {
	panic('unlinked editorfold host: map_fold_buffers')
}

pub fn (mut adapter Adapter) map_unfold_buffers(display &native.Entity, ids []u64) {
	panic('unlinked editorfold host: map_unfold_buffers')
}

pub fn (mut adapter Adapter) remove_buffer_selections(editor &Editor, snapshot &Snapshot, ids &[]u64) bool {
	panic('unlinked editorfold host: remove_buffer_selections')
}

pub fn (mut adapter Adapter) invalidate_selection_goals(editor &Editor, snapshot &Snapshot) {
	panic('unlinked editorfold host: invalidate_selection_goals')
}

pub fn (mut adapter Adapter) autoscroll_fit(editor &Editor) {
	panic('unlinked editorfold host: autoscroll_fit')
}

pub fn (mut adapter Adapter) update_data_on_scroll(editor &Editor, update bool) {
	panic('unlinked editorfold host: update_data_on_scroll')
}

pub fn (mut adapter Adapter) inlay_visibility_changed(editor &Editor) {
	panic('unlinked editorfold host: inlay_visibility_changed')
}

pub fn (mut adapter Adapter) emit(event BufferFoldEvent) {
	panic('unlinked editorfold host: emit')
}

pub fn (mut adapter Adapter) notify() {
	panic('unlinked editorfold host: notify')
}

pub fn (mut adapter Adapter) disable_header(display &native.Entity, buffer_id u64) {
	panic('unlinked editorfold host: disable_header')
}

pub fn (mut adapter Adapter) update_widths(display &native.Entity, widths []RendererWidth) bool {
	panic('unlinked editorfold host: update_widths')
}

pub fn (mut adapter Adapter) placeholder(display &native.Entity) Placeholder {
	panic('unlinked editorfold host: placeholder')
}

pub fn (mut adapter Adapter) insert_creases(display &native.Entity, creases []Crease) []u64 {
	panic('unlinked editorfold host: insert_creases')
}

pub fn (mut adapter Adapter) remove_creases(display &native.Entity, ids []u64) []RemovedCrease {
	panic('unlinked editorfold host: remove_creases')
}

pub fn (mut adapter Adapter) render_toggle(renderer &native.Entity, row u32, folded bool, callback ToggleCallback) RenderPlan {
	panic('unlinked editorfold host: render_toggle')
}

pub fn (mut adapter Adapter) render_trailer(renderer &native.Entity, row u32, folded bool) RenderPlan {
	panic('unlinked editorfold host: render_trailer')
}

pub fn (mut adapter Adapter) settings() Settings {
	panic('unlinked editorfold host: settings')
}

pub fn (mut adapter Adapter) update_restoration(editor &Editor, ranges []PointRange) {
	panic('unlinked editorfold host: update_restoration')
}

pub fn (mut adapter Adapter) workspace_id(editor &Editor) ?i64 {
	panic('unlinked editorfold host: workspace_id')
}

pub fn (mut adapter Adapter) file_path(buffer &native.Entity) ?string {
	panic('unlinked editorfold host: file_path')
}

pub fn (mut adapter Adapter) database() native.Entity {
	panic('unlinked editorfold host: database')
}

pub fn (mut adapter Adapter) spawn(work Work) native.Entity {
	panic('unlinked editorfold host: spawn')
}

pub fn (mut adapter Adapter) start_timer(ms u64) native.Entity {
	panic('unlinked editorfold host: start_timer')
}

pub fn (mut adapter Adapter) delete_file_folds(db &native.Entity, workspace_id i64, file_path string) native.Entity {
	panic('unlinked editorfold host: delete_file_folds')
}

pub fn (mut adapter Adapter) save_file_folds(db &native.Entity, workspace_id i64, file_path string, folds []StoredFold) native.Entity {
	panic('unlinked editorfold host: save_file_folds')
}

pub fn (mut adapter Adapter) get_file_folds(workspace_id i64, file_path &string) ![]StoredFold {
	panic('unlinked editorfold host: get_file_folds')
}

pub fn (mut adapter Adapter) poll_native(task &native.Entity) NativePoll {
	panic('unlinked editorfold host: poll_native')
}

pub fn (mut adapter Adapter) start_newline_scan(scan NewlineScan) native.Entity {
	panic('unlinked editorfold host: start_newline_scan')
}

pub fn (mut adapter Adapter) poll_newline_scan(task &native.Entity) NewlinePoll {
	panic('unlinked editorfold host: poll_newline_scan')
}

pub fn (mut adapter Adapter) log_error(message string) {
	panic('unlinked editorfold host: log_error')
}
