module tabswitcher

import sync.arc

pub const panel_width_rems = f32(28)

pub struct SettingsContent {
pub:
	show_file_preview ?bool
}

pub struct Content {
pub:
	tab_switcher ?SettingsContent
}

pub struct Settings {
pub:
	show_file_preview bool
}

pub fn from_settings(content &Content) Settings {
	value := content.tab_switcher or { panic('tab_switcher settings missing') }
	return Settings{ show_file_preview: value.show_file_preview or { panic('show_file_preview missing') } }
}

/// Toggles the tab switcher interface.
pub struct Toggle {
pub:
	select_last bool
}

/// Closes the selected item in the tab switcher.
pub struct CloseSelectedItem {}

/// Toggles between showing all tabs or just the current pane's tabs.
pub struct ToggleAll {}

/// Toggles the tab switcher showing all tabs across all panes, deduplicated by path.
/// Opens selected items in the active pane.
pub struct OpenInActivePane {}

fn no_release(_ u64) {}

pub struct Identity implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn (mut value Identity) drop() { value.release(value.id) }

pub struct ProjectPath implements IClone {
pub:
	worktree u64
	path     string
}

pub struct PaneSnapshot {
pub:
	items              []arc.Arc[Identity]
	active_index       int
	active_item        ?u64
	activation_history []u64
	preview_item       ?u64
}

pub struct Dock {
pub:
	focused bool
	pane    []arc.Arc[Identity]
}

pub struct WorkspaceSnapshot {
pub:
	panes       []arc.Arc[Identity]
	active_pane arc.Arc[Identity]
	docks       []Dock
	recent      map[u64]u64
	database_id ?u64
	active_item ?u64
}

pub struct TabMatch implements IClone {
pub:
	pane       arc.Weak[Identity]
	item_index int
	item       arc.Arc[Identity]
	detail     int
	preview    bool
}

pub struct OriginalItem {
pub:
	pane  arc.Arc[Identity]
	index int
}

pub struct Delegate {
pub:
	select_last         bool
	switcher            arc.Weak[Core]
	pane                arc.Weak[Identity]
	workspace           arc.Weak[Identity]
	project             arc.Arc[Identity]
	original_items      []OriginalItem
	is_all_panes        bool
	open_in_active_pane bool
pub mut:
	selected_index int
	matches        []TabMatch
	restored_items bool
}

struct State {
mut:
	delegate       []Delegate
	picker         []arc.Arc[Identity]
	init_modifiers ?u32
	query          string
}

pub struct Core implements Drop {
mut:
	state shared State
}

fn (mut core Core) drop() {
	lock core.state {
		core.state.delegate = []Delegate{}
		core.state.picker = []arc.Arc[Identity]{}
		core.state.query = ''
	}
}

pub struct TabSwitcher {
pub:
	core arc.Arc[Core]
}

pub struct DeferredQuery {
pub:
	core  arc.Arc[Core]
	query string
}

pub struct CloneRequest {
pub:
	pane arc.Weak[Identity]
}

pub enum WorkspaceEvent {
	item_added
	pane_removed
	item_removed
	other
}

pub enum ToggleAction {
	toggle
	toggle_all
	open_in_active_pane
}

pub enum Diagnostics {
	off
	errors
	all
}

pub struct ItemSettings {
pub:
	git_status       bool
	show_diagnostics Diagnostics
}

pub struct ItemSnapshot implements IClone {
pub:
	path             ?ProjectPath
	single_file_path ?ProjectPath
	can_split        bool
	text             string
}

pub enum DecorationKind {
	triangle
	dot
	other
}

pub struct IconDecoration {
pub:
	kind     DecorationKind
	color    u32
	knockout u32
	x        f32
	y        f32
}

pub struct Icon {
pub:
	name  string
	color u32
}

pub struct DecoratedIcon {
pub:
	icon       Icon
	decoration ?IconDecoration
}

pub struct Entry {
pub:
	ignored bool
}

