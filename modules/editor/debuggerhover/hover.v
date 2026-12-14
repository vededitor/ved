module debuggerhover

import sync.arc

pub const debugger_hover_min_width = f32(320)

pub struct Identity {
pub:
	id u64
}

pub struct Variable implements IClone {
pub:
	name                string
	value               string
	type_name           ?string
	evaluate_name       ?string
	variables_reference u64
	expandable          bool
}

pub struct HoverData {
pub:
	session_id   u64
	session_name string
	root         Variable
}

pub enum ChildrenState {
	unsupported
	unloaded
	loading
	loaded
	failed
}

pub struct TaskToken {
pub:
	id u64
}

fn no_release(_ u64) {}

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
pub mut:
	token arc.Arc[TaskToken]
}

pub fn lease(id u64) Lease { return Lease{ id: id, token: arc.new(TaskToken{ id: id }) } }

fn (mut value Lease) drop() {
	value.release(value.id)
	value.token.drop()
}

pub struct HoverNode {
pub:
	variable Variable
pub mut:
	is_expanded     bool
	children_state  ChildrenState
	children        []int
	failure         string
	load_task       []Lease
	load_generation u64
}

pub fn new_node(variable Variable) HoverNode {
	return HoverNode{
		children_state: if variable.expandable {
			ChildrenState.unloaded
		} else {
			ChildrenState.unsupported
		}
		variable:       variable
	}
}

pub fn (node &HoverNode) has_children() bool { return node.variable.expandable }

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

struct BoundsState {
mut:
	rows map[string]Bounds
}

pub struct BoundsStore {
mut:
	state shared BoundsState
}

pub fn new_bounds_store() arc.Arc[BoundsStore] {
	return arc.new(BoundsStore{ state: BoundsState{ rows: map[string]Bounds{} } })
}

pub fn record_row_bounds(owner &arc.Arc[BoundsStore], path &[]int, bounds Bounds) {
	core := owner.get()
	lock core.state {
		core.state.rows[path_key(path)] = bounds
	}
}

fn clear_bounds(owner &arc.Arc[BoundsStore]) {
	core := owner.get()
	lock core.state {
		core.state.rows.clear()
	}
}

fn read_bounds(owner &arc.Arc[BoundsStore], path &[]int) ?Bounds {
	core := owner.get()
	rlock core.state {
		return core.state.rows[path_key(path)] or { return none }
	}
}

pub struct LoadRequest implements IClone {
pub:
	view       arc.Weak[Identity]
	project    []arc.Weak[Identity]
	session_id u64
	path       []int
	reference  u64
	generation u64
}

pub struct LoadResult {
pub:
	children []Variable
	failure  ?string
}

pub struct WatchRequest implements IClone {
pub:
	view arc.Weak[Identity]
}

pub struct SessionFrame {
pub:
	session_id u64
	frame_id   i64
}

pub struct MenuIdentity {
pub:
	id    u64
	focus u64
}

pub struct MenuDismiss implements IClone {
pub:
	view           arc.Weak[Identity]
	menu           arc.Arc[MenuIdentity]
	previous_focus ?u64
}

pub enum ActionKind {
	none
	copy_value
	copy_expression
	add_watch
	variable_menu
	select
	toggle
	select_toggle
}

pub struct Action {
pub:
	kind                   ActionKind
	view                   []arc.Weak[Identity]
	path                   []int
	text                   string
	variable               []Variable
	prevent_mouse_default  bool
	stop_mouse_propagation bool
	log_if_expired         bool
}

pub struct MenuEntry {
pub:
	label  string
	action Action
}

pub struct Menu {
pub:
	identity    arc.Arc[MenuIdentity]
	entries     []MenuEntry
	key_context string = 'menu DebuggerHoverMenu'
}

