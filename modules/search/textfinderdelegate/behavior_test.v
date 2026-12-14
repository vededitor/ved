// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

struct RequestRecord implements IClone {
	id          u64
	kind        OperationKind
	path        string
	buffer      u64
	pane_count  int
	focus       bool
	direction   SplitDirection
	range_count int
	context     u32
}

struct Fixture {
mut:
	case_name                 string
	owners                    []arc.Arc[Entity]
	created                   []u64
	released                  map[u64]int
	runtime_releases          int
	host_payload_releases     int
	now                       i64 = 1000
	notifications             int
	dismissals                int
	focuses                   int
	refreshes                 int
	schedules                 int
	yields                    int
	errors                    []string
	requests                  []RequestRecord
	completed                 []u64
	cancelled                 []u64
	next_operation            u64 = 1
	next_entity               u64 = 200
	open_work                 []OpenWork
	points                    []Point
	batches                   []BatchPoll
	batch_calls               int
	cap                       int = 100
	pending_polls             int
	fail_poll                 bool
	pending_search            bool
	turning                   bool
	imported                  bool
	query_fail                bool
	queries                   []SearchQuery
	texts                     []string
	paths                     []ProjectPath
	existing_count            int
	chunk_sizes               []int
	splits                    int
	split_direction           SplitDirection
	languages                 []u64
	search_generation         u64 = 42
	change_generation_on_poll bool
	excerpts_cleared          int
	ranges_cleared            int
	appended                  []MultiRange
	search_notifications      int
}

__global tf_fixture = Fixture{}

struct HostPayload implements Drop {
mut:
	text string
}

@[markused]
fn (mut payload HostPayload) drop() {
	payload.text = ''
	tf_fixture.host_payload_releases++
}

struct TestHost implements Drop {
mut:
	payload []arc.Arc[HostPayload]
}

@[markused]
fn (mut host TestHost) drop() {
	for host.payload.len > 0 {
		mut payload := host.payload.pop()
		payload.drop()
	}
	host.payload = []arc.Arc[HostPayload]{}
}

struct TestContext implements Drop {
mut:
	runtime  arc.Arc[Runtime] @[required]
	delegate Delegate         @[required]
	closed   bool
}

fn tracked_entity(runtime &arc.Arc[Runtime], id u64, kind EntityKind) arc.Arc[Entity] {
	assert id !in tf_fixture.created
	tf_fixture.created << id
	return own_entity(runtime, id, kind)
}

fn entity(id u64) arc.Arc[Entity] {
	for owner in &tf_fixture.owners { if owner.get().id == id { return owner.clone() } }
	panic('missing fixture entity ${id}')
}

fn fixture(case_name string) TestContext {
	reset_fixture()
	tf_fixture.case_name = case_name
	runtime := new_runtime(TestHost{ payload: [arc.new(HostPayload{ text: 'owned host payload'.to_owned() })] })
	kinds := [EntityKind.project_search, .project, .workspace, .picker, .focus, .buffer, .buffer,
		.excerpts, .pane, .editor, .editor, .language]
	for i, kind in kinds { tf_fixture.owners << tracked_entity(&runtime, u64(i + 1), kind) }
	mut builder := new_from_project_search(entity(1))
	mut result := builder.poll() or { panic(err) }
	assert !result.pending && result.values.len == 1
	mut delegate := result.take()
	mut picker := entity(4)
	delegate.attach_picker(picker.downgrade())
	picker.drop()
	return TestContext{ runtime: runtime, delegate: delegate }
}

