// SPDX-License-Identifier: GPL-3.0-or-later
module securitymodal

import sync.arc
import modules.foundation.utilpaths
import unicode

$if !ownership ? {
	$compile_error('securitymodal requires V -ownership')
}

pub enum HostKind {
	ssh
	wsl
	docker
	mock
}

pub struct RemoteHost implements Owned, IClone {
pub:
	kind    HostKind
	host    string
	user    ?string
	port    ?u16
	mock_id u64
}

pub struct SharedPath {
pub:
	text string
}

pub struct WorktreeStore {
pub:
	id    u64
	style utilpaths.PathStyle
}

pub struct ModalToken {
pub:
	id u64
}

pub struct FocusToken {
pub:
	id u64
}

pub struct TaskLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut lease TaskLease) drop() { lease.release(lease.id) }

pub struct Worktree implements Owned {
pub:
	id         u64
	store_id   u64
	abs_path   arc.Arc[SharedPath]
	is_file    bool
	restricted bool
}

pub struct RestrictedPath implements Owned {
pub:
	worktree_id u64
	abs_path    arc.Arc[SharedPath]
	is_file     bool
	host        ?RemoteHost
}

pub struct TrustRequest implements Owned {
pub:
	store_id       u64
	worktrees      []u64
	absolute_paths []string
}

pub struct RestrictionRequest implements Owned {
pub:
	paths []arc.Arc[SharedPath]
	host  ?RemoteHost
}

pub struct Runtime {
pub mut:
	trusted_worktrees_available bool = true
	worktrees                   []Worktree
	trust_requests              []TrustRequest
	restriction_requests        []RestrictionRequest
	telemetry                   []string
	dismissed                   []u64
	notifications               int
	propagation_stops           int
	logs                        []string
}

pub struct SecurityModal implements Owned {
	owner          arc.Arc[ModalToken]
	focus          arc.Arc[FocusToken]
	home_dir_task  arc.Arc[TaskLease]
	worktree_store arc.Weak[WorktreeStore]
pub mut:
	restricted_paths      []RestrictedPath
	home_dir              ?string
	trust_parents         bool
	remote_host           ?RemoteHost
	trusted               ?bool
	restriction_inherited bool
	trust_path_text       string
	trust_path_read_only  bool = true
	trust_path_error      ?string
}

pub fn new_modal(store arc.Weak[WorktreeStore], remote_host ?RemoteHost, home_task arc.Arc[TaskLease], owner arc.Arc[ModalToken], focus arc.Arc[FocusToken], mut runtime Runtime) SecurityModal {
	mut modal := SecurityModal{ worktree_store: store, remote_host: remote_host, home_dir_task: home_task, owner: owner, focus: focus }
	modal.refresh_restricted_paths(mut runtime)
	if project := modal.single_trustable_path() {
		project_text := owned_path_text(project)
		style := modal.path_style()
		parsed := utilpaths.path(project_text.clone(), style)
		parent := utilpaths.parent_path(&parsed)
		modal.trust_path_text = if parent.found {
			parent.path.raw.clone()
		} else {
			project_text.clone()
		}
	}
	modal.trust_path_read_only = !modal.trust_parents
	return modal
}

pub fn (modal &SecurityModal) focus_handle() arc.Arc[FocusToken] { return modal.focus.clone() }

pub fn (modal &SecurityModal) fade_out_background() bool { return true }

pub fn (modal &SecurityModal) on_before_dismiss(mut runtime Runtime) bool {
	if modal.restriction_inherited { return true }
	if trusted := modal.trusted {
		if trusted {
			runtime.telemetry << 'Trust and Continue|Worktree Trust Modal'
		} else {
			runtime.telemetry << 'Open in Restricted|Worktree Trust Modal'
			mut paths := []arc.Arc[SharedPath]{}
			for i in 0 .. modal.restricted_paths.len {
				paths << modal.restricted_paths[i].abs_path.clone()
			}
			runtime.restriction_requests << RestrictionRequest{ paths: paths, host: modal.cloned_remote_host() }
		}
		return true
	}
	// Block dismiss via escape or clicking outside; user must pick an action
	return false
}

