module replcell

import sync.arc

pub enum CellPosition {
	first
	middle
	last
}

pub enum CellType {
	code
	markdown
	raw
}

pub enum MovementDirection {
	start
	end
}

pub enum CellControlType {
	run_cell
	rerun_cell
	stop_cell
	clear_cell
	cell_options
	collapse_cell
	expand_cell
}

pub fn (kind CellControlType) icon_name() string {
	return match kind {
		.run_cell { 'PlayFilled' }
		.rerun_cell { 'ArrowCircle' }
		.stop_cell { 'Stop' }
		.clear_cell { 'ListX' }
		.cell_options { 'Ellipsis' }
		.collapse_cell { 'ChevronDown' }
		.expand_cell { 'ChevronRight' }
	}
}

pub fn (kind CellControlType) id() string {
	return match kind {
		.run_cell { 'CellControlType::RunCell' }
		.rerun_cell { 'CellControlType::RerunCell' }
		.stop_cell { 'CellControlType::StopCell' }
		.clear_cell { 'CellControlType::ClearCell' }
		.cell_options { 'CellControlType::CellOptions' }
		.collapse_cell { 'CellControlType::CollapseCelln' }
		.expand_cell { 'CellControlType::ExpandCell' }
	}
}

pub struct CellControl {
pub:
	id      string
	kind    CellControlType
	handler fn (mut App) = fn (mut app App) {}
}

pub fn new_control(id string, kind CellControlType) CellControl {
	return CellControl{ id: id, kind: kind }
}

pub fn (control CellControl) on_click(handler fn (mut App)) CellControl {
	return CellControl{ id: control.id, kind: control.kind, handler: handler }
}

pub fn (control CellControl) cursor_style(_ string) CellControl { return control }

pub struct Event implements IClone {
pub:
	kind string
	id   string
}

pub struct App implements Drop {
pub mut:
	events         []Event
	language_tasks []LanguageContinuation
}

fn (mut app App) emit(kind string, id &string) { app.events << Event{kind, id.clone()} }

fn (mut app App) notify(id &string) { app.emit('notify', id) }

pub enum OutputKind {
	stream
	display_data
	execute_result
	error
	unsupported
}

pub struct NotebookOutput implements IClone {
pub:
	kind            OutputKind
	text            []string
	data            map[string]string
	ename           string
	evalue          string
	traceback       []string
	execution_count ?i32
}

// Placeholder data adapter for the outputs/terminal/markdown modules. The backend
// consumes these typed payloads; conversion and notebook serialization stay here.
pub struct Output implements IClone {
pub:
	kind      OutputKind
	text      string
	data      map[string]string
	ename     string
	evalue    string
	traceback string
}

pub fn convert_outputs(outputs &[]NotebookOutput) []Output {
	mut result := []Output{}
	for output in outputs {
		result << match output.kind {
			.stream { Output{ kind: .stream, text: output.text.join('') } }
			.display_data, .execute_result {
				Output{ kind: .display_data, data: output.data.clone() }
			}
			.error {
				Output{ kind: .error, ename: output.ename.clone(), evalue: output.evalue.clone(), traceback: output.traceback.join('\n') }
			}
			.unsupported { Output{ kind: .unsupported } }
		}
	}
	return result
}

fn (output &Output) to_nbformat() ?NotebookOutput {
	return match output.kind {
		.stream { NotebookOutput{ kind: .stream, text: [output.text.clone()] } }
		.display_data, .execute_result {
			NotebookOutput{ kind: .display_data, data: output.data.clone() }
		}
		.error {
			NotebookOutput{ kind: .error, ename: output.ename.clone(), evalue: output.evalue.clone(), traceback: output.traceback.split('\n') }
		}
		.unsupported { none }
	}
}

pub struct NotebookCell implements IClone {
pub:
	kind            CellType
	id              string
	metadata        map[string]string
	source          []string
	execution_count ?i32
	outputs         []NotebookOutput
	attachments     ?map[string]string
}

pub struct Node implements IClone, Drop {
pub mut:
	kind     string
	id       string
	text     string
	attrs    []string
	children []Node
	owners   RenderOwners
}

pub struct RenderSettings {
pub:
	line_height             f64 = 20
	output_max_height_lines int
	max_columns             int
	column_width            f64 = 8
	gutter_width            f64 = 24
	code_block_inset        f64 = 12
}

pub struct LanguageRegistry implements Drop {
pub:
	id u64
mut:
	state shared RegistryState
}

