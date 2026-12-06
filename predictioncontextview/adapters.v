// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncontextview

import sync.arc

pub struct Project implements Owned {
pub:
	entity_id u64
}

pub struct Client implements Owned {
pub:
	id u64
}

pub struct UserStore implements Owned {
pub:
	id u64
}

pub struct Store implements Owned {
pub:
	id u64
}

pub struct FocusState implements Owned {
pub:
	id u64
}

pub struct MultiBuffer implements Owned {
pub:
	id        u64
	read_only bool
}

pub struct Editor implements Drop {
pub:
	id      u64
	focus   arc.Arc[FocusState]
	buffer  arc.Arc[MultiBuffer]
	project arc.Arc[Project]
}

pub fn (mut editor Editor) drop() {
	editor.focus.drop()
	editor.buffer.drop()
	editor.project.drop()
}

pub struct Buffer implements Drop {
pub:
	id         u64
	file_paths []arc.Arc[string]
}

pub fn (mut buffer Buffer) drop() {
	for buffer.file_paths.len > 0 {
		mut path := buffer.file_paths.pop()
		path.drop()
	}
	unsafe { buffer.file_paths.free() }
}

pub struct Metadata implements Drop {
pub:
	key   string
	value arc.Arc[string]
mut:
	disposed bool
}

pub fn (mut metadata Metadata) drop() {
	if metadata.disposed { return }
	metadata.disposed = true
	metadata.value.drop()
	unsafe { metadata.key.free() }
}

pub fn (metadata &Metadata) clone() Metadata {
	return Metadata{ key: metadata.key.clone(), value: metadata.value.clone() }
}

pub struct PointRange implements Owned {
pub:
	start_row u32
	end_row   u32
}

pub fn (range &PointRange) clone() PointRange {
	return PointRange{ start_row: range.start_row, end_row: range.end_row }
}

pub struct Excerpt implements Owned {
pub:
	range PointRange
	order uint
}

pub struct RelatedFile implements Drop {
pub:
	buffer   arc.Arc[Buffer]
	excerpts []Excerpt
}

pub fn (mut file RelatedFile) drop() {
	file.buffer.drop()
	unsafe { file.excerpts.free() }
}

pub enum PathKind {
	file
	buffer
}

pub struct PathKey {
pub:
	kind        PathKind
	path        string
	buffer_id   u64
	sort_prefix u64
}

pub fn (path &PathKey) clone() PathKey {
	return PathKey{ kind: path.kind, path: path.path.clone(), buffer_id: path.buffer_id, sort_prefix: path.sort_prefix }
}

pub struct Anchor implements Owned {
pub:
	token u64
}

pub fn (anchor &Anchor) clone() Anchor { return Anchor{ token: anchor.token } }

pub struct TextAnchorRange implements Owned {
pub:
	start Anchor
	end   Anchor
}

pub enum BlockPlacement {
	above
}

pub struct AnchorLookup {
pub:
	values []Anchor
}

pub enum BlockStyle {
	sticky
}

pub struct Block implements Drop {
pub:
	anchor    Anchor
	placement BlockPlacement = .above
	height    uint           = 1
	style     BlockStyle     = .sticky
	label     arc.Arc[string]
	priority  int
}

pub fn (mut block Block) drop() { block.label.drop() }

pub fn (block &Block) render(anchor_x f32, info_color u32) Node {
	return Node{ kind: 'div', styles: ['text_ui_xs'], padding_left: anchor_x, color: info_color, text: [block.label.clone()] }
}

pub struct Node {
pub mut:
	kind         string
	id           string
	styles       []string
	text         []arc.Arc[string]
	children     []Node
	editor       []arc.Arc[Editor]
	padding_left f32
	color        u32
}

pub struct FooterRow {
pub:
	key   string
	value arc.Arc[string]
}

pub struct Footer {
pub:
	styles                 []string
	table_width_px         f32 = 300
	table_columns          int = 2
	use_ui_font            bool
	animation_repeat       bool = true
	rows                   []FooterRow
	count                  string
	back_disabled          bool
	forward_disabled       bool
	back_tooltip           string = 'Go to previous run'
	forward_tooltip        string = 'Go to next run'
	back_action            Action = .go_back
	forward_tooltip_action Action = .go_back
	forward_action         Action = .go_forward
	animation              bool
	animation_id           string = 'pulsating-count'
	animation_seconds      f64    = 2
	opacity_min            f32    = 0.4
	opacity_max            f32    = 0.8
}

pub struct ViewRender {
pub:
	key_context   string = 'EditPredictionContext'
	styles        []string
	editor        []arc.Arc[Editor]
	empty_message string
	footers       []Footer
	actions       []Action
}

pub enum BufferKind {
	multibuffer
}

pub enum EntityType {
	context_view
	editor
	other
}

pub struct ViewEntity {
pub:
	owner arc.Arc[ViewState]
}

pub struct EditorEntity {
pub:
	owner arc.Arc[Editor]
}

pub type AnyEntity = ViewEntity | EditorEntity

pub interface DebugPayload {
	name() string
}

pub struct RetrievalStarted implements Owned {
pub:
	project_entity_id u64
	timestamp_ns      u64
}

pub struct RetrievalFinished implements Drop {
pub:
	project_entity_id u64
	timestamp_ns      u64
	metadata          []Metadata
}

pub struct PredictionStarted implements Drop {
pub:
	payload []arc.Arc[DebugPayload]
}

pub struct PredictionFinished implements Drop {
pub:
	payload []arc.Arc[DebugPayload]
}

pub type DebugEvent = RetrievalStarted | RetrievalFinished | PredictionStarted | PredictionFinished