fn reset_fixture() {
	tf_fixture.owners = []arc.Arc[Entity]{}
	tf_fixture.created = []u64{}
	tf_fixture.released = map[u64]int{}
	tf_fixture.runtime_releases = 0
	tf_fixture.host_payload_releases = 0
	tf_fixture.now = 1000
	tf_fixture.notifications = 0
	tf_fixture.dismissals = 0
	tf_fixture.focuses = 0
	tf_fixture.refreshes = 0
	tf_fixture.schedules = 0
	tf_fixture.yields = 0
	tf_fixture.errors = []string{}
	tf_fixture.requests = []RequestRecord{}
	tf_fixture.completed = []u64{}
	tf_fixture.cancelled = []u64{}
	tf_fixture.next_operation = 1
	tf_fixture.next_entity = 200
	tf_fixture.open_work = []OpenWork{}
	tf_fixture.points = []Point{}
	tf_fixture.batches = []BatchPoll{}
	tf_fixture.batch_calls = 0
	tf_fixture.cap = 100
	tf_fixture.pending_polls = 0
	tf_fixture.fail_poll = false
	tf_fixture.pending_search = false
	tf_fixture.turning = false
	tf_fixture.imported = false
	tf_fixture.query_fail = false
	tf_fixture.queries = []SearchQuery{}
	tf_fixture.texts = []string{}
	tf_fixture.paths = []ProjectPath{}
	tf_fixture.existing_count = 0
	tf_fixture.chunk_sizes = []int{}
	tf_fixture.splits = 0
	tf_fixture.split_direction = .left
	tf_fixture.languages = []u64{}
	tf_fixture.search_generation = 42
	tf_fixture.change_generation_on_poll = false
	tf_fixture.excerpts_cleared = 0
	tf_fixture.ranges_cleared = 0
	tf_fixture.appended = []MultiRange{}
	tf_fixture.search_notifications = 0
	tf_fixture.texts = ['  alpha beta\nsecond alpha\n'.to_owned(), 'gamma delta\n'.to_owned()]
	tf_fixture.paths = [ProjectPath{ worktree_id: 1, path: 'src/a.v' },
		ProjectPath{ worktree_id: 1, path: 'src/b.v' }]
}

@[markused]
fn (mut context TestContext) drop() {
	if context.closed { return }
	context.closed = true
	context.delegate.drop()
	tf_fixture.open_work = []OpenWork{}
	tf_fixture.batches = []BatchPoll{}
	tf_fixture.queries = []SearchQuery{}
	tf_fixture.owners = []arc.Arc[Entity]{}
	mut missing := []u64{}
	for id in tf_fixture.created { if tf_fixture.released[id] != 1 { missing << id } }
	assert missing.len == 0, '${tf_fixture.case_name}: native entities not released exactly once: ${missing}'
	context.runtime.drop()
	assert tf_fixture.runtime_releases == 1
	assert tf_fixture.host_payload_releases == 1
}

fn (_ TestHost) release() { tf_fixture.runtime_releases++ }

fn (_ TestHost) release_entity(_ EntityKind, id u64) { tf_fixture.released[id]++ }

fn (_ TestHost) start(request &NativeRequest) !u64 {
	id := tf_fixture.next_operation
	tf_fixture.next_operation++
	tf_fixture.requests << RequestRecord{
		id:          id
		kind:        request.kind
		path:        if request.path.len > 0 { request.path[0].path.clone() } else { ''.to_owned() }
		buffer:      if request.kind == .set_excerpts { request.owners[1].get().id } else { 0 }
		pane_count:  request.pane.len
		focus:       request.focus
		direction:   request.direction
		range_count: request.ranges.len
		context:     request.context_lines
	}
	assert !request.permanent && request.allow_preview
	return id
}

fn (_ TestHost) poll(id u64) !NativePoll {
	if tf_fixture.fail_poll { return error('native failure') }
	if tf_fixture.pending_polls > 0 {
		tf_fixture.pending_polls--
		return NativePoll{ pending: true }
	}
	if tf_fixture.change_generation_on_poll {
		tf_fixture.search_generation++
		tf_fixture.change_generation_on_poll = false
	}
	if id == 999 {
		mut view := entity(1)
		result := NativePoll{ results: [fresh_results(&view.get().runtime)] }
		view.drop()
		return result
	}
	for record in &tf_fixture.requests {
		if record.id == id {
			if record.kind == .set_excerpts {
				return NativePoll{ ranges: []MultiRange{len: record.range_count, init: MultiRange{ start: u64(index), end: u64(index + 1) }} }
			}
			return NativePoll{ item: [entity(10)], is_editor: true }
		}
	}
	panic('unknown operation')
}

