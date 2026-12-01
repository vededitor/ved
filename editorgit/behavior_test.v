// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

struct Registered implements IClone {
	id       u64
	callback Callback
}

struct Scheduled implements IClone {
	id u64
mut:
	detached bool
	task     Task
}

struct Trace implements IClone {
	kind               CommandKind
	target             string
	auxiliary          u64
	number             u64
	text               string
	secondary_text     string
	ids                []u64
	native_tags        []string
	ranges             []AnchorRange
	offsets            []OffsetRange
	edits              []RestoreEdit
	point              Point
	action             Action
	selection_snapshot bool
	flag               bool
	other_flag         bool
}

struct Created implements IClone {
	kind       CreateKind
	target     string
	natives    []string
	text       string
	number     u64
	rows       RowRange
	flag       bool
	other_flag bool
	third_flag bool
	sticky     bool
	below      bool
	height     ?u32
}

struct Queried implements IClone {
	kind        QueryKind
	target      string
	auxiliary   u64
	anchor      Anchor
	text_anchor TextAnchor
	points      PointRange
	point       Point
	bias        Bias
}

struct Fixture {
mut:
	next               u64
	acquired           u64
	released           u64
	live               map[u64]bool
	parents            map[u64]u64
	tags               map[u64]string
	cache              map[string]Native
	calls              []Trace
	created            []Created
	queries            []Queried
	registrations      []Registered
	blocks             []Callback
	tasks              []Scheduled
	hunks              []DiffHunk
	base_hunks         []DiffHunk
	selections         []Selection
	newest             Selection
	newest_present     bool = true
	disjoint           []AnchorRange
	buffer_ids         []u64 = [u64(1), 2]
	dirty_ids          []u64 = [u64(1), 2]
	addons             []string
	addon_overrides    map[string]string
	historical         bool
	missing_file       bool
	singleton          bool
	local_missing      []u64
	diff_missing       []u64
	main_ids           map[u64]u64
	operations         Operations = Operations{ present: true, stage: true, unstage: true, restore: true }
	expanded           bool
	all_expanded       bool
	folded_ids         []u64
	folded_column      bool
	invalid_anchors    []u32
	unresolved_excerpt u32 = 0xffffffff
	end_excerpt        bool
	end_excerpt_row    u32
	focus              string
	texts              map[string]string
	next_prompt        u64
	pending            map[string]int
	failures           map[string]string
	poll_results       map[string][]string
	generated          bool = true
	static_blame       bool
	entry_present      bool = true
	underlying_present bool = true
	empty_row          int  = -1
	details            bool = true
	newest_cursor      Point
	inline_delay       bool
	inline_delay_ms    u64 = 25
	timer_counter      u64
	save_counter       u64
	open_counter       u64
	permalink_reversed bool
	base_offset        u32
	no_blocks          bool
	changed_generation u64
	checks             u64
}

__global (
	fixture Fixture
)

fn fresh_native(tag string) Native {
	fixture.next++
	fixture.acquired++
	fixture.live[fixture.next] = true
	fixture.tags[fixture.next] = tag.clone()
	return new_native(fixture.next, fixture_release)
}

fn cached_native(tag string) Native {
	if tag in fixture.cache { return fixture.cache[tag].clone() }
	value := fresh_native(tag.clone())
	fixture.cache[tag] = clone_native(&value)
	return clone_native(&value)
}

fn fixture_release(id u64) {
	assert id in fixture.live, 'double final release: ${id}'
	if id in fixture.parents {
		assert fixture.parents[id] in fixture.live, 'native callback context released before child'
	}
	fixture.live.delete(id)
	fixture.released++
	for i, item in fixture.registrations {
		if item.id == id {
			fixture.registrations.delete(i)
			break
		}
	}
	for i, item in fixture.tasks {
		if item.id == id && !item.detached {
			fixture.tasks.delete(i)
			break
		}
	}
}

fn tag_of(id u64) string { return fixture.tags[id].clone() }

fn owning_reply(context u64, tag string) Reply {
	value := cached_native(tag.clone())
	fixture.parents[value.id] = context
	return Reply{ natives: [clone_native(&value)] }
}

fn fixture_host() Host {
	return Host{ owner: cached_native('service'), query: fixture_query, command: fixture_command, create: fixture_create, subscribe: fixture_subscribe, spawn: fixture_spawn, poll: fixture_poll, render: fixture_render }
}

fn fixture_editor(project bool) EditorHandle {
	host := fixture_host()
	mut projects := Natives{}
	if project { projects.values << cached_native('project') }
	return new_editor(EditorInit{ host: host.clone(), entity: cached_native('editor'), buffer: cached_native('multibuffer'), focus: cached_native('focus'), project: projects.values.clone(), workspace: [cached_native('workspace')], show_review_button: true })
}

fn a(row u32) Anchor {
	return Anchor{ kind: .excerpt, text: TextAnchor{ timestamp: 1, offset: row, buffer_id: 1 } }
}

fn ar(start u32, end u32) AnchorRange { return AnchorRange{ start: a(start), end: a(end) } }

fn ta(row u32, buffer u64) TextAnchor {
	return TextAnchor{ timestamp: 1, offset: row, buffer_id: buffer }
}

fn fixture_hunk(buffer u64, start u32, end u32, base_start u64, base_end u64, secondary SecondaryStatus) DiffHunk {
	return DiffHunk{
		buffer_id:       buffer
		rows:            RowRange{ start: start, end: end }
		buffer_range:    TextRange{ start: ta(start, buffer), end: ta(end, buffer) }
		base_range:      OffsetRange{ start: base_start, end: base_end }
		status:          HunkStatus{
			kind:      if start == end {
				HunkKind.deleted
			} else {
				HunkKind.modified
			}
			secondary: secondary
		}
		excerpt_context: TextRange{ start: ta(start, buffer), end: ta(end, buffer) }
		multi_range:     ar(start, end)
		word_diffs:      [OffsetRange{ start: start, end: end }]
	}
}

