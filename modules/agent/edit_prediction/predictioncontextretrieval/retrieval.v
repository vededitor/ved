module predictioncontextretrieval

import sync.arc

pub enum ContextSource { lsp cursor_excerpt current_file edit_history edit_history_file git_log bm25 oracle_file oracle_snippet }
// Rust's derived Default selects All; put it first for V's default enum value.
pub enum ContextRetrievalType { all lsp editable current_file edit_history edit_history_file git_log bm25 oracle_file oracle_snippet none }
pub fn (kind ContextRetrievalType) str() string {
	return match kind {
		.lsp {'lsp'} .editable {'editable'} .current_file {'current-file'}
		.edit_history {'edit-history'} .edit_history_file {'edit-history-file'}
		.git_log {'git-log'} .bm25 {'bm25'} .oracle_file {'oracle-file'}
		.oracle_snippet {'oracle-snippet'} .all {'all'} .none {'none'}
	}
}
pub fn (kind ContextRetrievalType) context_sources() []ContextSource {
	return match kind {
		.lsp {[ContextSource.lsp]} .editable {editable_context_sources()}
		.current_file {[ContextSource.current_file]} .edit_history {[ContextSource.edit_history]}
		.edit_history_file {[ContextSource.edit_history_file]} .git_log {[ContextSource.git_log]}
		.bm25 {[ContextSource.bm25]} .oracle_file {[ContextSource.oracle_file]}
		.oracle_snippet {[ContextSource.oracle_snippet]} .all {
			mut sources := [ContextSource.lsp]
			sources << editable_context_sources()
			sources
		}
		.none {[]ContextSource{}}
	}
}
pub fn context_sources_for_types(kinds &[]ContextRetrievalType) []ContextSource {
	mut sources := []ContextSource{}
	for kind in *kinds {for source in kind.context_sources() {if source !in sources {sources << source}}}
	return sources
}
pub fn editable_context_sources() []ContextSource {
	return [.cursor_excerpt, .current_file, .edit_history, .edit_history_file, .git_log, .bm25]
}

pub struct RowRange {pub: start u32 end u32}
pub struct RelatedExcerpt implements IClone {
pub mut:
	row_range RowRange
	text arc.Arc[string]
	order u64
	context_source ContextSource
}
pub struct RelatedFile implements IClone {
pub:
	path arc.Arc[string]
pub mut:
	max_row u32
	excerpts []RelatedExcerpt
	in_open_source_repo bool
}
pub struct OracleTarget implements IClone {pub: path arc.Arc[string] row_ranges []RowRange}
pub struct ExampleSpec {pub: repository_url string expected_patches []string}
pub struct PromptInputs implements IClone {pub: related_files ?[]RelatedFile}
pub struct Project implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct Buffer implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct AppState implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct Progress implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct Lease implements Drop {pub: id u64 release fn(u64) = no_release}
fn no_release(_ u64) {}
pub fn (mut value Project) drop() {value.release(value.id)}
pub fn (mut value Buffer) drop() {value.release(value.id)}
pub fn (mut value AppState) drop() {value.release(value.id)}
pub fn (mut value Progress) drop() {value.release(value.id)}
pub fn (mut value Lease) drop() {value.release(value.id)}
pub struct LoadedState implements IClone {pub: project arc.Arc[Project] buffer arc.Arc[Buffer] cursor_position int}
pub struct Example {
pub:
	spec ExampleSpec
pub mut:
	state ?LoadedState
	prompt_inputs ?PromptInputs
}
fn (example &Example) has_related_files() bool {
	if inputs := example.prompt_inputs {return inputs.related_files != none}
	return false
}
fn (example &Example) loaded_state() ?LoadedState {
	if state := example.state {return state.clone()}
	return none
}
pub fn (example &Example) related_files() ?[]RelatedFile {
	if inputs := example.prompt_inputs {if files := inputs.related_files {return files.clone()}}
	return none
}
pub enum DiffLineKind { other old_path new_path hunk }
pub struct DiffLine {pub: kind DiffLineKind path string old_rows ?RowRange}
// The missing zeta_prompt::udiff parser owns path quoting and hunk syntax.
// Its adapter returns already-decoded paths and zero-based old-side ranges.
pub type DiffLineParser = fn (&string) DiffLine
pub enum DebugEvent { other context_retrieval_finished }
pub struct ServerStatus {pub: id u64 known bool pending_diagnostics bool}
pub enum LspEventKind { other added diagnostics_finished work_progress timeout }
pub struct LspEvent implements IClone {pub: kind LspEventKind id u64 name string message ?string}

