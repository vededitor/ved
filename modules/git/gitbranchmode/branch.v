module gitbranchmode

import sync.arc

// Native entities have independently counted owners. An adapter's final release
// callback releases its native handle; weak callback links never own the panel.
pub struct Identity implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut value Identity) drop() {
	value.release(value.id)
}

pub fn identity(id u64) arc.Arc[Identity] {
	return arc.new(Identity{ id: id })
}

// A unique native task/subscription handle. Sharing the lookup shares this
// lease, not the independently cancellable wait handle.
pub struct Lease implements Drop {
pub:
	id        u64
	marker    arc.Arc[Identity]
	release   fn (u64) = no_release
	on_detach fn (u64) = no_release
mut:
	detached bool
}

pub fn lease(id u64) Lease {
	return Lease{ id: id, marker: identity(id) }
}

pub fn (mut value Lease) detach() {
	if !value.detached {
		value.detached = true
		value.on_detach(value.id)
	}
}

fn (mut value Lease) drop() {
	if !value.detached { value.release(value.id) }
	value.marker.drop()
}

pub enum DefaultKind {
	not_loaded
	loading
	found
	missing
}

pub struct DefaultBranch implements IClone {
pub:
	kind DefaultKind
	name string
}

pub struct ShowRequest {
pub:
	from_empty_state bool
}

pub struct LookupCallback implements IClone {
pub:
	panel      arc.Weak[Identity]
	generation u64
}

pub struct WaitRequest implements IClone {
pub:
	panel      arc.Weak[Identity]
	lookup     arc.Weak[Lease]
	generation u64
	request    ShowRequest
}

pub struct PendingShow {
pub:
	request ShowRequest
	lookup  arc.Arc[Lease]
pub mut:
	wait Lease
}

pub enum ListSubscription {
	displayed
	followed
}

pub enum ListEvent {
	file_list_changed
	diff_base_changed
}

pub struct FollowedBranchDiff {
pub:
	list         arc.Weak[Identity]
	entity_id    u64
	subscription Lease
}

pub struct BranchBase {
pub mut:
	picked               ?string
	default_branch       DefaultBranch
	default_is_stale     bool
	default_lookup       arc.Arc[Lease]
	default_lookup_count u64
	pending_show         []PendingShow
	followed             []FollowedBranchDiff
}

pub fn new_branch_base() BranchBase {
	return BranchBase{ default_lookup: arc.new(lease(0)) }
}

pub fn (base &BranchBase) effective() ?string {
	if picked := base.picked { return picked.clone() }
	if base.default_branch.kind == .found { return base.default_branch.name.clone() }
	return none
}

pub fn (base &BranchBase) is_resolving() bool {
	return base.picked == none && base.default_branch.kind in [.not_loaded, .loading]
}

pub fn (base &BranchBase) is_unavailable() bool {
	return base.picked == none && base.default_branch.kind == .missing
}

pub fn (base &BranchBase) needs_lookup_to_decide() bool {
	if base.picked != none { return false }
	return match base.default_branch.kind {
		.not_loaded, .loading { true }
		.missing { base.default_is_stale }
		.found { false }
	}
}

pub fn (base &BranchBase) needs_lookup() bool {
	if base.picked != none { return false }
	return match base.default_branch.kind {
		.not_loaded { true }
		.loading { false }
		.found, .missing { base.default_is_stale }
	}
}

pub enum Mode {
	uncommitted
	branch
}

pub enum DiffBaseKind {
	merge
	head
	other
}

pub struct DiffBase implements IClone {
pub:
	kind     DiffBaseKind
	base_ref string
}

pub struct FileStatus {
pub:
	index_code    int
	worktree_code int
	unmerged      bool
}

pub enum Staging {
	staged
	unstaged
	partially_staged
}

pub struct DiffStat {
pub:
	added   int
	deleted int
}

pub struct StatusPath implements IClone {
pub:
	repo_path string
	status    FileStatus
}

pub struct StatusEntry implements IClone {
pub:
	repo_path string
	status    FileStatus
	staging   Staging
	diff_stat ?DiffStat
}

pub struct ListSnapshot implements IClone {
pub:
	diff_base       DiffBase
	repository_id   ?u64
	tree_diff_error ?string
	statuses        ?[]StatusPath
}

pub struct BranchList {
pub:
	list         arc.Arc[Identity]
	subscription Lease
}