pub interface Host {
	active_debug_session(project u64) ?SessionFrame
	focused() ?u64
	mouse_position() Point
	menu_contains_focused(menu u64) bool
	shape_text_width(text &string, font_size f32, font &string) f32
	replace_control_characters(text &string) string
	project_unavailable_error() string
mut:
	notify()
	schedule_load(request LoadRequest) Lease
	load_debugger_hover_children(project u64, session u64, reference u64) ![]Variable
	schedule_watch(project u64, session u64, frame i64, expression string, request WatchRequest)
	create_menu(entries &[]MenuEntry, key_context &string) arc.Arc[MenuIdentity]
	select_toggled_or_first(menu u64)
	subscribe_menu_dismiss(callback MenuDismiss) Lease
	focus_after_two_frames(menu arc.Arc[MenuIdentity])
	focus(handle u64)
	write_clipboard(text string)
	prevent_default()
	stop_propagation()
	log_error(message string)
}

pub struct HoverView {
pub:
	identity     arc.Arc[Identity]
	session_id   u64
	session_name string
	bounds       arc.Arc[BoundsStore]
pub mut:
	project           []arc.Weak[Identity]
	nodes             []HoverNode
	selected_path     []int
	menus             []Menu
	menu_position     Point
	menu_subscription []Lease
	operation_error   ?string
}

pub fn new_view(data HoverData, project []arc.Weak[Identity], identity arc.Arc[Identity]) HoverView {
	return HoverView{ identity: identity, project: project, session_id: data.session_id, session_name: data.session_name, nodes: [new_node(data.root)], bounds: new_bounds_store() }
}

pub fn build_debugger_hover_view(data ?HoverData, project []arc.Weak[Identity], identity arc.Arc[Identity], mut host Host) ?HoverView {
	if value := data {
		mut view := new_view(value, project, identity)
		if view.nodes[0].has_children() { toggle_node(mut view, []int{}, mut host) }
		return view
	}
	return none
}

// The stable node index is an internal mutable-borrow cursor. It never exposes a
// reference into a vector that child loading can resize.
pub fn node_mut(view &HoverView, path &[]int) ?int {
	mut index := 0
	for offset in path {
		node := &view.nodes[index]
		if node.children_state != .loaded || offset < 0 || offset >= node.children.len {
			return none
		}
		index = node.children[*offset]
	}
	return index
}

pub fn toggle_node(mut view HoverView, path []int, mut host Host) {
	index := node_mut(&view, &path) or { return }
	if !view.nodes[index].has_children() { return }
	view.nodes[index].is_expanded = !view.nodes[index].is_expanded
	should_load := view.nodes[index].is_expanded && view.nodes[index].children_state in [
		.unloaded,
		.failed,
	]
	reference := view.nodes[index].variable.variables_reference
	if should_load { view.nodes[index].children_state = .loading }
	host.notify()
	if should_load { load_children(mut view, path, reference, mut host) }
}

pub fn load_children(mut view HoverView, path []int, reference u64, mut host Host) {
	index := node_mut(&view, &path) or { return }
	view.nodes[index].load_generation++
	request := LoadRequest{ view: view.identity.downgrade(), project: clone_projects(&view), session_id: view.session_id, path: path, reference: reference, generation: view.nodes[index].load_generation }
	task := host.schedule_load(request)
	view.nodes[index].load_task = [task]
}

fn clone_projects(view &HoverView) []arc.Weak[Identity] {
	mut values := []arc.Weak[Identity]{}
	for project in view.project { values << project.clone() }
	return values
}

pub fn run_load(request &LoadRequest, mut host Host) LoadResult {
	if request.project.len == 0 { return LoadResult{ failure: 'project is no longer available' } }
	project := request.project[0].upgrade() or { return LoadResult{ failure: host.project_unavailable_error() } }
	children := host.load_debugger_hover_children(project.get().id, request.session_id, request.reference) or { return LoadResult{ failure: err.msg() } }
	return LoadResult{ children: children }
}

fn belongs_to(weak &arc.Weak[Identity], owner &arc.Arc[Identity]) bool {
	upgraded := weak.upgrade() or { return false }
	return arc.ptr_eq(&upgraded, owner)
}