fn fixture_theme() Theme {
	return Theme{ text: Color{ l: 0.8, a: 0.5 }, icon_accent: Color{ h: 0.2, a: 1 }, editor_background: Color{ l: 0.1, a: 1 }, surface_background: Color{ l: 0.2, a: 1 }, border: Color{ l: 0.3, a: 1 }, border_variant: Color{ l: 0.4, a: 1 }, ghost_hover: Color{ l: 0.5, a: 1 } }
}

fn fixture_snapshot(context u64) Snapshot {
	mut buffers := []BufferInfo{}
	for id in fixture.buffer_ids {
		native := cached_native('buffer${id}')
		fixture.parents[native.id] = context
		buffers << BufferInfo{ owner: clone_native(&native), id: id, has_file: !fixture.missing_file, file_exists: !fixture.missing_file, file_historic: fixture.historical, project_file: !fixture.missing_file, dirty: id in fixture.dirty_ids }
	}
	owner := cached_native('snapshot${fixture.changed_generation}')
	fixture.parents[owner.id] = context
	return Snapshot{ owner: clone_native(&owner), buffer: cached_native('multibuffer'), display: cached_native('display'), buffers: buffers.clone(), selections: fixture.selections.clone(), newest_selection: fixture.newest, has_newest_selection: fixture.newest_present, disjoint: fixture.disjoint.clone(), newest_head: fixture.newest.anchors.end, newest_cursor: fixture.newest_cursor, max_point: Point{ row: 100, column: 8 }, all_expanded: fixture.all_expanded, has_expanded: fixture.expanded, singleton: fixture.singleton, focused: fixture.focus == 'focus', folded_buffer_ids: fixture.folded_ids.clone(), settings: Settings{ has_inline_delay: fixture.inline_delay, inline_delay_ms: fixture.inline_delay_ms, hover_delay_ms: 50 }, theme: fixture_theme() }
}

fn fixture_addons(context u64) Reply {
	mut addons := Natives{}
	for tag in fixture.addons {
		addon := cached_native(tag.clone())
		fixture.parents[addon.id] = context
		addons.values << clone_native(&addon)
	}
	return Reply{ natives: addons.values.clone() }
}

fn fixture_query(context u64, request &Query) !Reply {
	assert context in fixture.live
	target := tag_of(request.target)
	fixture.queries << Queried{ kind: request.kind, target: target.clone(), auxiliary: request.auxiliary, anchor: request.anchor, text_anchor: request.text_anchor, points: request.points, point: request.point, bias: request.bias }
	match request.kind {
		.snapshot { return Reply{ snapshots: [fixture_snapshot(context)] } }
		.anchor_point, .anchor_display_point {
			return Reply{ point: Point{ row: request.anchor.text.offset } }
		}
		.display_to_point { return Reply{ point: request.point } }
		.point_to_display {
			return Reply{
				point: Point{
					row:    request.point.row
					column: if fixture.folded_column && request.bias == .left {
						u32(2)
					} else {
						request.point.column
					}
				}
			}
		}
		.anchor_before, .anchor_after {
			return Reply{
				anchor: Anchor{
					kind: .excerpt
					text: TextAnchor{
						timestamp: 1
						offset:    request.point.row
						bias:      if request.kind == .anchor_before {
							Bias.left
						} else {
							Bias.right
						}
						buffer_id: 1
					}
				}
			}
		}
		.anchor_valid {
			return Reply{ flag: request.anchor.text.offset !in fixture.invalid_anchors }
		}
		.anchor_compare {
			return Reply{
				signed: if request.anchor.text.offset < request.other_anchor.text.offset {
					-1
				} else if request.anchor.text.offset > request.other_anchor.text.offset {
					1
				} else {
					0
				}
			}
		}
		.line_len {
			return Reply{
				number: if int(request.point.row) == fixture.empty_row {
					u64(0)
				} else {
					u64(8)
				}
			}
		}
		.excerpt_containing {
			return Reply{ present: fixture.end_excerpt, text_range: TextRange{ end: ta(fixture.end_excerpt_row, 1) } }
		}
		.excerpt_anchor {
			return Reply{ present: request.text_anchor.offset != fixture.unresolved_excerpt, anchor: a(request.text_anchor.offset) }
		}
		.hunks_range {
			mut values := []DiffHunk{}
			for value in fixture.hunks {
				if value.rows.end >= request.points.start.row && value.rows.start <= request.points.end.row {
					values << value.clone()
				}
			}
			return Reply{ hunks: values.clone() }
		}
		.diff_for, .diff_for_buffer {
			if request.auxiliary in fixture.diff_missing { return Reply{} }
			return owning_reply(context, 'diff${request.auxiliary}')
		}
		.diff_main_buffer {
			id := target.all_after('diff').u64()
			return Reply{ number: if id in fixture.main_ids { fixture.main_ids[id] } else { id } }
		}
		.diff_hunks_base_range { return Reply{ hunks: fixture.base_hunks.clone() } }
		.buffer_for_id {
			if target == 'multibuffer' && request.auxiliary in fixture.local_missing {
				return Reply{}
			}
			if request.auxiliary !in fixture.buffer_ids { return Reply{} }
			return owning_reply(context, 'buffer${request.auxiliary}')
		}
		.operations { return Reply{ operations: fixture.operations } }
		.base_text_slice {
			return Reply{ text: 'base:${request.offsets.start}..${request.offsets.end}' }
		}
		.has_expanded { return Reply{ flag: fixture.expanded } }
		.buffer_ids_for_range { return Reply{ ids: fixture.buffer_ids.clone() } }
		.range_for_buffer {
			return Reply{ present: true, anchor_range: ar(u32(request.auxiliary * 10), u32(request.auxiliary * 10 + 5)) }
		}
		.range_to_buffers {
			if request.text == 'file_path_at' { return Reply{ text: 'src/file.v' } }
			return Reply{
				spans: [
					BufferSpan{ buffer: cached_native('buffer1'), remote_id: 1, offsets: OffsetRange{ start: 10, end: 20 }, points: PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } } },
					BufferSpan{ buffer: cached_native('buffer2'), remote_id: 2, offsets: OffsetRange{ start: 30, end: 50 }, points: PointRange{ start: Point{ row: 3 }, end: Point{ row: 5 } } },
				]
			}
		}
		.buffer_offsets {
			return Reply{ offsets: OffsetRange{ start: request.text_range.start.offset, end: request.text_range.end.offset } }
		}
		.base_point {
			return Reply{ point: Point{ row: request.point.row + fixture.base_offset, column: request.point.column } }
		}
		.diff_hunk_before {
			mut found := Hunks{}
			for value in fixture.hunks {
				if value.rows.end < request.point.row { found.values = [value.clone()] }
			}
			return Reply{ hunks: found.values.clone() }
		}
		.editor_addons { return fixture_addons(context) }
		.git_status_override {
			assert request.target in fixture.live
			if target in fixture.addon_overrides {
				return Reply{ present: true, text: fixture.addon_overrides[target].clone() }
			}
			return Reply{}
		}
		.project_git_status { return Reply{ present: true, text: 'modified' } }
		.text { return Reply{ text: fixture.texts[target].clone() } }
		.contains_focused, .is_focused { return Reply{ flag: fixture.focus == target } }
		.avatar_uri { return Reply{ present: true, text: 'https://avatar.invalid/me' } }
		.blame_generated { return Reply{ flag: fixture.generated } }
		.blame_static { return Reply{ flag: fixture.static_blame } }
		.underlying_point {
			return Reply{ present: fixture.underlying_present, number: 1, point: request.point }
		}
		.blame_for_row {
			if !fixture.entry_present { return Reply{} }
			return Reply{ blames: [BlameEntry{ owner: cached_native('blame-entry') }] }
		}
		.blame_repository { return owning_reply(context, 'repository') }
		.highlighted_sha { return Reply{ text: 'highlighted' } }
		.revision_target {
			return Reply{ present: true, text: 'src/file.v', secondary_text: '0123456789abcdef' }
		}
		.previous_revision_target {
			return Reply{ present: true, text: 'old/file.v', secondary_text: 'abcdef0123456789' }
		}
		.blame_details {
			if !fixture.details { return Reply{} }
			return Reply{ details: [ParsedCommitMessage{ owner: cached_native('commit-details'), message: 'Commit subject\n\nBody' }] }
		}
		.pixel_for_position { return Reply{ present: true, pixel: PixelPoint{ x: 5, y: 7 } } }
		.hash_order {
			mut ids := request.ids.clone()
			ids.reverse_in_place()
			return Reply{ ids: ids.clone() }
		}
		.global_blame_renderer { return owning_reply(context, 'blame-renderer') }
		.theme { return Reply{ theme: fixture_theme() } }
		.renderer_as_staged { return Reply{ flag: false } }
		.buffer_project_file {
			return Reply{ flag: !fixture.missing_file && target != 'non-project-buffer' }
		}
		.debug_value {
			match request.text {
				'DisplayRow' { return fixture_debug_row(request.auxiliary, request.flag) }
				'multi_buffer::Anchor' {
					return Reply{ text: 'Anchor(${request.anchor.text.offset})' }
				}
				'Arc<RelPath>' { return Reply{ text: '"${request.debug_text}"' } }
				'Range<MultiBufferOffset>' {
					return Reply{ text: 'MultiBufferOffset(${request.offsets.start})..MultiBufferOffset(${request.offsets.end})' }
				}
				else { return Reply{ text: 'Status(${request.auxiliary})' } }
			}
		}
	}
}

