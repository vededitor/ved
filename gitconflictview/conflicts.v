module gitconflictview

import sync.arc

pub struct Range {
pub:
	start int
	end int
}

pub struct ConflictRegion implements IClone {
pub:
	buffer_id u64
	range Range
	ours Range
	theirs Range
	ours_branch_name string
	theirs_branch_name string
}

pub struct ConflictSet {
pub:
	buffer_id u64
	conflicts []ConflictRegion
}

pub struct ConflictSetUpdate {
pub:
	old_range Range
	new_range Range
}

pub struct BlockRef { pub: range Range id u64 }
pub struct BufferIdentity { pub: id u64 }
pub struct EditorIdentity { pub: id u64 }

fn no_release(_ u64) {}
pub struct Subscription implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn (mut subscription Subscription) drop() {
	if subscription.id != 0 { subscription.release(subscription.id) }
}

pub struct BufferConflicts {
pub:
	buffer_id u64
pub mut:
	block_ids []BlockRef
	conflict_set arc.Arc[ConflictSet]
	subscription Subscription
}

pub struct ConflictAddon {
pub mut:
	buffers []BufferConflicts
}

pub fn (addon &'a ConflictAddon) to_any['a]() &'a ConflictAddon { return addon }
pub fn (mut addon ConflictAddon) to_any_mut() ?&ConflictAddon { return addon }

pub enum HighlightKind { outer ours ours_marker theirs theirs_marker gutter }
pub struct Highlight {
pub:
	buffer_id u64
	conflict_start int
	kind HighlightKind
	range Range
	color string
	include_gutter bool = true
}

pub struct Projection {
pub:
	buffer_id u64
	buffer_range Range
	start int
}

pub struct BufferSnapshot {
pub:
	id u64
	text string
	local_file_path string
}

pub struct Block {
pub:
	id u64
	anchor int
	height int = 1
	style string = 'sticky'
	priority int
	conflict ConflictRegion
}

pub struct EditorState {
pub mut:
	full_mode bool = true
	singleton bool = true
	all_hunks_expanded bool
	read_only bool
	project_available bool = true
	addon_registered bool
	addon ConflictAddon
	buffers []BufferSnapshot
	projections []Projection
	highlights []Highlight
	blocks []Block
	next_block_id u64 = 1
	diagnostics []string
}

pub interface ConflictStore {]
	mut:
	open_conflict_set(buffer_id u64) !arc.Arc[ConflictSet]
	subscribe(buffer_id u64) Subscription
	resolve(conflict &ConflictRegion, ranges &[]Range)
}

fn (editor &EditorState) contains_buffer(id u64) bool {
	for buffer in editor.buffers { if buffer.id == id { return true } }
	return false
}
fn (addon &ConflictAddon) index(id u64) ?int {
	for i in 0 .. addon.buffers.len { if addon.buffers[i].buffer_id == id { return i } }
	return none
}
fn (editor &EditorState) convert(id u64, range Range) ?Range {
	for projection in editor.projections {
		if projection.buffer_id == id && range.start >= projection.buffer_range.start && range.end <= projection.buffer_range.end {
			return Range{start: projection.start + range.start - projection.buffer_range.start end: projection.start + range.end - projection.buffer_range.start}
		}
	}
	return none
}

pub fn register_editor(mut editor EditorState, buffers &[]arc.Arc[BufferIdentity], mut store ConflictStore) ! {
	if !editor.full_mode || (!editor.singleton && !editor.all_hunks_expanded) || editor.read_only { return }
	editor.addon_registered = true
	if editor.singleton {
		for buffer in *buffers { open_conflict_set_for_buffer(mut editor, &buffer, mut store)! }
	}
}