pub fn complete_load(mut view HoverView, request &LoadRequest, result LoadResult, mut host Host) {
	if !belongs_to(&request.view, &view.identity) { return }
	index := node_mut(&view, &request.path) or { return }
	if view.nodes[index].load_generation != request.generation || view.nodes[index].load_task.len == 0 {
		return
	}
	view.nodes[index].load_task = []Lease{}
	if failure := result.failure {
		view.nodes[index].children_state = .failed
		view.nodes[index].failure = failure.clone()
	} else {
		mut indices := []int{}
		for child in result.children {
			indices << view.nodes.len
			view.nodes << new_node(child.clone())
		}
		view.nodes[index].children = indices
		view.nodes[index].children_state = .loaded
	}
	host.notify()
}

pub fn visible_paths(view &HoverView) [][]int {
	mut paths := [][]int{}
	mut path := []int{}
	collect(view, 0, mut path, mut paths)
	return paths
}

fn collect(view &HoverView, index int, mut path []int, mut out [][]int) {
	out << path.clone()
	node := &view.nodes[index]
	if !node.is_expanded || node.children_state != .loaded { return }
	for position, child in node.children {
		path << position
		collect(view, child, mut path, mut out)
		path.pop()
	}
}

pub fn has_menu(view &HoverView) bool { return view.menus.len > 0 }

pub fn context_menu(view &HoverView) ?arc.Arc[MenuIdentity] {
	if view.menus.len == 0 { return none }
	return view.menus[0].identity.clone()
}

pub fn variable_menu(mut view HoverView, variable Variable, mut host Host) arc.Arc[MenuIdentity] {
	mut entries := [MenuEntry{ label: 'Copy Value', action: Action{ kind: .copy_value, text: variable.value.clone() } }]
	if expression := variable.evaluate_name {
		entries << MenuEntry{ label: 'Copy as Expression', action: Action{ kind: .copy_expression, text: expression.clone() } }
		entries << MenuEntry{ label: 'Add to Watch', action: Action{ kind: .add_watch, view: [view.identity.downgrade()], text: expression.clone(), log_if_expired: true } }
	}
	context := 'menu DebuggerHoverMenu'
	identity := host.create_menu(&entries, &context)
	host.select_toggled_or_first(identity.get().id)
	previous := host.focused()
	subscription := host.subscribe_menu_dismiss(MenuDismiss{ view: view.identity.downgrade(), menu: identity.clone(), previous_focus: previous })
	view.menu_subscription = [subscription]
	view.menus = [Menu{ identity: identity.clone(), entries: entries }]
	view.menu_position = host.mouse_position()
	host.focus_after_two_frames(identity.clone())
	host.notify()
	return identity
}

pub fn dismiss_menu(mut view HoverView, callback &MenuDismiss, mut host Host) {
	if !belongs_to(&callback.view, &view.identity) { return }
	if host.menu_contains_focused(callback.menu.get().id) {
		if previous := callback.previous_focus { host.focus(previous) }
	}
	view.menus = []Menu{}
	host.notify()
}

pub fn add_watch(mut view HoverView, expression string, mut host Host) {
	if project_id := active_project(&view) {
		if active := host.active_debug_session(project_id) {
			if active.session_id == view.session_id {
				view.operation_error = none
				host.schedule_watch(project_id, active.session_id, active.frame_id, expression, WatchRequest{ view: view.identity.downgrade() })
				return
			}
		}
	}
	view.operation_error = 'The debug session is no longer paused here'
	host.notify()
}

fn active_project(view &HoverView) ?u64 {
	if view.project.len == 0 { return none }
	project := view.project[0].upgrade() or { return none }
	return project.get().id
}

pub fn complete_watch(mut view HoverView, request &WatchRequest, failure ?string, mut host Host) {
	if !belongs_to(&request.view, &view.identity) {
		host.log_error('debugger hover is no longer available')
		return
	}
	view.operation_error = if message := failure {
		?string('Could not add watch: ${message}')
	} else {
		?string(none)
	}
	host.notify()
}

pub fn select_path(mut view HoverView, path []int, mut host Host) {
	view.selected_path = path
	host.notify()
}

pub fn select_next(mut view HoverView, mut host Host) { select_adjacent(mut view, 1, mut host) }