fn fixture_command(context u64, request &Command) ! {
	assert context in fixture.live
	mut tags := []string{}
	for value in request.natives { tags << tag_of(value.id) }
	fixture.calls << Trace{ kind: request.kind, target: tag_of(request.target), auxiliary: request.auxiliary, number: request.number, text: request.text.clone(), secondary_text: request.secondary_text.clone(), ids: request.ids.clone(), native_tags: tags.clone(), ranges: request.ranges.clone(), offsets: request.offset_ranges.clone(), edits: request.edits.clone(), point: request.point, action: request.action, selection_snapshot: request.selections_snapshot.len == 1, flag: request.flag, other_flag: request.other_flag }
	match request.kind {
		.focus { fixture.focus = tag_of(request.target) }
		.set_text { fixture.texts[tag_of(request.target)] = request.text.clone() }
		.clear_editor { fixture.texts[tag_of(request.target)] = '' }
		.detach_task {
			for i in 0 .. fixture.tasks.len {
				if fixture.tasks[i].id == request.target { fixture.tasks[i].detached = true }
			}
		}
		.replace_block {
			for callback in request.callbacks { fixture.blocks << callback.clone() }
		}
		.remove_blocks { fixture.blocks.clear() }
		else {}
	}
}

fn fixture_create(context u64, request &CreateRequest) !Reply {
	assert context in fixture.live
	mut tags := []string{}
	for value in request.natives { tags << tag_of(value.id) }
	fixture.created << Created{ kind: request.kind, target: tag_of(request.target), natives: tags.clone(), text: request.text.clone(), number: request.number, rows: request.rows, flag: request.flag, other_flag: request.other_flag, third_flag: request.third_flag, sticky: request.sticky, below: request.below, height: request.height }
	match request.kind {
		.prompt_editor, .inline_editor {
			fixture.next_prompt++
			return owning_reply(context, 'prompt${fixture.next_prompt}')
		}
		.insert_block {
			if fixture.no_blocks { return Reply{} }
			for callback in request.callbacks { fixture.blocks << callback.clone() }
			return Reply{ ids: [u64(fixture.blocks.len)] }
		}
		.markdown { return owning_reply(context, 'markdown') }
		.scroll_handle { return owning_reply(context, 'scroll') }
		.blame { return owning_reply(context, 'blame') }
		.timer {
			fixture.timer_counter++
			return owning_reply(context, 'timer${fixture.timer_counter}')
		}
		.save_buffers, .save_editor {
			fixture.save_counter++
			return owning_reply(context, 'save${fixture.save_counter}')
		}
		.get_permalink { return owning_reply(context, 'permalink') }
		.open_display_diff {
			fixture.open_counter++
			return owning_reply(context, 'open${fixture.open_counter}')
		}
		.custom_render {
			return Reply{ nodes: [Node{ kind: .label, attributes: [text_attr(.text, 'custom')] }] }
		}
	}
}

