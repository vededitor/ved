// SPDX-License-Identifier: GPL-3.0-or-later
// Zed file_finder.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module filefinder

import sync.arc

pub const max_seed_query_length = 100
pub const search_debounce_ms = u64(100)
pub const worktree_update_refresh_debounce_ms = u64(200)

pub enum PathStyle {
	unix
	windows
}

pub enum MatchKind {
	history
	search
	absolute
	channel
	create_new
}

pub enum SplitDirection {
	left
	right
	up
	down
}

pub enum ModalWidthKind {
	small
	medium
	large
	xlarge
	full
}

pub enum Action {
	confirm
	select_previous
	toggle_ignored
	split_left
	split_right
	split_up
	split_down
	open_without_dismiss
	channel_notes
}

pub enum Registration {
	observe_workspace
	observe_open_path
	observe_new_path
	toggle_file_finder
	project_events
}

pub enum Notification {
	changed
	dismiss
	deferred_dismiss
	refresh
	select_query
	focus_picker
}

pub enum ProjectEvent {
	entries_updated
	worktree_added
	worktree_removed
	other
}

pub enum TargetKind {
	workspace
	finder
	focus
	pane
	element
}

pub struct OptionalBool implements Copy {
pub:
	present bool
	value   bool
}

pub struct OptionalInt implements Copy {
pub:
	present bool
	value   u32
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct TextRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct LineRange implements Copy {
pub:
	present bool
	start   u32
	end     u32
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub fn (p &ProjectPath) equals(q &ProjectPath) bool { return file_finder_project_path_equals(p, q) }

fn file_finder_project_path_equals(p &ProjectPath, q &ProjectPath) bool {
	return p.worktree_id == q.worktree_id && p.path == q.path
}

pub fn (p &ProjectPath) key() string { return file_finder_project_path_key(p) }

fn file_finder_project_path_key(p &ProjectPath) string { return '${p.worktree_id}:${p.path}' }

pub struct FoundPath implements IClone {
pub:
	project  ProjectPath
	absolute string
}

pub fn new_found_path(project ProjectPath, absolute string) FoundPath {
	return FoundPath{project, absolute}
}

pub fn (p &FoundPath) equals(q &FoundPath) bool { return file_finder_found_path_equals(p, q) }

fn file_finder_found_path_equals(p &FoundPath, q &FoundPath) bool {
	return p.project.equals(&q.project) && p.absolute == q.absolute
}

pub struct PathMatch implements IClone {
pub:
	score                         f64
	worktree_id                   u64
	path                          string
	path_prefix                   string
	positions                     []int
	is_dir                        bool
	distance_to_relative_ancestor u64 = ~u64(0)
}

pub struct Match implements IClone {
pub:
	kind              MatchKind
	found             FoundPath
	panel             ?PathMatch
	absolute          string
	channel_id        u64
	channel_name      string
	channel_positions []int
	channel_score     f64
	create_path       ProjectPath
}

pub fn history_match(path FoundPath, panel ?PathMatch) Match {
	return Match{ kind: .history, found: path, panel: panel }
}

pub fn search_match(panel PathMatch) Match { return Match{ kind: .search, panel: panel } }

pub fn (m &Match) relative_path() ?string {
	return file_finder_match_relative_path(m)
}

fn file_finder_match_relative_path(m &Match) ?string {
	if m.kind == .history { return m.found.project.path.clone() }
	if m.kind == .search {
		if path := m.panel { return path.path.clone() }
	}
	return none
}

pub fn (m &Match) panel_match() ?PathMatch { return file_finder_match_panel_match(m) }

fn file_finder_match_panel_match(m &Match) ?PathMatch {
	if p := m.panel { return p.clone() }
	return none
}

pub struct SelectedMatch implements IClone {
pub:
	item Match
}

// BEGIN file_finder adapted L548
// Wrapper with Eq comparing the worktree-qualified path of file matches
// END file_finder adapted
pub fn new_selected_match(item Match) ?SelectedMatch {
	if item.kind in [.channel, .create_new] { return none }
	return SelectedMatch{item}
}

pub fn (s &SelectedMatch) equals(other &SelectedMatch) bool {
	return file_finder_selected_match_equals(s, other)
}

fn file_finder_selected_match_equals(s &SelectedMatch, other &SelectedMatch) bool {
	return s.equals_match(&other.item)
}

pub fn (s &SelectedMatch) equals_match(other &Match) bool {
	return file_finder_selected_match_equals_match(s, other)
}

fn file_finder_selected_match_equals_match(s &SelectedMatch, other &Match) bool {
	a := &s.item
	if a.kind == .absolute && other.kind == .absolute { return a.absolute == other.absolute }
	if a.kind == .history && other.kind == .history {
		return a.found.project.equals(&other.found.project)
	}
	if a.kind == .search && other.kind == .search {
		if ap := a.panel_match() {
			if bp := other.panel { return ap.worktree_id == bp.worktree_id && ap.path == bp.path }
		}
	}
	if a.kind == .history && other.kind == .search {
		if p := other.panel {
			return a.found.project.worktree_id == p.worktree_id && a.found.project.path == p.path
		}
	}
	if a.kind == .search && other.kind == .history {
		if p := a.panel_match() {
			return other.found.project.worktree_id == p.worktree_id && other.found.project.path == p.path
		}
	}
	return false
}

pub struct Entry implements IClone {
pub:
	path    string
	is_file bool
	ignored bool
}

pub struct Worktree implements IClone {
pub:
	id           u64
	root_name    string
	absolute     string
	visible      bool = true
	single_file  bool
	root_ignored bool
	entries      []Entry
}

pub fn (w &Worktree) entry(path &string) ?Entry { return file_finder_worktree_entry(w, path) }

fn file_finder_worktree_entry(w &Worktree, path &string) ?Entry {
	for e in w.entries { if e.path == *path { return e.clone() } }
	return none
}

pub fn (w &Worktree) absolutize(path &string, style PathStyle) string {
	return file_finder_worktree_absolutize(w, path, style)
}

fn file_finder_worktree_absolutize(w &Worktree, path &string, style PathStyle) string {
	return path_join(&w.absolute, path, style)
}

pub struct Channel implements IClone {
pub:
	id   u64
	name string
}

pub struct ProjectSnapshot implements IClone {
pub:
	worktrees         []Worktree
	local             bool = true
	via_remote_server bool
	style             PathStyle
	channels          []Channel
}

pub fn (p &ProjectSnapshot) worktree(id u64) ?Worktree {
	return file_finder_project_snapshot_worktree(p, id)
}

fn file_finder_project_snapshot_worktree(p &ProjectSnapshot, id u64) ?Worktree {
	for w in p.worktrees { if w.id == id { return w.clone() } }
	return none
}

pub fn (p &ProjectSnapshot) entry(path &ProjectPath) ?Entry {
	return file_finder_project_snapshot_entry(p, path)
}

fn file_finder_project_snapshot_entry(p &ProjectSnapshot, path &ProjectPath) ?Entry {
	w := p.worktree(path.worktree_id) or { return none }
	return w.entry(&path.path)
}

pub fn (p &ProjectSnapshot) absolute_path(path &ProjectPath) ?string {
	return file_finder_project_snapshot_absolute_path(p, path)
}

fn file_finder_project_snapshot_absolute_path(p &ProjectSnapshot, path &ProjectPath) ?string {
	w := p.worktree(path.worktree_id) or { return none }
	return w.absolutize(&path.path, p.style)
}

pub fn (p &ProjectSnapshot) project_path_for_absolute(path &string) ?ProjectPath {
	return file_finder_project_snapshot_project_path_for_absolute(p, path)
}

fn file_finder_project_snapshot_project_path_for_absolute(p &ProjectSnapshot, path &string) ?ProjectPath {
	for w in p.worktrees {
		if *path == w.absolute { return ProjectPath{w.id, ''} }
		prefix := w.absolute.trim_right('/\\') + separator(p.style)
		if path.starts_with(prefix) {
			return ProjectPath{w.id, path[prefix.len..].replace('\\', '/')}
		}
	}
	return none
}

pub struct Settings implements IClone {
pub:
	prefill_query_from_selection    bool
	include_ignored                 OptionalBool
	include_channels                bool
	hide_root                       bool
	skip_focus_for_active_in_search bool
	enable_preview_from_file_finder bool
	file_icons                      bool = true
	modal_width                     ModalWidthKind
	small_width                     f64 = 480.0
	viewport_width                  f64 = 1280.0
	normal_em                       f64 = 16.0
	small_em                        f64 = 10.0
	home_dir                        string
	key_context_defaults            string
}

pub struct FileSearchQuery implements IClone {
pub:
	raw_query     string
	path_end      int
	path_position string
	row           OptionalInt
	column        OptionalInt
	line_range    LineRange
}

pub fn (q &FileSearchQuery) path_query() string {
	return file_finder_file_search_query_path_query(q)
}

fn file_finder_file_search_query_path_query(q &FileSearchQuery) string {
	return q.raw_query[..q.path_end]
}

pub fn (q &'a FileSearchQuery) borrow_query['a]() &'a FileSearchQuery { return q }

pub struct BufferSnapshot implements IClone {
pub:
	lines []string
}

pub fn (b &BufferSnapshot) max_point() Point { return file_finder_buffer_snapshot_max_point(b) }

fn file_finder_buffer_snapshot_max_point(b &BufferSnapshot) Point {
	if b.lines.len == 0 { return Point{} }
	return Point{u32(b.lines.len - 1), u32(b.lines.last().len)}
}

pub fn (b &BufferSnapshot) point_from_external_input(row u32, column u32) Point {
	return file_finder_buffer_snapshot_point_from_external_input(b, row, column)
}

fn file_finder_buffer_snapshot_point_from_external_input(b &BufferSnapshot, row u32, column u32) Point {
	maxp := b.max_point()
	r := if row > maxp.row { maxp.row } else { row }
	if b.lines.len == 0 { return Point{} }
	mut c := int(column)
	if c > b.lines[int(r)].len { c = b.lines[int(r)].len }
	for c > 0 && c < b.lines[int(r)].len && (b.lines[int(r)][c] & 0xc0) == 0x80 { c-- }
	return Point{r, u32(c)}
}

pub struct CandidateSet implements IClone {
pub:
	worktree          Worktree
	include_ignored   bool
	include_root_name bool
}

pub struct SearchRequest implements IClone {
pub:
	query       string
	relative_to string
	candidates  []CandidateSet
	max_results int = 100
}

pub struct FixedCandidate implements IClone {
pub:
	path      string
	root_name string
}

pub struct ResolvedPath implements IClone {
pub:
	present  bool
	absolute string
	is_file  bool
	is_dir   bool
}

pub struct PathPosition implements IClone {
pub:
	path   string
	row    OptionalInt
	column OptionalInt
}

pub struct OpenRequest implements IClone {
pub:
	path          ProjectPath
	split         bool
	direction     ?SplitDirection
	pane_id       u64
	focus         bool
	allow_preview bool
	activate      bool = true
}

pub struct OpenResult implements IClone {
pub:
	item_id   u64
	is_editor bool
	singleton bool
	buffer    BufferSnapshot
}

pub struct SelectionItem implements IClone {
pub:
	id         u64
	searchable bool
	suggestion string
}

pub struct OpenInput implements IClone {
pub:
	currently_opened ?FoundPath
	history          []FoundPath
	separate_history bool
	include_ignored  OptionalBool
	seed_query       ?string
	modifiers        u32
}

// Other modules provide these operations. Each blocking operation is an await
// boundary: it must finish (or report cancellation) before the translated
// continuation proceeds. It must not retain borrowed arguments after returning.
pub interface NativeApi {
	release_context()
	release_target(kind TargetKind, id u64)
	begin_resolution(path &string, kind ResolutionKind) !u64
	wait_resolution(id u64) !ResolvedPath
	release_resolution(id u64)
	create_target(kind TargetKind) !u64
	snapshot() !ProjectSnapshot
	settings() Settings
	parse_position(raw &string) !PathPosition
	unicode_lowercase(raw &string) !string
	fixed_matches(candidates &[]FixedCandidate, worktree u64, root &string, query &string, style PathStyle) ![]PathMatch
	search(request &SearchRequest, cancelled &arc.Atomic[bool]) ![]PathMatch
	is_local_file(path &string) !bool
	resolve_abs(path &string, file_only bool) !ResolvedPath
	resolve_project_path(path &string) !ProjectPath
	is_path_excluded(path &ProjectPath) bool
	wait_ms(ms u64) !
	open_path(request &OpenRequest) !OpenResult
	schedule_open(task OpenTask) !
	split_pane(direction SplitDirection) !u64
	go_to_range(item_id u64, range TextRange) !
	dispatch(action Action, channel_id u64) !
	notify(event Notification) !
	register(event Registration) !
	file_icon(filename &string) ?string
}

struct HostCore implements Drop {
	apis []NativeApi
}

pub struct Host implements Owned, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(api NativeApi) Host {
	$if !ownership ? {
		$compile_error('filefinder requires V -ownership')
	}
	return Host{arc.new(HostCore{ apis: [api] })}
}

pub fn (h &Host) clone() Host { return file_finder_host_clone(h) }

fn file_finder_host_clone(h &Host) Host { return Host{h.core.clone()} }

pub fn (h &Host) strong_count() u64 { return file_finder_host_strong_count(h) }

fn file_finder_host_strong_count(h &Host) u64 { return h.core.strong_count() }

fn (h &Host) api() &NativeApi { return file_finder_host_api(h) }

fn file_finder_host_api(h &Host) &NativeApi { return &h.core.get().apis[0] }

@[markused]
fn (mut core HostCore) drop() {
	if core.apis.len > 0 {
		core.api().release_context()
		unsafe { core.apis.free() }
	}
}

struct TargetCore implements Drop {
	host Host
	kind TargetKind
	id   u64
}

pub struct Target implements Owned, Drop {
	core arc.Arc[TargetCore]
}

pub struct WeakTarget implements Owned, Drop {
	core arc.Weak[TargetCore]
}

pub fn new_target(host &Host, kind TargetKind) !Target {
	id := host.api().create_target(kind)!
	return Target{arc.new(TargetCore{host.clone(), kind, id})}
}

pub fn (t &Target) clone() Target { return file_finder_target_clone(t) }

fn file_finder_target_clone(t &Target) Target { return Target{t.core.clone()} }

pub fn (t &Target) id() u64 { return file_finder_target_id(t) }

fn file_finder_target_id(t &Target) u64 { return t.core.get().id }

pub fn (t &Target) downgrade() WeakTarget { return file_finder_target_downgrade(t) }

fn file_finder_target_downgrade(t &Target) WeakTarget { return WeakTarget{t.core.downgrade()} }

pub fn (t &WeakTarget) clone() WeakTarget { return file_finder_weak_target_clone(t) }

fn file_finder_weak_target_clone(t &WeakTarget) WeakTarget { return WeakTarget{t.core.clone()} }

pub fn (t &WeakTarget) upgrade() ?Target { return file_finder_weak_target_upgrade(t) }

fn file_finder_weak_target_upgrade(t &WeakTarget) ?Target {
	core := t.core.upgrade() or { return none }
	return Target{core}
}

@[markused]
fn (mut t TargetCore) drop() {
	t.host.api().release_target(t.kind, t.id)
	t.host.drop()
}

// Explicit placeholders for dependencies outside this ranked source.
pub struct MissingNativeApi {}

pub fn (a &MissingNativeApi) release_context() {}

pub fn (a &MissingNativeApi) release_target(_ TargetKind, _ u64) {}

pub fn (a &MissingNativeApi) create_target(_ TargetKind) !u64 {
	return error('GPUI entity adapter is not installed')
}

pub fn (a &MissingNativeApi) snapshot() !ProjectSnapshot {
	return error('Project adapter is not installed')
}

pub fn (a &MissingNativeApi) settings() Settings { return Settings{} }

pub fn (a &MissingNativeApi) parse_position(_ &string) !PathPosition {
	return error('util::paths::PathWithPosition adapter is not installed')
}

pub fn (a &MissingNativeApi) unicode_lowercase(_ &string) !string {
	return error('Rust Unicode lowercase adapter is not installed')
}

pub fn (a &MissingNativeApi) fixed_matches(_ &[]FixedCandidate, _ u64, _ &string, _ &string, _ PathStyle) ![]PathMatch {
	return error('fuzzy_nucleo adapter is not installed')
}

pub fn (a &MissingNativeApi) search(_ &SearchRequest, _ &arc.Atomic[bool]) ![]PathMatch {
	return error('fuzzy_nucleo executor adapter is not installed')
}

pub fn (a &MissingNativeApi) is_local_file(_ &string) !bool {
	return error('Filesystem adapter is not installed')
}

pub fn (a &MissingNativeApi) resolve_abs(_ &string, _ bool) !ResolvedPath {
	return error('Project resolve-path adapter is not installed')
}

pub fn (a &MissingNativeApi) resolve_project_path(_ &string) !ProjectPath {
	return error('Workspace path adapter is not installed')
}

pub fn (a &MissingNativeApi) is_path_excluded(_ &ProjectPath) bool { return false }

pub fn (a &MissingNativeApi) wait_ms(_ u64) ! {
	return error('Executor timer adapter is not installed')
}

pub fn (a &MissingNativeApi) open_path(_ &OpenRequest) !OpenResult {
	return error('Workspace open adapter is not installed')
}

pub fn (a &MissingNativeApi) split_pane(_ SplitDirection) !u64 {
	return error('Workspace split adapter is not installed')
}

pub fn (a &MissingNativeApi) go_to_range(_ u64, _ TextRange) ! {
	return error('Editor navigation adapter is not installed')
}

pub fn (a &MissingNativeApi) dispatch(_ Action, _ u64) ! {
	return error('Window action adapter is not installed')
}

pub fn (a &MissingNativeApi) notify(_ Notification) ! {
	return error('GPUI notification adapter is not installed')
}

pub fn (a &MissingNativeApi) register(_ Registration) ! {
	return error('GPUI registration adapter is not installed')
}

pub fn (a &MissingNativeApi) file_icon(_ &string) ?string { return none }

pub enum ResolutionKind {
	absolute
	file_only
	local_file
}

pub struct PendingResolution implements Owned, Drop {
	host Host
	id   u64
}

pub fn begin_resolution(host &Host, path &string, kind ResolutionKind) !PendingResolution {
	id := host.api().begin_resolution(path, kind)!
	return PendingResolution{host.clone(), id}
}

pub fn (p &PendingResolution) wait() !ResolvedPath { return file_finder_pending_resolution_wait(p) }

fn file_finder_pending_resolution_wait(p &PendingResolution) !ResolvedPath {
	return p.host.api().wait_resolution(p.id)
}

@[markused]
pub fn (mut p PendingResolution) drop() {
	p.host.api().release_resolution(p.id)
	p.host.drop()
}

pub fn (a &MissingNativeApi) begin_resolution(_ &string, _ ResolutionKind) !u64 {
	return error('Project/Filesystem async resolver is not installed')
}

pub fn (a &MissingNativeApi) wait_resolution(_ u64) !ResolvedPath {
	return error('Project/Filesystem async resolver is not installed')
}

pub fn (a &MissingNativeApi) release_resolution(_ u64) {}

pub fn (a &MissingNativeApi) schedule_open(input_0 OpenTask) ! {
	file_finder_missing_native_api_schedule_open(a, input_0)!
}

fn file_finder_missing_native_api_schedule_open(_ &MissingNativeApi, input_0 OpenTask) ! {
	_ = input_0.host.strong_count()
	return error('GPUI detached-task executor is not installed')
}

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
pub fn (mut t Target) drop() { t.core.drop() }

@[markused]
pub fn (mut t WeakTarget) drop() { t.core.drop() }

pub enum EventKind {
	selected
	dismissed
}

pub struct FinderEvent implements IClone {
pub:
	kind         EventKind
	project_path ProjectPath
}

fn same_target(a &WeakTarget, b &WeakTarget) bool {
	left := a.upgrade() or { return false }
	right := b.upgrade() or { return false }
	return arc.ptr_eq(&left.core, &right.core)
}

fn (core &HostCore) api() &NativeApi { return &core.apis[0] }