pub fn (list &BranchList) shown_files(host &Host) ?[]StatusEntry {
	snapshot := host.list_snapshot(list.list.get().id)
	if snapshot.tree_diff_error != none { return none }
	return listed_files(&snapshot, host)
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct TabSnapshot implements IClone {
pub:
	diff_base           DiffBase
	repository_id       ?u64
	active_project_path ?ProjectPath
}

pub enum GitDiffSetting {
	default_branch
	head
	other
}

pub enum LookupResultKind {
	found
	missing
	task_error
	repository_error
}

pub struct LookupResult {
pub:
	kind          LookupResultKind
	name          string
	error_message string
}

pub struct Entry implements IClone {
pub:
	status ?StatusEntry
}

// All optional resource owners use a 0/1 array. This makes ownership transfers
// explicit, including cancellation, replacement and release on mode switches.
pub struct Panel {
pub:
	identity                 arc.Arc[Identity]
	workspace                arc.Weak[Identity]
	project                  arc.Arc[Identity]
	git_store                arc.Arc[Identity]
	focus                    arc.Arc[Identity]
	changes_mode_menu_handle arc.Arc[Identity]
pub mut:
	active_repository []arc.Arc[Identity]
	changes_mode      Mode
	branch_lists      []BranchList
	branch_base       BranchBase
	marks             []string
	bulk_staging      []Lease
	context_menu      []arc.Arc[Identity]
	selected_entry    ?int
	entries           []Entry
}

pub fn new_panel(panel_id u64, workspace &arc.Arc[Identity], project arc.Arc[Identity], git_store arc.Arc[Identity], focus arc.Arc[Identity], menu_handle arc.Arc[Identity]) Panel {
	return Panel{
		identity:                 identity(panel_id)
		workspace:                workspace.downgrade()
		project:                  project
		git_store:                git_store
		focus:                    focus
		changes_mode_menu_handle: menu_handle
		branch_base:              new_branch_base()
	}
}

// Each method below is a missing native or sibling service. The mode, lookup,
// synchronization, selection and menu algorithms remain in this module.
pub interface Host {
	repository_id(entity_id u64) u64
	list_snapshot(list_id u64) ListSnapshot
	active_branch_diff(workspace_id u64) ?arc.Arc[Identity]
	branch_diff_items(workspace_id u64) []arc.Arc[Identity]
	branch_diff_list(tab_id u64) arc.Arc[Identity]
	tab_snapshot(tab_id u64) TabSnapshot
	project_path_to_repo_path(repo_id u64, path &ProjectPath) ?string
	git_diff_setting(git_store_id u64) GitDiffSetting
	display_diff_for_repo(git_store_id u64, repo_id u64) ?arc.Arc[Identity]
	status_staging(status FileStatus) Staging
	entry_menu_titles(file_count int) EntryMenuTitles
mut:
	set_changes_tab(panel_id u64)
	update_visible_entries(panel_id u64)
	schedule_visible_entries_update(panel_id u64)
	notify(panel_id u64)
	start_default_branch(repo_id u64, force bool, callback LookupCallback) Lease
	start_lookup_wait(request WaitRequest) Lease
	defer_base_picker(request DeferredPicker)
	toggle_branch_picker(workspace_id u64, request PickerRequest)
	create_diff_list(diff_base DiffBase, git_store arc.Arc[Identity], repository arc.Arc[Identity]) arc.Arc[Identity]
	set_list_repository(list_id u64, repository arc.Arc[Identity])
	set_list_diff_base(list_id u64, diff_base DiffBase)
	subscribe_list(list arc.Weak[Identity], panel arc.Weak[Identity], kind ListSubscription) Lease
	deploy_branch_diff(request DeployRequest)
	move_diff_to_entry(tab_id u64, entry StatusEntry)
	create_menu() arc.Arc[Identity]
	create_embedded_picker(request PickerRequest) NativePicker
	subscribe_picker_dismiss(picker &arc.Arc[Identity], callback DismissCallback) Lease
	hide_menu(handle_id u64)
	select_submenu_parent(menu_id u64)
	log_error(message string)
}

pub fn (panel &Panel) is_branch_mode() bool { return panel.changes_mode == .branch }

// Rust returns a borrowed Entity. The V API returns a retained read handle so
// callers can safely retain the result without exposing an escaping raw borrow.
pub fn (panel &Panel) branch_list() ?arc.Arc[Identity] {
	if !panel.is_branch_mode() || panel.branch_lists.len == 0 { return none }
	return panel.branch_lists[0].list.clone()
}

pub fn (mut panel Panel) enter_branch_mode(mut host Host) {
	if panel.is_branch_mode() { return }
	panel.ensure_default_branch(mut host)
	panel.changes_mode = .branch
	panel.branch_lists = []BranchList{}
	panel.changes_mode_changed(mut host)
}

pub fn (mut panel Panel) enter_uncommitted_mode(mut host Host) {
	// A request waiting on the lookup usually leaves the panel in
	// uncommitted mode, so this drops it before the early return.
	panel.cancel_pending_branch_changes()
	if !panel.is_branch_mode() { return }
	panel.changes_mode = .uncommitted
	panel.branch_lists = []BranchList{}
	// The next switch to branch mode starts again from the active tab or
	// the default branch, rather than from a base picked long ago.
	panel.branch_base.picked = none
	panel.changes_mode_changed(mut host)
}

fn (mut panel Panel) changes_mode_changed(mut host Host) {
	panel.marks = []string{}
	panel.bulk_staging = []Lease{}
	panel.context_menu = []arc.Arc[Identity]{}
	panel.selected_entry = none
	panel.update_visible_entries_now(mut host)
}

fn (mut panel Panel) update_visible_entries_now(mut host Host) {
	panel.sync_branch_list(mut host)
	host.update_visible_entries(panel.identity.get().id)
}

pub fn (mut panel Panel) set_branch_base(base_ref string, mut host Host) {
	if picked_base_equals(&panel.branch_base, &base_ref) { return }
	panel.branch_base.picked = base_ref
	if panel.is_branch_mode() { host.schedule_visible_entries_update(panel.identity.get().id) }
	host.notify(panel.identity.get().id)
}

fn picked_base_equals(base &BranchBase, name &string) bool {
	if picked := base.picked { return picked == *name }
	return false
}

pub fn (mut panel Panel) update_entries_if_base_changed(previous_base ?string, mut host Host) {
	if panel.is_branch_mode() && panel.branch_base.effective() != previous_base {
		panel.update_visible_entries_now(mut host)
	}
}

pub fn (mut panel Panel) show_branch_changes(mut host Host) {
	panel.show_branch_changes_for(ShowRequest{}, mut host)
}

pub fn (mut panel Panel) show_branch_changes_and_open_diff(mut host Host) {
	panel.show_branch_changes_for(ShowRequest{ from_empty_state: true }, mut host)
}

pub fn (mut panel Panel) show_branch_changes_for(request ShowRequest, mut host Host) {
	host.set_changes_tab(panel.identity.get().id)
	if panel.active_repository.len == 0 { return }
	// The empty state's button opens the default branch's diff, as it
	// did before branch mode existed.
	if !request.from_empty_state {
		previous := panel.branch_base.effective()
		panel.adopt_followed_branch_diff_base(mut host)
		panel.update_entries_if_base_changed(previous, mut host)
	}
	// A pending request means a lookup is already running, so this one
	// replaces it rather than acting on a default that's being refreshed
	// and then having the stale request run on top of it.
	if panel.branch_base.pending_show.len > 0 || panel.branch_base.needs_lookup_to_decide() {
		panel.ensure_default_branch(mut host)
		panel.show_after_lookup(request, mut host)
		return
	}
	if panel.branch_base.is_unavailable() {
		panel.choose_branch_base_for(request, mut host)
		return
	}
	panel.enter_branch_mode(mut host)
	if request.from_empty_state { panel.open_branch_diff(none, mut host) }
}

pub fn (mut panel Panel) show_branch_changes_since(base_ref string, mut host Host) {
	panel.cancel_pending_branch_changes()
	host.set_changes_tab(panel.identity.get().id)
	was_branch := panel.is_branch_mode()
	panel.set_branch_base(base_ref, mut host)
	if was_branch {
		// Sync now rather than after the update debounce, so the new base
		// starts loading right away.
		panel.update_visible_entries_now(mut host)
	} else {
		panel.enter_branch_mode(mut host)
	}
}

struct PickState {
mut:
	value shared PickValue
}

struct PickValue {
mut:
	picked bool
}

pub struct PickCallback implements IClone {
pub:
	panel   arc.Weak[Identity]
	request ShowRequest
	picked  []arc.Arc[PickState]
}

pub fn on_base_picked(panel arc.Weak[Identity], request ShowRequest) PickCallback {
	return PickCallback{ panel: panel, request: request }
}

fn panel_matches(token &arc.Weak[Identity], panel &Panel) bool {
	owner := token.upgrade() or { return false }
	return owner.get().id == panel.identity.get().id
}

pub fn apply_base_picked(callback &PickCallback, branch_name string, mut panel Panel, mut host Host) {
	if callback.picked.len > 0 {
		mut picked := callback.picked[0].get()
		lock picked.value {
			picked.value.picked = true
		}
	}
	if !panel_matches(&callback.panel, &panel) { return }
	panel.show_branch_changes_since(branch_name, mut host)
	if callback.request.from_empty_state { panel.open_branch_diff(none, mut host) }
}

pub struct PickerRequest implements IClone {
pub:
	workspace       arc.Weak[Identity]
	repository      []arc.Arc[Identity]
	selected_branch ?string
	on_select       PickCallback
}

pub struct DeferredPicker implements IClone {
pub:
	request PickerRequest
}

pub fn run_deferred_picker(request DeferredPicker, mut host Host) {
	workspace := request.request.workspace.upgrade() or { return }
	host.toggle_branch_picker(workspace.get().id, request.request.clone())
}

pub fn (mut panel Panel) choose_branch_base(mut host Host) {
	// Otherwise the pending request could open its own picker once the
	// lookup finishes, which toggles this one closed.
	panel.cancel_pending_branch_changes()
	panel.choose_branch_base_for(ShowRequest{}, mut host)
}

pub fn (mut panel Panel) choose_branch_base_for(request ShowRequest, mut host Host) {
	if panel.active_repository.len == 0 { return }
	// Workspace actions call this while the workspace is being updated, so
	// the modal opens once that update has finished.
	host.defer_base_picker(DeferredPicker{
		request: PickerRequest{
			workspace:       panel.workspace.clone()
			repository:      [panel.active_repository[0].clone()]
			selected_branch: panel.branch_base.effective()
			on_select:       on_base_picked(panel.identity.downgrade(), request)
		}
	})
}

pub fn (mut panel Panel) cancel_pending_branch_changes() {
	had_pending := panel.branch_base.pending_show.len > 0
	panel.branch_base.pending_show = []PendingShow{}
	// A request can adopt the active tab's base before it waits, and
	// outside branch mode that base would outlive it.
	if had_pending && !panel.is_branch_mode() { panel.branch_base.picked = none }
}

pub fn (mut panel Panel) show_after_lookup(request ShowRequest, mut host Host) {
	lookup := panel.branch_base.default_lookup.clone()
	wait := host.start_lookup_wait(WaitRequest{
		panel:      panel.identity.downgrade()
		lookup:     lookup.downgrade()
		generation: panel.branch_base.default_lookup_count
		request:    request
	})
	panel.branch_base.pending_show = [PendingShow{ request: request, lookup: lookup, wait: wait }]
}

// The scheduler calls this only once its await completes. The wait ID excludes
// callbacks from a dropped/replaced wait; the weak panel excludes stale views.
pub fn complete_lookup_wait(callback &WaitRequest, wait_id u64, mut panel Panel, mut host Host) {
	if !panel_matches(&callback.panel, &panel) || panel.branch_base.pending_show.len == 0 { return }
	if panel.branch_base.pending_show[0].wait.id != wait_id { return }
	mut pending := panel.branch_base.pending_show.pop()
	// This task is the pending one, and dropping a task's handle
	// while it runs would cancel it.
	pending.wait.detach()
	panel.show_branch_changes_for(callback.request, mut host)
}

pub fn (mut panel Panel) show_uncommitted_changes(mut host Host) {
	host.set_changes_tab(panel.identity.get().id)
	panel.enter_uncommitted_mode(mut host)
}

pub fn (mut panel Panel) reset_branch_state(mut host Host) {
	count := panel.branch_base.default_lookup_count + 1
	panel.branch_base = new_branch_base()
	panel.branch_base.default_lookup_count = count
	// The active tab may have become active before the repository switch,
	// when it didn't belong to the active repository yet.
	panel.follow_active_branch_diff(mut host)
	if panel.is_branch_mode() { panel.ensure_default_branch(mut host) }
}

pub fn (mut panel Panel) default_branch_may_have_changed(mut host Host) {
	panel.branch_base.default_is_stale = true
	if panel.is_branch_mode() { panel.ensure_default_branch(mut host) }
}

pub fn (mut panel Panel) ensure_default_branch(mut host Host) {
	if panel.branch_base.needs_lookup() { panel.resolve_default_branch(mut host) }
}

pub fn (mut panel Panel) resolve_default_branch(mut host Host) {
	panel.branch_base.default_lookup_count++
	panel.branch_base.default_is_stale = false
	if panel.active_repository.len == 0 {
		panel.branch_base.default_branch = DefaultBranch{ kind: .missing }
		return
	}
	if panel.branch_base.default_branch.kind == .not_loaded {
		panel.branch_base.default_branch = DefaultBranch{ kind: .loading }
	}
	lookup := host.start_default_branch(panel.active_repository[0].get().id, true, LookupCallback{
		panel:      panel.identity.downgrade()
		generation: panel.branch_base.default_lookup_count
	})
	panel.branch_base.default_lookup = arc.new(lookup)
	// A request left on the old lookup would decide before this one answers.
	if panel.branch_base.pending_show.len > 0 {
		request := panel.branch_base.pending_show[0].request
		panel.branch_base.pending_show = []PendingShow{}
		panel.show_after_lookup(request, mut host)
	}
}

pub fn complete_default_lookup(callback &LookupCallback, result LookupResult, mut panel Panel, mut host Host) {
	// Outer task errors are ignored; repository errors are logged before the
	// weak panel/generation check, exactly as the awaited Rust result is flattened.
	if result.kind == .repository_error { host.log_error(result.error_message.clone()) }
	branch := if result.kind == .found {
		DefaultBranch{ kind: .found, name: result.name.clone() }
	} else {
		DefaultBranch{ kind: .missing }
	}
	if !panel_matches(&callback.panel, &panel) || panel.branch_base.default_lookup_count != callback.generation {
		return
	}
	if panel.branch_base.default_branch != branch {
		previous := panel.branch_base.effective()
		panel.branch_base.default_branch = branch
		host.schedule_visible_entries_update(panel.identity.get().id)
		panel.update_entries_if_base_changed(previous, mut host)
		host.notify(panel.identity.get().id)
	}
}

pub fn (mut panel Panel) sync_branch_list(mut host Host) {
	if !panel.is_branch_mode() { return }
	if panel.active_repository.len == 0 {
		panel.branch_lists = []BranchList{}
		return
	}
	base_ref := panel.branch_base.effective() or {
		panel.branch_lists = []BranchList{}
		return
	}
	diff_base := DiffBase{ kind: .merge, base_ref: base_ref }
	if panel.branch_lists.len > 0 {
		list_id := panel.branch_lists[0].list.get().id
		host.set_list_repository(list_id, panel.active_repository[0].clone())
		snapshot := host.list_snapshot(list_id)
		if snapshot.diff_base != diff_base { host.set_list_diff_base(list_id, diff_base) }
		return
	}
	list := host.create_diff_list(diff_base, panel.git_store.clone(), panel.active_repository[0].clone())
	subscription := host.subscribe_list(list.downgrade(), panel.identity.downgrade(), .displayed)
	panel.branch_lists = [BranchList{ list: list, subscription: subscription }]
}

pub fn (panel &Panel) branch_status_entries(host &Host) []StatusEntry {
	if !panel.is_branch_mode() || panel.branch_lists.len == 0 { return []StatusEntry{} }
	return panel.branch_lists[0].shown_files(host) or { []StatusEntry{} }
}

pub fn (mut panel Panel) follow_active_branch_diff(mut host Host) {
	follow_active_diff(mut panel, mut host)
}

fn follow_active_diff(mut panel Panel, mut host Host) {
	workspace := panel.workspace.upgrade() or { return }
	tab := host.active_branch_diff(workspace.get().id) or {
		panel.branch_base.followed = []FollowedBranchDiff{}
		return
	}
	list := host.branch_diff_list(tab.get().id)
	if panel.branch_base.followed.len > 0 && panel.branch_base.followed[0].entity_id == list.get().id {
		return
	}
	// Uncommitted mode only watches the tab, so a tab looked at long ago
	// doesn't decide the base the next time branch mode opens.
	subscription := host.subscribe_list(list.downgrade(), panel.identity.downgrade(), .followed)
	panel.branch_base.followed = [FollowedBranchDiff{
		list:         list.downgrade()
		entity_id:    list.get().id
		subscription: subscription
	}]
	if panel.is_branch_mode() { panel.adopt_branch_diff_base(&list, mut host) }
}

pub fn (mut panel Panel) adopt_followed_branch_diff_base(mut host Host) {
	adopt_followed(mut panel, mut host)
}

fn adopt_followed(mut panel Panel, mut host Host) {
	if panel.branch_base.followed.len == 0 { return }
	list := panel.branch_base.followed[0].list.upgrade() or { return }
	panel.adopt_branch_diff_base(&list, mut host)
}

pub fn (mut panel Panel) adopt_branch_diff_base(list &arc.Arc[Identity], mut host Host) {
	snapshot := host.list_snapshot(list.get().id)
	if snapshot.diff_base.kind != .merge || panel.active_repository.len == 0 { return }
	repo_id := snapshot.repository_id or { return }
	if repo_id != host.repository_id(panel.active_repository[0].get().id) { return }
	panel.set_branch_base(snapshot.diff_base.base_ref.clone(), mut host)
}

pub fn on_list_event(panel_token &arc.Weak[Identity], list &arc.Arc[Identity], kind ListSubscription, event ListEvent, mut panel Panel, mut host Host) {
	if !panel_matches(panel_token, &panel) { return }
	match kind {
		.displayed { host.schedule_visible_entries_update(panel.identity.get().id) }
		.followed {
			if event == .diff_base_changed && panel.is_branch_mode() {
				previous := panel.branch_base.effective()
				panel.adopt_branch_diff_base(list, mut host)
				panel.update_entries_if_base_changed(previous, mut host)
			}
		}
	}
}

pub struct DeployRequest {
pub:
	workspace  arc.Arc[Identity]
	project    arc.Arc[Identity]
	repository arc.Arc[Identity]
	base_ref   string
	list       []arc.Arc[Identity]
	entry      ?StatusEntry
}

pub fn (mut panel Panel) open_branch_diff(entry ?StatusEntry, mut host Host) {
	open_diff(&panel, entry, mut host)
}

fn open_diff(panel &Panel, entry ?StatusEntry, mut host Host) {
	if panel.active_repository.len == 0 { return }
	base_ref := panel.branch_base.effective() or { return }
	mut lists := []arc.Arc[Identity]{}
	if tab := panel.branch_diff_tab(&base_ref, &host) {
		lists << host.branch_diff_list(tab.get().id)
	} else if display := panel.display_diff_at(&panel.active_repository[0], &base_ref, &host) {
		lists << display
	}
	workspace := panel.workspace.upgrade() or { return }
	host.deploy_branch_diff(DeployRequest{
		workspace:  workspace
		project:    panel.project.clone()
		repository: panel.active_repository[0].clone()
		base_ref:   base_ref
		list:       lists
		entry:      entry
	})
}

pub fn (panel &Panel) branch_diff_showing(entry &StatusEntry, host &Host) ?arc.Arc[Identity] {
	return diff_showing(panel, entry, host)
}

fn diff_showing(panel &Panel, entry &StatusEntry, host &Host) ?arc.Arc[Identity] {
	base_ref := panel.branch_base.effective() or { return none }
	workspace := panel.workspace.upgrade() or { return none }
	active := host.active_branch_diff(workspace.get().id) or { return none }
	if panel.active_repository.len == 0 { return none }
	snapshot := host.tab_snapshot(active.get().id)
	path := snapshot.active_project_path or { return none }
	repo_path := host.project_path_to_repo_path(panel.active_repository[0].get().id, &path) or { return none }
	if panel.is_branch_diff_at(&active, &base_ref, host) && repo_path == entry.repo_path {
		return active
	}
	return none
}

pub fn (panel &Panel) branch_diff_tab(base_ref &string, host &Host) ?arc.Arc[Identity] {
	return find_diff_tab(panel, base_ref, host)
}

fn find_diff_tab(panel &Panel, base_ref &string, host &Host) ?arc.Arc[Identity] {
	workspace := panel.workspace.upgrade() or { return none }
	items := host.branch_diff_items(workspace.get().id)
	for index in 0 .. items.len {
		if panel.is_branch_diff_at(&items[index], base_ref, host) { return items[index].clone() }
	}
	return none
}

pub fn (panel &Panel) is_branch_diff_at(tab &arc.Arc[Identity], base_ref &string, host &Host) bool {
	if panel.active_repository.len == 0 { return false }
	snapshot := host.tab_snapshot(tab.get().id)
	if snapshot.diff_base.kind != .merge || snapshot.diff_base.base_ref != *base_ref {
		return false
	}
	repo_id := snapshot.repository_id or { return false }
	return repo_id == host.repository_id(panel.active_repository[0].get().id)
}

pub fn (panel &Panel) display_diff_at(repo &arc.Arc[Identity], base_ref &string, host &Host) ?arc.Arc[Identity] {
	return matching_display_diff(panel, repo, base_ref, host)
}

fn matching_display_diff(panel &Panel, repo &arc.Arc[Identity], base_ref &string, host &Host) ?arc.Arc[Identity] {
	if host.git_diff_setting(panel.git_store.get().id) != .default_branch { return none }
	list := host.display_diff_for_repo(panel.git_store.get().id, host.repository_id(repo.get().id)) or { return none }
	snapshot := host.list_snapshot(list.get().id)
	if snapshot.diff_base.kind == .merge && snapshot.diff_base.base_ref == *base_ref { return list }
	return none
}

pub fn (mut panel Panel) move_branch_diff_to_entry(mut host Host) {
	move_selected_diff(&panel, mut host)
}

fn move_selected_diff(panel &Panel, mut host Host) {
	selected := panel.selected_entry or { return }
	if selected < 0 || selected >= panel.entries.len { return }
	entry := panel.entries[selected].status or { return }
	base_ref := panel.branch_base.effective() or { return }
	tab := panel.branch_diff_tab(&base_ref, &host) or { return }
	host.move_diff_to_entry(tab.get().id, entry.clone())
}

pub enum Action {
	none
	uncommitted
	compare_against_base
	confirm
	view_file
	copy_path
	copy_relative_path
	file_history
}

pub struct Node {
pub:
	kind           string
	id             string
	label          string
	label_size     string
	color          string
	icon           string
	icon_size      string
	icon_color     string
	tooltip        string
	anchor         string
	checked        bool
	check_position string
	action         Action
	padding_x      int
	panel          []arc.Weak[Identity]
	menu_handle    []arc.Arc[Identity]
	children       []Node
}

pub struct Menu {
pub:
	identity arc.Arc[Identity]
pub mut:
	nodes    []Node
	focus    []arc.Arc[Identity]
	embedded []arc.Arc[Identity]
}

pub fn (panel &Panel) render_changes_mode_menu() Node {
	mut label := 'Uncommitted'.to_owned()
	if panel.is_branch_mode() {
		if base := panel.branch_base.effective() {
			label = 'Since ${base}'
		} else {
			label = 'Branch Changes'.to_owned()
		}
	}
	return Node{
		kind:        'popover_menu'
		id:          'git-panel-changes-mode'
		anchor:      'TopLeft'
		panel:       [panel.identity.downgrade()]
		menu_handle: [panel.changes_mode_menu_handle.clone()]
		children:    [Node{
			kind:       'button'
			id:         'git-panel-changes-mode-trigger'
			label:      label
			label_size: 'Small'
			icon:       'ChevronDown'
			icon_size:  'XSmall'
			icon_color: 'Muted'
			tooltip:    'Choose Which Changes to Show'
		}]
	}
}

pub fn changes_mode_menu(token &arc.Weak[Identity], panel &Panel, mut host Host) Menu {
	is_branch := panel_matches(token, panel) && panel.is_branch_mode()
	return Menu{
		identity: host.create_menu()
		nodes:    [
			Node{
				kind:           'toggleable_entry'
				label:          'Uncommitted'
				checked:        !is_branch
				// The check goes at the end so "Uncommitted" lines up with the
				// submenu trigger, which has no check slot.
				check_position: 'End'
				action:         .uncommitted
				panel:          [token.clone()]
			},
			Node{ kind: 'submenu', label: 'Compare Against Base', action: .compare_against_base, panel: [token.clone()] },
		]
	}
}

pub fn activate_uncommitted(token &arc.Weak[Identity], mut panel Panel, mut host Host) {
	if panel_matches(token, &panel) { panel.enter_uncommitted_mode(mut host) }
}

pub struct NativePicker {
pub:
	view  arc.Arc[Identity]
	focus arc.Arc[Identity]
}

pub struct DismissCallback implements IClone {
pub:
	picked      arc.Arc[PickState]
	menu_handle arc.Arc[Identity]
	menu        arc.Weak[Identity]
}

pub fn compare_against_base_submenu(menu Menu, token &arc.Weak[Identity], mut panel Panel, mut host Host) Menu {
	mut result := menu
	if !panel_matches(token, &panel) { return result }
	// The user is choosing the base now, so a waiting request shouldn't.
	panel.cancel_pending_branch_changes()
	picked := arc.new(PickState{ value: PickValue{} })
	callback := PickCallback{ panel: token.clone(), request: ShowRequest{}, picked: [picked.clone()] }
	picker := host.create_embedded_picker(PickerRequest{
		workspace:       panel.workspace.clone()
		repository:      panel.active_repository.clone()
		selected_branch: panel.branch_base.effective()
		on_select:       callback
	})
	mut subscription := host.subscribe_picker_dismiss(&picker.view, DismissCallback{
		picked:      picked
		menu_handle: panel.changes_mode_menu_handle.clone()
		menu:        result.identity.downgrade()
	})
	subscription.detach()
	result.embedded << picker.view.clone()
	result.focus << picker.focus.clone()
	return result
}

pub fn dismiss_embedded_picker(callback &DismissCallback, mut host Host) {
	menu := callback.menu.upgrade() or { return }
	picked := callback.picked.get()
	mut was_picked := false
	rlock picked.value {
		was_picked = picked.value.picked
	}
	if was_picked {
		host.hide_menu(callback.menu_handle.get().id)
	} else {
		host.select_submenu_parent(menu.get().id)
	}
}

pub fn (panel &Panel) render_no_branch_changes_ui(host &Host) Node {
	mut error_present := false
	mut loading_list := false
	if panel.is_branch_mode() && panel.branch_lists.len > 0 {
		snapshot := host.list_snapshot(panel.branch_lists[0].list.get().id)
		error_present = snapshot.tree_diff_error != none
		loading_list = snapshot.statuses == none
	}
	mut message := ''.to_owned()
	if error_present {
		message = "Couldn't load branch changes".to_owned()
	} else if loading_list || panel.branch_base.is_resolving() {
		// Only the first load for a base shows this, so refreshes after
		// every status change don't flicker.
		message = 'Loading branch changes…'.to_owned()
	} else if base_ref := panel.branch_base.effective() {
		message = 'No changes since ${base_ref}'
	} else {
		message = 'No default branch found. Pick a base branch.'.to_owned()
	}
	return Node{ kind: 'h_flex', padding_x: 4, children: [Node{ kind: 'label', label: message, color: 'Muted' }] }
}

pub enum TargetKind {
	file
	directory
	bulk
}

pub struct EntryMenuTitles {
pub:
	view_file          string
	copy_path          string
	copy_relative_path string
	view_file_history  string
}

pub fn (panel &Panel) build_branch_context_menu(file_count int, target_kind TargetKind, has_history bool, mut host Host) Menu {
	mut nodes := []Node{}
	fill_branch_context_menu(file_count, target_kind, has_history, &host, mut nodes)
	return Menu{ identity: host.create_menu(), nodes: nodes, focus: [panel.focus.clone()] }
}

fn fill_branch_context_menu(file_count int, target_kind TargetKind, has_history bool, host &Host, mut nodes []Node) {
	file_or_bulk := target_kind != .directory
	titles := host.entry_menu_titles(file_count)
	if file_or_bulk {
		nodes << Node{ kind: 'action', label: 'Open Diff', action: .confirm }
		nodes << Node{ kind: 'action', label: titles.view_file.clone(), action: .view_file }
		nodes << Node{ kind: 'separator' }
	}
	nodes << Node{ kind: 'action', label: titles.copy_path.clone(), action: .copy_path }
	nodes << Node{ kind: 'action', label: titles.copy_relative_path.clone(), action: .copy_relative_path }
	if file_or_bulk && has_history {
		nodes << Node{ kind: 'separator' }
		nodes << Node{ kind: 'action', label: titles.view_file_history.clone(), action: .file_history }
	}
}

pub fn listed_files(snapshot &ListSnapshot, host &Host) ?[]StatusEntry {
	statuses := snapshot.statuses or { return none }
	mut entries := []StatusEntry{}
	for status in statuses {
		entries << StatusEntry{
			repo_path: status.repo_path.clone()
			status:    status.status
			staging:   host.status_staging(status.status)
			// Per-file stats against the merge base aren't computed yet.
			diff_stat: none
		}
	}
	return entries
}