fn fixture_subscribe(context u64, callback Callback) !Native {
	value := fresh_native('subscription')
	fixture.parents[value.id] = context
	fixture.registrations << Registered{ id: value.id, callback: callback.clone() }
	return clone_native(&value)
}

fn fixture_spawn(context u64, task Task) !Native {
	value := fresh_native('ticket')
	fixture.parents[value.id] = context
	fixture.tasks << Scheduled{ id: value.id, task: task.clone() }
	return clone_native(&value)
}

fn fixture_poll(context u64, receiver &Native) !PollReply {
	assert context in fixture.live && receiver.id in fixture.live
	tag := tag_of(receiver.id)
	pending := fixture.pending[tag]
	if pending > 0 {
		fixture.pending[tag] = pending - 1
		return PollReply{ kind: .pending }
	}
	if tag in fixture.failures {
		return PollReply{ kind: .failed, message: fixture.failures[tag].clone() }
	}
	mut values := Natives{}
	if tag in fixture.poll_results {
		names := fixture.poll_results[tag].clone()
		for name in names { values.values << cached_native(name.clone()) }
	}
	return PollReply{
		kind:    .ready
		text:    if tag == 'permalink' {
			'https://example.invalid/commit#L1-L3'
		} else {
			''
		}
		natives: values.values.clone()
	}
}

fn fixture_render(context u64, _ Node) !Native {
	reply := owning_reply(context, 'rendered')
	return clone_native(&reply.natives[0])
}

fn take_task(index int) Task {
	task := fixture.tasks[index].task.clone()
	fixture.tasks.delete(index)
	return task.clone()
}

fn count_calls(kind CommandKind) int {
	mut count := 0
	for call in fixture.calls { if call.kind == kind { count++ } }
	return count
}

fn count_creates(kind CreateKind) int {
	mut count := 0
	for call in fixture.created { if call.kind == kind { count++ } }
	return count
}

fn reset_fixture() {
	fixture.tasks.clear()
	fixture.registrations.clear()
	fixture.blocks.clear()
	fixture.cache.clear()
	assert fixture.live.len == 0, 'native resources remain: ${fixture.live}'
	assert fixture.acquired == fixture.released
	fixture.checks++
	fixture.parents.clear()
	fixture.tags.clear()
	fixture.calls.clear()
	fixture.created.clear()
	fixture.queries.clear()
	fixture.hunks.clear()
	fixture.base_hunks.clear()
	fixture.selections.clear()
	fixture.disjoint.clear()
	fixture.buffer_ids = [u64(1), 2]
	fixture.dirty_ids = [u64(1), 2]
	fixture.addons.clear()
	fixture.addon_overrides.clear()
	fixture.historical = false
	fixture.missing_file = false
	fixture.singleton = false
	fixture.local_missing.clear()
	fixture.diff_missing.clear()
	fixture.main_ids.clear()
	fixture.operations = Operations{ present: true, stage: true, unstage: true, restore: true }
	fixture.expanded = false
	fixture.all_expanded = false
	fixture.folded_ids.clear()
	fixture.folded_column = false
	fixture.invalid_anchors.clear()
	fixture.unresolved_excerpt = 0xffffffff
	fixture.end_excerpt = false
	fixture.end_excerpt_row = 0
	fixture.focus = ''
	fixture.texts.clear()
	fixture.next_prompt = 0
	fixture.pending.clear()
	fixture.failures.clear()
	fixture.poll_results.clear()
	fixture.generated = true
	fixture.static_blame = false
	fixture.entry_present = true
	fixture.underlying_present = true
	fixture.empty_row = -1
	fixture.details = true
	fixture.inline_delay = false
	fixture.inline_delay_ms = 25
	fixture.timer_counter = 0
	fixture.save_counter = 0
	fixture.open_counter = 0
	fixture.permalink_reversed = false
	fixture.base_offset = 0
	fixture.no_blocks = false
	fixture.changed_generation = 0
	fixture.newest_present = true
	fixture.newest = Selection{ anchors: ar(2, 2), points: PointRange{ start: Point{ row: 2 }, end: Point{ row: 2 } }, offsets: OffsetRange{ start: 2, end: 2 } }
	fixture.selections = [fixture.newest]
	fixture.disjoint = [ar(2, 2)]
	fixture.newest_cursor = Point{ row: 2 }
}

fn check_native_identity_and_lifetimes() {
	service := fresh_native('independent-service')
	mut owners := Natives{ values: [fresh_native('independent-child')] }
	weak := downgrade_native(&owners.values[0])
	retain_parent(&owners.values[0], &service)
	before := native_strong_count(&owners.values[0])
	assert before == 1
	check_native_upgrade(&weak)
	owners.values.clear()
	expired := upgrade_native(&weak)
	assert expired.values.len == 0
}

fn check_native_upgrade(weak &WeakNative) {
	upgraded := upgrade_native(weak)
	assert upgraded.values.len == 1 && native_strong_count(&upgraded.values[0]) == 2
}

fn isolated_release(id u64) {
	assert id == 1000000
}