fn (_ TestHost) release_operation(id u64, cancel bool) {
	assert id !in tf_fixture.completed && id !in tf_fixture.cancelled
	if cancel { tf_fixture.cancelled << id } else { tf_fixture.completed << id }
}

fn (_ TestHost) take_pending_search(_ &arc.Arc[Entity]) ?u64 {
	if !tf_fixture.pending_search { return none }
	tf_fixture.pending_search = false
	return 999
}

fn (_ TestHost) set_project_turning(_ &arc.Arc[Entity], value bool) { tf_fixture.turning = value }

fn (_ TestHost) view_state(_ &arc.Arc[Entity]) ViewState {
	mut workspace := entity(3)
	result := ViewState{
		project:              entity(2)
		workspace:            workspace.downgrade()
		options:              SearchOptions{ whole_word: true }
		active_query:         if tf_fixture.imported {
			[SearchQuery{ text: 'prior' }]
		} else {
			[]SearchQuery{}
		}
		has_existing_matches: tf_fixture.imported
	}
	workspace.drop()
	return result
}

fn (_ TestHost) create_project_search(workspace &arc.Arc[Entity]) arc.Arc[Entity] {
	assert workspace.get().id == 3
	return entity(1)
}

fn (_ TestHost) new_focus() arc.Arc[Entity] { return entity(5) }

fn (_ TestHost) now_ms() i64 { return tf_fixture.now }

fn (_ TestHost) notify(_ &arc.Arc[Entity]) { tf_fixture.notifications++ }

fn (_ TestHost) dismiss(_ &arc.Arc[Entity]) { tf_fixture.dismissals++ }

fn (_ TestHost) focus_picker(_ &arc.Arc[Entity]) { tf_fixture.focuses++ }

fn (_ TestHost) refresh(_ &arc.Arc[Entity]) { tf_fixture.refreshes++ }

fn (_ TestHost) schedule_picker(_ arc.Weak[Entity]) { tf_fixture.schedules++ }

fn (_ TestHost) schedule_open(work OpenWork) { tf_fixture.open_work << work }

fn (_ TestHost) yield_foreground() { tf_fixture.yields++ }

fn (_ TestHost) log_error(message &string) { tf_fixture.errors << message.clone() }

fn (_ TestHost) existing_match_count(_ &arc.Arc[Entity]) int { return tf_fixture.existing_count }

fn (_ TestHost) existing_match_chunk(_ &arc.Arc[Entity], first int, count int) []MultiRange {
	tf_fixture.chunk_sizes << count
	return []MultiRange{len: count, init: MultiRange{ start: u64(first + index), end: u64(first + index + 1) }}
}

fn (_ TestHost) resolve_multibuffer_range(_ &arc.Arc[Entity], range MultiRange) ?ResolvedRange {
	if range.start == 999999 { return none }
	mut buffer := entity(6)
	result := ResolvedRange{ buffer: buffer.clone(), snapshot: TestHost{}.buffer_snapshot(&buffer), anchors: AnchorRange{ start: Anchor{ offset: 2 }, end: Anchor{ offset: 7 } } }
	buffer.drop()
	return result
}

fn (_ TestHost) buffer_snapshot(buffer &arc.Arc[Entity]) BufferSnapshot {
	index := if buffer.get().id == 7 { 1 } else { 0 }
	return BufferSnapshot{ text: tf_fixture.texts[index].clone(), path: [tf_fixture.paths[index].clone()] }
}

fn fresh_results(runtime &arc.Arc[Runtime]) SearchResults {
	id := tf_fixture.next_entity
	tf_fixture.next_entity++
	return new_results(tracked_entity(runtime, id, .results))
}

