// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/command.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vimcommand

import sync.arc

pub enum PositionKind {
	line
	mark
	last_line
	current_line
}

pub struct Position {
pub:
	kind   PositionKind
	row    u32
	name   rune
	offset i32
}

pub struct CommandRange {
pub:
	start Position
	end   ?Position
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub enum Bias {
	left
	right
}

pub struct Anchor {
pub:
	offset   int
	bias     Bias
	revision u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct Selection {
pub:
	start    Point
	end      Point
	reversed bool
	id       u64
}

pub enum Mode {
	normal
	insert
	replace
	visual
}

pub enum SaveIntent {
	save
	overwrite
	close
	skip
	save_all
}

pub enum OptionKind {
	wrap
	number
	relative_number
	ignore_case
	gdefault
}

pub struct VimOption {
pub:
	kind    OptionKind
	enabled bool
}

pub enum ActionKind {
	external
	set_options
	save
	split
	edit
	read
	normal
	delete_marks
	delete_all_marks
	visual_command
	shell_command
	count_command
	argument_required
	goto_line
	yank
	with_range
	with_count
	matching_lines
	shell_exec
	find
	replace
	no_action
}

// An action owns a flattened chain. Wrapper nodes precede their enclosed action;
// this keeps nested Box<dyn Action> cloning and consumption explicit in V.
pub struct ActionNode implements IClone {
pub mut:
	kind              ActionKind
	name              string
	text              string
	secondary         string
	range             ?CommandRange
	save_intent       ?SaveIntent
	options           []VimOption
	override_rows     []u32
	has_override      bool
	count             u32
	number            ?u64
	flag              bool
	backwards         bool
	restore_selection bool
	close_pinned      bool
}

pub struct Action implements Owned, IClone {
pub mut:
	nodes []ActionNode
}

pub struct ActionResult implements Owned {
pub mut:
	values []Action
}

pub struct WrappedAction implements Owned {
pub:
	action Action
}

pub fn wrapped_action_eq(a &WrappedAction, b &WrappedAction) bool {
	return a.action.nodes == b.action.nodes
}

pub fn wrapped_action_clone(a &WrappedAction) WrappedAction {
	return WrappedAction{ action: a.action.clone() }
}

pub fn wrapped_action_deref(a &WrappedAction) Action { return a.action.clone() }

pub fn action(kind ActionKind) Action { return Action{ nodes: [ActionNode{ kind: kind }] } }

pub fn external_action(name string) Action {
	return Action{ nodes: [ActionNode{ kind: .external, name: name }] }
}

pub fn node_action(node ActionNode) Action { return Action{ nodes: [node] } }

pub fn action_kind(value &Action) ActionKind {
	return if value.nodes.len == 0 { .no_action } else { value.nodes[0].kind }
}

pub fn inner_action(value &Action) Action {
	mut nodes := []ActionNode{}
	for i in 1 .. value.nodes.len { nodes << value.nodes[i].clone() }
	return Action{ nodes: nodes }
}

pub fn prepend_action(node ActionNode, value Action) Action {
	mut nodes := [node]
	for item in value.nodes { nodes << item.clone() }
	return Action{ nodes: nodes }
}

pub fn one_action(value Action) ActionResult { return ActionResult{ values: [value] } }

pub fn no_action() ActionResult { return ActionResult{} }

pub enum ArgumentHandler {
	none
	save
	edit
	read
	split_horizontal
	split_vertical
	normal
	reflow
	marks
}

pub enum RangeHandler {
	none
	save
	read
	normal
	select_range
	act_on_range
	count
	yank
}

pub struct Command implements Owned, IClone {
pub mut:
	prefix           string
	suffix           string
	actions          []Action
	action_name      string
	bang_actions     []Action
	argument_handler ArgumentHandler
	range_handler    RangeHandler
	default_range    ?CommandRange
	has_filename     bool
}

pub struct Commands implements Owned {
pub mut:
	values []Command
}

pub struct ParsedQuery implements Owned {
pub:
	args      string
	has_bang  bool
	has_space bool
}

pub struct ParsedQueryResult implements Owned {
pub mut:
	values []ParsedQuery
}

pub struct ParsedRange implements Owned {
pub:
	range ?CommandRange
	query string
}

pub struct MatchParse implements Owned {
pub:
	remaining string
	range     CommandRange
	search    string
	invert    bool
}

pub struct MatchParseResult implements Owned {
pub mut:
	values []MatchParse
}

pub struct InterceptItem implements Owned, IClone {
pub:
	text      string
	action    Action
	positions []int
}

pub struct InterceptResult implements Owned, IClone {
pub mut:
	items     []InterceptItem
	exclusive bool
}

pub struct Strings implements Owned {
pub mut:
	values []string
}

pub struct Points implements Owned {
pub mut:
	values []Point
}

pub struct Anchors implements Owned {
pub mut:
	values []Anchor
}

pub struct Rows implements Owned {
pub mut:
	values []u32
}

struct NativeResource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut r NativeResource) drop() { release_resource(mut r) }

fn release_resource(mut r NativeResource) { r.release(r.id) }

pub struct Lease implements Owned, IClone {
	owner arc.Arc[NativeResource]
pub:
	id u64
}

pub struct WeakLease implements Owned, IClone {
	owner arc.Weak[NativeResource]
pub:
	id u64
}

pub fn new_lease(id u64, release fn (u64)) Lease {
	$if !ownership ? {
		$compile_error('vimcommand requires V -ownership')
	}
	return Lease{ id: id, owner: arc.new(NativeResource{ id: id, release: release }) }
}

pub fn lease_count(lease &Lease) u64 { return lease.owner.strong_count() }

pub fn downgrade_lease(lease &Lease) WeakLease {
	return WeakLease{ id: lease.id, owner: lease.owner.downgrade() }
}

pub struct Leases implements Owned {
pub:
	values []Lease
}

pub fn upgrade_lease(weak &WeakLease) Leases {
	if owner := weak.owner.upgrade() {
		return Leases{ values: [Lease{ id: weak.id, owner: owner }] }
	}
	return Leases{}
}

pub enum PollState {
	pending
	ready
	cancelled
	failed
}

pub enum NativeKind {
	register_actions
	prompt
	palette
	save_active
	save_as
	write_file
	split_path
	open_path
	load_file
	send_keystrokes
	parse_keystroke
	dispatch
	notify
	log
	set_option
	copy_ranges
	delete_mark
	list_directory
	fuzzy_matches
	regex_compile
	regex_match
	show_search
	search
	task_control
	exec_in_shell
	spawn_process
	pipe_stdin
	write_stdin
	flush_stdin
	process_output
	spawn_terminal
	stop_recording
	switch_mode
	motion_range
	object_range
	relative_path
	entry_exists
	resolve_anchor
}

pub struct NativeRequest implements Owned {
pub:
	kind        NativeKind
	target      u64
	text        string
	detail      string
	paths       []string
	options     []string
	action      Action
	range       AnchorRange
	point       Point
	count       u64
	flag        bool
	second_flag bool
	third_flag  bool
	save_intent ?SaveIntent
	bytes       []u8
	terminal    []TerminalSpawn
	leases      []Lease
}

pub struct DirectoryEntry implements IClone {
pub:
	path   string
	is_dir bool
}

pub struct FuzzyMatch implements IClone {
pub:
	text         string
	positions    []int
	score        f64
	candidate_id int
}

pub struct TextEdit implements Owned, IClone {
pub:
	range AnchorRange
	text  string
}

pub struct NativeReply implements Owned, IClone {
pub:
	debug_text     string
	edits          []TextEdit
	state          PollState = .ready
	accepted       bool
	number         ?int
	text           string
	bytes          []u8
	stderr         []u8
	directories    []DirectoryEntry
	matches        []FuzzyMatch
	leases         []Lease
	points         []Point
	mode           ?Mode
	editor_text    []string
	selections     []Selection
	has_selections bool
}

pub struct Resolver implements IClone {
pub:
	owners      []Lease
	context_id  u64
	build       fn (u64, &string) !ActionResult               = missing_build_action
	replacement fn (u64, &string, CommandRange) !ActionResult = missing_replacement
}

pub struct Host implements Owned, IClone {
pub:
	owners     []Lease
	context_id u64
	request    fn (u64, NativeRequest) !NativeReply = missing_request
	poll       fn (u64, u64) !NativeReply           = missing_poll
	resolver   Resolver
}

fn missing_request(_ u64, request NativeRequest) !NativeReply {
	return error('missing native command adapter for ${request.kind}')
}

fn missing_poll(_ u64, _ u64) !NativeReply {
	return error('missing native command task poll adapter')
}

fn missing_build_action(_ u64, name &string) !ActionResult {
	return error('missing App.build_action adapter for ${*name}')
}

fn missing_replacement(_ u64, _ &string, _ CommandRange) !ActionResult {
	return error('missing Vim Replacement.parse adapter')
}

fn discard_reply(reply NativeReply) { _ = reply.accepted }

pub fn consume_action(value Action) { _ = value.nodes.len }

pub fn consume_lease(value Lease) { _ = value.id }

pub fn consume_command(value Command) { _ = value.prefix.len }

pub fn consume_vim(value Vim) { _ = value.mode }