// GPUI, project loading, prediction-store operations, and asynchronous waits
// are missing sibling services. These methods await their native operation;
// next_lsp_event uses the same retained timeout in both waiting phases.
pub interface Host {
mut:
	load_project(mut example Example, app_state arc.Arc[AppState]) !
	start_context_progress() arc.Arc[Progress]
	prediction_store_initialized() bool
	register_lsp_buffer(project &Project, buffer &Buffer) Lease
	server_statuses(project &Project, buffer &Buffer) []ServerStatus
	start_timeout(seconds u64) Lease
	subscribe_lsp(project &Project) Lease
	next_lsp_event(subscription &Lease, timeout &Lease) LspEvent
	server_name(project &Project, id u64) string
	set_substatus(progress &Progress, message string)
	clear_substatus(progress &Progress)
	set_info(progress &Progress, message string)
	save_buffer(project &Project, buffer &Buffer) !
	register_prediction_buffer(project &Project, buffer &Buffer)
	refresh_context(project &Project, buffer &Buffer, cursor int)
	next_debug_event(project &Project) ?DebugEvent
	context_for_project(project &Project) []RelatedFile
	collect_editable_context(state &LoadedState, targets []OracleTarget, sources []ContextSource) ![]RelatedFile
	visible_worktree(project &Project) ?u64
	refresh_worktree_entries(worktree u64, paths &[]arc.Arc[string]) !
	diff_line_parser() DiffLineParser
}

pub fn run_context_retrieval(mut example Example, app_state arc.Arc[AppState], kinds []ContextRetrievalType, force bool, mut host Host) ! {
	if (!force && example.has_related_files()) || example.spec.repository_url == '' {return}
	host.load_project(mut example, app_state.clone())!
	progress := host.start_context_progress()
	state := example.loaded_state() or {panic('loaded project has no state')}
	if !host.prediction_store_initialized() {return error('EditPredictionStore not initialized')}
	mut files := []RelatedFile{}
	sources := context_sources_for_types(&kinds)
	if ContextSource.lsp in sources {
		lsp_registration := host.register_lsp_buffer(state.project.get(), state.buffer.get())
		_ = lsp_registration.id
		wait_for_language_servers_to_start(&state, progress.get(), mut host)!
		host.register_prediction_buffer(state.project.get(), state.buffer.get())
		host.refresh_context(state.project.get(), state.buffer.get(), state.cursor_position)
		for {
			event := host.next_debug_event(state.project.get()) or {break}
			if event == .context_retrieval_finished {break}
		}
		files << host.context_for_project(state.project.get())
	}
	mut editable := []ContextSource{}
	for source in sources {if source != .lsp {editable << source}}
	if editable.len > 0 {
		mut targets := []OracleTarget{}
		if ContextSource.oracle_file in editable || ContextSource.oracle_snippet in editable {
			targets = oracle_targets_from_expected_patches(&example, host.diff_line_parser())
			mut paths := []arc.Arc[string]{}
			for target in targets {paths << target.path.clone()}
			refresh_paths(state.project.get(), &paths, mut host)!
		}
		new_files := host.collect_editable_context(&state, targets, editable)!
		merge_context_files(mut files, new_files)
	}
	mut excerpt_count := 0
	for file in files {excerpt_count += file.excerpts.len}
	host.set_info(progress.get(), '${excerpt_count} excerpts')
	if example.prompt_inputs != none {example.prompt_inputs = PromptInputs{related_files: files}}
}