pub fn select_previous(mut view HoverView, mut host Host) {
	select_adjacent(mut view, -1, mut host)
}

fn select_adjacent(mut view HoverView, direction int, mut host Host) {
	paths := visible_paths(&view)
	mut found := -1
	for index, path in paths {
		if path == view.selected_path {
			found = index
			break
		}
	}
	if found < 0 {
		view.selected_path = []int{}
		host.notify()
		return
	}
	next := found + direction
	if next >= 0 && next < paths.len {
		view.selected_path = paths[next].clone()
		host.notify()
	}
}

pub fn expand_selected(mut view HoverView, mut host Host) {
	path := view.selected_path.clone()
	index := node_mut(&view, &path) or { return }
	if !view.nodes[index].has_children() { return }
	if !view.nodes[index].is_expanded {
		toggle_node(mut view, path, mut host)
		return
	}
	if view.nodes[index].children_state == .loaded && view.nodes[index].children.len > 0 {
		view.selected_path << 0
		host.notify()
	}
}

pub fn collapse_selected(mut view HoverView, mut host Host) {
	path := view.selected_path.clone()
	index := node_mut(&view, &path) or { return }
	if view.nodes[index].is_expanded {
		toggle_node(mut view, path, mut host)
		return
	}
	if view.selected_path.len > 0 {
		view.selected_path.pop()
		host.notify()
	}
}

pub fn selected_row_bounds(view &HoverView) ?Bounds {
	return read_bounds(&view.bounds, &view.selected_path)
}

pub fn activate(action &Action, mut view HoverView, mut host Host) {
	if action.kind in [.copy_value, .copy_expression] {
		host.write_clipboard(action.text.clone())
		return
	}
	if action.view.len > 0 && !belongs_to(&action.view[0], &view.identity) {
		if action.log_if_expired { host.log_error('debugger hover is no longer available') }
		return
	}
	match action.kind {
		.add_watch { add_watch(mut view, action.text.clone(), mut host) }
		.variable_menu {
			if action.variable.len > 0 {
				if action.prevent_mouse_default { host.prevent_default() }
				if action.stop_mouse_propagation { host.stop_propagation() }
				variable_menu(mut view, action.variable[0].clone(), mut host)
			}
		}
		.select { select_path(mut view, action.path.clone(), mut host) }
		.toggle {
			host.prevent_default()
			toggle_node(mut view, action.path.clone(), mut host)
		}
		.select_toggle {
			host.prevent_default()
			select_path(mut view, action.path.clone(), mut host)
			toggle_node(mut view, action.path.clone(), mut host)
		}
		else {}
	}
}

pub struct Colors {
pub:
	name      ?u32
	value     ?u32
	type_name ?u32
}

pub struct Theme {
pub:
	syntax            map[string]u32
	text              u32
	text_accent       u32
	text_muted        u32
	default_font_size f32
	rem_size          f32
	buffer_font       string
}

pub fn debugger_hover_variable_colors(theme &Theme) Colors {
	return Colors{ name: theme.syntax['variable'] or { theme.text }, value: theme.syntax['variable.special'] or { theme.text_accent }, type_name: theme.syntax['type'] or { theme.text_muted } }
}

pub fn debugger_hover_type_suffix(depth int, type_name ?string) ?string {
	if depth > 0 { return none }
	value := type_name or { return none }
	if value.len == 0 { return none }
	return ': ${value}'
}

pub struct Highlight {
pub:
	start int
	end   int
	color ?u32
}

pub struct Element {
pub:
	kind         string
	selector     string
	id           string
	text         string
	style        string
	color        ?u32
	tooltip      string
	aria_label   string
	padding_left f32
	selected     bool
	expanded     bool
	action       []Action
	right_action []Action
	bounds_cache []arc.Arc[BoundsStore]
	bounds_path  []int
	highlights   []Highlight
	children     []Element
	menu         []arc.Arc[MenuIdentity]
	position     Point
	margin       f32
	priority     int
}

fn row_action(view &HoverView, kind ActionKind, path &[]int) Action {
	return Action{ kind: kind, view: [view.identity.downgrade()], path: path.clone() }
}