fn (_ TestHost) search(view &arc.Arc[Entity], query SearchQuery) SearchResults {
	tf_fixture.queries << query
	return fresh_results(&view.get().runtime)
}

fn (_ TestHost) poll_results(_ &SearchResults, maximum int) BatchPoll {
	assert maximum == 256
	tf_fixture.batch_calls++
	if tf_fixture.batches.len == 0 { return BatchPoll{ ended: true } }
	return tf_fixture.batches.pop()
}

fn (_ TestHost) max_search_result_ranges() int { return tf_fixture.cap }

fn (_ TestHost) file_path_filters(_ &arc.Arc[Entity]) Filters {
	return Filters{ include: '*.v', exclude: 'vendor/**' }
}

fn (_ TestHost) visible_worktrees(_ &arc.Arc[Entity]) int { return 2 }

fn (_ TestHost) build_query(text &string, filters &Filters, full bool, options SearchOptions) !SearchQuery {
	if tf_fixture.query_fail { return error('invalid regex') }
	return SearchQuery{ text: text.clone(), includes: filters.include.clone(), excludes: filters.exclude.clone(), match_full_paths: full, options: options }
}

fn (_ TestHost) split_pane(_ &arc.Arc[Entity], direction SplitDirection) arc.Arc[Entity] {
	tf_fixture.splits++
	tf_fixture.split_direction = direction
	return entity(9)
}

fn (_ TestHost) go_to_point(_ &arc.Arc[Entity], point Point) { tf_fixture.points << point }

fn (_ TestHost) query_buffer(_ &arc.Arc[Entity]) []arc.Arc[Entity] { return [entity(6)] }

fn (_ TestHost) set_language(_ &arc.Arc[Entity], language []arc.Arc[Entity]) {
	tf_fixture.languages << if language.len > 0 { language[0].get().id } else { u64(0) }
	mut owners := language
	for owners.len > 0 {
		mut owner := owners.pop()
		owner.drop()
	}
}

fn (_ TestHost) excerpts(_ &arc.Arc[Entity]) arc.Arc[Entity] { return entity(8) }

fn (_ TestHost) clear_excerpts(_ &arc.Arc[Entity]) { tf_fixture.excerpts_cleared++ }

fn (_ TestHost) clear_match_ranges(_ &arc.Arc[Entity]) u64 {
	tf_fixture.ranges_cleared++
	return tf_fixture.search_generation
}

fn (_ TestHost) search_id(_ &arc.Arc[Entity]) u64 { return tf_fixture.search_generation }

fn (_ TestHost) context_lines() u32 { return 3 }

fn (_ TestHost) append_match_ranges(_ &arc.Arc[Entity], ranges []MultiRange) {
	tf_fixture.appended << ranges
}

fn (_ TestHost) notify_search(_ &arc.Arc[Entity]) { tf_fixture.search_notifications++ }

fn (_ TestHost) option_label(option SearchOption) string { return option.str() }

fn (_ TestHost) option_icon(option SearchOption) string { return 'icon-${option}' }

fn (_ TestHost) file_display(_ &ProjectPath) FileDisplay {
	return FileDisplay{ path_separator: '\\', show_file_icons: true, icon_paths: ['file-v'] }
}

fn (_ TestHost) alt_click_text() string { return 'Alt-click'.to_owned() }

fn (_ TestHost) text_style() TextStyle {
	return TextStyle{ color: 7, font_family: 'buffer-font', font_features: ['liga'], font_fallbacks: ['fallback'], font_size: 14, font_weight: 400, line_height: 2 }
}

fn (_ TestHost) search_highlight() HighlightStyle { return HighlightStyle{ background: [u32(99)] } }

fn (_ TestHost) syntax_chunks(buffer &arc.Arc[Entity], range ByteRange) []SyntaxChunk {
	snapshot := TestHost{}.buffer_snapshot(buffer)
	return [SyntaxChunk{ text: snapshot.text[range.start..range.end].clone(), syntax_highlight_id: u32(1) }]
}