pub fn open_conflict_set_for_buffer(mut editor EditorState, buffer &arc.Arc[BufferIdentity], mut store ConflictStore) ! {
	weak := buffer.downgrade()
	strong := weak.upgrade() or { return }
	id := strong.get().id
	if i := editor.addon.index(id) {
		set := editor.addon.buffers[i].conflict_set.clone()
		buffer_ranges_updated(mut editor, set, mut store)!
		return
	}
	if !editor.project_available { return }
	set := store.open_conflict_set(id)!
	buffer_ranges_updated(mut editor, set, mut store)!
}

pub fn buffer_ranges_updated(mut editor EditorState, set arc.Arc[ConflictSet], mut store ConflictStore) ! {
	id := set.get().buffer_id
	if !editor.contains_buffer(id) || !editor.addon_registered { return }
	mut index := editor.addon.index(id) or { -1 }
	if index < 0 {
		editor.addon.buffers << BufferConflicts{buffer_id: id conflict_set: set.clone() subscription: store.subscribe(id)}
		index = editor.addon.buffers.len - 1
	} else { editor.addon.buffers[index].conflict_set = set.clone() }
	old_len := editor.addon.buffers[index].block_ids.len
	new_len := set.get().conflicts.len
	conflicts_updated(mut editor, &set, ConflictSetUpdate{old_range: Range{0, old_len} new_range: Range{0, new_len}})!
}

fn (mut editor EditorState) remove_blocks(ids &[]u64) {
	mut kept := []Block{}
	for block in editor.blocks {
		if block.id !in *ids { kept << Block{id: block.id anchor: block.anchor height: block.height style: block.style.clone() priority: block.priority conflict: block.conflict.clone()} }
	}
	editor.blocks = kept
}

fn (mut editor EditorState) remove_highlights(id u64, start int) {
	mut kept := []Highlight{}
	for h in editor.highlights {
		if h.buffer_id != id || h.conflict_start != start { kept << Highlight{buffer_id: h.buffer_id conflict_start: h.conflict_start kind: h.kind range: h.range color: h.color.clone() include_gutter: h.include_gutter} }
	}
	editor.highlights = kept
}

pub fn buffers_removed(mut editor EditorState, removed_ids &[]u64) {
	if !editor.addon_registered { return }
	mut removed := []u64{}
	mut i := editor.addon.buffers.len - 1
	for i >= 0 {
		if editor.addon.buffers[i].buffer_id in *removed_ids {
			for block in editor.addon.buffers[i].block_ids { removed << block.id }
			editor.addon.buffers.delete(i)
		}
		i--
	}
	editor.remove_blocks(&removed)
}