pub struct TabContentParams {
pub:
	detail                int
	selected              bool
	preview               bool
	deemphasized          bool
	max_title_len         u64
	truncate_title_middle bool
}

pub struct Candidate {
pub:
	id   int
	text string
}

pub struct Node {
pub:
	kind                 string
	id                   string
	text                 string
	style                string
	selected             bool
	color                u32
	tooltip              string
	index                int = -1
	close_click          bool
	close_right_mouse_up bool
	stop_propagation     bool
	icon                 []DecoratedIcon
	end_slot             []Node
	hover_slot           []Node
	retain               []arc.Arc[Identity]
	children             []Node
}

pub interface Host {
	workspace_snapshot(workspace u64) WorkspaceSnapshot
	project(workspace u64) arc.Arc[Identity]
	pane_snapshot(pane u64) PaneSnapshot
	tab_details(items &[]arc.Arc[Identity]) []int
	item_snapshot(item u64) ItemSnapshot
	modifiers() u32
	settings() Settings
	item_settings() ItemSettings
	item_tab_icon(item u64) ?Icon
	project_entry(project u64, path &ProjectPath) ?Entry
	git_status_summary(project u64, path &ProjectPath) ?int
	git_label_color(status int, ignored bool, selected bool) u32
	diagnostic_severities(project u64, path &ProjectPath) []int
	diagnostic_decoration(severity ?int) ?IconDecoration
	selected_background() u32
	element_background() u32
	tab_content(item u64, params TabContentParams) Node
	item_indicator(item &arc.Arc[Identity]) ?Node
	picker_focus(picker u64) arc.Arc[Identity]
mut:
	observe_new_workspaces()
	register_action(workspace u64, action ToggleAction)
	subscribe_workspace_detached(workspace arc.Arc[Identity], switcher arc.Weak[Core])
	create_picker(owner arc.Weak[Core], searchable bool, width_rems f32) arc.Arc[Identity]
	toggle_modal(workspace u64, switcher TabSwitcher)
	cycle_selection(picker u64)
	emit_dismiss(owner &arc.Arc[Core])
	dispatch_confirm()
	defer_query(request DeferredQuery)
	fuzzy_match(candidates &[]Candidate, query &string, max_results int) []int
	notify_picker(picker u64)
	activate_item(pane u64, index int, focus bool, history bool)
	close_items_with_project_path(workspace u64, path ProjectPath, close_intent bool, all bool)
	close_item_detached_and_log(pane u64, item u64, close_intent bool)
	start_clone_on_split(item arc.Arc[Identity], database_id ?u64, request CloneRequest)
	add_item(pane u64, item arc.Arc[Identity], focus bool, history bool)
	move_item(source u64, destination u64, item u64, destination_index int, focus bool)
	stop_propagation()
	log_error(message string)
}

pub fn initialize(mut host Host) { host.observe_new_workspaces() }

pub fn register(workspace u64, mut host Host) {
	host.register_action(workspace, .toggle)
	host.register_action(workspace, .toggle_all)
	host.register_action(workspace, .open_in_active_pane)
}

pub fn handle_toggle(workspace arc.Arc[Identity], active ?&TabSwitcher, action ToggleAction, select_last bool, mut host Host) {
	if switcher := active {
		picker := picker_owner(switcher) or { return }
		host.cycle_selection(picker.get().id)
		return
	}
	open(workspace, if action == .toggle { select_last } else { false }, action != .toggle, action == .open_in_active_pane, mut host)
}

pub fn open(workspace arc.Arc[Identity], select_last bool, global bool, open_in_active_pane bool, mut host Host) {
	snapshot := host.workspace_snapshot(workspace.get().id)
	mut pane := snapshot.active_pane.downgrade()
	for dock in snapshot.docks {
		if dock.focused && dock.pane.len > 0 { pane = dock.pane[0].downgrade() }
	}
	project := host.project(workspace.get().id)
	mut original := []OriginalItem{}
	for owner in snapshot.panes {
		original << OriginalItem{ pane: owner.clone(), index: host.pane_snapshot(owner.get().id).active_index }
	}
	switcher := new_switcher(project, select_last, pane, workspace.downgrade(), global, open_in_active_pane, original, mut host)
	host.toggle_modal(workspace.get().id, switcher)
}