fn (_ TestHost) syntax_style(_ u32) []HighlightStyle { return [HighlightStyle{ color: [u32(8)] }] }

fn (_ TestHost) combine_highlights(base []HighlightSpan, overlay HighlightSpan) []HighlightSpan {
	mut result := base.clone()
	result << overlay
	return result
}

fn sample(id u64, start int, end int) SearchMatch {
	mut buffer := entity(id)
	snapshot := TestHost{}.buffer_snapshot(&buffer)
	result := match_from_snapshot(&buffer, &snapshot, AnchorRange{ start: Anchor{ offset: start }, end: Anchor{ offset: end } }) or { panic('no match') }
	buffer.drop()
	return result
}

fn add_samples(mut delegate Delegate) {
	delegate.matches << sample(6, 2, 7)
	delegate.matches << sample(6, 19, 24)
	delegate.matches << sample(7, 0, 5)
	delegate.rebuild_entries()
}

fn test_grouping_selection_collapse_and_path_range_equality() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	assert context.delegate.entries.len == 6
	assert context.delegate.selected_index() == 1
	assert context.delegate.max_line_number == 2
	context.delegate.set_selected_index(2)
	context.delegate.rebuild_entries()
	assert context.delegate.selected_index() == 2
	assert !context.delegate.can_select(0) && !context.delegate.can_select(3)
	context.delegate.set_selected_group_collapsed(true)
	assert context.delegate.selected_index() == 0 && context.delegate.can_select(0)
	assert context.delegate.entries.len == 4
	context.delegate.set_selected_group_collapsed(false)
	assert context.delegate.selected_index() == 1
	context.delegate.toggle_all_collapsed()
	assert context.delegate.entries.len == 3 && context.delegate.collapsed_paths.len == 2
	context.delegate.toggle_all_collapsed()
	assert context.delegate.entries.len == 6
	assert context.delegate.first_selectable_index() or { -1 } == 1
}

fn test_multi_selection_pinning_and_preview_owners() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	context.delegate.toggle_item_selected(0)
	assert context.delegate.selected_item_count() == 0
	context.delegate.toggle_item_selected(5)
	context.delegate.toggle_item_selected(1)
	assert context.delegate.selected_item_count() == 2 && context.delegate.is_item_selected(5)
	context.delegate.prepend_selected_matches()
	assert context.delegate.matches.len == 3 && context.delegate.matches[0].path.path == 'src/b.v'
	assert context.delegate.unique_files.len == 2
	context.delegate.rebuild_entries()
	mut previews := []Preview{}
	if preview := context.delegate.try_get_preview_data_for_match() { previews << preview }
	assert previews.len == 1
	context.delegate.clear_results()
	assert context.delegate.matches.len == 0 && context.delegate.selected_matches.len == 2
	assert previews[0].buffer.get().kind == .buffer
	previews = []Preview{}
	context.delegate.clear_selection()
}

fn test_debounce_cancellation_invalid_query_and_imported_empty_once() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	context.delegate.imported_from_project_search = true
	context.delegate.active_query = [SearchQuery{ text: 'imported' }]
	assert context.delegate.update_matches(''.to_owned()).is_ready()
	assert context.delegate.matches.len == 3 && context.delegate.active_query[0].text == 'imported'
	assert context.delegate.update_matches(''.to_owned()).is_ready()
	assert context.delegate.matches.len == 0 && context.delegate.active_query.len == 0
	mut first := context.delegate.update_matches('alpha'.to_owned())
	assert !first.is_ready() && !context.delegate.poll_search() && tf_fixture.batch_calls == 0
	assert tf_fixture.queries[0].match_full_paths && tf_fixture.queries[0].includes == '*.v'
	second := context.delegate.update_matches('beta'.to_owned())
	assert first.is_ready() && !second.is_ready()
	tf_fixture.now += 100
	assert context.delegate.poll_search() && second.is_ready()
	tf_fixture.query_fail = true
	assert context.delegate.update_matches('['.to_owned()).is_ready()
	assert tf_fixture.errors == ['invalid regex']
	first.state.drop()
}

