// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub enum ActionKind {
	foreign
	toggle_marks_view
	toggle_registers_view
	push_helix_surround_add
	push_helix_surround_replace
	push_helix_surround_delete
	temporary_normal
	normal_before
	toggle_vim_mode
	toggle_helix_mode
	menu_select_next
	menu_select_previous
	toggle_project_panel_focus
	number
	open_default_keymap
	reset_pane_sizes
	maximize_pane
	resize_pane_right
	resize_pane_left
	resize_pane_up
	resize_pane_down
	search_submit
	go_to_tab
	go_to_previous_tab
	switch_to_normal_mode
	switch_to_insert_mode
	switch_to_replace_mode
	switch_to_visual_mode
	switch_to_visual_line_mode
	switch_to_visual_block_mode
	switch_to_helix_normal_mode
	push_forced_motion
	push_object
	push_find_forward
	push_find_backward
	push_sneak
	push_sneak_backward
	push_add_surrounds
	push_change_surrounds
	push_jump
	push_digraph
	push_literal
	push_change
	push_delete
	push_yank
	push_replace
	push_delete_surrounds
	push_mark
	push_indent
	push_outdent
	push_auto_indent
	push_rewrap
	push_shell_command
	push_lowercase
	push_uppercase
	push_opposite_case
	push_rot13
	push_rot47
	push_register
	push_record_register
	push_replay_register
	push_replace_with_register
	exchange
	clear_exchange
	push_toggle_comments
	push_toggle_block_comments
	clear_operators
	tab
	enter
	accept_edit_prediction
	push_helix_match
	push_helix_next
	push_helix_previous
	paste
	insert_from_above
	insert_from_below
}

pub struct Action implements Owned, IClone, Drop {
pub mut:
	kind       ActionKind
	name       string
	number     u64
	around     bool
	before     bool
	after      bool
	multiline  bool
	first_char ?rune
	target     []ObjectTarget
	line       bool
	prefix     ?string
	payload    string
	native     []Handle
}

@[markused]
pub fn (mut action Action) drop() {
	action.name = ''
	action.target = []ObjectTarget{}
	action.prefix = none
	action.payload = ''
	for i in 0 .. action.native.len { action.native[i].drop() }
	action.native = []Handle{}
}

pub enum RequestKind {
	register_globals
	observe_new_editors
	observe_new_workspaces
	register_workspace_action
	register_action
	observe_keystrokes
	subscribe_editor
	observe_settings
	install_addon
	remove_addon
	register_sibling_module
	workspace_for_window
	focused_pane
	active_pane
	pane_active_editor
	editor_addon
	pane_contains_focus
	search_bar_open
	update_settings_file
	dispatch_action
	propagate
	stop_propagation
	open_bundled_keymap
	reset_pane_sizes
	pane_size
	font_metrics
	resize_pane
	tab_info
	set_cursor
	set_clip
	set_collapse_matches
	set_input_enabled
	set_expects_character_input
	set_autoindent
	set_cursor_offset
	set_line_mode
	set_hide_predictions
	set_relative_lines
	clear_selection_drag
	refresh_selection_anchors
	group_until_transaction
	begin_selection_change
	end_selection_change
	select_anchor_ranges
	select_anchors
	select_display
	set_pending_anchor
	clear_navigation_overlays
	set_navigation_overlays
	accept_edit_prediction
	paste
	do_paste
	focused_event
	defer_vm
	cancel_running_command
	create_visual_marks
	visual_block_motion_identity
	store_visual_marks
	search_submit
	exchange_visual
	clear_exchange
	paste_replace
	vim_paste
	motion
	normal_replace
	visual_replace
	helix_replace
	insert_digraph
	handle_literal_input
	handle_literal_keystroke
	add_surrounds
	change_surrounds
	delete_surrounds
	helix_surround_add
	helix_surround_replace
	helix_surround_delete
	create_mark
	record_register
	replay_register
	read_register
	jump
	multi_replace
	push_to_change_list
	set_mark
	observe_insertion
	stop_replayer
	dismiss_menus_and_popups
	insert_characters
	repeat_insert
}