pub fn new_switcher(project arc.Arc[Identity], select_last bool, pane arc.Weak[Identity], workspace arc.Weak[Identity], global bool, open_in_active_pane bool, original []OriginalItem, mut host Host) TabSwitcher {
	modifiers := host.modifiers()
	core := arc.new(Core{
		state: State{
			init_modifiers: if !global && modifiers != 0 {
				?u32(modifiers)
			} else {
				?u32(none)
			}
		}
	})
	delegate := new_delegate(project, select_last, core.downgrade(), pane, workspace, global, open_in_active_pane, original, mut host)
	state := core.get()
	lock state.state {
		state.state.delegate = [delegate]
	}
	picker := host.create_picker(core.downgrade(), global, panel_width_rems)
	lock state.state {
		state.state.picker = [picker]
	}
	return TabSwitcher{ core: core }
}

pub fn new_delegate(project arc.Arc[Identity], select_last bool, switcher arc.Weak[Core], pane arc.Weak[Identity], workspace arc.Weak[Identity], all bool, open_in_active_pane bool, original []OriginalItem, mut host Host) Delegate {
	subscribe_to_updates(&workspace, &switcher, mut host)
	return Delegate{ project: project, select_last: select_last, switcher: switcher, pane: pane, workspace: workspace, is_all_panes: all, open_in_active_pane: open_in_active_pane, original_items: original }
}

pub fn subscribe_to_updates(workspace &arc.Weak[Identity], switcher &arc.Weak[Core], mut host Host) {
	owner := workspace.upgrade() or { return }
	host.subscribe_workspace_detached(owner, switcher.clone())
}

fn picker_owner(switcher &TabSwitcher) ?arc.Arc[Identity] {
	core := switcher.core.get()
	rlock core.state {
		if core.state.picker.len == 0 { return none }
		return core.state.picker[0].clone()
	}
}

fn picker_id(state &State) u64 {
	if state.picker.len == 0 { return 0 }
	return state.picker[0].get().id
}

pub fn handle_modifiers_changed(switcher &TabSwitcher, modifiers u32, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		initial := core.state.init_modifiers or { return }
		if modifiers == 0 || (initial & modifiers) != initial {
			core.state.init_modifiers = none
			if core.state.delegate[0].matches.len == 0 {
				host.emit_dismiss(&switcher.core)
			} else {
				host.dispatch_confirm()
			}
		}
	}
}

pub fn handle_close_selected_item(switcher &TabSwitcher, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		close_item_at(&core.state.delegate[0], core.state.delegate[0].selected_index, mut host)
	}
}

pub fn focus_handle(switcher &TabSwitcher, host &Host) ?arc.Arc[Identity] {
	picker := picker_owner(switcher) or { return none }
	return host.picker_focus(picker.get().id)
}

pub fn render(switcher &TabSwitcher) Node {
	picker := picker_owner(switcher) or { return Node{ kind: 'Empty' } }
	return Node{ kind: 'Column', style: 'width-rems:28 key-context:TabSwitcher on-modifiers-changed on-close-selected-item', retain: [picker] }
}

pub fn on_workspace_event(weak &arc.Weak[Core], event WorkspaceEvent, mut host Host) {
	core := weak.upgrade() or { return }
	switcher := TabSwitcher{ core: core }
	if event == .other { return }
	state := switcher.core.get()
	query := read_query(state)
	update_matches(&switcher, query, mut host)
	lock state.state {
		// When the Tab Switcher is being used and an item is
		// removed, there's a chance that the new selected index
		// will not match the actual tab that is now being displayed
		// by the pane, as such, the selected index needs to be
		// updated to match the pane's state.
		if event == .item_removed { sync_selected_index(mut state.state.delegate[0], &host) }
		host.notify_picker(picker_id(&state.state))
	}
}