pub fn (mut modal SecurityModal) dismiss(mut runtime Runtime) {
	runtime.dismissed << modal.owner.get().id
}

pub fn (mut modal SecurityModal) dismiss_inherited_restriction(mut runtime Runtime) {
	modal.restriction_inherited = true
	modal.dismiss(mut runtime)
}

pub fn (mut modal SecurityModal) stay_restricted_and_dismiss(mut runtime Runtime) {
	modal.trusted = false
	modal.dismiss(mut runtime)
}

pub fn (modal &SecurityModal) path_style() utilpaths.PathStyle {
	store := modal.worktree_store.upgrade() or { return utilpaths.local_style() }
	return store_style(store)
}

fn store_style(store arc.Arc[WorktreeStore]) utilpaths.PathStyle { return store.get().style }

pub fn (modal &SecurityModal) single_trustable_path() ?arc.Arc[SharedPath] {
	mut only := -1
	for i in 0 .. modal.restricted_paths.len {
		if modal.restricted_paths[i].is_file { continue }
		if only >= 0 { return none }
		only = i
	}
	if only < 0 { return none }
	return modal.restricted_paths[only].abs_path.clone()
}

pub fn (modal &SecurityModal) shorten_path(path &string, style utilpaths.PathStyle) string {
	if home := modal.home_dir {
		value := utilpaths.path(path.clone(), style)
		prefix := utilpaths.path(home.clone(), style)
		stripped := utilpaths.path_strip_prefix(&value, &prefix) or { return path.clone() }
		tilde := utilpaths.path('~', style)
		result := utilpaths.path_join(&tilde, &stripped)
		return result.raw.clone()
	}
	return path.clone()
}

pub fn (modal &SecurityModal) build_trust_label(style utilpaths.PathStyle) ?string {
	mut restricted_files := false
	mut parents := []string{}
	for i in 0 .. modal.restricted_paths.len {
		entry := &modal.restricted_paths[i]
		if entry.is_file {
			restricted_files = true
			continue
		}
		path := utilpaths.path(entry.abs_path.get().text.clone(), style)
		parent := utilpaths.parent_path(&path)
		if parent.found { parents << parent.path.raw.clone() }
	}
	if parents.len == 0 {
		if restricted_files { return 'Trust all single files' }
		return none
	}
	if parents.len == 1 {
		first_parent := parents[0].clone()
		parent := modal.shorten_path(&first_parent, style)
		return 'Trust all projects in the ' + parent + ' folder'
	}
	return 'Trust all projects in the parent folders'
}

pub fn validate_trust_scope(typed &string, project &string, home_dir ?string, style utilpaths.PathStyle) !string {
	trimmed := trim_unicode(typed)
	if trimmed.len == 0 { return error('Enter a folder to trust') }
	if home_dir == none && trimmed.starts_with('~') { return error('Home directory not available') }
	mut expanded := trimmed.clone()
	if trimmed.starts_with('~') {
		if home := home_dir {
			rest := trimmed[1..].trim_left(if style == .windows { '/\\' } else { '/' })
			relative := utilpaths.path(rest.clone(), style)
			components := utilpaths.components(&relative)
			if components.has_root { return error('Path must be relative to the home directory') }
			base := utilpaths.path(home.clone(), style)
			joined := utilpaths.path_join(&base, &relative)
			expanded = joined.raw.clone()
		}
	}
	path := utilpaths.path(expanded.clone(), style)
	if !utilpaths.is_absolute(&path) { return error('Enter an absolute folder path') }
	project_path := utilpaths.path(project.clone(), style)
	if !utilpaths.path_starts_with(&project_path, &path) {
		return error('Must be a parent folder of the project')
	}
	return expanded
}

pub struct TrustScope implements Owned {
pub:
	has_value bool
	path      string
}

pub fn (modal &SecurityModal) edited_trust_scope() !TrustScope {
	if !modal.trust_parents { return TrustScope{} }
	project := modal.single_trustable_path() or { return TrustScope{} }
	path := validate_for_project(project, &modal.trust_path_text, modal.cloned_home_dir(), modal.path_style())!
	return TrustScope{ has_value: true, path: path }
}

fn validate_for_project(project arc.Arc[SharedPath], typed &string, home_dir ?string, style utilpaths.PathStyle) !string {
	return validate_trust_scope(typed, &project.get().text, home_dir, style)!
}

