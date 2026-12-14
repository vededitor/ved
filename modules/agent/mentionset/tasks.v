module mentionset

import modules.agent.acp.acpmention
import encoding.utf8
import log
import sync.arc

pub struct MentionPoll implements IClone { pub: pending bool value []Mention failure string }
pub struct MentionTask implements Drop {
mut:
	state arc.Arc[TaskCell] @[required]
}
struct TaskCell implements Drop { mut: value shared TaskValue }
struct TaskValue { mut: machine []TaskMachine result []Mention failure string done bool }

pub fn ready_mention(mention Mention) MentionTask {
	return MentionTask{ state: arc.new(TaskCell{ value: TaskValue{ result: [mention], done: true } }) }
}
pub fn failed_mention(message string) MentionTask {
	return MentionTask{ state: arc.new(TaskCell{ value: TaskValue{ failure: message, done: true } }) }
}
fn pending_mention(machine TaskMachine) MentionTask {
	return MentionTask{ state: arc.new(TaskCell{ value: TaskValue{ machine: [machine] } }) }
}
pub fn (task &MentionTask) clone() MentionTask { return MentionTask{ state: task.state.clone() } }
pub fn (task &MentionTask) strong_count() i64 { return i64(task.state.strong_count()) }
@[markused]
pub fn (mut task MentionTask) drop() { task.state.drop() }
@[markused]
fn (mut cell TaskCell) drop() {
	lock cell.value { cell.value.machine = []TaskMachine{}; cell.value.result = []Mention{}; cell.value.failure = '' }
}
pub fn (task &MentionTask) peek() MentionPoll {
	state := task.state.get()
	rlock state.value {
		return MentionPoll{ pending: !state.value.done, value: state.value.result.clone(), failure: state.value.failure.clone() }
	}
}
pub fn (task &MentionTask) poll() MentionPoll {
	state := task.state.get()
	lock state.value {
		if !state.value.done {
			completed := state.value.machine[0].poll() or { state.value.failure = err.msg(); true }
			if completed {
				if state.value.failure.len == 0 { state.value.result = state.value.machine[0].take_result() }
				state.value.machine = []TaskMachine{}
				state.value.done = true
			}
		}
		return MentionPoll{ pending: !state.value.done, value: state.value.result.clone(), failure: state.value.failure.clone() }
	}
}

enum MachineKind { file directory_file symbol skill skill_local image fetch thread diagnostics git_diff directory converted_image }
struct DirectoryFile implements IClone { pub: relative_path string full_path string path ProjectPath }
struct TaskMachine {
mut:
	runtime arc.Arc[Runtime]
	kind MachineKind
	project []arc.Arc[Entity]
	retained []arc.Arc[Entity]
	operation []Operation
	stage int
	text string
	line_range acpmention.LineRange
	result []Mention
	status int
	content_type ?string
	header_valid bool
	children []MentionTask
	files []DirectoryFile
}
fn (mut task TaskMachine) take_result() []Mention {
	if task.result.len == 0 { return []Mention{} }
	return [task.result.pop()]
}
fn (mut task TaskMachine) start(request Request) ! {
	if task.operation.len > 0 { task.operation[0].complete() }
	task.operation = [start_operation(&task.runtime, request)!]
}
fn (mut task TaskMachine) finish(mention Mention) bool { task.result = [mention]; return true }