pub fn merge_context_files(mut files []RelatedFile, new_files []RelatedFile) {
	for new_file in new_files {
		mut found := -1
		for i, file in files {if *file.path.get() == *new_file.path.get() {found = i; break}}
		if found < 0 {files << new_file; continue}
		if new_file.max_row > files[found].max_row {files[found].max_row = new_file.max_row}
		files[found].in_open_source_repo = files[found].in_open_source_repo && new_file.in_open_source_repo
		files[found].excerpts << new_file.excerpts
	}
	for i in 0 .. files.len {coalesce_touching_excerpts(mut files[i].excerpts)}
}
struct ExcerptPosition {index int start u32 end u32}
// Sort by position and merge ranges that touch or overlap. Prompt rendering
// inserts no separator at touching boundaries; coalescing avoids invisible
// edit-addressing boundaries and redundant marker tags.
// Keep the minimum order and its context source. This preserves the highest
// priority for budget selection, while adjacent lower-priority text joins it.
pub fn coalesce_touching_excerpts(mut excerpts []RelatedExcerpt) {
	excerpts = coalesced_excerpts(&excerpts)
}
fn coalesced_excerpts(excerpts &[]RelatedExcerpt) []RelatedExcerpt {
	mut positions := []ExcerptPosition{}
	for i, excerpt in *excerpts {positions << ExcerptPosition{i, excerpt.row_range.start, excerpt.row_range.end}}
	positions.sort_with_compare(fn(a &ExcerptPosition, b &ExcerptPosition) int {
		if a.start != b.start {return if a.start < b.start {-1} else {1}}
		if a.end != b.end {return if a.end < b.end {-1} else {1}}
		return if a.index < b.index {-1} else if a.index > b.index {1} else {0}
	})
	mut coalesced := []RelatedExcerpt{}
	for position in positions {
		excerpt := (*excerpts)[position.index].clone()
		if coalesced.len == 0 {coalesced << excerpt; continue}
		mut last := coalesced.pop()
		if excerpt.row_range.start > last.row_range.end {
			coalesced << last
			coalesced << excerpt
			continue
		}
		if excerpt.row_range.end > last.row_range.end {
			text := merged_excerpt_text(&last, &excerpt) or {
				// Keep inconsistent excerpts separate instead of corrupting text.
				coalesced << last
				coalesced << excerpt
				continue
			}
			last.text = arc.new(text)
			last.row_range = RowRange{last.row_range.start, excerpt.row_range.end}
		}
		if excerpt.order < last.order {
			last.order = excerpt.order
			last.context_source = excerpt.context_source
		}
		coalesced << last
	}
	return coalesced
}
fn merged_excerpt_text(last &RelatedExcerpt, excerpt &RelatedExcerpt) ?string {
	// Shared rows come from one snapshot: discard the new excerpt's
	// duplicated prefix before appending its remaining text.
	mut overlap := u64(last.row_range.end - excerpt.row_range.start)
	old_text := last.text.get()
	if !old_text.ends_with('\n') && old_text.len > 0 {
		// An unterminated final line includes row_range.end itself.
		overlap++
	}
	tail := line_start_offset(excerpt.text.get(), overlap) or {return none}
	mut text := old_text.clone()
	if text != '' && !text.ends_with('\n') {text += '\n'}
	text += excerpt.text.get()[tail..]
	return text
}
// Adapter for format_prompt::line_start_offset: count LF bytes, including the
// valid empty row at EOF after a final LF, and leave CR bytes in the text.
pub fn line_start_offset(text &string, row u64) ?int {
	mut offset := 0
	for _ in u64(0) .. row {
		remaining := text[offset..]
		next := remaining.index('\n') or {return none}
		offset += next + 1
	}
	return offset
}
fn rust_lines(text &string) []string {
	mut lines := []string{}
	mut start := 0
	for i, ch in text.bytes() {if ch == `\n` {
		end := if i > start && (*text)[i - 1] == `\r` {i - 1} else {i}
		lines << text[start..end]
		start = i + 1
	}}
	if start < text.len {lines << text[start..]}
	return lines
}
pub fn oracle_targets_from_expected_patches(example &Example, parse DiffLineParser) []OracleTarget {
	mut indices := map[string]int{}
	mut paths := []string{}
	mut rows := [][]RowRange{}
	for patch in example.spec.expected_patches {
		// Hunk old-side rows refer to the current file for the first patch.
		// Later patches drift; oracle snippet padding absorbs small offsets.
		mut current := -1
		for line in rust_lines(&patch) {
			parsed := parse(&line)
			if parsed.kind in [.old_path, .new_path] {
				if parsed.kind == .old_path {current = -1}
				if parsed.path != '/dev/null' {
					if parsed.path !in indices {
						indices[parsed.path.clone()] = paths.len
						paths << parsed.path.clone()
						rows << []RowRange{}
					}
					if parsed.kind == .old_path || current < 0 {current = indices[parsed.path]}
				}
			} else if parsed.kind == .hunk && current >= 0 {
				if range := parsed.old_rows {rows[current] << range}
			}
		}
	}
	mut targets := []OracleTarget{}
	for i, path in paths {targets << OracleTarget{arc.new(path.clone()), rows[i].clone()}}
	return targets
}
pub fn refresh_paths(project &Project, paths &[]arc.Arc[string], mut host Host) ! {
	if paths.len == 0 {return}
	worktree := host.visible_worktree(project) or {return}
	host.refresh_worktree_entries(worktree, paths)!
}