fn read_query(core &Core) string {
	rlock core.state {
		return core.state.query.clone()
	}
}

pub fn update_matches(switcher &TabSwitcher, query string, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		core.state.query = query.clone()
		if core.state.delegate[0].is_all_panes {
			// needed because we need to borrow the workspace, but that may be borrowed when the picker
			// calls update_matches.
			host.defer_query(DeferredQuery{ core: switcher.core.clone(), query: query })
			return
		}
		update_pane_matches(mut core.state.delegate[0], &query, picker_id(&core.state), mut host)
	}
}

pub fn run_deferred(request &DeferredQuery, mut host Host) {
	core := request.core.get()
	lock core.state {
		update_all_pane_matches(mut core.state.delegate[0], &request.query, picker_id(&core.state), mut host)
	}
}

fn fill_matches(pane &arc.Arc[Identity], snapshot &PaneSnapshot, global bool, initial_index int, mut matches []TabMatch, host &Host) int {
	mut global_index := initial_index
	details := host.tab_details(&snapshot.items)
	count := if details.len < snapshot.items.len { details.len } else { snapshot.items.len }
	for index in 0 .. count {
		item := &snapshot.items[index]
		matches << TabMatch{
			pane:       pane.downgrade()
			item_index: if global {
				global_index
			} else {
				index
			}
			item:       item.clone()
			detail:     details[index]
			preview:    (snapshot.preview_item or { u64(0) }) == item.get().id
		}
		global_index++
	}
	return global_index
}

pub fn update_all_pane_matches(mut delegate Delegate, query &string, picker u64, mut host Host) {
	workspace := delegate.workspace.upgrade() or { return }
	snapshot := host.workspace_snapshot(workspace.get().id)
	mut all_items := []TabMatch{}
	mut index := 0
	for pane in snapshot.panes {
		pane_snapshot := host.pane_snapshot(pane.get().id)
		index = fill_matches(&pane, &pane_snapshot, true, index, mut all_items, &host)
	}
	mut matches := []TabMatch{}
	if query.len == 0 {
		matches = sort_global(&all_items, &snapshot.recent)
	} else {
		mut candidates := []Candidate{}
		for position, item in all_items {
			candidates << Candidate{ id: position, text: host.item_snapshot(item.item.get().id).text }
		}
		for position in host.fuzzy_match(&candidates, query, 10000) {
			if position >= 0 && position < all_items.len { matches << all_items[position].clone() }
		}
	}
	if delegate.open_in_active_pane {
		mut seen := map[string]bool{}
		mut unique := []TabMatch{}
		for item in matches {
			value := host.item_snapshot(item.item.get().id)
			if path := value.path {
				key := '${path.worktree}:${path.path}'
				if key in seen { continue }
				seen[key] = true
			}
			unique << item.clone()
		}
		matches = unique.clone()
	}
	previous := selected_item_id(&delegate)
	delegate.matches = matches
	delegate.selected_index = if query.len == 0 {
		compute_selected_index(mut delegate, previous, picker, mut host)
	} else {
		0
	}
}

fn sort_global(items &[]TabMatch, history &map[u64]u64) []TabMatch {
	mut order := []int{}
	for index in 0 .. items.len {
		mut position := order.len
		for position > 0 && global_before((*items)[index].item.get().id, (*items)[index].item_index, (*items)[order[position - 1]].item.get().id, (*items)[order[position - 1]].item_index, history) {
			position--
		}
		order.insert(position, index)
	}
	mut result := []TabMatch{}
	for index in order { result << items[index].clone() }
	return result
}

fn global_before(left_id u64, left_index int, right_id u64, right_index int, history &map[u64]u64) bool {
	l_has := left_id in *history
	r_has := right_id in *history
	if l_has != r_has { return l_has }
	if l_has {
		l := (*history)[left_id]
		r := (*history)[right_id]
		if l != r { return l > r }
	}
	return left_index < right_index
}