fn check_resolve_selection_and_restore() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	fixture.main_ids[2] = 1
	fixture.base_hunks = [fixture_hunk(1, 8, 9, 30, 40, .no_secondary),
		fixture_hunk(1, 9, 10, 30, 40, .overlaps)]
	input := Hunks{
		values: [fixture_hunk(1, 1, 2, 10, 20, .has_secondary),
			fixture_hunk(2, 3, 4, 30, 40, .has_secondary),
			fixture_hunk(1, 5, 6, 50, 60, .no_secondary)]
	}
	lock core.state {
		groups := resolve_diff_hunks(&core.state.values[0], input)
		assert groups.values.len == 3
		assert groups.values[1].hunks[0].buffer_range.start.offset == 8
		assert groups.values[1].hunks[0].status.secondary == .no_secondary
		fixture.operations = Operations{ present: true }
		toggle_resolved_diff_hunks(&core.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		assert count_calls(.stage) == 3
		stage_or_unstage_resolved_diff_hunks(&core.state.values[0], true, ResolvedGroups{ values: groups.values.clone() })
		assert count_calls(.stage) == 3
		fixture.operations = Operations{ present: true, stage: true, unstage: true, restore: true }
		restore_resolved_diff_hunks(mut core.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		assert count_calls(.unstage) == 3 && count_calls(.buffer_edit) == 3
		assert count_calls(.transaction_begin) == 1 && count_calls(.transaction_end) == 1
		for call in fixture.calls {
			if call.kind == .reselect_offsets {
				assert call.selection_snapshot && call.text == 'no_scroll'
			}
		}
		toggle_single_diff_hunk(&core.state.values[0], ar(3, 3))
		assert count_calls(.toggle_single_hunk) == 1
		fixture.addons = ['addon-first', 'addon-match', 'addon-later']
		fixture.addon_overrides['addon-match'] = 'untracked'
		fixture.addon_overrides['addon-later'] = 'deleted'
		fixture.queries.clear()
		overridden := status_for_buffer_id(&core.state.values[0], 1)
		assert overridden.present && overridden.text == 'untracked'
		assert fixture.queries.len == 3
		assert fixture.queries[0].kind == .editor_addons
		assert fixture.queries[1].kind == .git_status_override && fixture.queries[1].target == 'addon-first'
		assert fixture.queries[2].kind == .git_status_override && fixture.queries[2].target == 'addon-match'
		assert fixture.queries[1].auxiliary == 1 && fixture.queries[2].auxiliary == 1
		fixture.addon_overrides.clear()
		fixture.queries.clear()
		fallback := status_for_buffer_id(&core.state.values[0], 2)
		assert fallback.present && fallback.text == 'modified'
		assert fixture.queries.len == 5
		assert fixture.queries[0].kind == .editor_addons
		assert fixture.queries[1].kind == .git_status_override && fixture.queries[1].target == 'addon-first'
		assert fixture.queries[2].kind == .git_status_override && fixture.queries[2].target == 'addon-match'
		assert fixture.queries[3].kind == .git_status_override && fixture.queries[3].target == 'addon-later'
		assert fixture.queries[4].kind == .project_git_status && fixture.queries[4].target == 'project'
		assert fixture.queries[4].auxiliary == 2
	}
}

fn check_hunk_boundaries_and_display() {
	handle := fixture_editor(false)
	core := handle.core[0].get()
	fixture.hunks = [fixture_hunk(1, 2, 2, 0, 2, .has_secondary),
		fixture_hunk(1, 2, 3, 3, 4, .no_secondary), fixture_hunk(2, 5, 6, 4, 8, .no_secondary)]
	lock core.state {
		snapshot := editor_snapshot(&core.state.values[0])
		selected := hunks_for_ranges(&core.state.values[0].host, &snapshot, PointRanges{
			values: [
				PointRange{ start: Point{ row: 2 }, end: Point{ row: 2 } },
				PointRange{ start: Point{ row: 2 }, end: Point{ row: 2 } },
			]
		})
		assert selected.values.len == 2
		assert selected.values[0].status.kind == .deleted
		fixture.end_excerpt = true
		fixture.end_excerpt_row = 3
		filtered := diff_hunks_in_ranges(&core.state.values[0], &snapshot, AnchorRanges{ values: [ar(1, 5)] })
		assert filtered.values.len == 2
		fixture.unresolved_excerpt = 3
		fixture.queries.clear()
		not_filtered := diff_hunks_in_ranges(&core.state.values[0], &snapshot, AnchorRanges{ values: [ar(1, 5)] })
		assert not_filtered.values.len == 3
		for q in fixture.queries {
			if q.kind == .excerpt_anchor {
				assert q.text_anchor.offset == 3
			}
		}
		fixture.queries.clear()
		shown := display_diff_hunks_for_rows(&core.state.values[0].host, &snapshot, RowRange{ start: 0, end: 8 })
		assert shown.values.len == 3 && shown.values[0].display_rows.start == shown.values[0].display_rows.end
		for q in fixture.queries {
			if q.kind == .display_to_point {
				assert q.bias == .left
			}
		}
		fixture.folded_column = true
		folded := display_diff_hunks_for_rows(&core.state.values[0].host, &snapshot, RowRange{ start: 0, end: 8 })
		assert folded.values[0].kind == .folded
		after := hunk_after_position(&core.state.values[0], &snapshot, Point{ row: 2 }, false)
		assert after.values[0].rows.start == 5
		wrap := hunk_after_position(&core.state.values[0], &snapshot, Point{ row: 6 }, true)
		assert wrap.values[0].rows.start == 2
		set_expand_all_diff_hunks(&core.state.values[0])
		assert count_calls(.set_all_expanded) == 1
		assert fixture.calls[0].flag && fixture.calls[0].target == 'multibuffer'
	}
}

fn check_review_state_and_rendering() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	lock core.state {
		show_diff_review_overlay(mut core.state.values[0], RowRange{ start: 5, end: 2 })
		assert core.state.values[0].overlays.len == 1
		assert fixture.created[1].kind == .insert_block && fixture.created[1].sticky && fixture.created[1].below
		assert fixture.focus == 'prompt1' && fixture.registrations.len == 1
		show_diff_review_overlay(mut core.state.values[0], RowRange{ start: 2, end: 5 })
		assert count_creates(.prompt_editor) == 1
		fixture.texts['prompt1'] = '\u2003First review\u00a0'
		submit_diff_review_comment(mut core.state.values[0])
		assert total_review_comment_count(&core.state.values[0]) == 1
		assert core.state.values[0].comments[0].comments[0].comment == 'First review'
		assert count_calls(.clear_editor) == 1 && count_calls(.resize_block) == 1
		key := core.state.values[0].overlays[0].key.clone()
		add_review_comment(mut core.state.values[0], DiffHunkKey{ file_path: key.file_path.clone(), hunk_start_anchor: Anchor{ kind: .excerpt, text: TextAnchor{ timestamp: 2, offset: key.hunk_start_anchor.text.offset, buffer_id: 1 } } }, 'Second review', ar(2, 4))
		assert core.state.values[0].comments.len == 1
		height_snapshot := editor_snapshot(&core.state.values[0])
		assert calculate_overlay_height(&core.state.values[0], &key, true, &height_snapshot) == 7
		edit_review_comment(mut core.state.values[0], 0)
		assert fixture.focus == 'prompt2' && core.state.values[0].overlays[0].inline_edits.len == 1
		fixture.texts['prompt2'] = '\u2009\n'
		confirm_edit_review_comment(mut core.state.values[0], 0)
		assert core.state.values[0].comments[0].comments[0].comment == 'First review'
		assert !core.state.values[0].comments[0].comments[0].is_editing
		assert core.state.values[0].overlays[0].inline_edits.len == 0
		edit_review_comment(mut core.state.values[0], 1)
		fixture.texts['prompt3'] = 'Edited second'
		confirm_edit_review_comment_action(mut core.state.values[0], 1)
		assert core.state.values[0].comments[0].comments[1].comment == 'Edited second'
		edit_review_comment(mut core.state.values[0], 1)
	}
	callback := fixture.blocks[fixture.blocks.len - 1].clone()
	rendered := dispatch_callback(&callback)
	assert rendered.kind == .v_flex && rendered.children.len == 3
	assert count_node_kind(&rendered, .avatar) == 3
	assert count_node_kind(&rendered, .raw_text) == 1
	assert count_node_kind(&rendered, .native) == 2
	assert tree_has_text(&rendered, 'Lines 2-3 ⋯ Lines 4-6')
	assert tree_has_text(&rendered, '2 Comments')
	lock core.state {
		cancel_edit_review_comment_action(mut core.state.values[0], 1)
		toggle_review_comments_expanded(mut core.state.values[0])
		assert !core.state.values[0].overlays[0].comments_expanded
		before := count_calls(.resize_block)
		delete_review_comment(mut core.state.values[0], 999)
		assert count_calls(.resize_block) == before + 1
		fixture.invalid_anchors = [u32(4)]
		cleanup_orphaned_review_comments(mut core.state.values[0])
		assert total_review_comment_count(&core.state.values[0]) == 1
		dismiss_all_diff_review_overlays(mut core.state.values[0])
		assert fixture.registrations.len == 0
	}
}