pub struct LspWaitState {
pub mut:
	pending_start map[u64]bool
	pending_diagnostics map[u64]bool
	started []u64
	diagnostics []u64
	start_capacity int = 1
	diagnostic_capacity int = 1
}
// The subscription callback is explicit so native schedulers can dispatch it
// while another operation is awaited. try_send drops values when a queue is full.
pub fn dispatch_lsp_event(event LspEvent, project &Project, progress &Progress, mut waiting LspWaitState, mut host Host) {
	match event.kind {
		.added {
			host.set_substatus(progress, 'LSP started: ' + event.name)
			if waiting.started.len < waiting.start_capacity {waiting.started << event.id}
		}
		.diagnostics_finished {
			host.set_substatus(progress, 'LSP idle: ' + host.server_name(project, event.id))
			if waiting.diagnostics.len < waiting.diagnostic_capacity {waiting.diagnostics << event.id}
		}
		.work_progress {if message := event.message {host.set_substatus(progress, message.clone())}}
		else {}
	}
}
pub fn wait_for_language_servers_to_start(state &LoadedState, progress &Progress, mut host Host) ! {
	// Determine which servers exist for the buffer and which are still starting.
	mut waiting := LspWaitState{}
	for status in host.server_statuses(state.project.get(), state.buffer.get()) {
		if !status.known {waiting.pending_start[status.id] = true; waiting.pending_diagnostics[status.id] = true}
		else if status.pending_diagnostics {waiting.pending_diagnostics[status.id] = true}
	}
	host.set_substatus(progress, 'waiting for ${waiting.pending_diagnostics.len} LSPs')
	seconds := if waiting.pending_start.len == 0 {u64(30)} else {u64(300)}
	waiting.start_capacity = if waiting.pending_start.len > 0 {waiting.pending_start.len} else {1}
	waiting.diagnostic_capacity = if waiting.pending_diagnostics.len > 0 {waiting.pending_diagnostics.len} else {1}
	timeout := host.start_timeout(seconds)
	{
		subscription := host.subscribe_lsp(state.project.get())
		// Phase 1 waits for all servers to start, retaining diagnostics received early.
		for waiting.pending_start.len > 0 {
			if waiting.started.len > 0 {id := waiting.started[0]; waiting.started.delete(0); waiting.pending_start.delete(id); continue}
			event := host.next_lsp_event(&subscription, &timeout)
			if event.kind == .timeout {return error('LSP wait timed out after ${seconds / 60} minutes')}
			dispatch_lsp_event(event, state.project.get(), progress, mut waiting, mut host)
		}
		// Save current content so the servers begin their diagnostic pass.
		host.save_buffer(state.project.get(), state.buffer.get())!
		// Phase 2 shares the original timeout instead of starting another timer.
		for waiting.pending_diagnostics.len > 0 {
			if waiting.diagnostics.len > 0 {id := waiting.diagnostics[0]; waiting.diagnostics.delete(0); waiting.pending_diagnostics.delete(id); continue}
			event := host.next_lsp_event(&subscription, &timeout)
			if event.kind == .timeout {return error('LSP wait timed out after ${seconds / 60} minutes')}
			dispatch_lsp_event(event, state.project.get(), progress, mut waiting, mut host)
		}
	}
	host.clear_substatus(progress)
}