pub interface UpdateResource {
mut:
	cancel()
}

pub struct UpdateTask implements Drop {
mut:
	resources []UpdateResource
}

pub fn update_task(resource UpdateResource) UpdateTask {
	return UpdateTask{ resources: [resource] }
}

pub fn (mut task UpdateTask) drop() {
	for task.resources.len > 0 {
		mut resource := task.resources.pop()
		resource.cancel()
		drop_owned(resource)
	}
	unsafe { task.resources.free() }
}

// GPUI scheduling, store/buffer integration and anchor mapping are explicit
// service boundaries. Their unavailable default implementations never succeed.
pub interface Host {
	global_store(client &arc.Arc[Client], users &arc.Arc[UserStore]) !arc.Arc[Store]
	new_focus_handle() !arc.Arc[FocusState]
	subscribe_debug(store &arc.Arc[Store], project &arc.Arc[Project], listener DebugListener) !UpdateTask
	new_multibuffer(read_only bool) !arc.Arc[MultiBuffer]
	new_editor(buffer arc.Arc[MultiBuffer], project arc.Arc[Project]) !arc.Arc[Editor]
	related_files(store &arc.Arc[Store], project &arc.Arc[Project]) ![]RelatedFile
	schedule(task PopulateTask) !
	buffer_path_key(buffer &arc.Arc[Buffer]) !PathKey
	clear_multibuffer(buffer &arc.Arc[MultiBuffer]) !
	set_excerpts(buffer &arc.Arc[MultiBuffer], path PathKey, source arc.Arc[Buffer], ranges []PointRange, context_lines uint) !
	anchor_range_inside(buffer &arc.Arc[Buffer], range PointRange) !TextAnchorRange
	anchor_in_buffer(buffer &arc.Arc[MultiBuffer], anchor Anchor) !AnchorLookup
	insert_blocks(editor &arc.Arc[Editor], blocks []Block) !
	move_to_beginning(editor &arc.Arc[Editor]) !
	notify(view &arc.Arc[ViewState]) !
	focus(focus arc.Arc[FocusState]) !
	render(tree ViewRender) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) global_store(_ &arc.Arc[Client], _ &arc.Arc[UserStore]) !arc.Arc[Store] {
	return error('EditPredictionStore global adapter unavailable')
}

pub fn (_ &MissingHost) new_focus_handle() !arc.Arc[FocusState] {
	return error('GPUI focus adapter unavailable')
}

pub fn (_ &MissingHost) subscribe_debug(_ &arc.Arc[Store], _ &arc.Arc[Project], _ DebugListener) !UpdateTask {
	return error('edit prediction debug stream adapter unavailable')
}

pub fn (_ &MissingHost) new_multibuffer(_ bool) !arc.Arc[MultiBuffer] {
	return error('MultiBuffer constructor adapter unavailable')
}

pub fn (_ &MissingHost) new_editor(_ arc.Arc[MultiBuffer], _ arc.Arc[Project]) !arc.Arc[Editor] {
	return error('Editor constructor adapter unavailable')
}

pub fn (_ &MissingHost) related_files(_ &arc.Arc[Store], _ &arc.Arc[Project]) ![]RelatedFile {
	return error('context-with-buffers adapter unavailable')
}

pub fn (_ &MissingHost) schedule(_ PopulateTask) ! {
	return error('GPUI detached task scheduler unavailable')
}

pub fn (_ &MissingHost) buffer_path_key(_ &arc.Arc[Buffer]) !PathKey {
	return error('buffer PathKey adapter unavailable')
}

pub fn (_ &MissingHost) clear_multibuffer(_ &arc.Arc[MultiBuffer]) ! {
	return error('MultiBuffer clearing adapter unavailable')
}

pub fn (_ &MissingHost) set_excerpts(_ &arc.Arc[MultiBuffer], _ PathKey, _ arc.Arc[Buffer], _ []PointRange, _ uint) ! {
	return error('MultiBuffer excerpt adapter unavailable')
}

pub fn (_ &MissingHost) anchor_range_inside(_ &arc.Arc[Buffer], _ PointRange) !TextAnchorRange {
	return error('buffer anchor range adapter unavailable')
}

pub fn (_ &MissingHost) anchor_in_buffer(_ &arc.Arc[MultiBuffer], _ Anchor) !AnchorLookup {
	return error('MultiBuffer anchor mapping adapter unavailable')
}

pub fn (_ &MissingHost) insert_blocks(_ &arc.Arc[Editor], _ []Block) ! {
	return error('Editor block insertion adapter unavailable')
}

pub fn (_ &MissingHost) move_to_beginning(_ &arc.Arc[Editor]) ! {
	return error('Editor cursor adapter unavailable')
}

pub fn (_ &MissingHost) notify(_ &arc.Arc[ViewState]) ! {
	return error('GPUI notification adapter unavailable')
}

pub fn (_ &MissingHost) focus(_ arc.Arc[FocusState]) ! {
	return error('GPUI focus operation unavailable')
}

pub fn (_ &MissingHost) render(_ ViewRender) ! {
	return error('GPUI context-view renderer unavailable')
}

pub fn (mut event RetrievalFinished) drop() {
	for event.metadata.len > 0 { drop_owned(event.metadata.pop()) }
	unsafe { event.metadata.free() }
}

pub fn (mut event PredictionStarted) drop() {
	for event.payload.len > 0 {
		mut value := event.payload.pop()
		value.drop()
	}
	unsafe { event.payload.free() }
}

pub fn (mut event PredictionFinished) drop() {
	for event.payload.len > 0 {
		mut value := event.payload.pop()
		value.drop()
	}
	unsafe { event.payload.free() }
}
