module editorcompletions

import sync.arc

struct MockPosition implements Copy {
	left  int
	right int
}

struct MockResponse implements IClone {
	texts         []string
	incomplete    bool
	dynamic_width bool
}

struct MockState implements Owned {
mut:
	created                 map[string]int
	released                map[string]int
	error_drops             int
	provider_drops          int
	confirmation_drops      int
	confirm_intents         []CompletionIntent
	text                    string           = 'alpha al'
	settings                LanguageSettings = LanguageSettings{ use_on_type_format: true, completions: CompletionSettings{ words: .enabled, words_min_length: 2 }, show_completion_documentation: true }
	global_settings         EditorSettings
	triggers                []string       = ['.']
	responses               []MockResponse = [MockResponse{ texts: ['alpha', 'alpine'], dynamic_width: true }]
	word_values             []Word         = [
		Word{ text: 'alpha', range: ByteRange{0, 5} },
		Word{ text: 'albatross', range: ByteRange{0, 9} },
	]
	scopes                  []SnippetScope
	positions               map[u64]MockPosition
	after_positions         map[u64]MockPosition
	formatted               bool
	format_ranges           []ByteRange
	format_transaction      ?Transaction = Transaction{ id: 71 }
	additional_transaction  ?Transaction = Transaction{ id: 72 }
	initial_transaction     ?u64         = u64(70)
	via_collab              bool
	format_available        bool = true
	autoindent_available    bool
	autoindent_error        bool
	provider_error          bool
	additional_error        bool
	action_error            bool
	focused                 bool = true
	filter_visible          bool = true
	filter_entries          []MenuEntry
	provider_trigger        bool = true
	provider_sort           bool = true
	provider_filter         bool = true
	provider_snippets       bool
	confirm_more            bool
	command_supported       bool = true
	workspace_available     bool = true
	file_entry_available    bool = true
	file_ignored            bool
	worktree_available      bool = true
	missing_buffer          bool
	mapping_missing         bool
	visible_fixture         bool
	edit_snippet            bool
	insert_error            bool
	processed_intents       []CompletionIntent
	processed_ranges        []AnchorRange
	edited_ranges           []AnchorRange
	commit_ranges           []AnchorRange
	linked_ranges           []AnchorRange
	edited_text             string
	edited_mode             ?int
	inserted_snippet_text   string
	inserted_snippet_ranges []ByteRange
	effects                 []EffectKind
	input_texts             []string
	calls                   []string
	contexts                []CompletionContext
	word_ranges             []ByteRange
	word_skip_digits        []bool
	filter_queries          []string
	menu_sources            []MenuSource
	menu_widths             []bool
	menu_completions        [][]string
	menu_snippets           []int
	menu_previous_scrolls   []int
	cache_preserved         int
	merges                  []ByteRange
	errors                  []string
}

struct QueuedJob implements Owned {
	id u64
mut:
	jobs []Job
}

// The test executor, not each native handle, owns pending jobs. Its scoped
// fixture drains this storage before releasing the executor/counters. Native
// handles retain only queue counters; numeric ids only correlate owned jobs.
__global queued_jobs []QueuedJob

struct MockQueue implements Owned {
mut:
	next_id u64
}

fn created(state &arc.Arc[MockState], kind string) {
	mut data := unsafe { state.get() }
	data.created[kind] = (data.created[kind] or { 0 }) + 1
}

fn released(state &arc.Arc[MockState], kind string) {
	mut data := unsafe { state.get() }
	data.released[kind] = (data.released[kind] or { 0 }) + 1
}

fn record(state &arc.Arc[MockState], call string) {
	mut data := unsafe { state.get() }
	data.calls << call.clone()
}

struct MockEntity implements Owned {
	state arc.Arc[MockState]
	kind  string
}

fn (value &MockEntity) release() { released(&value.state, value.kind.clone()) }

fn native_entity(state &arc.Arc[MockState], kind string) Entity {
	created(state, kind.clone())
	return entity(MockEntity{ state: state.clone(), kind: kind })
}

struct SnapshotData implements IClone {
	text                 string
	positions            map[u64]MockPosition
	settings             LanguageSettings
	triggers             []string
	remote_id            u64
	mapping_missing      bool
	visible_fixture      bool
	anchor_identity_base u64
}

struct MockSnapshot implements Owned {
	state arc.Arc[MockState]
	data  SnapshotData
}

fn mock_snapshot_from(state &arc.Arc[MockState], data SnapshotData) Snapshot {
	created(state, 'snapshot')
	return snapshot(MockSnapshot{ state: state.clone(), data: data })
}

fn mock_snapshot(state &arc.Arc[MockState], id u64) Snapshot {
	data := state.get()
	return mock_snapshot_from(state, SnapshotData{
		text:            data.text.clone()
		positions:       if data.formatted {
			data.after_positions.clone()
		} else {
			data.positions.clone()
		}
		settings:        data.settings
		triggers:        data.triggers.clone()
		remote_id:       id
		mapping_missing: data.mapping_missing
		visible_fixture: data.visible_fixture
	})
}

fn (value &MockSnapshot) release() { released(&value.state, 'snapshot') }

fn (value &MockSnapshot) remote_id() u64 { return value.data.remote_id }

fn (value &MockSnapshot) offset(anchor Anchor) int {
	if point := value.data.positions[anchor.identity] {
		return if anchor.bias == .left { point.left } else { point.right }
	}
	return anchor.offset
}

fn (_ &MockSnapshot) anchor_before(anchor Anchor) Anchor { return Anchor{ ...anchor, bias: .left } }

fn (value &MockSnapshot) anchor_at(offset int, bias Bias) Anchor {
	return Anchor{ buffer_id: value.data.remote_id, identity: if value.data.anchor_identity_base > 0 {
		value.data.anchor_identity_base + u64(offset)
	} else {
		u64(0)
	}, offset: offset, bias: bias }
}

fn (_ &MockSnapshot) bias_right(anchor Anchor) Anchor { return Anchor{ ...anchor, bias: .right } }

fn (value &MockSnapshot) map_anchor(anchor Anchor) ?MappedAnchor {
	if value.data.mapping_missing { return none }
	id := if anchor.buffer_id == 0 { value.data.remote_id } else { anchor.buffer_id }
	return MappedAnchor{ anchor: Anchor{ ...anchor, buffer_id: id }, snapshot: mock_snapshot_from(&value.state, SnapshotData{ ...value.data, text: value.data.text.clone(), positions: value.data.positions.clone(), triggers: value.data.triggers.clone(), remote_id: id }) }
}

fn (value &MockSnapshot) map_range(range AnchorRange) ?MappedRange {
	if value.data.mapping_missing || range.start.buffer_id != range.end.buffer_id { return none }
	id := if range.start.buffer_id == 0 { value.data.remote_id } else { range.start.buffer_id }
	return MappedRange{ range: range, snapshot: mock_snapshot_from(&value.state, SnapshotData{ ...value.data, text: value.data.text.clone(), positions: value.data.positions.clone(), triggers: value.data.triggers.clone(), remote_id: id }) }
}

fn (value &MockSnapshot) buffer_range_to_multi(range AnchorRange) ?AnchorRange {
	if value.data.mapping_missing { return none }
	return range
}