fn (mut task TaskMachine) poll() !bool {
	if task.kind == .directory { return task.poll_directory() }
	response := task.operation[0].poll() or {
		task.operation[0].complete()
		task.operation = []Operation{}
		if task.kind == .file && task.stage == 0 { return task.finish(link_mention()) }
		if task.kind == .fetch && task.stage == 1 { return error('error reading response body: ${err.msg()}') }
		if task.kind == .skill_local { return error('Failed to read skill file ${task.text}: ${err.msg()}') }
		return error(err.msg())
	}
	if response.pending { return false }
	task.operation[0].complete()
	task.operation = []Operation{}
	match task.kind {
		.file, .directory_file {
			if task.stage == 0 {
				task.retained << own_entity(&task.runtime, response.entity_id, .buffer)
				task.stage = 1
				task.start(Request{ kind: .outline, entity_id: response.entity_id, text: task.text.clone() })!
				return false
			}
			return task.finish(text_mention(response.text, task.retained.clone()))
		}
		.symbol {
			buffer := own_entity(&task.runtime, response.entity_id, .buffer)
			snapshot := task.runtime.get().api.buffer_snapshot(buffer.get().id)
			content := lines_in_range(&snapshot.text, task.line_range)
			return task.finish(text_mention(content, [buffer]))
		}
		.skill {
			mut buffer := own_entity(&task.runtime, response.entity_id, .buffer)
			snapshot := task.runtime.get().api.buffer_snapshot(buffer.get().id)
			buffer.drop()
			return task.finish(text_mention(snapshot.text, []arc.Arc[Entity]{}))
		}
		.skill_local { return task.finish(text_mention(response.text, []arc.Arc[Entity]{})) }
		.image {
			if task.stage == 0 {
				task.retained << own_entity(&task.runtime, response.entity_id, .image)
				task.stage = 1
				task.start(Request{ kind: .convert_image, entity_id: response.entity_id })!
				return false
			}
			if !response.present { return error('Failed to convert image') }
			return task.finish(image_mention(response.text, task.runtime.get().api.language_model_image_format()))
		}
		.converted_image {
			if !response.present { return error('Failed to convert image') }
			return task.finish(image_mention(response.text, task.runtime.get().api.language_model_image_format()))
		}
		.thread {
			if task.stage == 0 {
				task.retained << own_entity(&task.runtime, response.entity_id, .connection)
				task.stage = 1
				task.start(Request{ kind: .thread_summary, entity_id: response.entity_id,
					project_id: task.project[0].get().id, text: task.text.clone() })!
				return false
			}
			return task.finish(text_mention(response.text, []arc.Arc[Entity]{}))
		}
		.diagnostics {
			content := if response.present { response.text.clone() } else { 'No diagnostics found.'.to_owned() }
			return task.finish(text_mention(content, []arc.Arc[Entity]{}))
		}
		.git_diff {
			content := if response.text.len == 0 { 'No changes found in branch diff.'.to_owned() } else { response.text.clone() }
			return task.finish(text_mention(content, []arc.Arc[Entity]{}))
		}
		.fetch { return task.poll_fetch(response) }
		.directory { return false }
	}
}

fn (mut task TaskMachine) poll_fetch(response NativePoll) !bool {
	if task.stage == 0 {
		task.retained << own_entity(&task.runtime, response.entity_id, .response)
		task.status = response.status
		task.content_type = response.content_type
		task.header_valid = response.header_valid
		task.stage = 1
		task.start(Request{ kind: .read_response_body, entity_id: response.entity_id }) or { return error('error reading response body: ${err.msg()}') }
		return false
	}
	if task.stage == 2 { return task.finish(text_mention(response.text, []arc.Arc[Entity]{})) }
	if task.status >= 400 && task.status < 500 {
		body := lossy_utf8(&response.bytes)
		return error('status error ${task.status}, response: ${debug_text(&body)}')
	}
	content_type := task.content_type or { return error('missing Content-Type header') }
	if !task.header_valid { return error('invalid Content-Type header') }
	match content_type {
		'text/plain' {
			if !utf8.validate(response.bytes.data, response.bytes.len) { return error('invalid UTF-8 response') }
			return task.finish(text_mention(response.bytes.bytestr(), []arc.Arc[Entity]{}))
		}
		'application/json' {
			json := task.runtime.get().api.json_pretty(&response.bytes)!
			return task.finish(text_mention('```json\n${json}\n```', []arc.Arc[Entity]{}))
		}
		else {
			mut handlers := [HtmlHandler.webpage_chrome, .paragraph, .heading, .list, .table, .styled_text]
			if task.text.contains('wikipedia.org') { handlers << [HtmlHandler.wikipedia_chrome, .wikipedia_infobox, .wikipedia_code] } else { handlers << .code }
			task.stage = 2
			task.start(Request{ kind: .html_to_markdown, bytes: response.bytes, handlers: handlers })!
			return false
		}
	}
}

