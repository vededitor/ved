// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

import sync
import sync.arc

pub const medium_spacing_size = f32(12.0)
pub const gutter_width = f32(19.0)
pub const code_block_inset = medium_spacing_size
pub const control_size = f32(20.0)
pub const notebook_extension = 'ipynb'

// Whether the notebook is in command mode (navigating cells) or edit mode (editing a cell).
pub enum NotebookMode {
	command
	edit
}

pub enum SelectionMode {
	select_only
	select_and_move
}

pub enum CellKind {
	code
	markdown
	raw
}

pub enum CellPosition {
	first
	last
	middle
}

pub enum MovementDirection {
	start
	end
}

pub enum EntityKind {
	project
	languages
	language
	notebook
	editor
	cell
	focus
	list
	picker
	filesystem
	buffer
	task
	subscription
	json_value
	kernel
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

pub struct Handle implements IClone {
pub:
	kind  EntityKind
	id    u64
	owner arc.Arc[NativeResource]
}

pub fn native_handle(kind EntityKind, id u64, resource NativeResource) Handle {
	return Handle{ kind: kind, id: id, owner: arc.new(resource) }
}

pub fn (handle &'a Handle) resource['a]() &'a NativeResource { return handle.owner.get() }

pub fn (handle &Handle) downgrade() WeakHandle {
	return WeakHandle{ kind: handle.kind, id: handle.id, owner: handle.owner.downgrade() }
}

pub struct WeakHandle implements IClone {
pub:
	kind  EntityKind
	id    u64
	owner arc.Weak[NativeResource]
}

pub fn (weak &WeakHandle) upgrade() ?Handle {
	if owner := weak.owner.upgrade() { return Handle{ kind: weak.kind, id: weak.id, owner: owner } }
	return none
}

struct Gate implements Drop {
mut:
	mutex &sync.Mutex
}

fn new_gate() Gate { return Gate{ mutex: sync.new_mutex() } }

fn (mut gate Gate) drop() {
	gate.mutex.destroy()
	unsafe { free(gate.mutex) }
}

pub struct OptionalHandle implements IClone {
	value ?Handle
}

pub fn optional_handle(value ?Handle) OptionalHandle { return OptionalHandle{ value: value } }

pub fn (optional &OptionalHandle) get_clone() ?Handle {
	if value := optional.value { return value.clone() }
	return none
}

pub struct OptionalText implements IClone {
pub:
	found bool
	text  string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct ProjectInfo implements IClone {
pub:
	languages  Handle
	filesystem Handle
}

// nbformat owns the schema. Unknown fields remain in the lossless JSON payload.
pub struct LanguageInfo implements IClone {
pub:
	found bool
	name  string
	json  string
}

pub struct KernelMetadata implements IClone {
pub:
	found        bool
	name         string
	display_name string
	language     OptionalText
	json         string
}

pub struct Metadata implements IClone {
pub mut:
	language_info LanguageInfo
	kernelspec    KernelMetadata
	extra_json    string = '{}'
}

pub struct CellData implements IClone {
pub:
	id            string
	kind          CellKind
	source        string
	metadata_json string = '{}'
	json          string
}

pub struct NotebookData implements IClone {
pub mut:
	nbformat       int = 4
	nbformat_minor int = 5
	metadata       Metadata
	cells          []CellData
}

pub enum NotebookFormat {
	v4
	v4_quirks
	legacy
	v3
	unsupported
}

pub struct ParsedNotebook implements IClone {
pub:
	kind        NotebookFormat
	notebook    NotebookData
	quirks      []string
	opaque_json string
}

pub struct Cell implements IClone {
	editor ?Handle
pub:
	kind   CellKind
	id     string
	entity Handle
}

pub fn new_cell(kind CellKind, id string, entity Handle, editor ?Handle) Cell {
	return Cell{ kind: kind, id: id, entity: entity, editor: editor }
}

pub fn (cell &Cell) editor_clone() ?Handle {
	if editor := cell.editor { return editor.clone() }
	return none
}

pub struct CellSnapshot implements IClone {
pub mut:
	dirty          bool
	editing        bool
	has_outputs    bool
	singleton      bool
	buffer_version u64
	text           string
}

pub struct CursorSnapshot implements IClone {
pub:
	selection_rows []u32
	max_row        u32
}

pub struct LoadCell implements IClone {
pub:
	cell          CellData
	languages     Handle
	language_task Handle
	is_new        bool
}

pub enum KernelSpecificationKind {
	jupyter
	python_environment
	jupyter_server
	ssh_remote
	wsl_remote
}

pub struct KernelSpecification implements IClone {
pub:
	kind         KernelSpecificationKind
	name         string
	display_name string
	language     string
	argv         []string
	path         string
	opaque_json  string
}

pub struct OptionalKernelSpecification implements IClone {
	value ?KernelSpecification
}

pub fn optional_kernel_specification(value ?KernelSpecification) OptionalKernelSpecification {
	return OptionalKernelSpecification{ value: value }
}

pub fn (optional &OptionalKernelSpecification) get_clone() ?KernelSpecification {
	if value := optional.value { return value.clone() }
	return none
}

pub enum KernelKind {
	running
	starting
	errored_launch
	shutting_down
	shutdown
	restarting
}

pub enum KernelStatus {
	idle
	busy
	starting
	error
	shutting_down
	shutdown
	restarting
}

pub fn (status KernelStatus) display() string {
	return match status {
		.idle { 'Idle' }
		.busy { 'Busy' }
		.starting { 'Starting' }
		.error { 'Error' }
		.shutting_down { 'Shutting Down' }
		.shutdown { 'Shutdown' }
		.restarting { 'Restarting' }
	}
}

struct Kernel implements IClone {
	running    ?Handle
	starting   ?Handle
	kind       KernelKind = .shutdown
	error_text string
}

fn (kernel &Kernel) running_clone() ?Handle {
	if value := kernel.running { return value.clone() }
	return none
}

pub struct LaunchKernel implements IClone {
pub:
	specification     KernelSpecification
	entity_id         u64
	working_directory string
	filesystem        Handle
	project           Handle
	view              NotebookEditor
}

pub enum MessageKind {
	other
	status
	kernel_info_reply
	execute_request
	interrupt_request
}

pub struct Message implements IClone {
pub:
	kind               MessageKind
	msg_id             string
	parent_id          OptionalText
	execution_state    string
	language_info_json string
	payload_json       string
}

pub struct NotebookItem implements IClone {
	inner arc.Arc[ItemCore]
}

struct ItemCore {
	gate      Gate
	languages Handle
	entity    Handle
mut:
	path     ProjectPath
	notebook NotebookData
	id       u64
}

pub fn new_notebook_item(path ProjectPath, languages Handle, notebook NotebookData, id u64, entity Handle) NotebookItem {
	return NotebookItem{ inner: arc.new(ItemCore{ gate: new_gate(), path: path, languages: languages, notebook: notebook, id: id, entity: entity }) }
}

pub fn (item &'a NotebookItem) entity['a]() &'a Handle { return &item.inner.get().entity }

pub fn (item &NotebookItem) notebook() NotebookData {
	core := item.inner.get()
	core.gate.mutex.lock()
	value := core.notebook.clone()
	core.gate.mutex.unlock()
	return value
}

pub fn (item &NotebookItem) entry_id() ?u64 {
	core := item.inner.get()
	core.gate.mutex.lock()
	id := core.id
	core.gate.mutex.unlock()
	return id
}

pub fn (item &NotebookItem) project_path() ?ProjectPath {
	core := item.inner.get()
	core.gate.mutex.lock()
	path := core.path.clone()
	core.gate.mutex.unlock()
	return path
}

pub fn (item &NotebookItem) path() ProjectPath {
	core := item.inner.get()
	core.gate.mutex.lock()
	path := core.path.clone()
	core.gate.mutex.unlock()
	return path
}

pub fn (item &NotebookItem) is_dirty() bool { return false }

pub fn (item &NotebookItem) language_name() OptionalText {
	notebook := item.notebook()
	if notebook.metadata.language_info.found {
		return OptionalText{ found: true, text: notebook.metadata.language_info.name.clone() }
	}
	if notebook.metadata.kernelspec.found && notebook.metadata.kernelspec.language.found {
		return notebook.metadata.kernelspec.language.clone()
	}
	return OptionalText{}
}

fn (item &NotebookItem) set_path(path ProjectPath, entry_id ?u64) {
	mut core := unsafe { item.inner.get() }
	core.gate.mutex.lock()
	core.path = path
	if id := entry_id { core.id = id }
	core.gate.mutex.unlock()
}

fn (item &NotebookItem) set_kernel_metadata(metadata KernelMetadata) {
	mut core := unsafe { item.inner.get() }
	core.gate.mutex.lock()
	core.notebook.metadata.kernelspec = metadata
	core.gate.mutex.unlock()
}

fn (item &NotebookItem) set_language_info(info LanguageInfo) {
	mut core := unsafe { item.inner.get() }
	core.gate.mutex.lock()
	core.notebook.metadata.language_info = info
	core.gate.mutex.unlock()
}

pub struct NotebookEditor implements IClone {
	inner arc.Arc[EditorCore]
}

pub struct WeakNotebookEditor implements IClone {
	inner arc.Weak[EditorCore]
}

struct EditorCore {
	gate        Gate
	host        Host
	entity      Handle
	project     Handle
	languages   Handle
	worktree_id u64
	focus       Handle
	picker      Handle
	item        NotebookItem
mut:
	state EditorState
}

struct EditorState implements IClone {
mut:
	language_task      Handle
	remote_id          ?u64
	list               Handle
	mode               NotebookMode
	selected           uint
	order              []string
	original_order     []string
	cells              map[string]Cell
	kernel             Kernel
	specification      OptionalKernelSpecification
	execution_requests map[string]string
}

pub fn (editor &NotebookEditor) downgrade() WeakNotebookEditor {
	return WeakNotebookEditor{ inner: editor.inner.downgrade() }
}

pub fn (weak &WeakNotebookEditor) upgrade() ?NotebookEditor {
	if inner := weak.inner.upgrade() { return NotebookEditor{ inner: inner } }
	return none
}

pub fn (editor &'a NotebookEditor) project['a]() &'a Handle { return &editor.inner.get().project }

pub fn (editor &'a NotebookEditor) entity['a]() &'a Handle { return &editor.inner.get().entity }

pub fn (editor &NotebookEditor) focus_handle() Handle { return editor.inner.get().focus.clone() }

pub fn (editor &NotebookEditor) notebook_item() NotebookItem {
	return editor.inner.get().item.clone()
}

pub fn (editor &NotebookEditor) strong_count() uint { return editor.inner.strong_count() }

fn (editor &'a NotebookEditor) host['a]() &'a Host { return &editor.inner.get().host }

fn (editor &NotebookEditor) state() EditorState {
	core := editor.inner.get()
	core.gate.mutex.lock()
	state := core.state.clone()
	core.gate.mutex.unlock()
	return state
}

pub fn (editor &NotebookEditor) cell_order() []string {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.order.clone()
	core.gate.mutex.unlock()
	return value
}

pub fn (editor &NotebookEditor) mode() NotebookMode {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.mode
	core.gate.mutex.unlock()
	return value
}

pub fn (editor &NotebookEditor) selected_index() uint {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.selected
	core.gate.mutex.unlock()
	return value
}

pub fn (editor &NotebookEditor) cell_count() uint {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := uint(core.state.cells.len)
	core.gate.mutex.unlock()
	return value
}

pub fn (editor &NotebookEditor) cell_by_id(id &string) ?Cell {
	core := editor.inner.get()
	core.gate.mutex.lock()
	if *id in core.state.cells {
		value := core.state.cells[*id].clone()
		core.gate.mutex.unlock()
		return value
	}
	core.gate.mutex.unlock()
	return none
}

fn (editor &NotebookEditor) cells() []Cell {
	core := editor.inner.get()
	core.gate.mutex.lock()
	keys := core.state.cells.keys()
	mut cells := []Cell{cap: keys.len}
	for index in 0 .. keys.len { cells << core.state.cells[keys[index]].clone() }
	core.gate.mutex.unlock()
	return cells
}

fn (editor &NotebookEditor) set_mode(mode NotebookMode) {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.mode = mode
	core.gate.mutex.unlock()
}

fn (editor &NotebookEditor) set_kernel(kernel Kernel) {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.kernel = kernel
	core.gate.mutex.unlock()
}

fn (editor &NotebookEditor) kernel() Kernel {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.kernel.clone()
	core.gate.mutex.unlock()
	return value
}

fn (editor &NotebookEditor) list() Handle {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.list.clone()
	core.gate.mutex.unlock()
	return value
}

pub fn (editor &NotebookEditor) kernel_specification() OptionalKernelSpecification {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.specification.clone()
	core.gate.mutex.unlock()
	return value
}

pub enum NativeAction {
	register_project_item
	detach_task
	detach_and_log
	notify
	emit_item
	focus
	list_splice
	list_reveal
	set_cell_language
	did_save_cell
	set_editing
	notify_cell
	run_markdown
	reparse_markdown
	clear_cell_outputs
	show_kernel_error
	start_execution
	move_cell_cursor
	render_cell
	set_buffer_text
	save_buffer
	save_buffer_as
	force_shutdown
	set_execution_state
	set_kernel_info
	handle_cell_message
	toggle_kernel_picker
	dispatch_action
	print
}

pub struct Command implements IClone {
	target    ?Handle
	secondary ?Handle
	language  ?Handle
pub:
	action    NativeAction
	text      string
	index     uint
	end       uint
	inserted  uint
	flag      bool
	version   u64
	direction MovementDirection
	position  CellPosition
	path      ProjectPath
	message   Message
	ui_action Action
}

pub fn (command &Command) target_clone() ?Handle {
	if value := command.target { return value.clone() }
	return none
}

pub fn (command &Command) secondary_clone() ?Handle {
	if value := command.secondary { return value.clone() }
	return none
}

pub fn (command &Command) language_clone() ?Handle {
	if value := command.language { return value.clone() }
	return none
}

pub enum ListenerKind {
	code_cell
	markdown_cell
	editor_focus
	item_changed
}

pub struct Listener implements IClone {
pub:
	kind    ListenerKind
	view    WeakNotebookEditor
	cell_id string
}

pub enum EventKind {
	run
	focused_in
	editor_focused
	finished_editing
	item_changed
	other
}

pub struct CellEvent implements IClone {
pub:
	kind    EventKind
	cell_id string
}

pub struct Subscription implements IClone {
pub:
	target   Handle
	listener Listener
}

pub struct Flags implements Copy {
pub:
	notebook_enabled            bool
	valid_local_dev_environment bool
}

pub struct FlagObserver implements IClone {
pub:
	host Host
}

pub struct SaveDestination implements IClone {
pub:
	new_path bool
	path     ProjectPath
}

pub enum Action {
	open_notebook
	clear_outputs
	run
	run_and_advance
	run_all
	move_cell_up
	move_cell_down
	add_markdown
	add_code
	delete_cell
	enter_edit_mode
	enter_command_mode
	select_next
	select_previous
	select_first
	select_last
	move_down
	move_up
	notebook_move_down
	notebook_move_up
	restart_kernel
	interrupt_kernel
	toggle_kernel_picker
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

fn (editor &NotebookEditor) language_task() Handle {
	core := editor.inner.get()
	core.gate.mutex.lock()
	value := core.state.language_task.clone()
	core.gate.mutex.unlock()
	return value
}
