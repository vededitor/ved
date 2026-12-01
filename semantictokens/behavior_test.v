// SPDX-License-Identifier: GPL-3.0-or-later
module semantictokens

enum Outcome {
	some
	none
	empty
	failed
	no_request
}

struct TestBuffer implements Owned, IClone {
mut:
	id         u64
	visible    bool = true
	enabled    bool = true
	registered bool = true
	relevant   bool = true
	version    Version
	language   Text = Text{ present: true, value: 'V' }
	pending    int
	outcome    Outcome
	tokens     Tokens
}

struct Adapter implements Owned, IClone {
	id   u64
	name string
}

struct TestInterner implements Owned {
mut:
	id     u64
	values []HighlightStyle
}

struct Fixture {
mut:
	created        [2048]int
	released       [2048]int
	next           u64
	service        u64
	total_created  int
	total_released int
	cases          int
	trace          []string
	release_order  []u64
	buffers        []TestBuffer
	rules          Rules
	stylizers      []Stylizer
	theme          Theme
	ordered        []string
	adapters       []Adapter
	interners      []TestInterner
	timer_pending  int
	launch_allowed bool = true
	apply_allowed  bool = true
	reverse_order  bool
	custom_anchors bool
	anchors        []AnchorOption
}

__global fixture Fixture

fn tracked(kind NativeKind) Native {
	fixture.next++
	fixture.created[fixture.next]++
	fixture.total_created++
	if kind == .service { fixture.service = fixture.next }
	return new_native(fixture.next, kind, release_tracked)
}

fn release_tracked(kind NativeKind, id u64) {
	assert fixture.created[id] == 1
	assert fixture.released[id] == 0, 'duplicate native release ${id}'
	if kind != .service {
		assert fixture.released[fixture.service] == 0, 'callback context died before child ${id}'
	}
	fixture.released[id]++
	fixture.total_released++
	fixture.release_order << id
}

fn assert_released() {
	for i in 1 .. int(fixture.next) + 1 {
		assert fixture.created[i] == fixture.released[i], 'native ${i} leaked (${fixture.created[i]} / ${fixture.released[i]})'
	}
	if fixture.service > 0 {
		assert fixture.release_order.last() == fixture.service
	}
}

fn begin_case() {
	assert_released()
	fixture.created = [2048]int{}
	fixture.released = [2048]int{}
	fixture.next = 0
	fixture.service = 0
	fixture.trace.clear()
	fixture.release_order.clear()
	fixture.buffers.clear()
	fixture.rules = Rules{}
	fixture.stylizers.clear()
	fixture.theme = Theme{}
	fixture.ordered.clear()
	fixture.adapters.clear()
	fixture.interners.clear()
	fixture.timer_pending = 0
	fixture.launch_allowed = true
	fixture.apply_allowed = true
	fixture.reverse_order = false
	fixture.custom_anchors = false
	fixture.anchors.clear()
	fixture.cases++
}

fn mock_host() Host {
	return Host{ owner: tracked(.service), request: mock_request, color: mock_color }
}

fn fixture_editor() Editor {
	host := mock_host()
	config := EditorConfig{ owner: tracked(.editor), providers: [tracked(.provider)], projects: [tracked(.project)], enabled: true }
	return new_editor(config, host)
}

fn mock_color(id u64, value Rgba) !Hsla {
	assert fixture.released[id] == 0
	return Hsla{ h: value.r, s: value.g, l: value.b, a: value.a }
}

fn mock_buffers(request &Request) Reply {
	mut values := []Buffer{}
	for buffer in fixture.buffers {
		include := request.op == .all_buffers || (request.op == .visible_buffers && buffer.visible) || (request.op == .lookup_buffer && buffer.id == request.buffer_id)
		if include { values << Buffer{ id: buffer.id, owner: tracked(.buffer) } }
	}
	return Reply{ buffers: values }
}

fn mock_order(request &Request) Reply {
	assert request.ids.len == request.operations.len
	mut ids := []u64{}
	for i, id in request.ids {
		match request.operations[i] {
			0 {
				if id !in ids { ids << id }
			}
			1 {
				index := ids.index(id)
				if index >= 0 { ids.delete(index) }
			}
			2 { ids.clear() }
			else { panic('bad collection operation') }
		}
	}
	if fixture.reverse_order { ids.reverse_in_place() }
	return Reply{ ids: ids }
}