fn update_pane_matches(mut delegate Delegate, query &string, picker u64, mut host Host) {
	previous := selected_item_id(&delegate)
	delegate.matches = []TabMatch{}
	pane := delegate.pane.upgrade() or { return }
	snapshot := host.pane_snapshot(pane.get().id)
	mut history := map[u64]int{}
	mut index := snapshot.activation_history.len - 1
	for index >= 0 {
		history[snapshot.activation_history[index]] = snapshot.activation_history.len - 1 - index
		index--
	}
	mut items := []TabMatch{}
	mut global_index := 0
	fill_matches(&pane, &snapshot, false, global_index, mut items, &host)
	mut order := []int{}
	for position in 0 .. items.len {
		mut place := order.len
		for place > 0 && pane_score(items[position].item.get().id, items[position].item_index, &history) < pane_score(items[order[place - 1]].item.get().id, items[order[place - 1]].item_index, &history) {
			place--
		}
		order.insert(place, position)
	}
	for position in order { delegate.matches << items[position].clone() }
	delegate.selected_index = if query.len == 0 {
		compute_selected_index(mut delegate, previous, picker, mut host)
	} else {
		0
	}
}

fn pane_score(item_id u64, item_index int, history &map[u64]int) int {
	return (*history)[item_id] or { item_index + history.len }
}

pub fn selected_item_id(delegate &Delegate) ?u64 {
	if delegate.selected_index < 0 || delegate.selected_index >= delegate.matches.len {
		return none
	}
	return delegate.matches[delegate.selected_index].item.get().id
}

pub fn compute_selected_index(mut delegate Delegate, previous ?u64, picker u64, mut host Host) int {
	if delegate.matches.len == 0 { return 0 }
	if selected := previous {
		// If the previously selected item is still in the list, select its new position.
		for index, item in delegate.matches { if item.item.get().id == selected { return index } }
		// Otherwise, try to preserve the previously selected index.
		return if delegate.selected_index < delegate.matches.len {
			delegate.selected_index
		} else {
			delegate.matches.len - 1
		}
	}
	if delegate.select_last {
		index := delegate.matches.len - 1
		set_selected_index(mut delegate, index, picker, mut host)
		return index
	}
	// This only runs when initially opening the picker
	// Index 0 is already active, so don't preselect it for switching.
	if delegate.matches.len > 1 {
		set_selected_index(mut delegate, 1, picker, mut host)
		return 1
	}
	return 0
}

pub fn close_item_at(delegate &Delegate, index int, mut host Host) {
	if index < 0 || index >= delegate.matches.len { return }
	item := &delegate.matches[index]
	value := host.item_snapshot(item.item.get().id)
	if delegate.open_in_active_pane {
		if path := value.single_file_path {
			workspace := delegate.workspace.upgrade() or { return }
			host.close_items_with_project_path(workspace.get().id, path.clone(), true, true)
			return
		}
	}
	pane := item.pane.upgrade() or { return }
	host.close_item_detached_and_log(pane.get().id, item.item.get().id, true)
}

/// Updates the selected index to ensure it matches the pane's active item,
/// as the pane's active item can be indirectly updated and this method
/// ensures that the picker can react to those changes.
pub fn sync_selected_index(mut delegate Delegate, host &Host) {
	mut active := ?u64(none)
	if delegate.is_all_panes {
		if workspace := delegate.workspace.upgrade() {
			active = host.workspace_snapshot(workspace.get().id).active_item
		}
	} else {
		if pane := delegate.pane.upgrade() {
			active = host.pane_snapshot(pane.get().id).active_item
		}
	}
	id := active or { return }
	for index, item in delegate.matches {
		if item.item.get().id == id {
			delegate.selected_index = index
			return
		}
	}
}

fn current_pane(delegate &Delegate, selected &TabMatch, snapshot &WorkspaceSnapshot) ?arc.Arc[Identity] {
	if pane := delegate.pane.upgrade() {
		for candidate in snapshot.panes {
			if candidate.get().id == pane.get().id { return pane.clone() }
		}
	}
	return selected.pane.upgrade()
}