fn count_node_kind(node &Node, kind NodeKind) int {
	mut result := if node.kind == kind { 1 } else { 0 }
	for child in node.children { result += count_node_kind(&child, kind) }
	return result
}

fn tree_has_text(node &Node, text string) bool {
	for attribute in node.attributes { if attribute.text == text { return true } }
	for child in node.children { if tree_has_text(&child, text) { return true } }
	return false
}

fn check_stage_continuation_and_save_boundaries() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	fixture.hunks = [fixture_hunk(1, 3, 4, 1, 2, .has_secondary)]
	fixture.pending['save1'] = 1
	lock core.state {
		stage_and_next(mut core.state.values[0])
		assert count_calls(.select_point) == 1 && count_calls(.stage) == 0
		assert count_creates(.save_buffers) == 1 && count_creates(.save_editor) == 0
		assert fixture.created[0].natives == ['project', 'buffer2', 'buffer1']
	}
	mut task := take_task(0)
	pending := poll_task(mut task)
	assert pending.kind == .pending
	fixture.changed_generation++
	ready := poll_task(mut task)
	assert ready.kind == .ready && count_calls(.stage) == 1
	assert task.weak_editor.len == 0 && task.receivers.len == 0
	fixture.disjoint = [ar(2, 4)]
	lock core.state {
		stage_and_next(mut core.state.values[0])
		assert count_calls(.select_point) == 1
		apply_all_diff_hunks(&core.state.values[0])
		apply_selected_diff_hunks(&core.state.values[0])
	}
	assert count_creates(.save_editor) == 2
	for created in fixture.created {
		if created.kind == .save_editor {
			assert created.natives == ['editor', 'project'] && created.flag && !created.other_flag && !created.third_flag
		}
	}
	fixture.failures['save2'] = 'save failed'
	mut failed := take_task(0)
	failure := poll_task(mut failed)
	assert failure.kind == .failed && failure.message == 'save failed'
	assert count_calls(.stage) == 1
}