fn mock_buffer_reply(request &Request) Reply {
	for buffer in fixture.buffers {
		if buffer.id != request.buffer_id { continue }
		match request.op {
			.buffer_info {
				return Reply{ info: BufferInfo{ enabled: buffer.enabled, registered: buffer.registered, relevant: buffer.relevant, version: buffer.version.clone(), language: buffer.language.clone() } }
			}
			.buffer_version { return Reply{ version: buffer.version.clone() } }
			.buffer_language { return Reply{ text: buffer.language.clone() } }
			.supports_tokens { return Reply{ bool_value: buffer.enabled } }
			.semantic_tokens {
				if buffer.outcome == .no_request { return Reply{} }
				return Reply{ available: true, handles: [tracked(.query)] }
			}
			else {}
		}
	}
	return Reply{}
}

fn mock_poll(request &Request) Reply {
	for i := 0; i < fixture.buffers.len; i++ {
		if fixture.buffers[i].id != request.buffer_id { continue }
		if fixture.buffers[i].pending > 0 {
			fixture.buffers[i].pending--
			return Reply{ state: .pending }
		}
		match fixture.buffers[i].outcome {
			.none { return Reply{ tokens: Tokens{} } }
			.empty { return Reply{ tokens: Tokens{ present: true } } }
			.failed { return Reply{ failed: true, error_text: 'outer: inner failure' } }
			.some { return Reply{ tokens: fixture.buffers[i].tokens.clone() } }
			.no_request { panic('no-request buffer was polled') }
		}
	}
	return Reply{ tokens: Tokens{ present: true } }
}

fn mock_stylizer(request &Request) Reply {
	for value in fixture.stylizers {
		if value.server_id != request.server_id { continue }
		return Reply{ stylizers: [Stylizer{ owners: [tracked(.stylizer)], server_id: value.server_id, rules: value.rules.clone(), modifiers: value.modifiers.clone() }] }
	}
	return Reply{}
}

fn mock_intern(request &Request) Reply {
	id := request.handles[0].id
	for i := 0; i < fixture.interners.len; i++ {
		if fixture.interners[i].id != id { continue }
		for j, value in fixture.interners[i].values {
			if value == request.style { return Reply{ index: u64(j) } }
		}
		fixture.interners[i].values << request.style
		return Reply{ index: u64(fixture.interners[i].values.len - 1) }
	}
	panic('missing test interner')
}

fn mock_anchors(request &Request) Reply {
	if fixture.custom_anchors { return Reply{ anchors: fixture.anchors.clone() } }
	mut anchors := []AnchorOption{}
	for value in request.anchors {
		anchors << AnchorOption{ present: true, value: Anchor{ text: value } }
	}
	return Reply{ anchors: anchors }
}

fn mock_new_interner() Reply {
	owner := tracked(.interner)
	fixture.interners << TestInterner{ id: owner.id }
	return Reply{ handles: [clone_native(&owner)] }
}

fn mock_request(id u64, request &Request) !Reply {
	assert fixture.released[id] == 0
	for value in request.handles {
		assert fixture.released[value.id] == 0
	}
	fixture.trace << '${request.op}:${request.buffer_id}:${request.server_id}:${request.text}'
	match request.op {
		.global_rules { return Reply{ rules: fixture.rules.clone() } }
		.all_buffers, .visible_buffers, .lookup_buffer { return mock_buffers(request) }
		.buffer_info, .buffer_version, .buffer_language, .supports_tokens, .semantic_tokens {
			return mock_buffer_reply(request)
		}
		.collection_order { return mock_order(request) }
		.start_timer {
			assert request.duration_ms == 50
			return Reply{ handles: [tracked(.timer)] }
		}
		.poll_timer {
			if fixture.timer_pending > 0 {
				fixture.timer_pending--
				return Reply{ state: .pending }
			}
			return Reply{}
		}
		.begin_editor_update {
			return Reply{
				bool_value: if request.text == 'launch' {
					fixture.launch_allowed
				} else {
					fixture.apply_allowed
				}
			}
		}
		.poll_tokens { return mock_poll(request) }
		.multi_buffer_snapshot { return Reply{ handles: [tracked(.snapshot)] } }
		.ordered_adapters { return Reply{ texts: fixture.ordered.clone() } }
		.adapter_for_server {
			for adapter in fixture.adapters {
				if adapter.id == request.server_id {
					return Reply{ text: Text{ present: true, value: adapter.name.clone() } }
				}
			}
			return Reply{}
		}
		.get_stylizer { return mock_stylizer(request) }
		.syntax_theme {
			return Reply{ theme: Theme{ owners: [tracked(.theme)], styles: fixture.theme.styles.clone() } }
		}
		.new_interner { return mock_new_interner() }
		.intern_style { return mock_intern(request) }
		.visible_anchors { return mock_anchors(request) }
		.anchor_compare {
			if request.left.text.offset < request.right.text.offset {
				return Reply{ int_value: -1 }
			}
			if request.left.text.offset > request.right.text.offset { return Reply{ int_value: 1 } }
			return Reply{}
		}
		.notify, .log_fetch_error { return Reply{} }
	}
}