pub fn confirm_open_in_active_pane(delegate &Delegate, selected TabMatch, mut host Host) {
	workspace := delegate.workspace.upgrade() or { return }
	snapshot := host.workspace_snapshot(workspace.get().id)
	pane := current_pane(delegate, &selected, &snapshot) or { return }
	pane_snapshot := host.pane_snapshot(pane.get().id)
	if index := index_for_item(&pane_snapshot, selected.item.get().id) {
		host.activate_item(pane.get().id, index, true, true)
		return
	}
	item := host.item_snapshot(selected.item.get().id)
	if item.path != none && item.can_split {
		host.start_clone_on_split(selected.item.clone(), snapshot.database_id, CloneRequest{ pane: pane.downgrade() })
		return
	}
	source := selected.pane.upgrade() or { return }
	host.move_item(source.get().id, pane.get().id, selected.item.get().id, pane_snapshot.items.len, true)
}

pub fn complete_clone(request &CloneRequest, item ?arc.Arc[Identity], mut host Host) {
	if clone := item {
		pane := request.pane.upgrade() or {
			host.log_error('pane was dropped')
			return
		}
		host.add_item(pane.get().id, clone, true, true)
	}
}

fn index_for_item(pane &PaneSnapshot, item u64) ?int {
	for index, candidate in pane.items { if candidate.get().id == item { return index } }
	return none
}

pub fn name() string { return 'tab switcher' }

pub fn placeholder_text() string { return 'Search all tabs…' }

pub fn no_matches_text() ?string { return 'No tabs' }

pub fn match_count(delegate &Delegate) int { return delegate.matches.len }

pub fn selected_index(delegate &Delegate) int { return delegate.selected_index }

pub fn select_on_hover() bool { return false }

pub fn set_selected_index(mut delegate Delegate, index int, picker u64, mut host Host) {
	delegate.selected_index = index
	if !delegate.open_in_active_pane && host.settings().show_file_preview {
		if index < 0 || index >= delegate.matches.len { return }
		selected := &delegate.matches[index]
		if pane := selected.pane.upgrade() {
			snapshot := host.pane_snapshot(pane.get().id)
			if item_index := index_for_item(&snapshot, selected.item.get().id) {
				host.activate_item(pane.get().id, item_index, false, false)
			}
		}
	}
	host.notify_picker(picker)
}

pub fn separators_after_indices() []int { return []int{} }

pub fn update_matches_task(switcher &TabSwitcher, query string, mut host Host) {
	update_matches(switcher, query, mut host)
}

pub fn confirm(switcher &TabSwitcher, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		confirm_delegate(mut core.state.delegate[0], mut host)
	}
}

fn confirm_delegate(mut delegate Delegate, mut host Host) {
	if delegate.selected_index < 0 || delegate.selected_index >= delegate.matches.len { return }
	selected := delegate.matches[delegate.selected_index].clone()
	delegate.restored_items = true
	for original in delegate.original_items {
		host.activate_item(original.pane.get().id, original.index, false, false)
	}
	if delegate.open_in_active_pane {
		confirm_open_in_active_pane(&delegate, selected, mut host)
	} else {
		if pane := selected.pane.upgrade() {
			snapshot := host.pane_snapshot(pane.get().id)
			if index := index_for_item(&snapshot, selected.item.get().id) {
				host.activate_item(pane.get().id, index, true, true)
			}
		}
	}
}

pub fn dismissed(switcher &TabSwitcher, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		delegate := &core.state.delegate[0]
		if !delegate.restored_items {
			for original in delegate.original_items {
				host.activate_item(original.pane.get().id, original.index, false, false)
			}
		}
		if owner := delegate.switcher.upgrade() {
			host.emit_dismiss(&owner)
		} else {
			host.log_error('tab switcher was dropped')
		}
	}
}

