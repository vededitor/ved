module gitsolodiff

import sync.arc

pub struct Identity {
pub:
	id u64
}

fn no_release(_ u64) {}

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
	marker  arc.Arc[Identity]
}

pub fn subscription(id u64) Subscription {
	return Subscription{ id: id, marker: arc.new(Identity{ id: id }) }
}

fn (mut value Subscription) drop() {
	value.release(value.id)
	value.marker.drop()
}

pub enum DiffStyle {
	unified
	split
}

pub enum StatusStyle {
	icon
	label_color
}

pub struct Settings {
pub:
	show_full_file bool
	diff_style     DiffStyle
	context_lines  u32
	status_style   StatusStyle
	buffer_font    string
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub enum AnchorKind {
	position
	minimum
	maximum
}

pub struct Anchor {
pub:
	buffer_id u64
	kind      AnchorKind
	offset    i64
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct Excerpt {
pub:
	start ?Anchor
	end   ?Anchor
}

pub enum SecondaryStatus {
	has_secondary
	addition_pending
	overlap
	no_secondary
	removal_pending
}

pub struct Hunk {
pub:
	range     PointRange
	secondary SecondaryStatus
}

pub struct BufferSnapshot {
pub:
	max_point  Point
	remote_id  u64
	capability string
}

pub struct SelectionSnapshot {
pub:
	ranges          []AnchorRange
	newest_head     Anchor
	diff_hunk_count int
}

pub struct DiffStat {
pub:
	added   u64
	deleted u64
}

pub struct StatusEntry {
pub:
	repo_path    string
	has_staged   bool
	has_unstaged bool
	status_code  int
	diff_stat    ?DiffStat
}

pub struct MultiBufferPlan {
pub:
	headers       bool
	capability    string
	ranges        []PointRange
	context_lines u32
	buffer        arc.Arc[Identity]
	diff          arc.Arc[Identity]
}

pub struct ExistingView {
pub:
	identity      arc.Arc[Identity]
	repository_id u64
	repo_path     string
}

pub struct OpenRequest {
pub:
	project      arc.Arc[Identity]
	repository   arc.Arc[Identity]
	workspace    arc.Arc[Identity]
	path         string
	project_path string
}

pub enum OpenState {
	ready
	pending
	failed
}

pub struct OpenTask {
pub:
	state   OpenState
	ready   []arc.Arc[Identity]
	request []OpenRequest
	failure string
}

pub struct StageRequest {
pub:
	repository arc.Arc[Identity]
	workspace  arc.Weak[Identity]
	path       string
	stage      bool
}

pub enum Action {
	previous_hunk
	next_hunk
	toggle_staged
	stage_and_next
	unstage_and_next
	restore
	stage_file
	unstage_file
	commit
}

pub enum EntityType {
	solo_diff
	splittable_editor
	editor
	other
}

pub struct NavData {
pub:
	type_id u64
	payload string
}

pub struct SaveOptions {
pub:
	payload string
}

pub struct ProjectItem {
pub:
	id   u64
	path string
}

pub struct Highlight {
pub:
	start int
	end   int
	color u32
}

pub struct Breadcrumbs {
pub:
	text       string
	highlights []Highlight
	font       string
}

pub enum ToolbarLocation {
	primary_left
	primary_right
	hidden
}

pub struct SoloDiffView {
pub:
	identity              arc.Arc[Identity]
	repository            arc.Arc[Identity]
	repository_id         u64
	repo_path             string
	buffer                arc.Arc[Identity]
	diff                  arc.Arc[Identity]
	editor                arc.Arc[Identity]
	workspace             arc.Weak[Identity]
	settings_subscription Subscription
pub mut:
	showing_full_file   bool
	previous_diff_style DiffStyle
}

pub struct SoloDiffButtonStates {
pub:
	stage        bool
	unstage      bool
	restore      bool
	prev_next    bool
	selection    bool
	stage_file   bool
	unstage_file bool
}

pub struct Toolbar {
pub mut:
	solo_diff []arc.Weak[Identity]
}

pub enum ToolbarCommand {
	none
	toggle_full_file
	dispatch
	stage_file
	unstage_file
}

pub struct Node {
pub:
	kind     string
	id       string
	text     string
	icon     string
	style    string
	tooltip  string
	focus    u64
	disabled bool
	command  ToolbarCommand
	action   Action
	retain   []arc.Arc[Identity]
	added    u64
	deleted  u64
	children []Node
}

pub interface Host {
	settings() Settings
	repository_id(repository u64) u64
	existing_views(workspace u64) []ExistingView
	repo_path_to_project_path(repository u64, path &string) ?string
	workspace_project(workspace u64) arc.Arc[Identity]
	buffer_snapshot(buffer u64) BufferSnapshot
	hunks_intersecting_buffer(diff u64, buffer u64, first Anchor, last Anchor) []Hunk
	editor_diff_style(editor u64) DiffStyle
	editor_selection_snapshot(editor u64) SelectionSnapshot
	excerpt_containing(editor u64, anchor Anchor) ?Excerpt
	hunks_in_ranges(editor u64, ranges &[]AnchorRange) []SecondaryStatus
	status_for_path(repository u64, path &string) ?StatusEntry
	focus_handle(editor u64) u64
	buffer_file_name(buffer u64) ?string
	buffer_compact_path(buffer u64) ?string
	display_repo_path(path &string) string
	debug_repo_path(path &string) string
	translate_editor_event(event string) []string
	editor_act_as(editor u64, requested EntityType) ?arc.Arc[Identity]
	project_items(editor u64) []ProjectItem
	active_project_path(editor u64) ?string
	editor_can_save(editor u64) bool
	file_status_label_color(status int) u32
	item_solo_view(item u64) ?arc.Arc[Identity]
	git_status_icon(status int) Node
mut:
	activate_item(workspace u64, item &arc.Arc[Identity], focus bool, history bool)
	focus(handle u64)
	open_buffer(project u64, path string) !arc.Arc[Identity]
	open_uncommitted_diff(project u64, buffer arc.Arc[Identity]) !arc.Arc[Identity]
	create_view_identity() arc.Arc[Identity]
	create_multibuffer(plan MultiBufferPlan) arc.Arc[Identity]
	create_splittable_editor(style DiffStyle, multibuffer arc.Arc[Identity], project arc.Arc[Identity], workspace arc.Arc[Identity]) arc.Arc[Identity]
	set_should_serialize(editor u64, value bool)
	set_diff_scrollbar_markers(editor u64, value bool)
	go_to_next_hunk_from_origin(editor u64, point Point, wrap bool)
	observe_settings(view arc.Weak[Identity]) Subscription
	add_view_to_active_pane(workspace u64, view SoloDiffView, activate bool) arc.Arc[Identity]
	toggle_split(editor u64)
	remove_excerpts_for_buffer_path(editor u64, buffer u64)
	update_excerpts_for_buffer_path(editor u64, buffer arc.Arc[Identity], ranges []PointRange, context_lines u32, diff arc.Arc[Identity])
	notify()
	defer_action(action Action)
	schedule_stage(request StageRequest)
	stage_entries(repository u64, paths []string, stage bool) !
	editor_deactivated(editor u64)
	set_nav_history(editor u64, history string)
	editor_navigate(editor u64, data arc.Arc[NavData]) bool
	editor_added_to_workspace(editor u64, workspace u64)
	save_editor(editor u64, options SaveOptions, project arc.Arc[Identity]) !
}

pub fn open_or_focus(entry StatusEntry, repository arc.Arc[Identity], workspace arc.Weak[Identity], mut host Host) OpenTask {
	workspace_entity := workspace.upgrade() or { return OpenTask{ state: .failed, failure: 'workspace was dropped' } }
	repository_id := host.repository_id(repository.get().id)
	for existing in host.existing_views(workspace_entity.get().id) {
		if existing.repository_id == repository_id && existing.repo_path == entry.repo_path {
			host.activate_item(workspace_entity.get().id, &existing.identity, true, true)
			host.focus(host.focus_handle(existing.identity.get().id))
			return OpenTask{ state: .ready, ready: [existing.identity.clone()] }
		}
	}
	project_path := host.repo_path_to_project_path(repository.get().id, &entry.repo_path) or { return OpenTask{ state: .failed, failure: 'could not resolve repository path ${host.debug_repo_path(&entry.repo_path)}' } }
	project := host.workspace_project(workspace_entity.get().id)
	return OpenTask{ state: .pending, request: [OpenRequest{ project: project, repository: repository, workspace: workspace_entity, path: entry.repo_path.clone(), project_path: project_path }] }
}

pub fn run_open(task OpenTask, mut host Host) !arc.Arc[Identity] {
	if task.state == .failed { return error(task.failure) }
	if task.state == .ready { return task.ready[0].clone() }
	request := &task.request[0]
	buffer := host.open_buffer(request.project.get().id, request.project_path.clone())!
	diff := host.open_uncommitted_diff(request.project.get().id, buffer.clone())!
	view := new_view(request.project.clone(), request.repository.clone(), request.path.clone(), buffer, diff, request.workspace.clone(), mut host)
	return host.add_view_to_active_pane(request.workspace.get().id, view, true)
}

pub fn new_view(project arc.Arc[Identity], repository arc.Arc[Identity], path string, buffer arc.Arc[Identity], diff arc.Arc[Identity], workspace arc.Arc[Identity], mut host Host) SoloDiffView {
	repository_id := host.repository_id(repository.get().id)
	settings := host.settings()
	plan := build_multibuffer(buffer.clone(), diff.clone(), settings.show_full_file, &host)
	multibuffer := host.create_multibuffer(plan)
	editor := host.create_splittable_editor(settings.diff_style, multibuffer, project, workspace.clone())
	host.set_should_serialize(editor.get().id, false)
	host.set_diff_scrollbar_markers(editor.get().id, settings.show_full_file)
	host.go_to_next_hunk_from_origin(editor.get().id, Point{}, true)
	identity := host.create_view_identity()
	observer := host.observe_settings(identity.downgrade())
	return SoloDiffView{ identity: identity, repository: repository, repository_id: repository_id, repo_path: path, buffer: buffer, diff: diff, editor: editor, workspace: workspace.downgrade(), showing_full_file: settings.show_full_file, previous_diff_style: settings.diff_style, settings_subscription: observer }
}

pub fn on_settings_changed(mut view SoloDiffView, mut host Host) {
	style := host.settings().diff_style
	if style != view.previous_diff_style {
		if host.editor_diff_style(view.editor.get().id) != style {
			host.toggle_split(view.editor.get().id)
		}
		view.previous_diff_style = style
		host.notify()
	}
}

pub fn build_multibuffer(buffer arc.Arc[Identity], diff arc.Arc[Identity], full bool, host &Host) MultiBufferPlan {
	ranges, count := excerpt_ranges(&buffer, &diff, full, host)
	return MultiBufferPlan{ headers: false, capability: host.buffer_snapshot(buffer.get().id).capability, ranges: ranges, context_lines: count, buffer: buffer, diff: diff }
}

pub fn excerpt_ranges(buffer &arc.Arc[Identity], diff &arc.Arc[Identity], full bool, host &Host) ([]PointRange, u32) {
	if full {
		return [PointRange{ start: Point{}, end: host.buffer_snapshot(buffer.get().id).max_point }], 0
	}
	return hunk_ranges(buffer, diff, host), host.settings().context_lines
}

pub fn hunk_ranges(buffer &arc.Arc[Identity], diff &arc.Arc[Identity], host &Host) []PointRange {
	snapshot := host.buffer_snapshot(buffer.get().id)
	hunks := host.hunks_intersecting_buffer(diff.get().id, buffer.get().id, Anchor{ buffer_id: snapshot.remote_id, kind: .minimum }, Anchor{ buffer_id: snapshot.remote_id, kind: .maximum })
	mut ranges := []PointRange{}
	for hunk in hunks { ranges << hunk.range }
	return ranges
}

pub fn set_showing_full_file(mut view SoloDiffView, full bool, mut host Host) {
	if view.showing_full_file == full { return }
	ranges, count := excerpt_ranges(&view.buffer, &view.diff, full, &host)
	host.remove_excerpts_for_buffer_path(view.editor.get().id, view.buffer.get().id)
	host.update_excerpts_for_buffer_path(view.editor.get().id, view.buffer.clone(), ranges, count, view.diff.clone())
	host.set_diff_scrollbar_markers(view.editor.get().id, full)
	view.showing_full_file = full
	host.notify()
}

pub fn matches(view &SoloDiffView, repository &arc.Arc[Identity], path &string, host &Host) bool {
	return view.repository_id == host.repository_id(repository.get().id) && view.repo_path == *path
}

pub fn button_states(view &SoloDiffView, host &Host) SoloDiffButtonStates {
	snapshot := host.editor_selection_snapshot(view.editor.get().id)
	mut selection := false
	mut ranges := snapshot.ranges.clone()
	for range in ranges {
		if range.start != range.end {
			selection = true
			break
		}
	}
	if !selection {
		ranges = []AnchorRange{}
		if excerpt := host.excerpt_containing(view.editor.get().id, snapshot.newest_head) {
			if start := excerpt.start {
				if end := excerpt.end { ranges << AnchorRange{ start: start, end: end } }
			}
		}
	}
	mut stage := false
	mut unstage := false
	for status in host.hunks_in_ranges(view.editor.get().id, &ranges) {
		match status {
			.has_secondary, .addition_pending { stage = true }
			.overlap {
				stage = true
				unstage = true
			}
			.no_secondary, .removal_pending { unstage = true }
		}
	}
	status := host.status_for_path(view.repository.get().id, &view.repo_path) or { StatusEntry{ has_unstaged: true } }
	return SoloDiffButtonStates{ stage: stage, unstage: unstage, restore: stage || unstage, prev_next: snapshot.diff_hunk_count > 0, selection: selection, stage_file: status.has_unstaged, unstage_file: status.has_staged }
}

pub fn dispatch_action(view &SoloDiffView, action Action, mut host Host) {
	host.focus(focus_handle(view, &host))
	host.defer_action(action)
}

pub fn change_file_stage(view &SoloDiffView, stage bool, mut host Host) {
	host.schedule_stage(StageRequest{ repository: view.repository.clone(), workspace: view.workspace.clone(), path: view.repo_path.clone(), stage: stage })
}

pub fn run_stage(request &StageRequest, mut host Host) ! {
	host.stage_entries(request.repository.get().id, [request.path.clone()], request.stage) or {
		return error('${if request.stage {
			'failed to stage file'
		} else {
			'failed to unstage file'
		}}: ${err.msg()}')
	}
}

pub fn focus_handle(view &SoloDiffView, host &Host) u64 {
	return host.focus_handle(view.editor.get().id)
}

pub fn tab_icon() Node { return Node{ kind: 'Icon', text: 'Diff', style: 'Muted' } }

pub fn tab_content_text(view &SoloDiffView, host &Host) string {
	return host.buffer_file_name(view.buffer.get().id) or { host.display_repo_path(&view.repo_path) }
}

pub fn tab_tooltip_text(view &SoloDiffView, host &Host) ?string {
	return host.buffer_compact_path(view.buffer.get().id) or { host.display_repo_path(&view.repo_path) }
}

pub fn to_item_events(event string, host &Host) []string {
	return host.translate_editor_event(event)
}

pub fn telemetry_event_text() ?string { return 'Solo Diff View Opened' }

pub fn deactivated(view &SoloDiffView, mut host Host) {
	host.editor_deactivated(view.editor.get().id)
}

pub fn act_as_type(view &SoloDiffView, requested EntityType, host &Host) ?arc.Arc[Identity] {
	if requested == .solo_diff { return view.identity.clone() }
	if requested == .splittable_editor { return none }
	return host.editor_act_as(view.editor.get().id, requested)
}

pub fn as_searchable(view &SoloDiffView) arc.Arc[Identity] { return view.editor.clone() }

pub fn for_each_project_item(view &SoloDiffView, host &Host) []ProjectItem {
	return host.project_items(view.editor.get().id)
}

pub fn active_project_path(view &SoloDiffView, host &Host) ?string {
	return host.active_project_path(view.editor.get().id)
}

pub fn set_nav_history(view &SoloDiffView, history string, mut host Host) {
	host.set_nav_history(view.editor.get().id, history)
}

pub fn navigate(view &SoloDiffView, data arc.Arc[NavData], mut host Host) bool {
	return host.editor_navigate(view.editor.get().id, data)
}

pub fn breadcrumb_location() ToolbarLocation { return .primary_left }

pub fn breadcrumbs(view &SoloDiffView, host &Host) Breadcrumbs {
	text := host.display_repo_path(&view.repo_path)
	// When the git panel is set to convey status via label color rather
	// than an icon, tint the whole path like multibuffer headers do.
	mut highlights := []Highlight{}
	if host.settings().status_style == .label_color {
		if status := host.status_for_path(view.repository.get().id, &view.repo_path) {
			highlights << Highlight{ start: 0, end: text.len, color: host.file_status_label_color(status.status_code) }
		}
	}
	return Breadcrumbs{ text: text, highlights: highlights, font: host.settings().buffer_font }
}

pub fn added_to_workspace(view &SoloDiffView, workspace u64, mut host Host) {
	host.editor_added_to_workspace(view.editor.get().id, workspace)
}

pub fn can_save(view &SoloDiffView, host &Host) bool {
	return host.editor_can_save(view.editor.get().id)
}

pub fn save(view &SoloDiffView, options SaveOptions, project arc.Arc[Identity], mut host Host) ! {
	host.save_editor(view.editor.get().id, options, project)!
}

pub fn render(view &SoloDiffView) arc.Arc[Identity] { return view.editor.clone() }

pub fn new_style_toolbar() Toolbar { return Toolbar{} }

pub fn new_git_toolbar() Toolbar { return Toolbar{} }

pub fn solo_diff(toolbar &Toolbar) ?arc.Arc[Identity] {
	if toolbar.solo_diff.len == 0 { return none }
	return toolbar.solo_diff[0].upgrade()
}

fn selected_view(toolbar &Toolbar, candidate ?&SoloDiffView) bool {
	view := candidate or { return false }
	owner := solo_diff(toolbar) or { return false }
	return arc.ptr_eq(&owner, &view.identity)
}

pub fn toggle_showing_full_file(toolbar &Toolbar, mut view SoloDiffView, mut host Host) {
	if selected_view(toolbar, &view) {
		set_showing_full_file(mut view, !view.showing_full_file, mut host)
	}
}

pub fn set_active_pane_item(mut toolbar Toolbar, item ?u64, git_toolbar bool, host &Host) ToolbarLocation {
	toolbar.solo_diff = []arc.Weak[Identity]{}
	if id := item {
		if view := host.item_solo_view(id) { toolbar.solo_diff << view.downgrade() }
	}
	return if toolbar.solo_diff.len == 0 {
		ToolbarLocation.hidden
	} else if git_toolbar {
		ToolbarLocation.primary_right
	} else {
		ToolbarLocation.primary_left
	}
}

pub fn toolbar_dispatch_action(toolbar &Toolbar, view &SoloDiffView, action Action, mut host Host) {
	if selected_view(toolbar, view) { dispatch_action(view, action, mut host) }
}

pub fn stage_file(toolbar &Toolbar, view &SoloDiffView, mut host Host) {
	if selected_view(toolbar, view) { change_file_stage(view, true, mut host) }
}

pub fn unstage_file(toolbar &Toolbar, view &SoloDiffView, mut host Host) {
	if selected_view(toolbar, view) { change_file_stage(view, false, mut host) }
}

pub fn render_style_toolbar(toolbar &Toolbar, candidate ?&SoloDiffView, host &Host) Node {
	if !selected_view(toolbar, candidate) { return Node{ kind: 'Empty' } }
	view := candidate or { return Node{ kind: 'Empty' } }
	mut children := [
		Node{
			kind:    'IconButton'
			id:      'solo-diff-toggle-excerpts'
			icon:    if view.showing_full_file {
				'ChevronDownUp'
			} else {
				'ChevronUpDown'
			}
			style:   'Small'
			tooltip: if view.showing_full_file {
				'Show Changes Only'
			} else {
				'Show Full File'
			}
			command: .toggle_full_file
		},
		Node{ kind: 'DiffStyleControls', retain: [view.editor.clone()] },
		Node{ kind: 'Divider', style: 'vertical mr-1' },
	]
	if host.settings().status_style != .label_color {
		if status := host.status_for_path(view.repository.get().id, &view.repo_path) {
			children << host.git_status_icon(status.status_code)
		}
	}
	return Node{ kind: 'Row', style: 'pl-0.5 gap-1', children: children }
}

fn toolbar_button(id string, text string, tooltip string, action Action, disabled bool, focus u64) Node {
	return Node{ kind: 'Button', id: id, text: text, tooltip: tooltip, focus: focus, action: action, disabled: disabled, command: .dispatch }
}

pub fn render_git_toolbar(toolbar &Toolbar, candidate ?&SoloDiffView, host &Host) Node {
	if !selected_view(toolbar, candidate) { return Node{ kind: 'Empty' } }
	view := candidate or { return Node{ kind: 'Empty' } }
	focus := focus_handle(view, host)
	states := button_states(view, host)
	mut children := []Node{}
	if status := host.status_for_path(view.repository.get().id, &view.repo_path) {
		if stat := status.diff_stat {
			children << Node{ kind: 'DiffStat', id: 'solo-diff-stat', added: stat.added, deleted: stat.deleted }
		}
	}
	children << Node{ kind: 'Divider', style: 'vertical ml-1' }
	children << Node{
		kind:     'Group'
		style:    'small'
		children: [
			Node{ kind: 'IconButton', id: 'up', icon: 'ArrowUp', style: 'Small', disabled: !states.prev_next, tooltip: 'Go to Previous Hunk', focus: focus, command: .dispatch, action: .previous_hunk },
			Node{ kind: 'IconButton', id: 'down', icon: 'ArrowDown', style: 'Small', disabled: !states.prev_next, tooltip: 'Go to Next Hunk', focus: focus, command: .dispatch, action: .next_hunk },
		]
	}
	children << Node{ kind: 'Divider', style: 'vertical' }
	mut staging := []Node{}
	if states.selection {
		staging << toolbar_button('stage', 'Toggle Staged', 'Toggle Staged', .toggle_staged, !states.stage && !states.unstage, focus)
	} else {
		staging << toolbar_button('stage', 'Stage', 'Stage and Go to Next Hunk', .stage_and_next, !states.stage, focus)
		staging << toolbar_button('unstage', 'Unstage', 'Unstage and Go to Next Hunk', .unstage_and_next, !states.unstage, focus)
	}
	staging << toolbar_button('restore', 'Restore', 'Restore selected hunk', .restore, !states.restore, focus)
	children << Node{ kind: 'Group', style: 'small', children: staging }
	children << Node{ kind: 'Divider', style: 'vertical' }
	all := if states.stage_file {
		Node{ kind: 'Button', id: 'stage-file', text: 'Stage All', style: 'width:px-to-rem:80', disabled: !states.stage_file, tooltip: 'Stage All', focus: focus, action: .stage_file, command: .stage_file }
	} else {
		Node{ kind: 'Button', id: 'unstage-file', text: 'Unstage All', style: 'width:px-to-rem:80', disabled: !states.unstage_file, tooltip: 'Unstage All', focus: focus, action: .unstage_file, command: .unstage_file }
	}
	children << Node{ kind: 'Group', style: 'small', children: [all] }
	children << Node{ kind: 'Divider', style: 'vertical' }
	children << toolbar_button('commit', 'Commit', 'Commit', .commit, false, focus)
	return Node{ kind: 'Row', style: 'my-neg-1 py-1 gap-1.5 flex-wrap justify-between', children: children }
}

pub fn activate_toolbar(node &Node, toolbar &Toolbar, mut view SoloDiffView, mut host Host) {
	if node.disabled { return }
	match node.command {
		.none {}
		.toggle_full_file { toggle_showing_full_file(toolbar, mut view, mut host) }
		.dispatch { toolbar_dispatch_action(toolbar, &view, node.action, mut host) }
		.stage_file { stage_file(toolbar, &view, mut host) }
		.unstage_file { unstage_file(toolbar, &view, mut host) }
	}
}