fn check_restore_sentinel_and_readonly() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	diff := cached_native('diff1')
	buffer := cached_native('buffer1')
	min_anchor := TextAnchor{ buffer_id: 1 }
	max_anchor := TextAnchor{ replica_id: 65535, timestamp: 0xffffffff, offset: 0xffffffff, bias: .right, buffer_id: 1 }
	groups := ResolvedGroups{
		values: [ResolvedDiffHunks{
			diff:   clone_native(&diff)
			buffer: [clone_native(&buffer)]
			hunks:  [
				ResolvedDiffHunk{ buffer_range: TextRange{ start: min_anchor, end: max_anchor } },
				ResolvedDiffHunk{ buffer_range: TextRange{ start: ta(2, 1), end: ta(2, 1) } },
			]
		}]
	}
	lock core.state {
		restore_diff_hunks(&core.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		assert count_calls(.buffer_edit) == 1
		assert fixture.calls[0].edits.len == 1 && fixture.calls[0].edits[0].range.start.offset == 2
		core.state.values[0].read_only = true
		restore_resolved_diff_hunks(mut core.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		git_restore(mut core.state.values[0])
		restore_and_next(mut core.state.values[0])
		restore_file(mut core.state.values[0])
		apply_all_diff_hunks(&core.state.values[0])
		apply_selected_diff_hunks(&core.state.values[0])
		assert fixture.calls.len == 1
	}
}

fn expired_editor_target() WeakEditor {
	handle := fixture_editor(false)
	return downgrade_editor(&handle)
}

fn check_expired_action_target() {
	handle := fixture_editor(true)
	target := expired_editor_target()
	upgraded := upgrade_editor(&target)
	assert upgraded.values.len == 0
	core := handle.core[0].get()
	lock core.state {
		set_diff_hunk_action_target(mut core.state.values[0], [target.clone()])
		apply_toggle(mut core.state.values[0], Hunks{ values: [fixture_hunk(1, 2, 3, 1, 2, .has_secondary)] })
		assert count_calls(.log_error) == 1 && count_calls(.stage) == 0
	}
}

fn check_blame_scheduling_and_cancellation() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	entry := BlameEntry{ owner: cached_native('blame-entry') }
	lock core.state {
		start_git_blame(mut core.state.values[0], true)
		assert count_creates(.blame) == 1
		fixture.static_blame = true
		start_git_blame(mut core.state.values[0], false)
		assert count_creates(.blame) == 1
		show_blame_popover(mut core.state.values[0], 1, &entry, PixelPoint{ x: 10, y: 20 }, true)
		assert core.state.values[0].popover.len == 0 && fixture.tasks.len == 1
	}
	mut task := take_task(0)
	ready := poll_task(mut task)
	assert ready.kind == .ready && count_creates(.timer) == 0
	lock core.state {
		assert core.state.values[0].popover[0].position == PixelPoint{ x: 10, y: 20 }
		assert core.state.values[0].popover[0].keyboard_grace
		assert hide_blame_popover(mut core.state.values[0], false)
		assert fixture.tasks.len == 1
		show_blame_popover(mut core.state.values[0], 2, &entry, PixelPoint{ x: 999 }, false)
		assert fixture.tasks.len == 0 && core.state.values[0].popover[0].position.x == 10
		assert hide_blame_popover(mut core.state.values[0], true)
		assert !hide_blame_popover(mut core.state.values[0], true)
		fixture.inline_delay = true
		start_git_blame_inline(mut core.state.values[0], true)
		assert !core.state.values[0].show_inline_blame && fixture.tasks.len == 1
	}
	fixture.pending['timer1'] = 1
	mut delayed := take_task(0)
	pending := poll_task(mut delayed)
	assert pending.kind == .pending && count_creates(.timer) == 1
	resumed := poll_task(mut delayed)
	assert resumed.kind == .ready
	lock core.state {
		assert core.state.values[0].show_inline_blame
		start_inline_blame_timer(mut core.state.values[0])
		core.state.values[0].inline_blame_enabled = true
		toggle_git_blame_inline_internal(mut core.state.values[0], true)
		assert fixture.tasks.len == 0
		core.state.values[0].blame.clear()
		fixture.singleton = true
		fixture.historical = true
		start_git_blame(mut core.state.values[0], true)
		assert core.state.values[0].blame.len == 0
	}
}

fn check_blame_observer_and_actions() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	fixture.generated = false
	lock core.state {
		core.state.values[0].last_bounds = Bounds{ origin: PixelPoint{ x: 100, y: 200 } }
		blame_hover(mut core.state.values[0])
		assert fixture.registrations.len == 2
		assert core.state.values[0].pending_blame_observation.len == 1
	}
	callback := fixture.registrations[1].callback.clone()
	fixture.generated = true
	dispatch_callback(&callback)
	assert fixture.tasks.len == 1
	mut task := take_task(0)
	ready := poll_task(mut task)
	assert ready.kind == .ready
	lock core.state {
		assert core.state.values[0].pending_blame_observation.len == 0
		assert core.state.values[0].popover[0].position == PixelPoint{ x: 105, y: 207 }
		core.state.values[0].show_inline_blame = true
		active := active_git_blame_entry(&core.state.values[0])
		assert active.present && active.blames.len == 1
		assert !open_git_blame_commit_internal(&core.state.values[0])
		blame_revision(&core.state.values[0])
		blame_previous_revision(&core.state.values[0])
		assert count_calls(.open_blame_commit) == 1 && count_calls(.open_blame_revision) == 2
	}
}

fn check_permalink_newest_and_error_paths() {
	handle := fixture_editor(true)
	core := handle.core[0].get()
	fixture.newest = Selection{ anchors: ar(1, 5), points: PointRange{ start: Point{ row: 1 }, end: Point{ row: 5 } }, reversed: true }
	fixture.base_offset = 100
	lock core.state {
		copy_permalink_to_line(&core.state.values[0])
	}
	assert fixture.created[0].kind == .get_permalink && fixture.created[0].rows == RowRange{ start: 101, end: 102 }
	assert fixture.created[0].natives == ['project', 'buffer1']
	mut copy := take_task(0)
	result := poll_task(mut copy)
	assert result.kind == .ready && count_calls(.clipboard) == 1
	fixture.failures['permalink'] = 'network unavailable'
	lock core.state {
		open_permalink_to_line(&core.state.values[0])
	}
	mut open := take_task(0)
	failed := poll_task(mut open)
	assert failed.kind == .ready && count_calls(.toast) == 1 && count_calls(.log_error) == 1
	for call in fixture.calls {
		if call.kind == .toast {
			assert call.text == 'Failed to open permalink to line: network unavailable' && call.secondary_text == 'OpenPermalinkToLine'
		}
	}
}

struct TaskAndWeak implements Owned {
mut:
	task Task
	weak WeakEditor
}

fn make_join_task() TaskAndWeak {
	// The source takes an explicit project and buffer iterator. Neither is
	// required to match the editor's project or complete current buffer set.
	handle := fixture_editor(false)
	project := cached_native('explicit-project')
	buffers := Buffers{
		values: [
			cached_native('buffer4'),
			cached_native('non-project-buffer'),
			cached_native('buffer2'),
		]
	}
	weak := downgrade_editor(&handle)
	core := handle.core[0].get()
	mut tasks := []Task{}
	lock core.state {
		tasks << update_uncommitted_diff_for_buffer(&core.state.values[0], &project, buffers)
	}
	return TaskAndWeak{ task: tasks[0].clone(), weak: weak.clone() }
}