pub fn icon(tab &TabMatch, project &arc.Arc[Identity], selected bool, host &Host) ?DecoratedIcon {
	base := host.item_tab_icon(tab.item.get().id) or { return none }
	settings := host.item_settings()
	snapshot := host.item_snapshot(tab.item.get().id)
	mut color := u32(0)
	if settings.git_status {
		if path := snapshot.path {
			if entry := host.project_entry(project.get().id, &path) {
				summary := host.git_status_summary(project.get().id, &path) or { 0 }
				color = host.git_label_color(summary, entry.ignored, selected)
			}
		}
	}
	mut severity := ?int(none)
	if settings.show_diagnostics != .off {
		if path := snapshot.path {
			for candidate in host.diagnostic_severities(project.get().id, &path) {
				if previous := severity {
					if candidate < previous { severity = candidate }
				} else {
					severity = candidate
				}
			}
		}
	}
	mut decoration := ?IconDecoration(none)
	if value := host.diagnostic_decoration(severity) {
		if value.kind != .triangle || settings.show_diagnostics != .errors {
			decoration = IconDecoration{
				kind:     value.kind
				color:    value.color
				knockout: if selected {
					host.selected_background()
				} else {
					host.element_background()
				}
				x:        -2
				y:        -2
			}
		}
	}
	return DecoratedIcon{ icon: Icon{ name: base.name.clone(), color: color }, decoration: decoration }
}

pub fn render_match(delegate &Delegate, index int, selected bool, host &Host) ?Node {
	if index < 0 || index >= delegate.matches.len { return none }
	tab := &delegate.matches[index]
	label := host.tab_content(tab.item.get().id, TabContentParams{ detail: tab.detail, selected: true, preview: tab.preview, deemphasized: false, max_title_len: 18446744073709551615, truncate_title_middle: true })
	mut icons := []DecoratedIcon{}
	if value := icon(tab, &delegate.project, selected, host) { icons << value }
	mut indicators := []Node{}
	mut indicator_color := u32(0)
	if value := host.item_indicator(&tab.item) {
		indicator_color = value.color
		indicators << value
	}
	indicators << Node{ kind: 'Div', style: 'w-2' }
	indicator := Node{ kind: 'Row', style: 'shrink-0', children: indicators }
	// We need this on_mouse_up here because on macOS you may have ctrl held
	// down to open the menu, and a ctrl-click comes through as a right click.
	close := Node{ kind: 'Div', id: 'close-button', index: index, close_right_mouse_up: true, stop_propagation: true, children: [Node{ kind: 'IconButton', id: 'close_tab', text: 'Close', style: 'Small', color: indicator_color, tooltip: 'Close:CloseSelectedItem', index: index, close_click: true, stop_propagation: true }] }
	mut end_slot := []Node{}
	mut hover_slot := []Node{}
	if delegate.selected_index == index {
		end_slot << close
	} else {
		end_slot << indicator
		hover_slot << close
	}
	return Node{
		kind:       'ListItem'
		index:      index
		style:      'Sparse inset'
		selected:   selected
		icon:       icons
		end_slot:   end_slot
		hover_slot: hover_slot
		children:   [Node{
			kind:     'Row'
			id:       if index == 0 {
				'tab-switcher-first-item'
			} else {
				''
			}
			style:    'full-width min-w-0 overflow-hidden'
			children: [label]
		}]
	}
}

pub fn activate_close(switcher &TabSwitcher, index int, mut host Host) {
	host.stop_propagation()
	core := switcher.core.get()
	lock core.state {
		close_item_at(&core.state.delegate[0], index, mut host)
	}
}

pub fn match_ids(switcher &TabSwitcher) []u64 {
	core := switcher.core.get()
	rlock core.state {
		mut ids := []u64{}
		for item in core.state.delegate[0].matches { ids << item.item.get().id }
		return ids
	}
}

pub fn selected_position(switcher &TabSwitcher) int {
	core := switcher.core.get()
	rlock core.state {
		return core.state.delegate[0].selected_index
	}
}

pub fn select_index(switcher &TabSwitcher, index int, mut host Host) {
	core := switcher.core.get()
	lock core.state {
		set_selected_index(mut core.state.delegate[0], index, picker_id(&core.state), mut host)
	}
}