fn count_calls(op Op) int {
	mut count := 0
	for value in fixture.trace { if value.starts_with('${op}:') { count++ } }
	return count
}

fn add_buffer(id u64, outcome Outcome) {
	fixture.buffers << TestBuffer{ id: id, version: Version{ values: [u32(1)] }, outcome: outcome, tokens: Tokens{ present: true, servers: [ServerTokens{ server_id: 10, tokens: [BufferToken{ start: TextAnchor{ offset: 2, buffer_id: id }, end: TextAnchor{ offset: 4, buffer_id: id }, token_type: 1 }] }] } }
}

fn add_styling() {
	fixture.stylizers << Stylizer{ server_id: 10, rules: [TokenRules{ token_type: 1, values: [Rule{ foreground_color: RgbaOption{ present: true, value: Rgba{ r: 0.25, a: 1 } } }] }] }
}

fn finish(mut editor Editor) {
	for _ in 0 .. 12 { if poll_update(mut editor) { return } }
	panic('refresh failed to complete')
}

fn snapshot_for(editor &Editor, id u64) HighlightSnapshots {
	all := snapshot_highlights(&editor.highlights)
	mut values := []HighlightSnapshot{}
	for value in all.values { if value.buffer_id == id { values << value.clone() } }
	return HighlightSnapshots{ values: values }
}

fn case_basic_lifetime() {
	begin_case()
	add_buffer(1, .some)
	add_styling()
	mut editor := fixture_editor()
	assert supports_semantic_tokens(&editor)
	assert count_calls(.supports_tokens) == 1
	refresh_semantic_tokens(mut editor, none, false)
	assert count_calls(.start_timer) == 0
	finish(mut editor)
	assert count_calls(.notify) == 1
	version := cached_version(&editor.state, 1)
	assert version.values.len == 1 && version.values[0].values == [u32(1)]
	values := snapshot_for(&editor, 1)
	assert values.values.len == 1 && values.values[0].values.len == 1
	assert values.values[0].values[0].server_id == 10
	consume_editor(editor)
	assert fixture.released[fixture.service] == 0
	assert fixture.released[values.values[0].interner[0].id] == 0
}

fn case_vector_rules() {
	begin_case()
	a := Version{ values: [u32(3), 2] }
	b := Version{ values: [u32(4), 1] }
	c := Version{ values: [u32(3), 2, 0] }
	assert version_changed_since(&a, &b)
	assert version_changed_since(&b, &a)
	assert version_changed_since(&c, &a)
	assert !version_changed_since(&a, &a)
	assert !version_changed_since(&a, &c)
	host := mock_host()
	mut state := new_state(&host, true)
	assert !update_rules(mut state, Rules{})
	first := Rules{ values: [Rule{ token_type: Text{ value: 'inactive payload' } }] }
	second := Rules{ values: [Rule{}] }
	assert rules_equal(&first, &second)
	assert update_rules(mut state, first)
	assert !update_rules(mut state, second)
	toggle_enabled(mut state)
	assert !state_enabled(&state)
}