fn debug_text(text &string) string {
	mut result := '"'
	for character in text.runes() {
		match character {
			`"` { result += '\\"' }
			`\\` { result += '\\\\' }
			`\n` { result += '\\n' }
			`\r` { result += '\\r' }
			`\t` { result += '\\t' }
			0 { result += '\\0' }
			else { if character < 32 || (character >= 127 && character <= 159) { result += '\\u{${character:x}}' } else { result += character.str() } }
		}
	}
	return result + '"'
}

pub fn fetch_url_content(http_client arc.Arc[Entity], url string) MentionTask {
	runtime := http_client.get().runtime.clone()
	client_id := http_client.get().id
	normalized := if !url.starts_with('https://') && !url.starts_with('http://') { 'https://${url}' } else { url.clone() }
	mut task := TaskMachine{ runtime: runtime.clone(), kind: .fetch, text: normalized.clone(), retained: [http_client] }
	task.start(Request{ kind: .http_get, entity_id: client_id, text: normalized, follow_redirects: true }) or { return failed_mention(err.msg()) }
	return pending_mention(task)
}

fn lines_in_range(text &string, range acpmention.LineRange) string {
	mut row := u32(0)
	mut start := text.len
	mut end := text.len
	if range.start == 0 { start = 0 }
	for index, byte in text.bytes() {
		if byte == `\n` {
			row++
			if row == range.start { start = index + 1 }
			if row == range.end + 1 { end = index + 1; break }
		}
	}
	if end < start { return ''.to_owned() }
	return (*text)[start..end]
}

// Rust's from_utf8_lossy groups a malformed leading sequence up to the first
// invalid continuation; valid text passes through unchanged.
fn lossy_utf8(bytes &[]u8) string {
	mut output := []u8{}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		width := if first < 0x80 { 1 } else if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if width == 1 { output << first; index++; continue }
		mut valid := width > 1 && index + width <= bytes.len
		if valid { valid = utf8.validate_str((*bytes)[index..index + width].bytestr()) }
		if valid { output << (*bytes)[index..index + width]; index += width; continue }
		output << [u8(0xef), 0xbf, 0xbd]
		mut consumed := 1
		if width > 1 {
			for consumed < width && index + consumed < bytes.len {
				next := (*bytes)[index + consumed]
				if next < 0x80 || next > 0xbf { break }
				if consumed == 1 && ((first == 0xe0 && next < 0xa0) || (first == 0xed && next > 0x9f) || (first == 0xf0 && next < 0x90) || (first == 0xf4 && next > 0x8f)) { break }
				consumed++
			}
		}
		index += consumed
	}
	return output.bytestr()
}

fn (mut task TaskMachine) poll_directory() !bool {
	mut pending := false
	for child in &task.children { if child.poll().pending { pending = true } }
	if pending { return false }
	mut entries := []DirectoryContent{}
	mut buffers := []arc.Arc[Entity]{}
	for index, child in &task.children {
		result := child.peek()
		if result.failure.len > 0 { log.error(result.failure); continue }
		if result.value.len == 0 { continue }
		mention := &result.value[0]
		entries << DirectoryContent{ relative_path: task.files[index].relative_path.clone(), full_path: task.files[index].full_path.clone(), content: mention.content.clone() }
		buffers << mention.tracked_buffers.clone()
	}
	return task.finish(text_mention(render_directory_contents(&task.runtime, entries), buffers))
}