fn (value &MockSnapshot) range_to_buffer_ranges(range AnchorRange) []VisibleRange {
	if !value.data.visible_fixture {
		return [VisibleRange{ snapshot: mock_snapshot_from(&value.state, value.data.clone()), offset_range: ByteRange{value.offset(range.start), value.offset(range.end)}, excerpt_range: range }]
	}
	mut result := []VisibleRange{}
	for id in [u64(1), 2, 99] {
		result << VisibleRange{ snapshot: mock_snapshot_from(&value.state, SnapshotData{ ...value.data, text: value.data.text.clone(), positions: value.data.positions.clone(), triggers: value.data.triggers.clone(), remote_id: id }), offset_range: if id == 2 {
			ByteRange{0, 0}
		} else {
			ByteRange{0, 3}
		}, excerpt_range: range }
	}
	return result
}

fn ascii_word(character u8) bool {
	return (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`) || (character >= `0` && character <= `9`) || character == `_`
}

fn (value &MockSnapshot) surrounding_word(anchor Anchor, completion_scope bool) SurroundingWord {
	offset := int_min(value.data.text.len, int_max(0, value.offset(anchor)))
	mut start := offset
	mut end := offset
	for start > 0 && ascii_word(value.data.text[start - 1]) { start-- }
	for end < value.data.text.len && ascii_word(value.data.text[end]) { end++ }
	return SurroundingWord{ range: ByteRange{start, end}, is_word: start < end }
}

fn (value &MockSnapshot) text(range ByteRange) string {
	return value.data.text[range.start..range.end]
}

fn (value &MockSnapshot) entire_text() string { return value.data.text.clone() }

fn (value &MockSnapshot) contains_str_at(offset int, text &string) bool {
	return offset >= 0 && offset + text.len <= value.data.text.len && value.data.text[offset..offset + text.len] == *text
}

fn (value &MockSnapshot) point_at(anchor Anchor) Point {
	offset := int_min(value.data.text.len, value.offset(anchor))
	mut row := u32(0)
	mut column := u32(0)
	for character in value.data.text[..offset].bytes() {
		if character == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{row, column}
}

fn (value &MockSnapshot) max_point() Point {
	return value.point_at(value.anchor_at(value.data.text.len, .right))
}

fn (value &MockSnapshot) clip_point(point Point, bias Bias) Point {
	lines := value.data.text.split('\n')
	row := int_min(int(point.row), lines.len - 1)
	return Point{u32(row), u32(int_min(int(point.column), lines[row].len))}
}

fn (value &MockSnapshot) point_to_offset(point Point) int {
	lines := value.data.text.split('\n')
	mut result := 0
	for row in 0 .. int_min(int(point.row), lines.len - 1) { result += lines[row].len + 1 }
	return result + int(point.column)
}

fn (value &MockSnapshot) settings_at(anchor Anchor) LanguageSettings { return value.data.settings }

fn (_ &MockSnapshot) language_at(anchor Anchor) ?string { return 'Rust' }

fn (value &MockSnapshot) completion_triggers() []string { return value.data.triggers.clone() }

struct MockClassifier implements Owned {
	state arc.Arc[MockState]
}

fn (_ &MockClassifier) is_word(character rune) bool {
	return character <= 127 && ascii_word(u8(character))
}

struct MockUnicode {}

fn (_ &MockUnicode) to_lowercase(text &string) string { return text.to_lower() }

fn (_ &MockUnicode) char_to_lowercase(character rune) string { return character.str().to_lower() }

fn (_ &MockUnicode) is_uppercase(character rune) bool {
	return character >= `A` && character <= `Z`
}

fn (_ &MockUnicode) is_alphanumeric(character rune) bool {
	return (character >= `A` && character <= `Z`) || (character >= `a` && character <= `z`) || (character >= `0` && character <= `9`)
}

struct MockMatcher {}

fn (_ &MockMatcher) match_strings(candidates &[]SnippetMatchCandidate, query &string, smart_case bool, allow_errors bool, max_results int) []SnippetStringMatch {
	mut result := []SnippetStringMatch{}
	for candidate in *candidates {
		if candidate.text.to_lower().starts_with(query.to_lower()) && result.len < max_results {
			result << SnippetStringMatch{ candidate_id: candidate.id, score: 1 }
		}
	}
	return result
}

struct MockOperation implements Owned {
	state arc.Arc[MockState]
	kind  string
mut:
	outputs      []OperationOutput
	entities     []Entity
	snapshots    []Snapshot
	lists        []CompletionList
	snippet_jobs []SnippetJob
}

fn native_operation(state &arc.Arc[MockState], kind string, output OperationOutput, entities []Entity, snapshots []Snapshot, lists []CompletionList) Operation {
	created(state, kind.clone())
	return operation(MockOperation{ state: state.clone(), kind: kind, outputs: [output], entities: entities, snapshots: snapshots, lists: lists })
}

fn (value &MockOperation) wait() !OperationOutput {
	record(&value.state, 'wait:${value.kind}')
	mut state := unsafe { value.state.get() }
	if (value.kind == 'provider' && state.provider_error) || (value.kind == 'additional' && state.additional_error) || (value.kind == 'autoindent' && state.autoindent_error) || (value.kind == 'action' && state.action_error) {
		return MockError{ state: value.state.clone(), message: '${value.kind} failed' }
	}
	if value.kind == 'format' { state.formatted = true }
	mut self := unsafe { value }
	if self.kind == 'snippets' { return self.snippet_jobs[0].run() }
	assert self.outputs.len == 1
	return self.outputs.pop()
}

fn (value &MockOperation) cancel() { record(&value.state, 'cancel:${value.kind}') }

fn (value &MockOperation) release() { released(&value.state, value.kind.clone()) }

struct MockTask implements Owned {
	state arc.Arc[MockState]
	queue arc.Arc[MockQueue]
	id    u64
}

fn (value &MockTask) cancel() {
	mut queue := unsafe { value.queue.get() }
	for mut entry in queued_jobs {
		if entry.id == value.id {
			entry.jobs = []Job{}
			break
		}
	}
}

fn (value &MockTask) release() { released(&value.state, 'task') }

fn cancel_queue(queue &arc.Arc[MockQueue]) {
	mut state := unsafe { queue.get() }
	for mut entry in queued_jobs { entry.jobs = []Job{} }
	queued_jobs.clear()
}

fn run_queued(queue &arc.Arc[MockQueue], id u64) ! {
	mut state := unsafe { queue.get() }
	for index in 0 .. queued_jobs.len {
		if queued_jobs[index].id == id && queued_jobs[index].jobs.len > 0 {
			mut job := queued_jobs[index].jobs.pop()
			defer { drop_owned(job) }
			run_job(mut job)!
			return
		}
	}
	return error('queued job unavailable')
}

fn pending_jobs(queue &arc.Arc[MockQueue]) int {
	mut result := 0
	for index in 0 .. queued_jobs.len { result += queued_jobs[index].jobs.len }
	return result
}

fn plain_completion(text string) Completion {
	return Completion{ new_text: text.clone(), label: SnippetCodeLabel{ text: text.clone(), filter_range: SnippetByteRange{0, text.len} }, source: CompletionSource{ kind: .lsp, server_id: 7 } }
}

fn response_output(state &arc.Arc[MockState]) OperationOutput {
	mut responses := []CompletionResponse{}
	for spec in state.get().responses {
		mut values := []Completion{}
		for text in spec.texts { values << plain_completion(text.clone()) }
		responses << CompletionResponse{ completions: values, display_options: DisplayOptions{ dynamic_width: spec.dynamic_width }, is_incomplete: spec.incomplete }
	}
	return OperationOutput{ responses: responses }
}

struct MockProvider implements Drop {
mut:
	state   arc.Arc[MockState]
	capture Entity
}

@[markused]
fn (mut value MockProvider) drop() {
	mut state := unsafe { value.state.get() }
	state.provider_drops++
	value.capture.drop()
	value.state.drop()
}

fn mock_provider(state &arc.Arc[MockState]) Provider {
	return provider(MockProvider{ state: state.clone(), capture: native_entity(state, 'provider_context') })
}

fn (value &MockProvider) completions(buffer &Entity, position Anchor, context CompletionContext, editor_context &Entity) Operation {
	mut state := unsafe { value.state.get() }
	state.contexts << context
	return native_operation(&value.state, 'provider', response_output(&value.state), [
		buffer.clone(),
		value.capture.clone(),
	], []Snapshot{}, []CompletionList{})
}

fn (value &MockProvider) resolve_completions(buffer Entity, indices []int, completions CompletionList, editor_context &Entity) Operation {
	return native_operation(&value.state, 'resolve', OperationOutput{ resolved: true }, [
		buffer,
		value.capture.clone(),
	], []Snapshot{}, [completions])
}

fn (value &MockProvider) apply_additional_edits_for_completion(buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange, editor_context &Entity) Operation {
	assert push_to_history
	mut state := unsafe { value.state.get() }
	state.commit_ranges = ranges
	return native_operation(&value.state, 'additional', OperationOutput{ transaction: state.additional_transaction }, [
		buffer,
		value.capture.clone(),
	], []Snapshot{}, [completions])
}

fn (value &MockProvider) is_completion_trigger(buffer &Entity, position Anchor, text &string, trigger_in_words bool) bool {
	return value.state.get().provider_trigger
}

fn (_ &MockProvider) selection_changed(mat ?&SnippetStringMatch, editor_context &Entity) {}

fn (value &MockProvider) sort_completions() bool { return value.state.get().provider_sort }

fn (value &MockProvider) filter_completions() bool { return value.state.get().provider_filter }

fn (value &MockProvider) show_snippets() bool { return value.state.get().provider_snippets }

struct MockConfirmation implements Drop {
mut:
	state arc.Arc[MockState]
}

fn (value &MockConfirmation) confirm(intent CompletionIntent, context &Entity) bool {
	mut state := unsafe { value.state.get() }
	state.confirm_intents << intent
	return state.confirm_more
}

@[markused]
fn (mut value MockConfirmation) drop() {
	mut state := unsafe { value.state.get() }
	state.confirmation_drops++
	value.state.drop()
}

struct MockApi implements Owned {
	state arc.Arc[MockState]
	queue arc.Arc[MockQueue]
}

fn (value &MockApi) spawn(job Job) Task {
	mut queue := unsafe { value.queue.get() }
	id := queue.next_id
	queue.next_id++
	queued_jobs << QueuedJob{ id: id, jobs: [job] }
	created(&value.state, 'task')
	return task(MockTask{ state: value.state.clone(), queue: value.queue.clone(), id: id })
}

fn (value &MockApi) multi_snapshot(context &Entity) Snapshot {
	return mock_snapshot(&value.state, 1)
}

fn (value &MockApi) buffer_snapshot(buffer &Entity) Snapshot {
	return mock_snapshot(&value.state, 1)
}

fn (value &MockApi) buffer_for_id(context &Entity, id u64) ?Entity {
	if value.state.get().missing_buffer || id == 99 { return none }
	return native_entity(&value.state, 'buffer')
}

fn (_ &MockApi) visible_range(context &Entity, snapshot &Snapshot) AnchorRange {
	return AnchorRange{snapshot.borrow().anchor_at(0, .left), snapshot.borrow().anchor_at(3, .right)}
}

fn (value &MockApi) worktree_for_id(project &Entity, id u64) ?Entity {
	if !value.state.get().worktree_available { return none }
	return native_entity(&value.state, 'worktree')
}

fn (value &MockApi) entry_for_id(worktree &Entity, id u64) ?WorktreeEntry {
	if !value.state.get().file_entry_available { return none }
	return WorktreeEntry{ ignored: value.state.get().file_ignored }
}

fn (value &MockApi) text_system(context &Entity) Entity {
	return native_entity(&value.state, 'text_system')
}

fn (value &MockApi) create_style(context &Entity) Entity {
	return native_entity(&value.state, 'style')
}

fn (_ &MockApi) rem_size(context &Entity) f32 { return 16 }

fn (value &MockApi) shared_scroll_anchor(context &Entity) Entity {
	return native_entity(&value.state, 'scroll')
}

fn (_ &MockApi) visible_rows(context &Entity) ?f32 { return f32(40) }

fn (_ &MockApi) vertical_scroll_margin(context &Entity) f32 { return 3 }

fn (value &MockApi) words(snapshot Snapshot, range ByteRange, skip_digits bool) Operation {
	mut state := unsafe { value.state.get() }
	state.word_ranges << range
	state.word_skip_digits << skip_digits
	return native_operation(&value.state, 'words', OperationOutput{ words: state.word_values.clone() }, []Entity{}, [snapshot], []CompletionList{})
}

fn (value &MockApi) snippet_work(project &Entity, buffer &Entity, position Anchor) SnippetWork {
	mut owned_snapshot := mock_snapshot(&value.state, 1)
	defer { owned_snapshot.drop() }
	return SnippetWork{ snapshot: owned_snapshot.clone(), cursor: position, text: owned_snapshot.borrow().entire_text(), position: owned_snapshot.borrow().offset(position), scopes: value.state.get().scopes.clone(), classifier: MockClassifier{ state: value.state.clone() }, unicode: MockUnicode{}, matcher: MockMatcher{} }
}

fn (value &MockApi) background_snippets(job SnippetJob) Operation {
	created(&value.state, 'snippets')
	record(&value.state, 'schedule:snippets')
	return operation(MockOperation{ state: value.state.clone(), kind: 'snippets', snippet_jobs: [job] })
}

fn (value &MockApi) project_is_via_collab(project &Entity) bool {
	return value.state.get().via_collab
}

fn (value &MockApi) on_type_format(project &Entity, buffer Entity, position Anchor, input string, push_to_host_history bool) ?Operation {
	assert push_to_host_history
	record(&value.state, 'format-request:${input}')
	if !value.state.get().format_available {
		drop_owned(buffer)
		return none
	}
	return native_operation(&value.state, 'format', OperationOutput{ transaction: value.state.get().format_transaction }, [
		buffer,
		project.clone(),
	], []Snapshot{}, []CompletionList{})
}

fn (value &MockApi) wait_for_autoindent(buffer &Entity) ?Operation {
	if !value.state.get().autoindent_available { return none }
	return native_operation(&value.state, 'autoindent', OperationOutput{}, [buffer.clone()], []Snapshot{}, []CompletionList{})
}

fn (value &MockApi) edited_ranges(buffer &Entity, transaction Transaction) []ByteRange {
	return value.state.get().format_ranges.clone()
}

fn (value &MockApi) push_transaction(buffer &Entity, transaction Transaction) {
	record(&value.state, 'push:${transaction.id}')
}

fn (value &MockApi) finalize_buffer_transaction(buffer &Entity) {
	record(&value.state, 'finalize-buffer')
}

fn (value &MockApi) effect(context &Entity, effect Effect) {
	mut state := unsafe { value.state.get() }
	state.effects << effect.kind
	if effect.kind == .input_handled { state.input_texts << effect.text.clone() }
	if effect.kind == .refresh_prediction_completion_accepted {
		assert effect.refresh_debounce
		assert !effect.refresh_user_requested
	}
}

struct MockMenu implements Owned {
	state       arc.Arc[MockState]
	buffer      Entity
	completions CompletionList
	captures    []Entity
}

fn (value &MockMenu) release() { released(&value.state, 'menu') }

fn (value &MockApi) create_menu(init &MenuInit) Entity {
	mut state := unsafe { value.state.get() }
	state.menu_sources << init.source
	state.menu_widths << init.display_options.dynamic_width
	mut texts := []string{}
	mut snippets := 0
	values := init.completions.borrow()
	for index in 0 .. values.len {
		texts << (*values)[index].new_text.clone()
		snippets += (*values)[index].snippet_details.len
	}
	state.menu_completions << texts
	state.menu_snippets << snippets
	state.menu_previous_scrolls << init.previous_scroll.len
	mut captures := []Entity{}
	for index in 0 .. init.languages.len { captures << init.languages[index].clone() }
	for index in 0 .. init.previous_scroll.len { captures << init.previous_scroll[index].clone() }
	created(&value.state, 'menu')
	return entity(MockMenu{ state: value.state.clone(), buffer: init.buffer.clone(), completions: init.completions.clone(), captures: captures })
}

fn (value &MockApi) filter_existing_menu(menu &Menu, query string, position Anchor, buffer &Entity, providers []Provider) Operation {
	mut state := unsafe { value.state.get() }
	state.filter_queries << query
	drop_owned(providers)
	mut entries := state.filter_entries.clone()
	if entries.len == 0 {
		for index in 0 .. menu.completions.borrow().len {
			entries << MenuEntry{ is_match: true, candidate_id: index }
		}
	}
	return native_operation(&value.state, 'cached_filter', OperationOutput{ entries: entries, visible: state.filter_visible }, [
		buffer.clone(),
		menu.native.clone(),
	], []Snapshot{}, [menu.completions.clone()])
}

fn (value &MockApi) async_filter(menu &Menu, query string, position Anchor, buffer Entity) Operation {
	mut state := unsafe { value.state.get() }
	state.filter_queries << query
	mut entries := state.filter_entries.clone()
	if entries.len == 0 {
		for index in 0 .. menu.completions.borrow().len {
			entries << MenuEntry{ is_match: true, candidate_id: index }
		}
	}
	return native_operation(&value.state, 'filter', OperationOutput{ entries: entries, visible: state.filter_visible }, [
		buffer,
		menu.native.clone(),
	], []Snapshot{}, [menu.completions.clone()])
}

fn (value &MockApi) set_filter_results(menu &Menu, entries &[]MenuEntry, providers []Provider) MenuFilterResult {
	drop_owned(providers)
	mut selected := 0
	for index, entry in *entries {
		if entry.is_match {
			selected = index
			break
		}
	}
	return MenuFilterResult{ entries: entries.clone(), selected_item: selected, visible: value.state.get().filter_visible && entries.len > 0 }
}

fn (value &MockApi) menu_scroll_handle(menu &Menu) Entity {
	return native_entity(&value.state, 'scroll')
}

fn (value &MockApi) code_action_scroll_handle(menu &Entity) Entity {
	return native_entity(&value.state, 'code-action-scroll')
}

fn (value &MockApi) preserve_markdown_cache(menu &Menu, previous &Menu) {
	mut state := unsafe { value.state.get() }
	state.cache_preserved++
}

fn (value &MockApi) workspace_languages(context &Entity) []Entity {
	return [native_entity(&value.state, 'languages')]
}

fn (value &MockApi) is_focused(context &Entity) bool { return value.state.get().focused }

fn (value &MockApi) editor_settings() EditorSettings { return value.state.get().global_settings }

fn (value &MockApi) process_completion_for_edit(completion &Completion, intent CompletionIntent, buffer &Entity, position Anchor) CompletionEdit {
	mut state := unsafe { value.state.get() }
	state.processed_intents << intent
	state.processed_ranges << completion.replace_range
	return CompletionEdit{ new_text: completion.new_text.clone(), replace_range: if intent == .complete_with_insert {
		completion.source.insert_range or { completion.replace_range }
	} else {
		completion.replace_range
	}, snippets: if state.edit_snippet {
		[SnippetEdit{ text: 'unprocessed'.clone(), native: [native_entity(&value.state, 'parsed-snippet')] }]
	} else {
		[]SnippetEdit{}
	} }
}

fn (value &MockApi) begin_transaction(context &Entity) { record(&value.state, 'begin') }

fn (value &MockApi) insert_snippet(context &Entity, ranges &[]ByteRange, snippet SnippetEdit) ! {
	mut state := unsafe { value.state.get() }
	state.inserted_snippet_text = snippet.text.clone()
	state.inserted_snippet_ranges = ranges.clone()
	drop_owned(snippet)
	if state.insert_error {
		return MockError{ state: value.state.clone(), message: 'bad snippet'.clone() }
	}
}

fn (value &MockApi) edit(context &Entity, ranges &[]AnchorRange, text &string, autoindent ?int) {
	mut state := unsafe { value.state.get() }
	state.edited_ranges = ranges.clone()
	state.edited_text = text.clone()
	state.edited_mode = autoindent
}

fn (value &MockApi) new_linked_edits(context &Entity) Entity {
	return native_entity(&value.state, 'linked')
}

fn (value &MockApi) push_linked_edit(linked &Entity, context &Entity, range AnchorRange, text &string) {
	mut state := unsafe { value.state.get() }
	state.linked_ranges << range
}

fn (value &MockApi) apply_linked_edits(linked &Entity) { record(&value.state, 'linked-apply') }

fn (value &MockApi) end_transaction(context &Entity) ?u64 {
	record(&value.state, 'end')
	return value.state.get().initial_transaction
}

fn (value &MockApi) invalidate_autoclose(context &Entity, selections &[]Selection, snapshot &Snapshot) {
	record(&value.state, 'invalidate-autoclose')
}

fn (value &MockApi) lsp_store(project &Entity) Entity {
	return native_entity(&value.state, 'lsp_store')
}

fn (_ &MockApi) minimum_buffer_range(buffer_id u64) AnchorRange {
	return AnchorRange{Anchor{ buffer_id: buffer_id }, Anchor{ buffer_id: buffer_id }}
}

fn (value &MockApi) execute_commands(lsp_store &Entity, server_id uint) ?[]string {
	return if value.state.get().command_supported { ['after-completion'] } else { []string{} }
}

fn (value &MockApi) apply_code_action(lsp_store &Entity, buffer Entity, action CodeAction, push_to_history bool) Operation {
	assert !push_to_history
	assert action.command.command == 'after-completion'
	record(&value.state, 'command')
	return native_operation(&value.state, 'action', OperationOutput{ project_transaction: [native_entity(&value.state, 'project_transaction')] }, [
		buffer,
		lsp_store.clone(),
	], []Snapshot{}, []CompletionList{})
}

fn (value &MockApi) workspace(context &Entity) ?Entity {
	if !value.state.get().workspace_available { return none }
	return native_entity(&value.state, 'workspace')
}

fn (value &MockApi) open_project_transaction(editor WeakEditor, workspace WeakEntity, transaction Entity, title string) Operation {
	mut owner := workspace.upgrade() or { panic('workspace expired before open') }
	owner.drop()
	drop_owned(editor)
	drop_owned(workspace)
	record(&value.state, 'open:${title}')
	return native_operation(&value.state, 'open', OperationOutput{}, [transaction], []Snapshot{}, []CompletionList{})
}

fn (value &MockApi) merge_transactions(context &Entity, additional u64, initial u64) {
	mut state := unsafe { value.state.get() }
	state.merges << ByteRange{int(additional), int(initial)}
}

fn (value &MockApi) project_completions(project &Entity, buffer &Entity, position Anchor, context CompletionContext) Operation {
	mut state := unsafe { value.state.get() }
	state.contexts << context
	return native_operation(&value.state, 'provider', response_output(&value.state), [
		project.clone(),
		buffer.clone(),
	], []Snapshot{}, []CompletionList{})
}

fn (value &MockApi) resolve_completions(project &Entity, buffer Entity, indices []int, completions CompletionList) Operation {
	return native_operation(&value.state, 'resolve', OperationOutput{ resolved: true }, [
		project.clone(),
		buffer,
	], []Snapshot{}, [completions])
}

fn (value &MockApi) additional_edits(project &Entity, buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange) Operation {
	assert push_to_history
	mut state := unsafe { value.state.get() }
	state.commit_ranges = ranges
	return native_operation(&value.state, 'additional', OperationOutput{ transaction: state.additional_transaction }, [
		project.clone(),
		buffer,
	], []Snapshot{}, [completions])
}

fn (value &MockApi) log_error(message &string) {
	mut state := unsafe { value.state.get() }
	state.errors << message.clone()
}

struct Fixture implements Owned {
mut:
	state  arc.Arc[MockState]
	queue  arc.Arc[MockQueue]
	api    Api
	editor Editor
}

fn fixture(text string, position int) Fixture {
	assert queued_jobs.len == 0
	state := arc.new(MockState{ text: text })
	queue := arc.new(MockQueue{})
	api := api(MockApi{ state: state.clone(), queue: queue.clone() })
	anchor := Anchor{ buffer_id: 1, offset: position, bias: .right }
	editor := new_editor(api.clone(), native_entity(&state, 'context'), [native_entity(&state, 'project')], [Selection{ id: 1, start: anchor, end: anchor }])
	return Fixture{ state: state.clone(), queue: queue.clone(), api: api.clone(), editor: editor }
}

fn (mut fixture Fixture) finish() {
	fixture.editor.drop()
	cancel_queue(&fixture.queue)
	fixture.api.drop()
	fixture.queue.drop()
	assert fixture.state.get().created == fixture.state.get().released
	assert fixture.state.strong_count() == 1, 'remaining native captures: ${fixture.state.strong_count()}'
	fixture.state.drop()
}

fn menu_for(fixture &Fixture, items CompletionList, position Anchor, id u64, source MenuSource, query ?string, incomplete bool) Menu {
	mut entries := []MenuEntry{}
	for index in 0 .. items.borrow().len {
		entries << MenuEntry{ is_match: true, candidate_id: index }
	}
	return Menu{ id: id, source: source, initial_position: position, initial_query: query, is_incomplete: incomplete, buffer: native_entity(&fixture.state, 'buffer'), completions: items, native: native_entity(&fixture.state, 'existing-menu'), entries: entries, visible: true }
}

fn test_provider_replacement_shares_one_captured_owner_until_last_release() {
	mut fixture := fixture('al', 2)
	mut first := mock_provider(&fixture.state)
	mut retained := first.clone()
	fixture.editor.set_completion_provider([first.clone()])
	assert first.strong_count() == 3
	first.drop()
	fixture.editor.set_completion_provider([]Provider{})
	assert fixture.state.get().provider_drops == 0
	assert retained.strong_count() == 1
	retained.drop()
	assert fixture.state.get().provider_drops == 1
	assert fixture.state.get().released['provider_context'] == 1
	fixture.finish()
}

fn test_input_overrides_pending_rename_and_explicit_word_request() {
	mut fixture := fixture('alpha al', 8)
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.set_show_completions_on_input(false)
	letter := 'l'
	fixture.editor.trigger_completion_on_input(&letter, false)
	assert pending_jobs(&fixture.queue) == 0
	fixture.editor.set_flag(.pending_rename, true)
	fixture.editor.show_completions()
	assert pending_jobs(&fixture.queue) == 0
	fixture.editor.set_flag(.pending_rename, false)
	fixture.editor.show_word_completions()
	assert pending_jobs(&fixture.queue) == 1
	assert fixture.state.get().contexts.len == 0
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.editor.has_visible_completions_menu()
	assert fixture.state.get().menu_sources[0] == MenuSource{ kind: .words, ignore_threshold: true }
	assert fixture.state.get().word_skip_digits == [true]
	fixture.finish()
}

fn test_cached_complete_menu_filters_prefix_and_cancels_older_tasks() {
	mut fixture := fixture('alpha alm', 9)
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	assert pending_jobs(&fixture.queue) == 1
	anchor := Anchor{ buffer_id: 1, offset: 9, bias: .right }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([plain_completion('almanac')]), anchor, 8, MenuSource{}, 'al', false))
	fixture.editor.show_completions()
	assert pending_jobs(&fixture.queue) == 1
	run_queued(&fixture.queue, 1) or { panic(err) }
	assert pending_jobs(&fixture.queue) == 0
	assert fixture.state.get().filter_queries == ['alm']
	assert fixture.editor.menu_id() == ?u64(8)
	assert 'cancel:provider' in fixture.state.get().calls
	fixture.finish()
}

fn test_empty_query_hides_cached_results_before_trigger_character_request() {
	mut fixture := fixture('object.', 7)
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	anchor := Anchor{ buffer_id: 1, offset: 7, bias: .right }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([plain_completion('old')]), anchor, 8, MenuSource{}, 'object', false))
	dot := '.'
	fixture.editor.trigger_completion_on_input(&dot, false)
	assert fixture.editor.menu_id() == none
	assert fixture.state.get().contexts.len == 1
	assert fixture.state.get().contexts[0].trigger_kind == .trigger_character
	assert fixture.state.get().contexts[0].trigger_character == ?string('.')
	assert pending_jobs(&fixture.queue) == 1
	fixture.finish()
}

fn test_provider_words_and_snippets_merge_order_options_and_owned_metadata() {
	mut fixture := fixture('alpha al', 8)
	mut state := unsafe { fixture.state.get() }
	state.responses = [MockResponse{ texts: ['alpha'], dynamic_width: true },
		MockResponse{ texts: ['alpine'], incomplete: true, dynamic_width: false }]
	state.word_values = [Word{ text: 'alpha' }, Word{ text: 'al' }, Word{ text: 'albatross' }]
	state.provider_snippets = true
	state.scopes = [SnippetScope{ default_scope: 'rust', snippets: [SnippetDefinition{ name: 'all helper', prefix: ['all'], body: r'all(${1})', description: 'body' }] }]
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.editor.has_visible_completions_menu()
	assert state.menu_completions == [['alpha', 'alpine', 'albatross', r'all(${1})']]
	assert state.menu_widths == [false]
	assert state.menu_snippets == [1]
	assert state.calls[0] == 'schedule:snippets'
	mut guard := read_recover(&fixture.editor.cell)
	menu := &guard.get().completion_menu[0]
	assert menu.is_incomplete
	values := menu.completions.borrow()
	assert (*values)[2].source.kind == .buffer_word
	assert (*values)[2].insert_text_mode == ?int(1)
	assert (*values)[3].source.server_id == ~uint(0)
	assert (*values)[3].snippet_details[0].source.lsp_completion.sort_text == ?string('􏿿')
	guard.drop()
	fixture.finish()
}

fn test_fallback_uses_nonempty_response_list_and_cancels_word_future() {
	mut fixture := fixture('al', 2)
	mut state := unsafe { fixture.state.get() }
	state.settings = LanguageSettings{ completions: CompletionSettings{ words: .fallback, words_min_length: 1 } }
	state.responses = [MockResponse{}]
	fixture.editor.set_flag(.show_predictions_in_menu, true)
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert state.menu_completions.len == 0
	assert 'cancel:words' in state.calls
	assert EffectKind.update_edit_prediction in state.effects
	assert !fixture.editor.has_visible_completions_menu()
	fixture.finish()
}

fn test_provider_failure_keeps_word_fallback_and_logs_error() {
	mut fixture := fixture('alpha al2', 9)
	mut state := unsafe { fixture.state.get() }
	state.provider_error = true
	state.settings = LanguageSettings{ completions: CompletionSettings{ words: .fallback, words_min_length: 2 } }
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.editor.has_visible_completions_menu()
	assert state.word_skip_digits == [false]
	assert state.errors == ['provider failed']
	assert state.error_drops == 1
	assert state.menu_completions[0] == ['albatross', 'alpha']
	fixture.finish()
}

fn test_editor_drop_cancels_future_captures_and_weak_editor_expires() {
	mut fixture := fixture('alpha al', 8)
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	mut weak := fixture.editor.downgrade()
	fixture.editor.show_completions()
	assert pending_jobs(&fixture.queue) == 1
	assert fixture.state.get().provider_drops == 0
	fixture.editor.drop()
	assert weak.upgrade() == none
	assert pending_jobs(&fixture.queue) == 0
	assert fixture.state.get().provider_drops == 1
	assert 'cancel:provider' in fixture.state.get().calls
	assert 'cancel:words' in fixture.state.get().calls
	weak.drop()
	fixture.finish()
}

fn test_formatting_pins_only_contiguous_formatter_displacement_and_keeps_history_order() {
	mut fixture := fixture('ab  cd', 2)
	mut state := unsafe { fixture.state.get() }
	state.via_collab = true
	state.autoindent_available = true
	state.positions[11] = MockPosition{2, 2}
	state.after_positions[11] = MockPosition{2, 4}
	state.format_ranges = [ByteRange{0, 1}, ByteRange{2, 3}, ByteRange{3, 4}]
	anchor := Anchor{ buffer_id: 1, identity: 11, offset: 2, bias: .right }
	fixture.editor.set_selections([Selection{ id: 1, start: anchor, end: anchor, goal: 9 }], 1)
	mut task := fixture.editor.trigger_on_type_formatting('é'.clone()) or { panic('missing formatting task') }
	run_queued(&fixture.queue, 0) or { panic(err) }
	selections := fixture.editor.selections()
	assert selections[0].start.bias == .left
	assert selections[0].start == selections[0].end
	assert selections[0].goal == none
	assert state.calls == ['format-request:é', 'wait:autoindent', 'wait:format', 'push:71',
		'finalize-buffer']
	assert state.effects == [.select_anchors_no_scroll, .refresh_document_highlights]
	task.drop()
	fixture.finish()
}

fn test_formatting_gap_and_user_movement_do_not_reposition_cursor() {
	mut fixture := fixture('ab cd', 2)
	mut state := unsafe { fixture.state.get() }
	state.positions[11] = MockPosition{2, 2}
	state.after_positions[11] = MockPosition{2, 5}
	state.format_ranges = [ByteRange{2, 3}, ByteRange{4, 5}]
	anchor := Anchor{ buffer_id: 1, identity: 11, offset: 2, bias: .right }
	fixture.editor.set_selections([Selection{ id: 1, start: anchor, end: anchor }], 1)
	assert fixture.editor.trigger_on_type_formatting('') == none
	assert fixture.editor.trigger_on_type_formatting('ab') == none
	mut task := fixture.editor.trigger_on_type_formatting(';') or { panic('missing formatting') }
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.editor.selections()[0].head() == anchor
	assert state.effects == [.refresh_document_highlights]
	task.drop()
	fixture.finish()
}

fn test_format_future_keeps_buffer_alive_after_editor_drop_and_releases_on_error() {
	mut fixture := fixture('al', 2)
	mut task := fixture.editor.trigger_on_type_formatting(';') or { panic('missing formatting') }
	fixture.editor.drop()
	assert pending_jobs(&fixture.queue) == 1
	assert (fixture.state.get().released['format'] or { 0 }) == 0
	run_queued(&fixture.queue, 0) or {
		assert err.msg().contains('editor dropped')
		drop_owned(err)
	}
	assert fixture.state.get().released['format'] == 1
	assert 'cancel:format' in fixture.state.get().calls
	task.drop()
	fixture.finish()
}

fn test_completion_multicursor_prefix_suffix_command_and_transaction_merge_retain_callbacks() {
	mut fixture := fixture('foobar foobar xx', 3)
	mut state := unsafe { fixture.state.get() }
	state.global_settings = EditorSettings{ auto_signature_help: true }
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.set_flag(.linked_edits_enabled, true)
	fixture.editor.set_flag(.show_predictions_in_menu, true)
	mut selections := []Selection{}
	for index, position in [3, 10, 15] {
		anchor := Anchor{ buffer_id: 1, offset: position, bias: .right }
		selections << Selection{ id: u64(index + 1), start: anchor, end: anchor }
	}
	fixture.editor.set_selections(selections, 1)
	position := Anchor{ buffer_id: 1, offset: 3, bias: .right }
	replace := AnchorRange{Anchor{ buffer_id: 1, offset: 0 }, Anchor{ buffer_id: 1, offset: 6, bias: .right }}
	item := Completion{
		replace_range:    replace
		new_text:         'fooz'.clone()
		label:            SnippetCodeLabel{ text: 'fooz'.clone() }
		source:           CompletionSource{ kind: .lsp, server_id: 7, command: LspCommand{ command: 'after-completion'.clone(), title: 'post action'.clone(), arguments: ['x'.clone()] } }
		insert_text_mode: 1
		confirm:          [confirmation(MockConfirmation{ state: fixture.state.clone() })]
	}
	fixture.editor.install_menu(menu_for(&fixture, completion_list([item]), position, 9, MenuSource{}, 'foo', false))
	mut task := fixture.editor.confirm_completion(none) or { panic('missing completion task') }
	assert !fixture.editor.has_visible_completions_menu()
	assert state.edited_ranges.len == 3
	assert state.edited_ranges[0].start.offset == 0 && state.edited_ranges[0].end.offset == 6
	assert state.edited_ranges[1].start.offset == 7 && state.edited_ranges[1].end.offset == 13
	assert state.edited_ranges[2].start.offset == 15 && state.edited_ranges[2].end.offset == 15
	assert state.commit_ranges.len == 3
	assert state.linked_ranges.len == 3
	assert state.edited_text == 'fooz'
	assert state.edited_mode == none
	assert state.input_texts == ['z']
	assert state.confirm_intents == [.complete]
	assert state.confirmation_drops == 0
	assert EffectKind.show_signature_help in state.effects
	assert EffectKind.finalize_last_transaction in state.effects
	assert EffectKind.discard_prediction_rejected in state.effects
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert state.merges == [ByteRange{72, 70}]
	assert 'command' in state.calls
	assert 'open:post action' in state.calls
	assert state.confirmation_drops == 1
	task.drop()
	fixture.finish()
}

fn test_read_only_confirmations_preserve_menu_while_compose_uses_source_intent() {
	mut fixture := fixture('al', 2)
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	item := Completion{ replace_range: AnchorRange{Anchor{ buffer_id: 1 }, position}, new_text: 'alpha', label: SnippetCodeLabel{ text: 'alpha' } }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([item]), position, 5, MenuSource{}, 'al', false))
	fixture.editor.set_flag(.read_only, true)
	assert fixture.editor.confirm_completion(none) == none
	assert fixture.editor.confirm_completion_insert() == none
	assert fixture.editor.confirm_completion_replace() == none
	assert fixture.editor.has_visible_completions_menu()
	assert fixture.editor.compose_completion(none) == none
	assert fixture.state.get().processed_intents == [.compose]
	assert fixture.state.get().edited_text == 'alpha'
	assert EffectKind.finalize_last_transaction !in fixture.state.get().effects
	fixture.finish()
}

fn test_snippet_edit_errors_keep_transaction_sequence_and_insert_intent_range() {
	mut fixture := fixture('foobar', 3)
	mut state := unsafe { fixture.state.get() }
	state.edit_snippet = true
	state.insert_error = true
	position := Anchor{ buffer_id: 1, offset: 3, bias: .right }
	item := Completion{ replace_range: AnchorRange{Anchor{ buffer_id: 1 }, Anchor{ buffer_id: 1, offset: 6 }}, new_text: 'fooz', source: CompletionSource{ insert_range: AnchorRange{Anchor{ buffer_id: 1 }, position} } }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([item]), position, 5, MenuSource{}, 'foo', false))
	assert fixture.editor.confirm_completion_insert() == none
	assert state.processed_intents == [.complete_with_insert]
	assert state.inserted_snippet_text == 'fooz'
	assert state.inserted_snippet_ranges == [ByteRange{0, 3}]
	assert state.errors == ['bad snippet']
	assert state.error_drops == 1
	assert state.calls == ['begin', 'linked-apply', 'end', 'invalidate-autoclose']
	fixture.finish()
}

fn test_additional_edit_failure_releases_captured_completion_and_skips_command_and_merge() {
	mut fixture := fixture('al', 2)
	mut state := unsafe { fixture.state.get() }
	state.additional_error = true
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	item := Completion{ replace_range: AnchorRange{Anchor{ buffer_id: 1 }, position}, new_text: 'alpha', confirm: [confirmation(MockConfirmation{ state: fixture.state.clone() })], source: CompletionSource{ kind: .lsp, command: LspCommand{ command: 'after-completion', title: 'command' } } }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([item]), position, 5, MenuSource{}, 'al', false))
	mut task := fixture.editor.confirm_completion_replace() or { panic('no task') }
	run_queued(&fixture.queue, 0) or {
		assert err.msg() == 'additional failed'
		drop_owned(err)
	}
	assert state.confirmation_drops == 1
	assert state.merges.len == 0
	assert 'command' !in state.calls
	task.drop()
	fixture.finish()
}

fn test_layout_visible_ranges_and_lsp_file_relevance_release_all_native_leases() {
	mut fixture := fixture('alpha', 3)
	mut state := unsafe { fixture.state.get() }
	state.visible_fixture = true
	{
		layout := fixture.editor.text_layout_details()
		assert layout.rem_size == 16
		assert layout.visible_rows == ?f32(40)
		assert layout.vertical_scroll_margin == 3
		drop_owned(layout)
	}
	{
		buffers := fixture.editor.visible_buffers()
		assert buffers.len == 1
		drop_owned(buffers)
		ranges := fixture.editor.visible_buffer_ranges()
		assert ranges.len == 2
		assert ranges[0].snapshot.borrow().remote_id() == 1
		assert ranges[1].snapshot.borrow().remote_id() == 99
		drop_owned(ranges)
	}
	assert !fixture.editor.is_lsp_relevant(none)
	assert !fixture.editor.is_lsp_relevant(BufferFile{})
	assert !fixture.editor.is_lsp_relevant(BufferFile{ project_file: true })
	file := BufferFile{ project_file: true, entry_id: u64(4), worktree_id: 3 }
	assert fixture.editor.is_lsp_relevant(file)
	state.file_ignored = true
	assert !fixture.editor.is_lsp_relevant(file)
	state.file_ignored = false
	state.file_entry_available = false
	assert !fixture.editor.is_lsp_relevant(file)
	state.file_entry_available = true
	state.worktree_available = false
	assert !fixture.editor.is_lsp_relevant(file)
	fixture.finish()
}

fn test_project_provider_trigger_forwarding_and_default_owned_arguments() {
	mut fixture := fixture('al', 2)
	mut buffer := native_entity(&fixture.state, 'buffer')
	mut project_provider := ProjectProvider{ api: fixture.api.clone(), project: native_entity(&fixture.state, 'project-provider') }
	position := Anchor{ buffer_id: 1, offset: 2 }
	empty := ''
	pair := 'ab'
	letter := 'a'
	dot := '.'
	assert !project_provider.is_completion_trigger(&buffer, position, &empty, true)
	assert !project_provider.is_completion_trigger(&buffer, position, &pair, true)
	assert !project_provider.is_completion_trigger(&buffer, position, &letter, false)
	assert project_provider.is_completion_trigger(&buffer, position, &letter, true)
	assert project_provider.is_completion_trigger(&buffer, position, &dot, false)
	assert project_provider.show_snippets()
	mut request := project_provider.completions(&buffer, position, CompletionContext{}, &buffer)
	output := request.wait() or { panic(err) }
	assert output.responses.len == 1
	drop_owned(output)
	request.drop()
	mut resolving := project_provider.resolve_completions(buffer.clone(), [0], completion_list([plain_completion('alpha')]), &buffer)
	assert (resolving.wait() or { panic(err) }).resolved
	resolving.drop()
	mut additional := project_provider.apply_additional_edits_for_completion(buffer.clone(), completion_list([]Completion{}), 0, true, []AnchorRange{}, &buffer)
	assert (additional.wait() or { panic(err) }).transaction == ?Transaction(Transaction{ id: 72 })
	additional.drop()
	defaults := ProviderDefaults{}
	assert defaults.sort_completions() && defaults.filter_completions() && !defaults.show_snippets()
	mut default_resolve := defaults.resolve_completions(native_entity(&fixture.state, 'default-buffer'), [0], completion_list([Completion{ confirm: [confirmation(MockConfirmation{ state: fixture.state.clone() })] }]), &buffer)
	assert fixture.state.get().confirmation_drops == 1
	assert !(default_resolve.wait() or { panic(err) }).resolved
	default_resolve.drop()
	mut default_additional := defaults.apply_additional_edits_for_completion(native_entity(&fixture.state, 'default-buffer'), completion_list([]Completion{}), 0, true, []AnchorRange{}, &buffer)
	assert (default_additional.wait() or { panic(err) }).transaction == none
	default_additional.drop()
	drop_owned(project_provider)
	buffer.drop()
	fixture.finish()
}

struct MockError implements Drop {
mut:
	state   arc.Arc[MockState]
	message string
}

fn (value &MockError) msg() string { return value.message.clone() }

fn (_ &MockError) code() int { return 1 }

@[markused]
fn (mut value MockError) drop() {
	mut state := unsafe { value.state.get() }
	state.error_drops++
	value.message = ''
	value.state.drop()
}

fn test_initial_filter_selects_first_match_after_header() {
	mut fixture := fixture('al', 2)
	mut state := unsafe { fixture.state.get() }
	state.filter_entries = [MenuEntry{}, MenuEntry{ is_match: true, candidate_id: 1 }]
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	mut accepted := fixture.editor.confirm_completion(none) or { panic('header was selected') }
	assert state.edited_text == 'alpine'
	accepted.drop()
	fixture.finish()
}

fn test_cached_filter_updates_entries_selection_and_visibility_before_confirm() {
	mut fixture := fixture('al', 2)
	mut state := unsafe { fixture.state.get() }
	state.filter_entries = [MenuEntry{}, MenuEntry{ is_match: true, candidate_id: 1 }]
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([
		plain_completion('old'),
		plain_completion('new'),
	]), position, 6, MenuSource{}, 'al', false))
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.editor.confirm_completion(none) == none
	assert state.edited_text == 'new'
	fixture.finish()
}

fn test_transition_from_code_actions_retains_previous_scroll_owner_until_menu_drop() {
	mut fixture := fixture('al', 2)
	fixture.editor.install_code_actions(native_entity(&fixture.state, 'code-action-menu'))
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	fixture.editor.show_completions()
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert fixture.state.get().menu_previous_scrolls == [1]
	assert fixture.state.get().released['code-action-menu'] == 1
	assert (fixture.state.get().released['code-action-scroll'] or { 0 }) == 0
	fixture.finish()
}

fn test_snippet_background_work_owns_exact_snapshot_and_preserves_cursor_anchor() {
	mut fixture := fixture('old text', 4)
	mut scoped_snapshot := mock_snapshot_from(&fixture.state, SnapshotData{ text: 'new'.clone(), remote_id: 1, anchor_identity_base: 1000 })
	cursor := Anchor{ buffer_id: 1, identity: 88, offset: 3, bias: .right }
	work := SnippetWork{ snapshot: scoped_snapshot.clone(), cursor: cursor, text: 'new'.clone(), position: 3, scopes: [SnippetScope{ snippets: [SnippetDefinition{ name: 'new name', prefix: ['new'], body: 'replacement' }] }], classifier: MockClassifier{ state: fixture.state.clone() }, unicode: MockUnicode{}, matcher: MockMatcher{} }
	mut pending := fixture.api.borrow().background_snippets(SnippetJob{ work: work })
	scoped_snapshot.drop()
	assert (fixture.state.get().released['snapshot'] or { 0 }) == 0
	output := pending.wait() or { panic(err) }
	assert output.responses.len == 1
	assert output.responses[0].completions.len == 1
	assert output.responses[0].completions[0].replace_range.start.identity == 1000
	assert output.responses[0].completions[0].replace_range.end == cursor
	assert output.responses[0].completions[0].match_start == ?Anchor(Anchor{ buffer_id: 1, identity: 1000 })
	assert fixture.state.get().released['snapshot'] == 1
	drop_owned(output)
	pending.drop()
	fixture.finish()
}

fn test_invalid_menu_entry_releases_detached_native_menu_and_callback() {
	mut fixture := fixture('al', 2)
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	mut menu := menu_for(&fixture, completion_list([Completion{ new_text: 'alpha', confirm: [confirmation(MockConfirmation{ state: fixture.state.clone() })] }]), position, 1, MenuSource{}, 'al', false)
	menu.entries = [MenuEntry{}]
	fixture.editor.install_menu(menu)
	assert fixture.editor.confirm_completion(none) == none
	assert fixture.state.get().confirmation_drops == 1
	assert fixture.state.get().released['existing-menu'] == 1
	fixture.finish()
}

fn test_command_transaction_without_workspace_releases_owned_result_payload() {
	mut fixture := fixture('al', 2)
	mut state := unsafe { fixture.state.get() }
	state.workspace_available = false
	fixture.editor.set_completion_provider([mock_provider(&fixture.state)])
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	item := Completion{ replace_range: AnchorRange{Anchor{ buffer_id: 1 }, position}, new_text: 'alpha', source: CompletionSource{ kind: .lsp, command: LspCommand{ command: 'after-completion', title: 'command' } } }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([item]), position, 5, MenuSource{}, 'al', false))
	mut pending := fixture.editor.confirm_completion(none) or { panic('missing task') }
	run_queued(&fixture.queue, 0) or { panic(err) }
	assert state.released['project_transaction'] == 1
	assert state.merges == [ByteRange{72, 70}]
	pending.drop()
	fixture.finish()
}

struct MockMenuCallback implements Owned {
	capture Entity
}

fn (_ &MockMenuCallback) with_menu(mut menu Menu) bool {
	menu.selected_item = 1
	return true
}

fn (_ &MockMenuCallback) without_menu() bool { return false }

fn test_menu_callback_consumes_capture_and_returns_typed_result_for_matching_id() {
	mut fixture := fixture('al', 2)
	position := Anchor{ buffer_id: 1, offset: 2, bias: .right }
	fixture.editor.install_menu(menu_for(&fixture, completion_list([
		plain_completion('first'),
		plain_completion('second'),
	]), position, 7, MenuSource{}, 'al', false))
	assert !fixture.editor.with_completions_menu_matching_id[bool](8, MenuCallback[bool](MockMenuCallback{ capture: native_entity(&fixture.state, 'callback') }))
	assert fixture.state.get().released['callback'] == 1
	assert fixture.editor.with_completions_menu_matching_id[bool](7, MenuCallback[bool](MockMenuCallback{ capture: native_entity(&fixture.state, 'callback') }))
	assert fixture.state.get().released['callback'] == 2
	assert fixture.editor.confirm_completion(none) == none
	assert fixture.state.get().edited_text == 'second'
	fixture.finish()
}