pub enum Axis {
	horizontal
	vertical
}

pub enum DeferredKind {
	push_count_digit
	search_submit
	focused
	refresh_selection_anchors
}

pub struct Request implements Owned, IClone, Drop {
pub mut:
	kind                   RequestKind
	target_id              u64
	vim_id                 u64
	window_id              u64
	name                   string
	text                   string
	flag                   bool
	flag2                  bool
	optional_flag          ?bool
	mode                   Mode
	count                  u64
	transaction            ?u64
	axis                   Axis
	amount                 f32
	action                 Action
	action_kind            ActionKind
	actions                []ActionKind
	workspace_bindings     []WorkspaceBinding
	mode_edit              ?ModeSettingsEdit
	editor_registration    fn (&Handle, bool, mut Globals, &Host) !SettingsRegistration = register
	workspace_registration fn (&Handle, &Host) ! = register_workspace
	keystroke              ?KeystrokeEvent
	bindings               []ActionBinding
	listeners              []WeakVim
	observers              []SettingsObserver
	vims                   []SharedVim
	insertions             []CharacterInsertion
	selections             []Selection
	anchor_selections      []AnchorSelection
	ranges                 []AnchorRange
	anchors                []Anchor
	pending                ?AnchorSelection
	overlays               []NavigationOverlay
	motion                 Motion
	first_char             rune
	second_char            rune
	object_target          []ObjectTarget
	surround_target        []SurroundTarget
	bracket_anchors        []AnchorPair
	clipboard_selections   ?[]string
	utf16_range            ?SignedRange
	deferred               []DeferredBinding
}

@[markused]
pub fn (mut r Request) drop() {
	r.name = ''
	r.text = ''
	r.action.drop()
	r.workspace_bindings = []WorkspaceBinding{}
	r.keystroke = none
	r.actions = []ActionKind{}
	r.bindings = []ActionBinding{}
	r.listeners = []WeakVim{}
	r.observers = []SettingsObserver{}
	r.vims = []SharedVim{}
	r.insertions = []CharacterInsertion{}
	r.selections = []Selection{}
	r.anchor_selections = []AnchorSelection{}
	r.ranges = []AnchorRange{}
	r.anchors = []Anchor{}
	r.pending = none
	r.overlays = []NavigationOverlay{}
	r.object_target = []ObjectTarget{}
	r.surround_target = []SurroundTarget{}
	r.bracket_anchors = []AnchorPair{}
	r.clipboard_selections = none
	r.deferred = []DeferredBinding{}
}

pub struct Reply implements Owned, IClone, Drop {
pub mut:
	applied       bool
	handles       []Handle
	vims          []SharedVim
	flag          bool
	id            u64
	width         f32
	height        f32
	font_size     f32
	line_height   f32
	advance_width ?f32
	active_index  u64
	item_count    u64
	vim_mode      ?bool
	helix_mode    ?bool
	registers     []RegisterData
}

@[markused]
pub fn (mut r Reply) drop() {
	for i in 0 .. r.handles.len { r.handles[i].drop() }
	r.handles = []Handle{}
	for i in 0 .. r.vims.len { r.vims[i].drop() }
	r.vims = []SharedVim{}
	r.registers = []RegisterData{}
}

pub struct Host implements Owned, IClone, Drop {
pub:
	runtime         Handle
	window_id       u64
	editor          fn (&NativeResource, &Request) !Reply                       = missing_editor
	snapshot        fn (&NativeResource, u64) !Snapshot                         = missing_snapshot
	point           fn (&NativeResource, &Snapshot, &PointQuery) !PointReply    = missing_point
	sibling         fn (&NativeResource, mut Vim, mut Globals, &Request) !Reply = missing_sibling
	allocate_vim_id fn (&NativeResource) !u64 = missing_id
	notify          fn (u64)                  = no_notify
	log             fn (&string)              = default_log
}

