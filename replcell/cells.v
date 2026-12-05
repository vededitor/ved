module replcell

import math
import sync.arc

struct CellFields {
	identifier string
	meta       map[string]string
mut:
	saved_source string
	selected     bool
	position     ?CellPosition
}

pub struct MarkdownCell implements Drop {
mut:
	data                CellFields
	editor_handle       arc.Arc[Editor]
	reparse_task        ReparseTask
	markdown_source     string
	markdown_handle     arc.Arc[MarkdownDocument]
	image_cache         arc.Arc[ImageCache]
	editor_subscription EditorSubscription
	editing             bool
}

pub fn new_markdown_cell(id string, metadata map[string]string, source string, languages arc.Arc[LanguageRegistry], mut app App) MarkdownCell {
	markdown_language := languages.get().language_for_name('Markdown'.to_owned())
	buffer, task := new_cell_buffer(&source, languages)
	editor := buffer.get()
	lock editor.state {
		editor.state.pending_language = 'Markdown'.to_owned()
	}
	editor_subscription := subscribe_editor(&buffer)
	app.language_tasks << new_language_continuation(buffer.clone(), markdown_language, true)
	return MarkdownCell{ data: CellFields{ identifier: id.clone(), meta: metadata, saved_source: source.clone() }, editor_handle: buffer, reparse_task: task, markdown_source: source.clone(), markdown_handle: arc.new(new_markdown_document(source.clone())), image_cache: arc.new(ImageCache{ id: id }), editor_subscription: editor_subscription, editing: source.len == 0 }
}

pub fn (cell &'a MarkdownCell) editor['a]() &'a arc.Arc[Editor] { return &cell.editor_handle }

pub fn (cell &MarkdownCell) current_source() string { return cell.editor_handle.get().text() }

pub fn (cell &MarkdownCell) is_dirty() bool { return cell.editor_handle.get().is_dirty() }

pub fn (cell &MarkdownCell) to_nbformat_cell() NotebookCell {
	text := cell.current_source()
	return NotebookCell{ kind: .markdown, id: cell.data.identifier.clone(), metadata: cell.data.meta.clone(), source: source_lines(&text) }
}

pub fn (cell &MarkdownCell) is_editing() bool { return cell.editing }

pub fn (mut cell MarkdownCell) set_editing(editing bool) { cell.editing = editing }

pub fn (mut cell MarkdownCell) reparse_markdown() {
	text := cell.current_source()
	cell.data.saved_source = text.clone()
	cell.markdown_handle.get().reset(text.clone())
	cell.markdown_source = text
}

pub fn (mut cell MarkdownCell) poll_tasks(mut app App) {
	cell.reparse_task.poll()
	for cell.editor_subscription.poll_blurred() { cell.blurred(mut app) }
}

pub fn (mut cell MarkdownCell) run(mut app App) {
	if cell.editing {
		cell.editing = false
		app.emit('markdown-finished-editing', &cell.data.identifier)
		app.emit('markdown-run', &cell.data.identifier)
		app.notify(&cell.data.identifier)
	}
}

pub fn (mut cell MarkdownCell) blurred(mut app App) {
	if cell.editing {
		cell.editing = false
		app.emit('markdown-finished-editing', &cell.data.identifier)
		app.notify(&cell.data.identifier)
	}
}

pub fn (mut cell MarkdownCell) preview_clicked(mut app App) {
	cell.editing = true
	value := cell.editor_handle.get()
	lock value.state {
		value.state.focused = true
	}
	app.notify(&cell.data.identifier)
}

pub fn (cell &MarkdownCell) control() ?CellControl { return none }

pub struct CellSource {
pub:
	existing        bool
	execution_count ?i32
	outputs         []Output
}

pub fn (source CellSource) into_outputs() (?i32, []Output) {
	if source.existing { return source.execution_count, source.outputs }
	return none, []Output{}
}

pub struct CodeCell implements Drop {
mut:
	data                 CellFields
	editor_handle        arc.Arc[Editor]
	reparse_task         ReparseTask
	language_task        LanguageContinuation
	count                ?i32
	outputs              []Output
	execution_start_time ?i64
	duration             ?i64
	executing            bool
}