pub fn conflicts_updated(mut editor EditorState, set &arc.Arc[ConflictSet], event ConflictSetUpdate) ! {
	if !editor.addon_registered { return }
	id := set.get().buffer_id
	index := editor.addon.index(id) or { return }
	old_len := editor.addon.buffers[index].block_ids.len
	mut old := event.old_range
	valid_order := old.start >= 0 && old.start <= old.end
	if !valid_order || old.end > old_len {
		editor.diagnostics << 'conflicts updated event old range is invalid for buffer conflicts view (block_ids len is ${old_len}, old_range is ${old.start}..${old.end})'
		if valid_order { old = Range{start: int_min(old.start, old_len) end: int_min(old.end, old_len)} }
	}
	if event.new_range.start < 0 || event.new_range.end < event.new_range.start || event.new_range.end > set.get().conflicts.len { return error('conflict update new range out of bounds') }
	// Remove obsolete highlights and blocks
	if valid_order {
		mut removed_ids := []u64{}
		for i in old.start .. old.end {
			block := editor.addon.buffers[index].block_ids[i]
			if editor.convert(id, block.range) == none { continue }
			editor.remove_highlights(id, block.range.start)
			removed_ids << block.id
		}
		editor.remove_blocks(&removed_ids)
	}
	// Add new highlights and blocks
	mut added_ids := []u64{}
	for i in event.new_range.start .. event.new_range.end {
		conflict := &set.get().conflicts[i]
		if outer := editor.convert(id, conflict.range) {
			if ours := editor.convert(id, conflict.ours) { if theirs := editor.convert(id, conflict.theirs) { update_conflict_highlighting(mut editor, conflict, outer, ours, theirs) } }
		}
		if anchor := editor.convert(id, Range{conflict.range.start, conflict.range.start}) {
			block_id := editor.next_block_id
			editor.next_block_id++
			editor.blocks << Block{id: block_id anchor: anchor.start conflict: conflict.clone()}
			added_ids << block_id
		}
	}
	if valid_order {
		mut replacement := []BlockRef{}
		for i in 0 .. old.start { replacement << editor.addon.buffers[index].block_ids[i] }
		// Rust zips source conflicts with IDs returned by insert_blocks.
		for offset, block_id in added_ids { replacement << BlockRef{range: set.get().conflicts[event.new_range.start + offset].range id: block_id} }
		for i in old.end .. old_len { replacement << editor.addon.buffers[index].block_ids[i] }
		editor.addon.buffers[index].block_ids = replacement
	}
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn update_conflict_highlighting(mut editor EditorState, conflict &ConflictRegion, outer Range, ours Range, theirs Range) {
	id := conflict.buffer_id
	start := conflict.range.start
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .gutter range: Range{outer.start, theirs.end} color: 'editor_background'}
	// Prevent diff hunk highlighting within the entire conflict region.
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .outer range: outer color: 'version_control_conflict_marker_theirs'}
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .ours range: ours color: 'version_control_conflict_marker_ours'}
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .ours_marker range: Range{outer.start, ours.start} color: 'version_control_conflict_marker_ours'}
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .theirs range: theirs color: 'version_control_conflict_marker_theirs'}
	editor.highlights << Highlight{buffer_id: id conflict_start: start kind: .theirs_marker range: Range{theirs.end, outer.end} color: 'version_control_conflict_marker_theirs'}
}

pub struct Button {
pub:
	id string
	label string
	ranges []Range
	agent bool
}

pub fn render_conflict_buttons(conflict &ConflictRegion, ai_enabled bool) []Button {
	mut buttons := [Button{id: 'head' label: 'Use ${conflict.ours_branch_name}' ranges: [conflict.ours]}, Button{id: 'origin' label: 'Use ${conflict.theirs_branch_name}' ranges: [conflict.theirs]}, Button{id: 'both' label: 'Use Both' ranges: [conflict.ours, conflict.theirs]}]
	if ai_enabled { buttons << Button{id: 'resolve-with-agent' label: 'Resolve with Agent' agent: true} }
	return buttons
}

pub struct ConflictContent {
pub:
	file_path string
	conflict_text string
	ours_branch_name string
	theirs_branch_name string
}

pub fn conflict_content(editor &EditorState, conflict &ConflictRegion) ?ConflictContent {
	for buffer in editor.buffers {
		if buffer.id != conflict.buffer_id { continue }
		if conflict.range.start < 0 || conflict.range.end > buffer.text.len || conflict.range.end < conflict.range.start { return none }
		return ConflictContent{file_path: buffer.local_file_path.clone() conflict_text: buffer.text[conflict.range.start..conflict.range.end]
	ours_branch_name: conflict.ours_branch_name.clone() theirs_branch_name: conflict.theirs_branch_name.clone()}
	}
	return none
}

pub struct RepositoryPath {
pub:
	recorded_merge_head bool
	currently_conflicted bool
	project_path ?string
}
pub fn collect_conflicted_file_paths(repositories &[][]RepositoryPath) []string {
	mut paths := []string{}
	for repository in *repositories { for path in repository { if path.recorded_merge_head && path.currently_conflicted { if project_path := path.project_path { paths << project_path.clone() } } } }
	return paths
}