fn variable_action(view &HoverView, variable &Variable, right_click bool) Action {
	return Action{ kind: .variable_menu, view: [view.identity.downgrade()], variable: [variable.clone()], prevent_mouse_default: right_click, stop_mouse_propagation: right_click }
}

pub fn render_header(view &HoverView) Element {
	root := &view.nodes[0].variable
	mut actions := [Element{ kind: 'IconButton', id: 'copy-debug-value', text: 'Copy', style: 'Square Small Muted', aria_label: 'Copy Value', tooltip: 'Copy Value', action: [Action{ kind: .copy_value, text: root.value.clone() }] }]
	if expression := root.evaluate_name {
		actions << Element{ kind: 'IconButton', id: 'watch-debug-value', text: 'Eye', style: 'Square Small Muted', aria_label: 'Add to Watch', tooltip: 'Add to Watch', action: [Action{ kind: .add_watch, view: [view.identity.downgrade()], text: expression.clone() }] }
	}
	actions << Element{ kind: 'IconButton', id: 'debug-value-actions', text: 'Ellipsis', style: 'Square Small Muted', aria_label: 'Value Actions', tooltip: 'Value Actions', action: [variable_action(view, root, false)] }
	return Element{
		kind:     'Row'
		style:    'full-width min-w-0 h-6 px-1 gap-1'
		children: [
			Element{ kind: 'Icon', text: 'Debug', style: 'Small Muted' },
			Element{ kind: 'Div', style: 'min-w-0 flex-1', children: [Element{ kind: 'Label', text: view.session_name.clone(), style: 'XSmall Muted single-line truncate' }] },
			Element{ kind: 'Row', style: 'ml-auto flex-none gap-1', children: actions },
		]
	}
}

pub fn render_status_row(message &string, depth int) Element {
	return Element{ kind: 'StatusRow', style: 'full-width min-h-5 pr-1 flex items-center text-ui-sm font-buffer', padding_left: f32(depth) * 14 + 18, children: [Element{ kind: 'Label', text: message.clone(), style: 'single-line truncate Muted' }] }
}

pub fn render_node(view &HoverView, index int, depth int, path &[]int, theme &Theme) Element {
	node := &view.nodes[index]
	variable := &node.variable
	selector := debugger_hover_row_selector(path)
	toggle := debugger_hover_toggle_selector(path)
	colors := debugger_hover_variable_colors(theme)
	if depth == 0 && !node.has_children() {
		text := '${variable.name} = ${variable.value}'
		return Element{
			kind:         'Scalar'
			selector:     selector.clone()
			style:        'full-width min-w-0 text-ui-sm font-buffer whitespace-normal'
			right_action: [variable_action(view, variable, true)]
			children:     [Element{
				kind:       'StyledText'
				selector:   '${selector}-value-container'
				style:      'full-width'
				text:       text.clone()
				highlights: [
					Highlight{ start: 0, end: variable.name.len, color: colors.name },
					Highlight{ start: variable.name.len, end: variable.name.len + 3, color: theme.text_muted },
					Highlight{ start: variable.name.len + 3, end: text.len, color: colors.value },
				]
			}]
		}
	}
	mut content := []Element{}
	if node.has_children() {
		content << Element{ kind: 'Disclosure', selector: toggle.clone(), id: toggle, style: 'stop-left-mousedown-propagation', expanded: node.is_expanded, action: [row_action(view, .toggle, path)] }
	} else {
		content << Element{ kind: 'Div', style: 'w-4 flex-none' }
	}
	mut variable_labels := [
		Element{ kind: 'Label', id: '${selector}-name', text: variable.name.clone(), tooltip: variable.name.clone(), style: 'flex-none single-line', color: colors.name },
		Element{
			kind:     'Row'
			selector: '${selector}-value-container'
			style:    'flex-none gap-0.5'
			children: [
				Element{ kind: 'Label', text: '=', style: 'single-line Muted' },
				Element{ kind: 'Label', id: '${selector}-value', text: variable.value.clone(), tooltip: variable.value.clone(), style: 'flex-none single-line Muted', color: colors.value },
			]
		},
	]
	if suffix := debugger_hover_type_suffix(depth, variable.type_name) {
		variable_labels << Element{ kind: 'Label', text: suffix, style: 'flex-none single-line Muted', color: colors.type_name }
	}
	content << Element{ kind: 'Row', style: 'flex-none gap-0.5 text-ui-sm font-buffer', children: variable_labels }
	return Element{
		kind:         'RowContainer'
		selector:     selector
		style:        if node.has_children() {
			'min-width(relative:1) flex-none rounded-sm cursor-pointer'
		} else {
			'min-width(relative:1) flex-none rounded-sm'
		}
		action:       [row_action(view, if node.has_children() {
			ActionKind.select_toggle
		} else {
			ActionKind.select
		}, path)]
		right_action: [variable_action(view, variable, true)]
		bounds_cache: [view.bounds.clone()]
		bounds_path:  path.clone()
		children:     [Element{ kind: 'Row', style: 'min-width(relative:1) min-h-5 items-center gap-1 rounded-sm px-1 hover:ghost-element-hover selected:ghost-element-selected', selected: view.selected_path == *path, padding_left: f32(depth) * 14, children: content }]
	}
}