pub fn new_code_cell(cell_source CellSource, id string, metadata map[string]string, source string, languages arc.Arc[LanguageRegistry], language SharedLanguageTask) CodeCell {
	buffer, task := new_cell_buffer(&source, languages)
	mut language_task := new_language_continuation(buffer.clone(), language, false)
	mut progress := language_task.poll()
	progress.drop()
	count, outputs := cell_source.into_outputs()
	return CodeCell{ data: CellFields{ identifier: id, meta: metadata, saved_source: source }, editor_handle: buffer, reparse_task: task, language_task: language_task, count: count, outputs: outputs }
}

pub fn (mut cell CodeCell) poll_tasks() {
	cell.reparse_task.poll()
	mut progress := cell.language_task.poll()
	progress.drop()
}

pub fn (mut cell CodeCell) set_language(language []arc.Arc[Language]) {
	cell.editor_handle.get().set_language_owned(language)
}

pub fn (cell &'a CodeCell) editor['a]() &'a arc.Arc[Editor] { return &cell.editor_handle }

pub fn (cell &CodeCell) current_source() string { return cell.editor_handle.get().text() }

pub fn (cell &CodeCell) is_dirty() bool { return cell.editor_handle.get().is_dirty() }

pub fn (cell &CodeCell) to_nbformat_cell() NotebookCell {
	text := cell.current_source()
	return NotebookCell{ kind: .code, id: cell.data.identifier.clone(), metadata: cell.data.meta.clone(), source: source_lines(&text), execution_count: cell.count, outputs: cell.outputs_to_nbformat() }
}

pub fn (cell &CodeCell) outputs_to_nbformat() []NotebookOutput {
	mut outputs := []NotebookOutput{}
	for output in cell.outputs { if serialized := output.to_nbformat() { outputs << serialized } }
	return outputs
}

pub fn (cell &CodeCell) has_outputs() bool { return cell.outputs.len > 0 }

pub fn (mut cell CodeCell) clear_outputs() {
	cell.outputs.clear()
	cell.duration = none
}

pub fn (mut cell CodeCell) start_execution(now_ns i64) {
	cell.execution_start_time = now_ns
	cell.duration = none
	cell.executing = true
}

pub fn (mut cell CodeCell) finish_execution(now_ns i64) {
	if start := cell.execution_start_time { cell.duration = now_ns - start }
	cell.execution_start_time = none
	cell.executing = false
}

pub fn (cell &CodeCell) is_executing() bool { return cell.executing }

pub fn (mut cell CodeCell) show_kernel_error(message &string, mut app App) {
	cell.outputs << Output{ kind: .error, ename: 'Kernel Error', evalue: 'cell could not be executed', traceback: message.clone() }
	cell.execution_start_time = none
	cell.executing = false
	app.notify(&cell.data.identifier)
}

pub fn (cell &CodeCell) execution_duration() ?i64 { return cell.duration }

pub fn format_duration(nanoseconds i64) string {
	seconds := f64(nanoseconds) / 1_000_000_000
	if seconds < 1 { return '${nanoseconds / 1_000_000}ms' }
	if seconds < 60 { return tenths(seconds) + 's' }
	minutes := i64(math.floor(seconds / 60))
	return '${minutes}m ' + tenths(math.fmod(seconds, 60)) + 's'
}

pub enum MessageKind {
	stream
	display_data
	execute_result
	execute_input
	execute_reply
	error
	other
}

pub struct JupyterMessage implements IClone {
pub:
	kind            MessageKind
	text            string
	data            map[string]string
	execution_count ?i64
	ename           string
	evalue          string
	traceback       []string
}

pub fn (mut cell CodeCell) handle_message(message &JupyterMessage, now_ns i64, mut app App) {
	match message.kind {
		.stream { cell.outputs << Output{ kind: .stream, text: message.text.clone() } }
		.display_data, .execute_result {
			cell.outputs << Output{ kind: .display_data, data: message.data.clone() }
		}
		.execute_input {
			cell.count = if count := message.execution_count { ?i32(i32(count)) } else { none }
		}
		.execute_reply { cell.finish_execution(now_ns) }
		.error {
			cell.outputs << Output{ kind: .error, ename: message.ename.clone(), evalue: message.evalue.clone(), traceback: message.traceback.join('\n') }
		}
		.other {}
	}
	app.notify(&cell.data.identifier)
}

pub fn (cell &CodeCell) control() ?CellControl {
	kind := if cell.executing {
		CellControlType.stop_cell
	} else if cell.has_outputs() {
		CellControlType.rerun_cell
	} else {
		CellControlType.run_cell
	}
	return new_control(kind.id(), kind)
}