fn case_conversion() {
	begin_case()
	host := mock_host()
	base := HighlightStyle{ color: ColorOption{ present: true, value: Hsla{ h: 0.1 } }, background_color: ColorOption{ present: true, value: Hsla{ h: 0.2 } }, font_weight: WeightOption{ present: true, value: 500 }, font_style: FontStyleOption{ present: true, value: .oblique }, underline: DecorationOption{ present: true, value: Decoration{ thickness: 3, wavy: true } }, fade_out: FloatOption{ present: true, value: 0.5 } }
	theme := Theme{ styles: [NamedStyle{ name: 'base', style: base }] }
	stylizer := Stylizer{
		server_id: 9
		modifiers: [Modifier{ name: 'decl', mask: 2 }]
		rules:     [
			TokenRules{
				token_type: 1
				values:     [
					Rule{ style: ['missing', 'base'], foreground_color: RgbaOption{ present: true, value: Rgba{ r: 0.8 } }, underline: OverrideOption{ present: true, value: ColorOverride{ inherit: true } }, strikethrough: OverrideOption{ present: true, value: ColorOverride{ inherit: false } }, font_weight: RuleWeightOption{ present: true, value: .bold }, font_style: RuleStyleOption{ present: true, value: .italic } },
					Rule{ token_modifiers: ['decl'] },
				]
			},
			TokenRules{ token_type: 2, values: [Rule{ token_modifiers: ['unknown'], style: ['base'] }] },
		]
	}
	converted := convert_token(&stylizer, &theme, 1, 0, &host) or { panic('unexpected absent style') }
	assert converted.color.value.h == 0.8 && converted.background_color.value.h == 0.2
	assert converted.font_weight.value == 700 && converted.font_style.value == .italic
	assert converted.underline.present && converted.underline.value.thickness == 1 && !converted.underline.value.wavy
	assert converted.underline.value.color.value.h == 0.8
	assert converted.strikethrough.present && !converted.strikethrough.value.color.present
	assert !converted.fade_out.present
	if _ := convert_token(&stylizer, &theme, 1, 2, &host) {
		assert false
	}
	default_style := convert_token(&stylizer, &theme, 2, 0, &host) or { panic('unmatched non-disabling rule returns default style') }
	assert default_style == HighlightStyle{}
	if _ := convert_token(&stylizer, &theme, 99, 0, &host) {
		assert false
	}
	mut merged := HighlightStyle{ color: ColorOption{ present: true, value: Hsla{ h: 0.7 } } }
	apply_rule(mut merged, &Rule{ background_color: RgbaOption{ present: true, value: Rgba{ r: 0.9 } }, underline: OverrideOption{ present: true, value: ColorOverride{ kind: .replace, color: Rgba{ r: 0.4 } } }, font_weight: RuleWeightOption{ present: true, value: .normal }, font_style: RuleStyleOption{ present: true, value: .normal } }, &theme, &host)
	assert merged.color.value.h == 0.7 && merged.background_color.value.h == 0.9
	assert merged.font_weight.value == 400 && merged.font_style.value == .normal
	assert merged.underline.value.color.value.h == 0.4
}

fn case_delay_join_cache() {
	begin_case()
	add_buffer(1, .empty)
	add_buffer(2, .empty)
	fixture.buffers[0].pending = 1
	fixture.timer_pending = 1
	fixture.reverse_order = true
	mut editor := fixture_editor()
	refresh_semantic_tokens(mut editor, none, false)
	assert !poll_update(mut editor)
	assert count_calls(.buffer_version) == 0
	fixture.buffers[0].version = Version{ values: [u32(3), 2] }
	assert !poll_update(mut editor)
	assert count_calls(.semantic_tokens) == 2 && count_calls(.notify) == 0
	assert poll_update(mut editor)
	version := cached_version(&editor.state, 1)
	assert version.values[0].values == [u32(3), 2]
	assert count_calls(.notify) == 1
	mut language_order := []string{}
	for trace in fixture.trace {
		if trace.starts_with('buffer_language:') { language_order << trace.clone() }
	}
	assert language_order == ['buffer_language:2:0:', 'buffer_language:1:0:']
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	assert count_calls(.semantic_tokens) == 2 && count_calls(.notify) == 1
	fixture.buffers[0].version = Version{ values: [u32(2), 3] }
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	assert count_calls(.semantic_tokens) == 3
}

fn case_filters_hidden_cow() {
	begin_case()
	add_buffer(1, .some)
	add_buffer(2, .empty)
	add_styling()
	fixture.buffers[1].relevant = false
	mut editor := fixture_editor()
	assert supports_semantic_tokens(&editor)
	assert count_calls(.supports_tokens) == 2
	refresh_semantic_tokens(mut editor, u64(2), false)
	finish(mut editor)
	assert count_calls(.semantic_tokens) == 2
	old := editor_highlights(&editor)
	assert highlight_map_count(&old) == 2
	fixture.buffers[0].visible = false
	fixture.buffers[1].enabled = false
	refresh_semantic_tokens(mut editor, u64(2), false)
	finish(mut editor)
	current := snapshot_highlights(&editor.highlights)
	assert current.values.len == 1 && current.values[0].buffer_id == 1
	previous := snapshot_highlights(&old)
	assert previous.values.len == 2
	editor.lsp_data_enabled = false
	refresh_semantic_tokens(mut editor, none, false)
	assert !update_pending(&editor)
	empty := snapshot_highlights(&editor.highlights)
	assert empty.values.len == 0
	assert previous.values[0].interner.len == 1
	assert editor.state.fetched.len == 0
}