pub fn render_entries(view &HoverView, index int, depth int, path &[]int, theme &Theme) []Element {
	mut out := []Element{}
	collect_entries(view, index, depth, path, theme, mut out)
	return out
}

fn collect_entries(view &HoverView, index int, depth int, path &[]int, theme &Theme, mut out []Element) {
	out << render_node(view, index, depth, path, theme)
	node := &view.nodes[index]
	if !node.is_expanded { return }
	match node.children_state {
		.loaded {
			for child_position, child in node.children {
				mut child_path := path.clone()
				child_path << child_position
				collect_entries(view, child, depth + 1, &child_path, theme, mut out)
			}
		}
		.loading {
			message := 'Loading…'
			out << render_status_row(&message, depth + 1)
		}
		.failed { out << render_status_row(&node.failure, depth + 1) }
		else {}
	}
}

pub fn content_width(view &HoverView, theme &Theme, host &Host) ?f32 {
	if !view.nodes[0].has_children() { return none }
	mut width := f32(0)
	paths := visible_paths(view)
	// Labels override the row's text size with their own default size.
	for path in paths {
		index := node_mut(view, &path) or { continue }
		variable := &view.nodes[index].variable
		suffix := debugger_hover_type_suffix(path.len, variable.type_name) or { '' }
		text := '${variable.name} = ${variable.value}${suffix}'
		clean := host.replace_control_characters(&text)
		candidate := host.shape_text_width(&clean, theme.default_font_size, &theme.buffer_font) + f32(path.len) * 14 + theme.rem_size * 3
		if candidate > width { width = candidate }
	}
	return width
}

pub fn render(view &HoverView, theme &Theme) Element {
	clear_bounds(&view.bounds)
	mut rows := render_entries(view, 0, 0, &[]int{}, theme)
	if view.menus.len > 0 {
		rows << Element{ kind: 'DeferredMenu', menu: [view.menus[0].identity.clone()], position: view.menu_position, margin: 8, priority: 3 }
	}
	// The editor draws hover popovers at priority 2.
	if failure := view.operation_error { rows << render_status_row(&failure, 0) }
	return Element{ kind: 'Column', id: 'debugger-hover-view', style: 'full-width flex-none gap-0', children: rows }
}

fn path_key(path &[]int) string {
	mut parts := []string{}
	for index in path { parts << (*index).str() }
	return parts.join('-')
}

pub fn debugger_hover_row_selector(path &[]int) string {
	return if path.len == 0 {
		'debugger-hover-node-root'
	} else {
		'debugger-hover-node-${path_key(path)}'
	}
}

pub fn debugger_hover_toggle_selector(path &[]int) string {
	return if path.len == 0 {
		'debugger-hover-toggle-root'
	} else {
		'debugger-hover-toggle-${path_key(path)}'
	}
}