fn missing_editor(_ &NativeResource, request &Request) !Reply {
	return error('vimcore: editor/GPUI adapter unavailable for ${request.kind}')
}

fn missing_snapshot(_ &NativeResource, _ u64) !Snapshot {
	return error('vimcore: editor snapshot adapter unavailable')
}

fn missing_point(_ &NativeResource, _ &Snapshot, query &PointQuery) !PointReply {
	return error('vimcore: editor/movement adapter unavailable for ${query.operation}')
}

fn missing_sibling(_ &NativeResource, mut _ Vim, mut _ Globals, request &Request) !Reply {
	return error('vimcore: sibling Vim adapter unavailable for ${request.kind}')
}

fn missing_id(_ &NativeResource) !u64 {
	return error('vimcore: GPUI entity ID allocator unavailable')
}

fn no_notify(_ u64) {}

fn default_log(text &string) { eprintln(*text) }

pub fn host(runtime Handle) Host { return Host{ runtime: runtime } }

@[markused]
pub fn (mut host Host) drop() { host.runtime.drop() }

fn (h &Host) call(request Request) !Reply {
	mut owned := request
	defer { owned.drop() }
	return h.editor(h.runtime.resource(), &owned)!
}

fn (h &Host) query(snapshot &Snapshot, query PointQuery) !PointReply {
	return h.point(h.runtime.resource(), snapshot, &query)!
}

fn (mut vim Vim) sibling(mut globals Globals, request Request, host &Host) !Reply {
	mut owned := request
	defer { owned.drop() }
	return host.sibling(host.runtime.resource(), mut vim, mut globals, &owned)!
}

fn (mut vim Vim) call_editor(request Request, host &Host) !Reply {
	mut owned := request
	defer { owned.drop() }
	mut editor := vim.editor() or { return Reply{} }
	defer { editor.drop() }
	owned.target_id = editor.id()
	mut reply := host.editor(host.runtime.resource(), &owned)!
	reply.applied = true
	return reply
}

fn (h &Host) editor_call(editor &Handle, request Request) !Reply {
	mut owned := request
	defer { owned.drop() }
	owned.target_id = editor.id()
	return h.editor(h.runtime.resource(), &owned)!
}

fn (mut vim Vim) defer_action(kind DeferredKind, number u64, preserve bool, host &Host) ! {
	host.call_void(Request{ kind: .defer_vm, vim_id: vim.id, deferred: [DeferredBinding{ vim: vim.weak_self_clone()!, kind: kind, number: number, preserve: preserve }] })!
}

pub struct Keystroke implements IClone {
pub:
	key             string
	control         bool
	alt             bool
	platform        bool
	function        bool
	shift           bool
	ime_in_progress bool
}

pub struct KeystrokeEvent implements IClone {
pub:
	action             ?Action
	keystroke          Keystroke
	pending_keystrokes bool
}

pub enum EditorEventKind {
	focused
	blurred
	selections_changed
	input_ignored
	input_handled
	transaction_begun
	transaction_undone
	edited
	focused_in
	cursor_shape_changed
	pushed_to_nav_history
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind          EditorEventKind
	local         bool
	text          string
	utf16_range   ?SignedRange
	transaction   u64
	anchor        Anchor
	is_deactivate bool
}

// Every ignored native result still owns its payload. Bind and destroy it
// explicitly; discarded Result<Reply> expressions do not run Drop in current V.
fn (h &Host) call_void(request Request) ! {
	mut reply := h.call(request)!
	defer { reply.drop() }
}

fn (h &Host) editor_call_void(editor &Handle, request Request) ! {
	mut reply := h.editor_call(editor, request)!
	defer { reply.drop() }
}

fn (mut vim Vim) call_editor_void(request Request, host &Host) ! {
	mut reply := vim.call_editor(request, host)!
	defer { reply.drop() }
}

fn (mut vim Vim) sibling_void(mut globals Globals, request Request, host &Host) ! {
	mut reply := vim.sibling(mut globals, request, host)!
	defer { reply.drop() }
}