fn case_outcomes() {
	begin_case()
	add_buffer(1, .some)
	add_styling()
	mut editor := fixture_editor()
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	fixture.buffers[0].version = Version{ values: [u32(2)] }
	fixture.buffers[0].outcome = .failed
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	failed := snapshot_for(&editor, 1)
	assert failed.values.len == 1 && count_calls(.log_fetch_error) == 1
	known := cached_version(&editor.state, 1)
	assert known.values[0].values == [u32(1)]
	fixture.buffers[0].outcome = .none
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	none_result := snapshot_for(&editor, 1)
	assert none_result.values.len == 0
	still_known := cached_version(&editor.state, 1)
	assert still_known.values[0].values == [u32(1)]
	fixture.buffers[0].outcome = .empty
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	empty_result := snapshot_for(&editor, 1)
	assert empty_result.values.len == 1 && empty_result.values[0].values.len == 0
	new_known := cached_version(&editor.state, 1)
	assert new_known.values[0].values == [u32(2)]
}

fn case_drain_early_return_and_cancel() {
	begin_case()
	add_buffer(1, .empty)
	mut editor := fixture_editor()
	cache_version(mut editor.state, 1, Version{ values: [u32(8)] })
	fixture.timer_pending = 9
	refresh_semantic_tokens(mut editor, none, false)
	assert !poll_update(mut editor)
	timer := editor.state.tasks[0].timers[0].id
	editor.providers.clear()
	refresh_semantic_tokens(mut editor, none, true)
	assert editor.state.fetched.len == 0 && update_pending(&editor)
	assert fixture.released[timer] == 0
	editor.state.enabled = false
	refresh_semantic_tokens(mut editor, none, false)
	assert fixture.released[timer] == 1 && !update_pending(&editor)
	assert count_calls(.notify) == 1
}

fn case_empty_join_invalidates() {
	begin_case()
	add_buffer(1, .some)
	add_styling()
	mut editor := fixture_editor()
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	fixture.buffers[0].outcome = .no_request
	refresh_semantic_tokens(mut editor, none, true)
	finish(mut editor)
	remaining := snapshot_for(&editor, 1)
	assert remaining.values.len == 0 && editor.state.fetched.len == 0
	assert count_calls(.notify) == 1
}

fn case_project_expiry_and_update_failure() {
	begin_case()
	add_buffer(1, .empty)
	fixture.buffers[0].pending = 1
	mut editor := fixture_editor()
	project_id := editor.projects[0].id
	refresh_semantic_tokens(mut editor, none, false)
	assert !poll_update(mut editor)
	editor.projects.clear()
	assert fixture.released[project_id] == 1
	assert poll_update(mut editor)
	assert editor.state.fetched.len == 1 && count_calls(.notify) == 0
	assert count_calls(.new_interner) == 0
	editor.projects << retain_native(tracked(.project), &editor.host.owner)
	fixture.buffers[0].version = Version{ values: [u32(2)] }
	fixture.launch_allowed = false
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	assert count_calls(.semantic_tokens) == 1
	fixture.launch_allowed = true
	fixture.apply_allowed = false
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	assert count_calls(.semantic_tokens) == 2 && count_calls(.notify) == 0
}