pub fn (mut modal SecurityModal) trust_and_dismiss(mut runtime Runtime) {
	scope := modal.edited_trust_scope() or {
		// Invalid path: flag the field and keep the modal open.
		modal.trust_path_error = err.msg()
		return
	}
	if runtime.trusted_worktrees_available {
		if store := modal.worktree_store.upgrade() {
			apply_trust(store, &modal, scope, mut runtime)
		}
	}
	modal.trusted = true
	modal.dismiss(mut runtime)
}

fn apply_trust(store arc.Arc[WorktreeStore], modal &SecurityModal, scope TrustScope, mut runtime Runtime) {
	mut ids := []u64{}
	mut paths := []string{}
	for i in 0 .. modal.restricted_paths.len {
		entry := &modal.restricted_paths[i]
		if entry.worktree_id !in ids { ids << entry.worktree_id }
	}
	if modal.trust_parents {
		if scope.has_value {
			paths << scope.path.clone()
		} else {
			for i in 0 .. modal.restricted_paths.len {
				entry := &modal.restricted_paths[i]
				if entry.is_file { continue }
				path := utilpaths.path(entry.abs_path.get().text.clone(), store.get().style)
				parent := utilpaths.parent_path(&path)
				if parent.found {
					mut already := false
					for j in 0 .. paths.len {
						other := utilpaths.path(paths[j].clone(), store.get().style)
						if utilpaths.path_equal(&other, &parent.path) {
							already = true
							break
						}
					}
					if !already { paths << parent.path.raw.clone() }
				}
			}
		}
	}
	runtime.trust_requests << TrustRequest{ store_id: store.get().id, worktrees: ids, absolute_paths: paths }
}

pub fn (mut modal SecurityModal) refresh_restricted_paths(mut runtime Runtime) {
	if runtime.trusted_worktrees_available {
		store := modal.worktree_store.upgrade() or { return }
		refresh_with_store(store, mut modal, mut runtime)
	} else if modal.restricted_paths.len > 0 {
		modal.restricted_paths.clear()
		runtime.notifications++
	}
}

fn refresh_with_store(store arc.Arc[WorktreeStore], mut modal SecurityModal, mut runtime Runtime) {
	mut next := []RestrictedPath{}
	for i in 0 .. runtime.worktrees.len {
		tree := &runtime.worktrees[i]
		if tree.store_id != store.get().id || !tree.restricted { continue }
		next << RestrictedPath{ worktree_id: tree.id, abs_path: tree.abs_path.clone(), is_file: tree.is_file, host: modal.cloned_remote_host() }
	}
	if !restricted_equal(&modal.restricted_paths, &next, store.get().style) {
		modal.trust_parents = false
		modal.restricted_paths = next
		if modal.restricted_paths.len == 0 {
			modal.trusted = true
			modal.dismiss(mut runtime)
		} else {
			runtime.notifications++
		}
	}
}