pub struct Language {
pub:
	name string
}

struct BufferState {
mut:
	text               string
	dirty              bool
	language           string
	pending_language   string
	language_handles   []arc.Arc[Language]
	unknown_injections bool
	reparse_count      int
	focused            bool
	cursor             int
	blur_generation    u64
}

// Editor/Buffer adapter retains actual shared ownership and serialized updates.
pub struct EditorConfiguration implements Copy {
pub:
	scale_ui_elements_with_buffer_font_size bool
	show_active_line_background             bool
	size_by_content                         bool = true
	show_gutter                             bool
	modal_editing                           bool = true
	mouse_wheel_zoom                        bool
	scrollbars                              bool
	minimap                                 bool
}

pub struct Editor implements Drop {
	registry arc.Arc[LanguageRegistry]
pub:
	configuration EditorConfiguration
mut:
	state shared BufferState
}

pub fn new_cell_buffer(source &string, languages arc.Arc[LanguageRegistry]) (arc.Arc[Editor], ReparseTask) {
	subscription := subscribe_registry(&languages)
	buffer := arc.new(Editor{ registry: languages, state: BufferState{ text: source.clone() } })
	task := ReparseTask{ buffer: buffer.downgrade(), subscription: subscription, active: true }
	return buffer, task
}

pub fn (task &ReparseTask) registry_changed() bool {
	mut buffer := task.buffer.upgrade() or { return false }
	defer { buffer.drop() }
	value := buffer.get()
	lock value.state {
		if value.state.unknown_injections { value.state.reparse_count++ }
	}
	return true
}

pub fn (editor &Editor) set_text(text string) {
	lock editor.state {
		editor.state.text = text
		editor.state.dirty = true
	}
}

pub fn (editor &Editor) text() string {
	rlock editor.state {
		return editor.state.text.clone()
	}
}

pub fn (editor &Editor) is_dirty() bool {
	rlock editor.state {
		return editor.state.dirty
	}
}

// A zero-or-one owning array lowers Rust Option<Arc<Language>> without extracting
// an owning Arc from an option behind a borrowed receiver.
pub fn (editor &Editor) set_language_owned(language []arc.Arc[Language]) {
	assert language.len <= 1
	name := if language.len == 1 { language[0].get().name.clone() } else { ''.to_owned() }
	lock editor.state {
		editor.state.language = name
		editor.state.language_handles = language
		editor.state.pending_language = ''.to_owned()
	}
}

pub fn (editor &Editor) set_language(language ?&arc.Arc[Language]) {
	lock editor.state {
		if lang := language {
			editor.state.language_handles = [lang.clone()]
			editor.state.language = lang.get().name.clone()
		} else {
			editor.state.language_handles = []arc.Arc[Language]{}
			editor.state.language = ''.to_owned()
		}
		editor.state.pending_language = ''.to_owned()
	}
}

@[markused]
pub fn (mut editor Editor) drop() {
	editor.registry.drop()
	lock editor.state {
		editor.state.language_handles = []arc.Arc[Language]{}
		editor.state.text = ''.to_owned()
		editor.state.language = ''.to_owned()
		editor.state.pending_language = ''.to_owned()
	}
}

pub fn move_in_editor(editor &arc.Arc[Editor], direction MovementDirection) {
	value := editor.get()
	lock value.state {
		value.state.cursor = if direction == .start { 0 } else { value.state.text.len }
		value.state.focused = true
	}
}

fn source_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	lines := text.split('\n')
	mut result := []string{}
	for i, line in lines {
		if i == lines.len - 1 && line.len == 0 { break }
		content := if i < lines.len - 1 && line.ends_with('\r') {
			line[..line.len - 1]
		} else {
			line.clone()
		}
		result << content + '\n'
	}
	return result
}

pub fn (editor &Editor) set_unknown_injections(value bool) {
	lock editor.state {
		editor.state.unknown_injections = value
	}
}

pub fn (editor &Editor) reparse_count() int {
	rlock editor.state {
		return editor.state.reparse_count
	}
}

pub fn (editor &Editor) pending_language() string {
	rlock editor.state {
		return editor.state.pending_language.clone()
	}
}

pub fn (editor &Editor) language_name() string {
	rlock editor.state {
		return editor.state.language.clone()
	}
}

pub fn (editor &Editor) blur() {
	lock editor.state {
		editor.state.focused = false
		editor.state.blur_generation++
	}
}

pub fn (control &CellControl) click(mut app App) { control.handler(mut app) }