pub fn (mut cell CodeCell) click_control(mut app App) {
	if cell.executing {
		app.emit('interrupt-kernel', &cell.data.identifier)
	} else {
		cell.run(mut app)
	}
}

pub fn (mut cell CodeCell) run(mut app App) { app.emit('run', &cell.data.identifier) }

pub fn (cell &CodeCell) execution_count() ?i32 {
	if count := cell.count {
		if count > 0 { return count }
	}
	return none
}

pub fn (mut cell CodeCell) set_execution_count(count i32) &CodeCell {
	cell.count = count
	return &cell
}

pub struct RawCell implements Drop {
mut:
	data CellFields
}

@[markused]
pub fn (mut cell RawCell) drop() {
	cell.data = CellFields{}
}

pub fn new_raw_cell(id string, metadata map[string]string, source string) RawCell {
	return RawCell{ data: CellFields{ identifier: id, meta: metadata, saved_source: source } }
}

pub fn (cell &RawCell) to_nbformat_cell() NotebookCell {
	return NotebookCell{ kind: .raw, id: cell.data.identifier.clone(), metadata: cell.data.meta.clone(), source: source_lines(&cell.data.saved_source) }
}

pub fn (cell &RawCell) control() ?CellControl { return none }

pub fn (cell &'a CodeCell) id['a]() &'a string { return &cell.data.identifier }

pub fn (cell &CodeCell) cell_type() CellType { return .code }

pub fn (cell &'a CodeCell) metadata['a]() &'a map[string]string { return &cell.data.meta }

pub fn (cell &'a CodeCell) source['a]() &'a string { return &cell.data.saved_source }

pub fn (cell &CodeCell) selected() bool { return cell.data.selected }

pub fn (mut cell CodeCell) set_selected(selected bool) &CodeCell {
	cell.data.selected = selected
	return &cell
}

pub fn (cell &CodeCell) cell_position() ?CellPosition { return cell.data.position }

pub fn (mut cell CodeCell) set_cell_position(position CellPosition) &CodeCell {
	cell.data.position = position
	return &cell
}

pub fn (cell &'a MarkdownCell) id['a]() &'a string { return &cell.data.identifier }

pub fn (cell &MarkdownCell) cell_type() CellType { return .markdown }

pub fn (cell &'a MarkdownCell) metadata['a]() &'a map[string]string { return &cell.data.meta }

pub fn (cell &'a MarkdownCell) source['a]() &'a string { return &cell.data.saved_source }

pub fn (cell &MarkdownCell) selected() bool { return cell.data.selected }

pub fn (mut cell MarkdownCell) set_selected(selected bool) &MarkdownCell {
	cell.data.selected = selected
	return &cell
}

pub fn (cell &MarkdownCell) cell_position() ?CellPosition { return cell.data.position }

pub fn (mut cell MarkdownCell) set_cell_position(position CellPosition) &MarkdownCell {
	cell.data.position = position
	return &cell
}

pub fn (cell &'a RawCell) id['a]() &'a string { return &cell.data.identifier }

pub fn (cell &RawCell) cell_type() CellType { return .raw }

pub fn (cell &'a RawCell) metadata['a]() &'a map[string]string { return &cell.data.meta }

pub fn (cell &'a RawCell) source['a]() &'a string { return &cell.data.saved_source }

pub fn (cell &RawCell) selected() bool { return cell.data.selected }

pub fn (mut cell RawCell) set_selected(selected bool) &RawCell {
	cell.data.selected = selected
	return &cell
}

pub fn (cell &RawCell) cell_position() ?CellPosition { return cell.data.position }

pub fn (mut cell RawCell) set_cell_position(position CellPosition) &RawCell {
	cell.data.position = position
	return &cell
}

@[markused]
pub fn (mut cell CodeCell) drop() {
	cell.editor_handle.drop()
	cell.reparse_task.drop()
	cell.language_task.drop()
	cell.data = CellFields{}
	cell.outputs = []Output{}
}

@[markused]
pub fn (mut cell MarkdownCell) drop() {
	cell.editor_handle.drop()
	cell.reparse_task.drop()
	cell.editor_subscription.drop()
	cell.markdown_handle.drop()
	cell.image_cache.drop()
	cell.data = CellFields{}
	cell.markdown_source = ''.to_owned()
}

fn tenths(seconds f64) string {
	value := i64(math.round_to_even(seconds * 10))
	return '${value / 10}.${value % 10}'
}