pub fn resolve_conflict(mut editor EditorState, alive &arc.Weak[EditorIdentity], conflict ConflictRegion, ranges []Range, mut store ConflictStore) {
	owner := alive.upgrade() or { return }
	_ = owner.get().id
	if !editor.contains_buffer(conflict.buffer_id) { return }
	store.resolve(&conflict, &ranges)
	if !editor.addon_registered { return }
	index := editor.addon.index(conflict.buffer_id) or { return }
	mut lo := 0
	mut hi := editor.addon.buffers[index].block_ids.len
	for lo < hi {
		mid := (lo + hi) / 2
		if editor.addon.buffers[index].block_ids[mid].range.start < conflict.range.start { lo = mid + 1 } else { hi = mid }
	}
	if lo >= editor.addon.buffers[index].block_ids.len || editor.addon.buffers[index].block_ids[lo].range.start != conflict.range.start { return }
	if editor.convert(conflict.buffer_id, conflict.range) == none { return }
	block_id := editor.addon.buffers[index].block_ids[lo].id
	editor.remove_highlights(conflict.buffer_id, conflict.range.start)
	ids := [block_id]
	editor.remove_blocks(&ids)
}

pub enum GitStoreEvent { conflicts_updated statuses_changed other }
pub struct AgentSettings { pub mut: enabled bool = true show_merge_conflict_indicator bool = true }
pub struct MergeConflictIndicator {
pub mut:
	conflicted_paths []string
	last_shown_paths map[string]bool
	dismissed bool
	notifications int
	subscription Subscription
}

pub fn new_indicator(repositories &[][]RepositoryPath, subscription Subscription) MergeConflictIndicator {
	paths := collect_conflicted_file_paths(repositories)
	mut seen := map[string]bool{}
	for path in paths { seen[path.clone()] = true }
	return MergeConflictIndicator{conflicted_paths: paths last_shown_paths: seen subscription: subscription}
}

pub fn (mut indicator MergeConflictIndicator) on_git_store_event(event GitStoreEvent, settings &AgentSettings, via_collab bool, repositories &[][]RepositoryPath) {
	if !settings.enabled || !settings.show_merge_conflict_indicator || event == .other || via_collab { return }
	paths := collect_conflicted_file_paths(repositories)
	mut current := map[string]bool{}
	for path in paths { current[path.clone()] = true }
	if paths.len == 0 {
		indicator.conflicted_paths.clear()
		indicator.last_shown_paths.clear()
		indicator.dismissed = false
		indicator.notifications++
	} else if indicator.last_shown_paths != current {
		indicator.last_shown_paths = current
		indicator.conflicted_paths = paths
		indicator.dismissed = false
		indicator.notifications++
	}
}

pub fn (mut indicator MergeConflictIndicator) resolve_with_agent() []string {
	paths := indicator.conflicted_paths.clone()
	indicator.dismissed = true
	indicator.notifications++
	return paths
}
pub fn (mut indicator MergeConflictIndicator) dismiss() { indicator.dismissed = true; indicator.notifications++ }
pub struct IndicatorView { pub: visible bool message string tooltip string style string }
pub fn (indicator &MergeConflictIndicator) render(settings &AgentSettings) IndicatorView {
	if !settings.enabled || !settings.show_merge_conflict_indicator || indicator.conflicted_paths.len == 0 || indicator.dismissed { return IndicatorView{} }
	count := indicator.conflicted_paths.len
	return IndicatorView{visible: true message: 'Resolve Merge Conflict${if count == 1 { '' } else { 's' }} with Agent' tooltip: 'Found ${count} ${if count == 1 { 'conflict' } else { 'conflicts' }} across the codebase\nClick to Resolve with Agent' style: 'height-22 rounded-sm border-accent-opacity-0.2 tab-0 GitMergeConflict small-label dismiss-Close-xsmall'}
}
pub fn (mut indicator MergeConflictIndicator) set_active_pane_item() {}
pub fn (indicator &MergeConflictIndicator) hide_setting(mut settings AgentSettings) { settings.show_merge_conflict_indicator = false }