fn restricted_equal(a &[]RestrictedPath, b &[]RestrictedPath, style utilpaths.PathStyle) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len {
		mut found := false
		for j in 0 .. b.len {
			if a[i].worktree_id == b[j].worktree_id {
				left := utilpaths.path(a[i].abs_path.get().text.clone(), style)
				right := utilpaths.path(b[j].abs_path.get().text.clone(), style)
				if a[i].is_file != b[j].is_file || a[i].host != b[j].host || !utilpaths.path_equal(&left, &right) {
					return false
				}
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

pub fn remote_host_label(host &RemoteHost) string {
	if host.kind == .mock { return 'mock-' + host.mock_id.str() }
	mut label := host.host.clone()
	if host.kind == .ssh {
		if port := host.port {
			label = if host.host.contains(':') {
				'[' + host.host + ']:' + port.str()
			} else {
				host.host + ':' + port.str()
			}
		}
	}
	if user := host.user { return user + '@' + label }
	return label
}

pub enum Action {
	confirm
	toggle_security
	trust_click
	restricted_click
	toggle_parents
}

pub enum TrustRow {
	none
	editable
	static_
}

pub struct ButtonView implements Owned {
pub:
	id             string
	label          string
	action         Action
	filled         bool
	layer          string
	key_binding    string
	key_binding_px f32 = 12
}

pub struct RenderedModal implements Owned {
	owner arc.Weak[ModalToken]
pub:
	focus                  arc.Arc[FocusToken]
	empty                  bool
	id                     string = 'security-modal'
	width_rems             f32    = 40
	key_context            string = 'SecurityModal'
	header                 string
	header_icon            string   = 'Warning'
	header_icon_color      string   = 'Warning'
	header_styles          []string = ['v_flex', 'p_3', 'gap_1', 'rounded_t_md',
		'editor_background.opacity(0.5)', 'border_b_1', 'border_variant']
	paths_container_styles []string = ['size_full', 'vertical_scrollbar', 'v_flex', 'id:paths_container',
		'max_h_24', 'overflow_y_scroll', 'track_scroll', 'path:Muted', 'path:icon_size+0.5rem']
	paths                  []string
	body_styles            []string = ['v_flex', 'gap_2']
	messages               []string
	bullets                []string
	trust_row              TrustRow
	trust_label            string
	trust_checked          bool
	trust_input            string
	trust_input_error      ?string
	trust_input_read_only  bool
	trust_row_styles       []string
	trust_placeholder      string   = 'Folder to trust'
	footer_styles          []string = ['h_flex', 'px_3', 'pb_3', 'gap_1', 'justify_end']
	buttons                []ButtonView
}

pub fn (mut modal SecurityModal) render(mut runtime Runtime) RenderedModal {
	if modal.restricted_paths.len == 0 {
		modal.dismiss(mut runtime)
		return RenderedModal{ owner: modal.owner.downgrade(), focus: modal.focus.clone(), empty: true }
	}
	count := modal.restricted_paths.len
	header := if count == 1 {
		'Unrecognized Project'
	} else {
		'Unrecognized Projects (' + count.str() + ')'
	}
	style := modal.path_style()
	mut labels := []string{}
	for i in 0 .. modal.restricted_paths.len {
		entry := &modal.restricted_paths[i]
		mut path_text := entry.abs_path.get().text.clone()
		if entry.is_file {
			parsed := utilpaths.path(path_text.clone(), style)
			parent := utilpaths.parent_path(&parsed)
			if !parent.found { continue }
			path_text = parent.path.raw.clone()
		}
		shortened := modal.shorten_path(&path_text, style)
		mut label := shortened.clone()
		if host_label := restricted_host_label(entry) { label += ' (' + host_label + ')' }
		labels << label
	}
	mut trust_row := TrustRow.none
	mut trust_label := ''
	mut row_styles := []string{}
	if label := modal.build_trust_label(style) {
		trust_label = label.clone()
		if project := modal.single_trustable_path() {
			consume_path(project)
			trust_row = .editable
			trust_label = 'Trust all projects in'
			row_styles = ['h_flex', 'items_start', 'gap_1p5', 'checkbox:h_flex.h_8',
				'checkbox:trust-parents']
		} else {
			trust_row = .static_
			row_styles = ['checkbox:trust-parents']
		}
	}
	return RenderedModal{
		owner:                 modal.owner.downgrade()
		focus:                 modal.focus.clone()
		header:                header
		paths:                 labels
		messages:              [
			'Untrusted projects are opened in Restricted Mode to protect your system.',
			'Review .zed/settings.json for any extensions or commands configured by this project.',
			'Restricted Mode prevents:',
		]
		bullets:               ['Project settings from being applied', 'Language servers from running',
			'MCP Server integrations from installing']
		trust_row:             trust_row
		trust_label:           trust_label
		trust_checked:         modal.trust_parents
		trust_input:           modal.trust_path_text.clone()
		trust_input_error:     modal.cloned_input_error()
		trust_input_read_only: modal.trust_path_read_only
		trust_row_styles:      row_styles
		buttons:               [
			ButtonView{ id: 'rm', label: 'Stay in Restricted Mode', action: .restricted_click, key_binding: 'ToggleWorktreeSecurity' },
			ButtonView{ id: 'tc', label: 'Trust and Continue', action: .trust_click, filled: true, layer: 'ModalSurface', key_binding: 'Confirm' },
		]
	}
}

fn consume_path(path arc.Arc[SharedPath]) { _ = path.get().text.len }

fn same_modal(owner arc.Arc[ModalToken], modal &SecurityModal) bool {
	return arc.ptr_eq(&owner, &modal.owner)
}

pub fn (view &RenderedModal) dispatch(action Action, selected bool, mut modal SecurityModal, mut runtime Runtime) bool {
	owner := view.owner.upgrade() or { return false }
	if !same_modal(owner, &modal) { return false }
	match action {
		.confirm { modal.trust_and_dismiss(mut runtime) }
		.toggle_security { modal.stay_restricted_and_dismiss(mut runtime) }
		.trust_click {
			modal.trust_and_dismiss(mut runtime)
			runtime.propagation_stops++
		}
		.restricted_click {
			modal.stay_restricted_and_dismiss(mut runtime)
			runtime.propagation_stops++
		}
		.toggle_parents {
			modal.trust_parents = selected
			if view.trust_row == .editable {
				modal.trust_path_read_only = !selected
				if !selected { modal.trust_path_error = none }
			}
			runtime.notifications++
			runtime.propagation_stops++
		}
	}
	return true
}

pub struct HomeCompletion implements Owned {
	owner arc.Weak[ModalToken]
	lease arc.Arc[TaskLease]
}

pub fn (modal &SecurityModal) home_completion() HomeCompletion {
	return HomeCompletion{ owner: modal.owner.downgrade(), lease: modal.home_dir_task.clone() }
}

pub fn (task HomeCompletion) complete(home ?string, mut modal SecurityModal, mut runtime Runtime) bool {
	result := complete_home(&task, home, mut modal, mut runtime)
	drop_owned(task)
	return result
}

fn complete_home(task &HomeCompletion, home ?string, mut modal SecurityModal, mut runtime Runtime) bool {
	owner := task.owner.upgrade() or {
		runtime.logs << 'security modal dropped before home directory completion'
		return false
	}
	if !same_modal(owner, &modal) { return false }
	modal.home_dir = home
	runtime.notifications++
	return true
}

// Upstream documentation for the corresponding state and rendering branches.
//! A UI interface for managing the [`TrustedWorktrees`] data.
/// Editable trust scope shown inline with the checkbox when a single
/// project is being prompted for; read-only until the checkbox is ticked.
// The editable trust-scope field is shown only when a single project is
// being prompted for (Delta opens one worktree per thread).
// Single project: the editable scope field replaces
// the static folder name, inline with the checkbox.
// Top-aligned so the field's validation error
// grows downward without shifting the checkbox;
// the checkbox sits in a fixed-height box matching
// the input row.
// Zero or several projects: keep the static label.
// Pre-fill with the single project's parent folder (today's static
// scope), read-only until the checkbox is ticked.
/// The user-edited trust scope, when an editable field is shown. `Ok(None)`
/// means fall back to the default per-parent behavior; `Err` is a validation
/// message to surface on the field.
/// The sole untrusted, non-file project, when exactly one is being prompted
/// for. This is the case where the trust scope can be edited (Delta opens
/// one worktree per thread); with zero or several we keep the static label.
/// Validates a user-edited trust-scope path. Returns the absolute folder to
/// trust when `typed` is an ancestor of (or equal to) `project`; otherwise an
/// error message suitable for display. A leading `~` is expanded via `home_dir`.

fn owned_path_text(path arc.Arc[SharedPath]) string { return path.get().text.clone() }

fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && unicode.is_space(runes[start]) { start++ }
	for end > start && unicode.is_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn (modal &SecurityModal) cloned_remote_host() ?RemoteHost {
	if modal.remote_host != none { return modal.remote_host.clone() }
	return none
}

fn (modal &SecurityModal) cloned_home_dir() ?string {
	if modal.home_dir != none { return modal.home_dir.clone() }
	return none
}

fn (modal &SecurityModal) cloned_input_error() ?string {
	if modal.trust_path_error != none { return modal.trust_path_error.clone() }
	return none
}

fn restricted_host_label(entry &RestrictedPath) ?string {
	if entry.host != none {
		host := entry.host.clone()
		return remote_host_label(&host)
	}
	return none
}