fn check_join_order_and_completed_capture_release() {
	fixture.pending['open1'] = 1
	fixture.poll_results['open1'] = ['display-diff1']
	fixture.poll_results['open2'] = ['display-diff2']
	mut pair := make_join_task()
	assert count_creates(.open_display_diff) == 2
	assert fixture.created[0].natives == ['explicit-project', 'buffer4']
	assert fixture.created[1].natives == ['explicit-project', 'buffer2']
	assert fixture.created[0].target == 'explicit-project'
	assert fixture.queries.len == 3, 'each supplied buffer must be inspected without an editor snapshot'
	assert fixture.queries[0].kind == .buffer_project_file && fixture.queries[0].target == 'buffer4'
	assert fixture.queries[1].kind == .buffer_project_file && fixture.queries[1].target == 'non-project-buffer'
	assert fixture.queries[2].kind == .buffer_project_file && fixture.queries[2].target == 'buffer2'
	pending := poll_task(mut pair.task)
	assert pending.kind == .pending && count_calls(.add_diff) == 0
	ready := poll_task(mut pair.task)
	assert ready.kind == .ready && count_calls(.add_diff) == 1
	assert fixture.calls[0].native_tags == ['display-diff1', 'display-diff2']
	assert pair.task.strong_editor.len == 0 && pair.task.captures.len == 0
	expired := upgrade_editor(&pair.weak)
	assert expired.values.len == 0
}

struct NodeAndWeak implements Owned {
	node Node
	weak WeakEditor
}

fn make_controls() NodeAndWeak {
	handle := fixture_editor(true)
	host := fixture_host()
	request := RenderHunkRequest{ editor: clone_editor(&handle), display_row: 3, status: HunkStatus{ secondary: .addition_pending }, range: ar(3, 5), line_height: 18, created_file: true }
	node := default_render_hunk_controls(request, &host)
	return NodeAndWeak{ node: node.clone(), weak: downgrade_editor(&handle) }
}

fn check_owned_controls_and_derives() {
	controls := make_controls()
	assert controls.node.children.len == 4
	assert controls.node.children[0].callbacks[0].strong_editor.len == 1
	assert tree_has_text(&controls.node, 'Stage Hunk') && tree_has_text(&controls.node, 'Previous Hunk')
	mut alpha := f32(0)
	for attribute in controls.node.children[0].attributes {
		if attribute.kind == .alpha { alpha = attribute.number }
	}
	assert alpha == f32(0.66)
	mut disabled := false
	for attribute in controls.node.children[1].attributes {
		if attribute.kind == .disabled { disabled = attribute.flag }
	}
	assert disabled
	owners := upgrade_editor(&controls.weak)
	assert owners.values.len == 1
	dispatch_callback(&controls.node.children[0].callbacks[0])
	assert fixture.tasks.len == 1
	host := fixture_host()
	a_hunk := DisplayDiffHunk{ kind: .folded, display_row: 4, created_file: true, word_diffs: [OffsetRange{ start: 8, end: 9 }] }
	b_hunk := DisplayDiffHunk{ kind: .folded, display_row: 4 }
	assert equal_display_diff_hunk(&a_hunk, &b_hunk)
	assert debug_display_diff_hunk(&b_hunk, &host) == 'Folded { display_row: DisplayRow(4) }'
	pretty_folded := debug_display_diff_hunk_options(&b_hunk, &host, true)
	assert pretty_folded == 'Folded {\n    display_row: DisplayRow(\n        4,\n    ),\n}'
	indicator := PhantomDiffReviewIndicator{ start_anchor: a(1), end_anchor: a(2), active: true }
	indicator_debug := debug_phantom_diff_review_indicator(indicator, &host)
	assert indicator_debug == 'PhantomDiffReviewIndicator { start: Anchor(1), end: Anchor(2), is_active: true }'
	indicator_pretty := debug_phantom_diff_review_indicator_options(indicator, &host, true)
	assert indicator_pretty == 'PhantomDiffReviewIndicator {\n    start: Anchor(1),\n    end: Anchor(2),\n    is_active: true,\n}'
	key := DiffHunkKey{ file_path: 'file.v', hunk_start_anchor: a(3) }
	assert debug_diff_hunk_key(&key, &host) == 'DiffHunkKey { file_path: "file.v", hunk_start_anchor: Anchor(3) }'
	pretty_key := debug_diff_hunk_key_options(&key, &host, true)
	assert pretty_key == 'DiffHunkKey {\n    file_path: "file.v",\n    hunk_start_anchor: Anchor(3),\n}'
	clone := clone_diff_hunk_key(&key)
	assert clone.file_path == key.file_path
	labels := format_line_ranges(&[RowRange{ start: 2, end: 2 }])
	assert labels.values.len == 0
	assert !hidden_unstaged_render_hunk_as_staged(HunkStatus{})
	assert render_hunk_as_staged(HunkStatus{ secondary: .no_secondary })
}

fn test_editor_git_behavior() {
	reset_fixture()
	check_native_identity_and_lifetimes()
	reset_fixture()
	check_resolve_selection_and_restore()
	reset_fixture()
	check_hunk_boundaries_and_display()
	reset_fixture()
	check_review_state_and_rendering()
	reset_fixture()
	check_stage_continuation_and_save_boundaries()
	reset_fixture()
	check_restore_sentinel_and_readonly()
	reset_fixture()
	check_expired_action_target()
	reset_fixture()
	check_blame_scheduling_and_cancellation()
	reset_fixture()
	check_blame_observer_and_actions()
	reset_fixture()
	check_permalink_newest_and_error_paths()
	reset_fixture()
	check_join_order_and_completed_capture_release()
	reset_fixture()
	check_owned_controls_and_derives()
	reset_fixture()
	println('editorgit behavior: ${fixture.checks - 1} groups, ${fixture.checks} lifetime checkpoints; native acquisitions=${fixture.acquired}; final releases=${fixture.released}')
}

fn fixture_debug_row(row u64, pretty bool) Reply {
	if pretty { return Reply{ text: 'DisplayRow(\n    ${row},\n)' } }
	return Reply{ text: 'DisplayRow(${row})' }
}