fn test_stream_cap_status_empty_and_selected_reinsertion() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	context.delegate.toggle_item_selected(5)
	tf_fixture.cap = 2
	ranges := [AnchorRange{ start: Anchor{ offset: 2 }, end: Anchor{ offset: 7 } },
		AnchorRange{ start: Anchor{ offset: 8 }, end: Anchor{ offset: 12 } },
		AnchorRange{ start: Anchor{ offset: 19 }, end: Anchor{ offset: 24 } }]
	tf_fixture.batches << BatchPoll{
		results: [SearchResult{ kind: .waiting_for_scan },
			SearchResult{ kind: .buffer, buffer: [entity(6)], ranges: ranges }]
	}
	work_result := fresh_results(&context.runtime)
	mut work := stream_results_to_picker(new_flag(false), new_flag(false), context.delegate.picker.clone(), work_result, false)
	assert work.poll(mut context.delegate)
	assert context.delegate.matches.len == 3 && work.total_matches == 2
	assert context.delegate.matches[0].path.path == 'src/b.v'
	work.drop()
	mut empty := stream_results_to_picker(new_flag(false), new_flag(false), context.delegate.picker.clone(), fresh_results(&context.runtime), false)
	assert empty.poll(mut context.delegate)
	assert context.delegate.matches.len == 1 && context.delegate.matches[0].path.path == 'src/b.v'
	empty.drop()
}

fn test_stream_handoff_and_cancel_release_native_results() {
	mut context := fixture(@FN)
	tf_fixture.batches << BatchPoll{ results: [SearchResult{ kind: .buffer, buffer: [entity(6)], ranges: [AnchorRange{ start: Anchor{ offset: 2 }, end: Anchor{ offset: 7 } }] }] }
	context.delegate.turning_into_project_search.get().store(true)
	waiter := context.delegate.update_matches('alpha'.to_owned())
	tf_fixture.now += 100
	assert context.delegate.poll_search() && waiter.is_ready()
	mut tasks := context.delegate.in_progress_search.take_connected()
	mut task := tasks.pop()
	mut recovered := task.take_result()
	assert recovered.len == 1 && context.delegate.matches.len == 1
	id := recovered[0].owner.get().id
	weak := recovered[0].owner.downgrade()
	assert tf_fixture.released[id] == 0
	task.drop()
	recovered = []SearchResults{}
	assert weak.upgrade() == none && tf_fixture.released[id] == 1
	context.delegate.turning_into_project_search.get().store(false)
	cancelled := context.delegate.update_matches('cancel'.to_owned())
	context.delegate.in_progress_search.drop()
	assert cancelled.is_ready()
}

fn test_plunder_yields_chunks_and_respects_cancel() {
	mut context := fixture(@FN)
	tf_fixture.existing_count = 1002
	context.delegate.hook_up_any_ongoing_search(context.delegate.picker.clone())
	assert !context.delegate.poll_search()
	assert context.delegate.matches.len == 1000
	assert !context.delegate.poll_search()
	assert context.delegate.matches.len == 1002 && tf_fixture.yields == 2
	assert context.delegate.poll_search()
	assert tf_fixture.chunk_sizes == [1000, 2]
	context.delegate.hook_up_any_ongoing_search(context.delegate.picker.clone())
	context.delegate.cancel_flag.get().store(true)
	assert context.delegate.poll_search()
	assert context.delegate.matches.len == 1002
}