fn case_precedence_anchors_stability() {
	begin_case()
	host := mock_host()
	project := retain_native(tracked(.project), &host.owner)
	fixture.ordered = ['primary', 'secondary', 'primary']
	fixture.adapters = [Adapter{ id: 2, name: 'primary' }, Adapter{ id: 7, name: 'secondary' }]
	tokens := Tokens{
		present: true
		servers: [ServerTokens{ server_id: 99 }, ServerTokens{ server_id: 7 },
			ServerTokens{ server_id: 2 }]
	}
	precedences := server_precedences(&project, &Text{ present: true, value: 'V' }, &tokens, &host)
	assert precedence_for(&precedences, 2) == 100 && precedence_for(&precedences, 7) == 101 && precedence_for(&precedences, 99) == 99
	no_language := server_precedences(&project, &Text{}, &tokens, &host)
	assert precedence_for(&no_language, 7) == 7 && count_calls(.ordered_adapters) == 1
	wide := Tokens{ present: true, servers: [ServerTokens{ server_id: u64(4294967297) }] }
	narrow := server_precedences(&project, &Text{}, &wide, &host)
	assert narrow.values[0].value == 1
	snapshot := retain_native(tracked(.snapshot), &host.owner)
	created := call(&host, Request{ op: .new_interner })
	interner := one_handle(&created)
	stylizer := Stylizer{ server_id: 333, rules: [TokenRules{ token_type: 1, values: [Rule{ style: ['base'] }] }] }
	theme := Theme{ styles: [NamedStyle{ name: 'base', style: HighlightStyle{ font_weight: WeightOption{ present: true, value: 400 } } }] }
	buffer_tokens := [BufferToken{ token_type: 1 }, BufferToken{ token_type: 1 },
		BufferToken{ token_type: 1 }]
	fixture.custom_anchors = true
	fixture.anchors = [
		AnchorOption{ present: true, value: Anchor{ text: TextAnchor{ offset: 4 } } },
		AnchorOption{ present: true },
		AnchorOption{},
		AnchorOption{ present: true },
		AnchorOption{ present: true },
	]
	converted := buffer_into_editor_highlights(&buffer_tokens, &stylizer, 9, &snapshot, &interner, &theme, &host)
	assert converted.values.len == 1 && converted.values[0].server_id == 333
	assert count_calls(.intern_style) == 1
	values := [
		Highlight{ range: AnchorRange{ start: Anchor{ text: TextAnchor{ offset: 4 } } }, precedence: 1, server_id: 10 },
		Highlight{ range: AnchorRange{ start: Anchor{ text: TextAnchor{ offset: 1 } } }, precedence: 3, server_id: 20 },
		Highlight{ range: AnchorRange{ start: Anchor{ text: TextAnchor{ offset: 4 } } }, precedence: 1, server_id: 30 },
		Highlight{ range: AnchorRange{ start: Anchor{ text: TextAnchor{ offset: 4 } } }, precedence: 0, server_id: 40 },
	]
	ordered := stable_sort_highlights(&values, &snapshot, &host)
	assert ordered.values[0].server_id == 20 && ordered.values[1].server_id == 40
	assert ordered.values[2].server_id == 10 && ordered.values[3].server_id == 30
}

fn case_pending_query_replacement() {
	begin_case()
	add_buffer(1, .empty)
	fixture.buffers[0].pending = 9
	mut editor := fixture_editor()
	refresh_semantic_tokens(mut editor, none, false)
	assert !poll_update(mut editor)
	query := editor.state.tasks[0].fetches[0].receivers[0].id
	refresh_semantic_tokens(mut editor, none, false)
	assert fixture.released[query] == 1
	assert count_calls(.notify) == 0
	fixture.buffers[0].pending = 0
	finish(mut editor)
	assert count_calls(.notify) == 1
}

fn case_shared_clear_and_stale_result() {
	begin_case()
	add_buffer(1, .some)
	add_styling()
	mut editor := fixture_editor()
	refresh_semantic_tokens(mut editor, none, false)
	finish(mut editor)
	previous := editor_highlights(&editor)
	editor.state.enabled = false
	refresh_semantic_tokens(mut editor, none, false)
	old := snapshot_highlights(&previous)
	current := snapshot_highlights(&editor.highlights)
	assert old.values.len == 1 && current.values.len == 0
	editor.state.enabled = true
	fixture.buffers[0].pending = 1
	fixture.buffers[0].version = Version{ values: [u32(2)] }
	refresh_semantic_tokens(mut editor, none, false)
	assert !poll_update(mut editor)
	cache_version(mut editor.state, 1, Version{ values: [u32(3)] })
	assert poll_update(mut editor)
	known := cached_version(&editor.state, 1)
	assert known.values[0].values == [u32(3)]
	assert count_calls(.new_interner) == 1 && count_calls(.notify) == 3
}

fn test_semantic_tokens() {
	case_basic_lifetime()
	case_vector_rules()
	case_conversion()
	case_delay_join_cache()
	case_filters_hidden_cow()
	case_outcomes()
	case_drain_early_return_and_cancel()
	case_empty_join_invalidates()
	case_project_expiry_and_update_failure()
	case_precedence_anchors_stability()
	case_pending_query_replacement()
	case_shared_clear_and_stale_result()
	assert_released()
	assert fixture.total_created == fixture.total_released
	println('semantictokens: ${fixture.cases} cases; ${fixture.total_created} native acquisitions / ${fixture.total_released} final releases')
}