fn test_constructor_awaits_native_search_and_transfers_owners() {
	mut context := fixture(@FN)
	tf_fixture.pending_search = true
	tf_fixture.pending_polls = 1
	tf_fixture.imported = true
	mut builder := new_from_project_search(entity(1))
	assert tf_fixture.turning
	first := builder.poll() or { panic(err) }
	assert first.pending
	mut next := builder.poll() or { panic(err) }
	mut delegate := next.take()
	assert delegate.imported_from_project_search && delegate.active_query[0].text == 'prior'
	assert delegate.in_progress_search.disconnected.len == 1
	mut stream := delegate.in_progress_search.take_disconnected()
	id := stream[0].owner.get().id
	delegate.drop()
	assert tf_fixture.released[id] == 0
	stream = []SearchResults{}
	assert tf_fixture.released[id] == 1 && 999 in tf_fixture.completed
	workspace := entity(3)
	mut plain := new(&workspace)
	mut plain_result := plain.poll() or { panic(err) }
	mut plain_delegate := plain_result.take()
	plain_delegate.drop()
}

fn test_population_group_order_and_superseded_await() {
	mut context := fixture(@FN)
	view := entity(1)
	mut matches := [sample(7, 0, 5), sample(6, 2, 7), sample(7, 6, 11)]
	mut populate := matches_to_multibuffer(&view, &matches)
	assert tf_fixture.excerpts_cleared == 1 && tf_fixture.ranges_cleared == 1
	assert (populate.poll() or { panic(err) }) == .pending
	assert (populate.poll() or { panic(err) }) == .completed
	assert tf_fixture.requests[0].buffer == 7 && tf_fixture.requests[0].range_count == 2
	assert tf_fixture.requests[1].buffer == 6 && tf_fixture.requests[0].context == 3
	assert tf_fixture.appended.len == 3 && tf_fixture.search_notifications == 2
	populate.drop()
	mut superseded := matches_to_multibuffer(&view, &matches)
	tf_fixture.change_generation_on_poll = true
	assert (superseded.poll() or { panic(err) }) == .superseded_by_new_search
	assert tf_fixture.appended.len == 3
	superseded.drop()
	mut before := matches_to_multibuffer(&view, &matches)
	tf_fixture.search_generation++
	request_count := tf_fixture.requests.len
	assert (before.poll() or { panic(err) }) == .superseded_by_new_search
	assert tf_fixture.requests.len == request_count
	before.drop()
	matches = []SearchMatch{}
}

fn test_population_cancellation_and_cooperative_yield() {
	mut context := fixture(@FN)
	view := entity(1)
	mut matches := []SearchMatch{}
	for _ in 0 .. 101 { matches << sample(6, 2, 7) }
	mut populate := matches_to_multibuffer(&view, &matches)
	assert (populate.poll() or { panic(err) }) == .completed
	assert tf_fixture.yields == 1 && tf_fixture.appended.len == 101
	populate.drop()
	tf_fixture.pending_polls = 1
	mut cancelled := matches_to_multibuffer(&view, &matches)
	assert (cancelled.poll() or { panic(err) }) == .pending
	cancelled.drop()
	assert tf_fixture.cancelled.len == 1
	matches = []SearchMatch{}
}

fn test_double_click_open_split_and_native_operation_lifetime() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	context.delegate.set_selected_index(1)
	context.delegate.confirm(false)
	assert tf_fixture.focuses == 1 && tf_fixture.requests.len == 0
	tf_fixture.now += 20
	context.delegate.confirm(false)
	assert tf_fixture.requests.len == 1 && tf_fixture.dismissals == 1
	mut open := tf_fixture.open_work.pop()
	assert open.poll() && tf_fixture.points == [Point{ row: 0, column: 2 }]
	context.delegate.toggle_item_selected(1)
	context.delegate.toggle_item_selected(5)
	context.delegate.open_in_split(.right)
	assert tf_fixture.splits == 1 && tf_fixture.split_direction == .right
	assert !tf_fixture.requests[1].focus && tf_fixture.requests[2].focus
	assert tf_fixture.requests[1].pane_count == 1 && context.delegate.selected_matches.len == 0
	tf_fixture.open_work = []OpenWork{}
	assert tf_fixture.cancelled.len == 2
	context.delegate.open_in_split(.down)
	assert tf_fixture.requests[3].kind == .split_preview && tf_fixture.requests[3].direction == .down
	mut split := tf_fixture.open_work.pop()
	assert split.poll()
}

fn test_confirm_multi_expired_workspace_and_error_path() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	context.delegate.toggle_item_selected(1)
	context.delegate.toggle_item_selected(5)
	context.delegate.confirm_multi(false)
	assert tf_fixture.requests.len == 2 && !tf_fixture.requests[0].focus && tf_fixture.requests[1].focus
	tf_fixture.fail_poll = true
	mut failed := tf_fixture.open_work.pop()
	assert failed.poll() && tf_fixture.errors == ['native failure']
	tf_fixture.open_work = []OpenWork{}
	context.delegate.workspace.drop()
	context.delegate.workspace = arc.Weak[Entity]{}
	context.delegate.toggle_item_selected(1)
	context.delegate.open_in_split(.left)
	assert context.delegate.selected_matches.len == 1
	assert tf_fixture.requests.len == 2
}

fn test_regex_language_toolbar_captures_and_menu() {
	mut context := fixture(@FN)
	context.delegate.query_editor = [entity(11)]
	context.delegate.regex_language = [entity(12)]
	toggle_search_option(mut context.delegate, SearchOptions{ regex: true })
	toggle_search_option(mut context.delegate, SearchOptions{ regex: true })
	assert tf_fixture.languages == [u64(12), 0] && tf_fixture.refreshes == 2
	trailer := context.delegate.searchbar_trailer()
	assert trailer.children.len == 6
	assert trailer.children[0].callbacks[0].owners.len == 2
	trailer.children[0].callbacks[0].invoke(mut context.delegate, false)
	assert context.delegate.search_options.case_sensitive
	menu := context.delegate.actions_menu()
	assert menu.len == 8 && menu[6].label == 'Open File' && menu[7].action == .to_project_search
}

fn test_matched_line_utf8_window_trim_and_highlights() {
	mut context := fixture(@FN)
	item := sample(6, 2, 7)
	styled := render_matched_line(&item)
	assert styled.text == 'alpha beta' && styled.style.line_height == 1
	assert styled.style.font_family == 'buffer-font' && styled.highlights.len == 2
	assert styled.highlights[1].range == ByteRange{ start: 0, end: 5 }
	assert styled.highlights[1].style.font_weight == [700]
	long_text := 'é'.repeat(400) + 'target' + 'λ'.repeat(400)
	snapshot := BufferSnapshot{ text: long_text.clone() }
	window := matched_line_window(&snapshot, ByteRange{ start: 800, end: 806 }, 800)
	assert window.start == 288 && window.end == 1318
	assert snapshot.text[window.start..window.end].runes().len == 518
	tf_fixture.texts[0] = '\u2003\talpha'.to_owned()
	unicode_item := sample(6, 4, 9)
	unicode_styled := render_matched_line(&unicode_item)
	assert unicode_styled.text == 'alpha' && unicode_styled.highlights[1].range.start == 0
}

fn test_render_rows_header_actions_and_line_number_width() {
	mut context := fixture(@FN)
	add_samples(mut context.delegate)
	header := context.delegate.render_match(0, true)
	assert header.elements.len == 1
	assert header.elements[0].children[0].children[1].children[0].label == 'a.v'
	assert header.elements[0].children[0].children[1].children[1].label == 'src'
	assert header.elements[0].children[0].children[0].children[0].tooltip_meta == 'Alt-click to toggle all'
	header.elements[0].children[0].children[0].children[0].callbacks[0].invoke(mut context.delegate, true)
	assert context.delegate.collapsed_paths.len == 2
	context.delegate.toggle_all_collapsed()
	context.delegate.max_line_number = 1000
	rows := context.delegate.render_match_with_checkbox(1, true, Element{ kind: .checkbox })
	assert rows.elements[0].children[0].kind == .checkbox
	assert rows.elements[0].children[1].children[0].width_rems == 2.0
	assert context.delegate.render_match(999, false).elements.len == 0
}
