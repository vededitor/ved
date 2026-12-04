// vtest vflags: -ownership -enable-globals
module inlineprompt

import sync.arc

struct Fixture {
mut:
	entities         []arc.Arc[inlineprompt.Resource]
	configs          []EditorConfig
	callbacks        []ModelCallbacks
	settings         SettingsFile
	mentions         []MentionEntry
	snapshot         EditorSnapshot
	codegen          CodegenSnapshot
	text             string
	calls            []string
	toasts           []Toast
	events           []PromptEditorEvent
	telemetry        []TelemetryEvent
	releases         map[u64]int
	next_id          u64
	new_editor_count int
	read_only        bool
	images           bool
	paste_task       bool
	active_model     bool
	feedback         bool
	focused          bool
}

__global (
	fixture Fixture
)

fn mock_release(id u64) { fixture.releases[id] = (fixture.releases[id] or { 0 }) + 1 }

fn mock_resource() Resource {
	fixture.next_id++
	return Resource{ id: fixture.next_id, release: mock_release }
}

fn mock_new() arc.Arc[inlineprompt.Resource] { return arc.new(mock_resource()) }

fn mock_ref(index int) arc.Arc[inlineprompt.Resource] { return fixture.entities[index].clone() }

fn mock_reset() {
	fixture.configs = []EditorConfig{}
	fixture.callbacks = []ModelCallbacks{}
	fixture.mentions = []MentionEntry{}
	fixture.entities = []arc.Arc[inlineprompt.Resource]{}
	fixture.releases = map[u64]int{}
	fixture.next_id = 100
	for _ in 0 .. 15 { fixture.entities << mock_new() }
	fixture.settings = SettingsFile{}
	fixture.snapshot = EditorSnapshot{}
	fixture.codegen = CodegenSnapshot{ kind: .buffer, status: CodegenStatus{ kind: .idle }, alternative_count: 1, is_insertion: true }
	fixture.text = ''
	fixture.calls = []string{}
	fixture.toasts = []Toast{}
	fixture.events = []PromptEditorEvent{}
	fixture.telemetry = []TelemetryEvent{}
	fixture.new_editor_count = 0
	fixture.read_only = false
	fixture.images = false
	fixture.paste_task = false
	fixture.active_model = true
	fixture.feedback = true
	fixture.focused = true
}

fn mock_editor(config EditorConfig, _ &Window) arc.Arc[inlineprompt.Resource] {
	assert config.min_lines == 1 && config.max_lines == 8 && config.soft_wrap_editor_width
	if config.set_text { fixture.text = config.text.clone() }
	fixture.configs << config
	fixture.new_editor_count++
	return mock_ref(if fixture.new_editor_count == 1 { 6 } else { 14 })
}

fn mock_focus(_ &Resource) arc.Arc[inlineprompt.Resource] { return mock_ref(9) }

fn mock_contains(_ &Resource, _ &Window) bool { return fixture.focused }

fn mock_focus_set(_ &Resource, _ &Window) { fixture.calls << 'focus' }

fn mock_subscribe(_ &Resource, _ &Window) Resource {
	fixture.calls << 'subscribe'
	return mock_resource()
}

fn mock_observe(_ &Resource, _ ModeKind) Resource { return mock_resource() }

fn mock_completion(_ &Resource, editor arc.Weak[inlineprompt.Resource], mentions arc.Arc[inlineprompt.Resource], workspace arc.Weak[inlineprompt.Resource]) {
	fixture.calls << 'provider'
	drop_owned(editor)
	drop_owned(mentions)
	drop_owned(workspace)
}

fn mock_cursor(_ &Resource, value bool) { fixture.calls << 'cursor:${value}' }

fn mock_text(_ &Resource) string { return fixture.text.clone() }

fn mock_set_text(_ &Resource, text &string, _ &Window) { fixture.text = text.clone() }

fn mock_move(_ &Resource, start bool, _ &Window) {
	fixture.calls << if start { 'beginning' } else { 'end' }
}

fn mock_snapshot(_ &Resource, _ &Window) EditorSnapshot {
	return EditorSnapshot{ text: fixture.text.clone(), cursor_offset: fixture.snapshot.cursor_offset, menu_kind: fixture.snapshot.menu_kind, menu_visible: fixture.snapshot.menu_visible, max_row: fixture.snapshot.max_row, creases: fixture.snapshot.creases.clone() }
}

fn mock_menu(_ &Resource) MenuState {
	return MenuState{ kind: fixture.snapshot.menu_kind, visible: fixture.snapshot.menu_visible }
}

fn mock_row(_ &Resource) u32 { return fixture.snapshot.max_row }

fn mock_readonly(_ &Resource, value bool) { fixture.read_only = value }

fn mock_insert(_ &Resource, text &string, _ &Window) {
	fixture.text += *text
	fixture.calls << 'insert'
}

fn mock_complete(_ &Resource, _ &Window) { fixture.calls << 'complete' }

fn mock_mentions(project arc.Weak[inlineprompt.Resource], store arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] {
	drop_owned(project)
	drop_owned(store)
	return mock_ref(7)
}

fn mock_mention_ids(_ &Resource) map[u64]bool {
	mut ids := map[u64]bool{}
	for index in 0 .. fixture.mentions.len { ids[fixture.mentions[index].id] = true }
	return ids
}

fn mock_clear(_ &Resource) []MentionEntry {
	mut result := []MentionEntry{}
	for index in 0 .. fixture.mentions.len {
		result << MentionEntry{ id: fixture.mentions[index].id, value: fixture.mentions[index].value.clone() }
	}
	fixture.mentions = []MentionEntry{}
	return result
}

fn mock_set_mentions(_ &Resource, entries []MentionEntry) {
	fixture.mentions = take_mentions(entries)
}

fn take_mentions(entries []MentionEntry) []MentionEntry { return entries }

fn mock_remove_invalid(_ &Resource, _ &EditorSnapshot) { fixture.calls << 'invalid-mentions' }

fn mock_buffer(_ &Resource) arc.Arc[inlineprompt.Resource] { return mock_ref(3) }

fn mock_anchor(_ &Resource, offset int, bias AnchorBias) Anchor {
	fixture.calls << 'anchor:${offset}:${bias}'
	return Anchor{ token: u64(offset * 2 + if bias == .after { 1 } else { 0 }) }
}

fn mock_crease(label string, icon string, range AnchorRange, owner arc.Weak[inlineprompt.Resource]) Crease {
	assert label == 'file' && icon == 'file.svg'
	assert range.start.token == 3 && range.end.token == 10
	drop_owned(owner)
	return Crease{ entity: mock_new() }
}

fn mock_insert_creases(_ &Resource, creases []Crease) []u64 {
	assert creases.len == 1
	fixture.calls << 'insert-creases'
	drop_owned(creases)
	return [u64(55)]
}

fn mock_fold(_ &Resource, creases []Crease, auto_scroll bool, _ &Window) {
	assert !auto_scroll && creases.len == 1
	fixture.calls << 'fold-creases'
	drop_owned(creases)
}

fn mock_codegen(_ &Resource, kind ModeKind) CodegenSnapshot {
	return CodegenSnapshot{ kind: kind, status: fixture.codegen.status.clone(), is_insertion: fixture.codegen.is_insertion, alternative_count: fixture.codegen.alternative_count, active_alternative: fixture.codegen.active_alternative, description: fixture.codegen.description.clone(), failure: fixture.codegen.failure.clone(), language_name: fixture.codegen.language_name.clone(), selected_text: fixture.codegen.selected_text.clone(), completion: fixture.codegen.completion.clone() }
}

fn mock_cycle(_ &Resource, next bool) { fixture.calls << if next { 'next' } else { 'prev' } }

fn mock_model() Model {
	return Model{ entity: mock_ref(10), provider_id: 'provider', model_id: 'model', name: 'Default', telemetry_id: 'telemetry-model', supports_images: fixture.images }
}

fn mock_registry() ModelRegistry {
	return ModelRegistry{
		inline_model:       [mock_model()]
		default_model:      [mock_model()]
		alternative_models: [
			Model{ entity: mock_ref(10), name: 'Second' },
			Model{ entity: mock_ref(10), name: 'Third' },
		]
	}
}

fn mock_picker(callbacks ModelCallbacks, focus arc.Arc[inlineprompt.Resource], inline bool, _ &Window) arc.Arc[inlineprompt.Resource] {
	assert inline
	fixture.callbacks << callbacks
	drop_owned(focus)
	return mock_ref(8)
}

fn mock_selector(picker arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] {
	return picker
}

fn mock_setting(fs arc.Arc[inlineprompt.Resource], edit ModelSettingsEdit) {
	edit.apply(mut fixture.settings)
	drop_owned(fs)
}

fn mock_favorite(_ &Model, favorite bool, fs arc.Arc[inlineprompt.Resource]) {
	fixture.calls << 'favorite:${favorite}'
	drop_owned(fs)
}

fn mock_active(_ &Resource) []Model {
	return if fixture.active_model { [mock_model()] } else { []Model{} }
}

fn mock_streaming(_ &Model) bool { return true }

fn mock_toggle(_ &Resource, _ &Window) { fixture.calls << 'toggle' }

fn mock_cycle_favorite(_ &Resource, _ &Window) { fixture.calls << 'favorite-next' }

fn mock_binding(_ &string, _ &Window) OptionalText { return some_text('ctrl-j') }

fn mock_paste(editor arc.Arc[inlineprompt.Resource], mentions arc.Arc[inlineprompt.Resource], workspace arc.Weak[inlineprompt.Resource], _ &Window) ?Resource {
	drop_owned(editor)
	drop_owned(mentions)
	drop_owned(workspace)
	fixture.calls << 'paste'
	if fixture.paste_task { return mock_resource() }
	return none
}

fn mock_detach(task Resource) {
	fixture.calls << 'detach'
	drop_owned(task)
}

fn mock_stop() { fixture.calls << 'stop-propagation' }

fn mock_workspace(_ &Window) ?arc.Arc[inlineprompt.Resource] { return mock_ref(0) }

fn mock_remote(_ &Resource) bool { return true }

fn mock_edit(_ &Resource, kind &string, remote bool) {
	assert *kind == 'inline assist' && remote
	fixture.calls << 'edit'
}

fn mock_telemetry(event TelemetryEvent) { fixture.telemetry << event }

fn mock_toast(_ &Resource, toast Toast) { fixture.toasts << toast }

fn mock_clipboard(text &string) { fixture.calls << 'clipboard:${*text}' }

fn mock_emit(event PromptEditorEvent) { fixture.events << event }

fn mock_notify() { fixture.calls << 'notify' }

fn mock_feedback() bool { return fixture.feedback }

fn mock_theme() ThemeSnapshot {
	return ThemeSnapshot{ ui_font: FontSpec{ family: 'UI' }, buffer_font: FontSpec{ family: 'Mono', fallbacks: ['Fallback'], features: ['liga'] }, ui_font_size: 14, buffer_font_size: 13, buffer_line_height: 1.5, syntax: mock_ref(12), local_player: mock_ref(13) }
}

fn mock_text_style(_ &Window) TextStyle {
	return TextStyle{ font: FontSpec{ family: 'Base', features: ['kern'] }, font_size: 12, relative_line_height: 1.2 }
}

fn mock_markdown(_ &Resource, _ &Window) arc.Arc[inlineprompt.Resource] { return mock_ref(11) }

fn mock_reset_markdown(_ &Resource, text &string) { fixture.calls << 'markdown:${*text}' }

fn mock_image(url &string) OptionalText { return some_text(url.clone()) }

fn mock_host() Host {
	return Host{ new_owner: mock_new, new_editor: mock_editor, editor_focus: mock_focus, contains_focus: mock_contains, focus: mock_focus_set, subscribe_editor: mock_subscribe, observe_codegen: mock_observe, set_completion_provider: mock_completion, show_cursor: mock_cursor, editor_text: mock_text, set_editor_text: mock_set_text, move_cursor: mock_move, editor_snapshot: mock_snapshot, editor_menu: mock_menu, editor_max_row: mock_row, set_read_only: mock_readonly, insert_text: mock_insert, show_completions: mock_complete, new_mentions: mock_mentions, mention_ids: mock_mention_ids, clear_mentions: mock_clear, set_mentions: mock_set_mentions, remove_invalid_mentions: mock_remove_invalid, buffer_snapshot: mock_buffer, anchor: mock_anchor, crease_for_mention: mock_crease, insert_creases: mock_insert_creases, fold_creases: mock_fold, codegen_snapshot: mock_codegen, cycle_codegen: mock_cycle, model_registry: mock_registry, new_model_picker: mock_picker, new_model_selector: mock_selector, set_model_settings: mock_setting, toggle_favorite: mock_favorite, active_model: mock_active, use_streaming_tools: mock_streaming, toggle_model_selector: mock_toggle, cycle_favorite_models: mock_cycle_favorite, action_keybinding: mock_binding, paste_images: mock_paste, detach: mock_detach, stop_propagation: mock_stop, workspace_for_window: mock_workspace, is_remote: mock_remote, log_edit: mock_edit, telemetry: mock_telemetry, show_toast: mock_toast, write_clipboard: mock_clipboard, emit: mock_emit, notify: mock_notify, feedback_enabled: mock_feedback, theme: mock_theme, window_text_style: mock_text_style, markdown_state: mock_markdown, reset_markdown: mock_reset_markdown, resolve_agent_image: mock_image }
}

fn mock_buffer_view(host &Host) PromptEditor {
	return new_buffer(InlineAssistId{ value: 4 }, new_margins(EditorMargins{ gutter_full_width: 30, gutter_margin: 8, right: 11 }), [
		'first',
		'second',
	], mock_ref(3), mock_ref(2), 'session', mock_ref(4), mock_ref(5), fixture.entities[1].downgrade(), fixture.entities[0].downgrade(), &Window{}, host)
}

fn mock_terminal_view(host &Host) PromptEditor {
	return new_terminal(TerminalInlineAssistId{ value: 7 }, ['first', 'second'], mock_ref(3), mock_ref(2), 'session-terminal', mock_ref(4), mock_ref(5), fixture.entities[1].downgrade(), fixture.entities[0].downgrade(), &Window{}, host)
}

fn test_ids_model_settings_configuration_and_borrowed_accessors() {
	mock_reset()
	h := mock_host()
	view := mock_buffer_view(&h)
	mut id := InlineAssistId{ value: 5 }
	assert id.post_inc().value == 5 && id.value == 6
	mut terminal_id := TerminalInlineAssistId{ value: 9 }
	assert terminal_id.post_inc().value == 9 && terminal_id.value == 10
	assert view.buffer_id().value == 4 && view.buffer_codegen().get().id == fixture.entities[2].get().id
	assert view.mention_set().get().id == fixture.entities[7].get().id
	assert fixture.configs[0].show_cursor_when_unfocused && fixture.configs[0].context_menu_override
	assert fixture.configs[0].placeholder == 'Generate… (ctrl-j to chat ― ↓↑ for history — @ to include context)'
	model := mock_model()
	model_count := fixture.entities[10].strong_count()
	current := fixture.callbacks[0].current_model(&h)
	assert current.len == 1 && current[0].model_id == 'model'
	drop_owned(current)
	assert fixture.entities[10].strong_count() == model_count
	fixture.callbacks[0].select_model(&model, &h)
	assert fixture.settings.agent[0].inline_assistant_model[0].provider == 'provider'
	fixture.callbacks[0].favorite_model(&model, true, &h)
	assert 'favorite:true' in fixture.calls
	assert supported_modes() == [PromptContextType.file, .symbol, .thread, .fetch, .skill] && available_commands().len == 0
	assert GenerationMode.transform.tooltip_accept() == 'Accept Transform'
}

fn test_confirm_cancel_and_distinct_buffer_terminal_codegen_error_states() {
	mock_reset()
	h := mock_host()
	mut view := mock_buffer_view(&h)
	view.confirm(&h)
	assert fixture.events.last().kind == .start_requested && fixture.telemetry.len == 1
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .pending } }
	view.cancel(&h)
	assert fixture.events.last().kind == .stop_requested
	view.handle_buffer_codegen_changed(mock_ref(2), &h)
	assert fixture.read_only && view.session.completion.kind == .pending
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .done }, completion: some_text('done') }
	view.handle_buffer_codegen_changed(mock_ref(2), &h)
	assert !fixture.read_only && view.session.completion.text.text == 'done'
	view.confirm(&h)
	assert fixture.events.last().kind == .confirm_requested && !fixture.events.last().execute
	view.session.completion = CompletionState{ kind: .rated }
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .error, error: 'bad' }, completion: some_text('partial') }
	view.handle_buffer_codegen_changed(mock_ref(2), &h)
	assert view.session.completion.kind == .rated
	mut terminal := mock_terminal_view(&h)
	terminal.handle_terminal_codegen_changed(mock_ref(2), &h)
	assert terminal.session.completion.kind == .generated && terminal.session.completion.text.text == 'partial'
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .done } }
	terminal.secondary_confirm(&h)
	assert fixture.events.last().execute
	assert fixture.entities[2].strong_count() == 3
}

fn test_history_edits_pending_prompt_and_terminal_line_clamp() {
	mock_reset()
	h := mock_host()
	w := Window{}
	mut view := mock_terminal_view(&h)
	assert view.mode.height_in_lines == 2 && fixture.events[0].kind == .resized
	view.pending_prompt = 'draft'
	view.move_up(&w, &h)
	assert fixture.text == 'second' && view.prompt_history_ix == ?int(1)
	view.handle_prompt_editor_events(fixture.entities[6].get(), .edited, &w, &h)
	assert view.prompt_history_ix == ?int(1) && view.pending_prompt == 'draft'
	view.move_up(&w, &h)
	assert fixture.text == 'first'
	view.move_down(&w, &h)
	view.move_down(&w, &h)
	assert fixture.text == 'draft' && view.prompt_history_ix == none
	fixture.text = 'changed'
	view.handle_prompt_editor_events(fixture.entities[6].get(), .edited, &w, &h)
	assert view.pending_prompt == 'changed' && view.edited_since_done && view.session.completion.kind == .pending
	view.show_rate_limit_notice = true
	view.handle_prompt_editor_events(fixture.entities[6].get(), .blurred, &w, &h)
	assert !view.show_rate_limit_notice
	fixture.snapshot = EditorSnapshot{ max_row: 50 }
	view.count_lines(&h)
	assert view.mode.height_in_lines == 8
	count := fixture.events.len
	view.count_lines(&h)
	assert fixture.events.len == count
}

fn test_rating_telemetry_no_model_and_copyable_toast() {
	mock_reset()
	h := mock_host()
	mut view := mock_buffer_view(&h)
	view.thumbs_up(&h)
	assert fixture.toasts.last().message == "Can't rate, still generating..."
	view.session.completion = CompletionState{ kind: .generated, text: some_text('result') }
	fixture.active_model = false
	view.thumbs_down(&h)
	assert fixture.toasts.last().message == 'No configured model'
	fixture.active_model = true
	fixture.text = 'prompt'
	fixture.codegen = CodegenSnapshot{ selected_text: some_text('selection') }
	base := fixture.entities[10].strong_count()
	view.thumbs_down(&h)
	assert view.session.completion.kind == .rated && fixture.telemetry.last().rating == .negative
	assert fixture.telemetry.last().completion.text == 'result' && fixture.telemetry.last().selected_text.text == 'selection' && fixture.telemetry.last().use_streaming_tools
	assert fixture.entities[10].strong_count() == base
	view.thumbs_up(&h)
	assert fixture.toasts.last().copy_uuid.text == 'session'
	fixture.toasts[fixture.toasts.len - 1].click(&h)
	assert fixture.calls.last() == 'clipboard:session'
}

fn test_paste_capture_propagation_and_completion_trigger() {
	mock_reset()
	h := mock_host()
	view := mock_buffer_view(&h)
	w := Window{}
	view.paste(&w, &h)
	assert 'paste' !in fixture.calls
	fixture.images = true
	fixture.paste_task = true
	view.paste(&w, &h)
	assert fixture.calls[fixture.calls.len - 3..] == ['paste', 'stop-propagation', 'detach']
	fixture.text = 'é@'
	fixture.snapshot = EditorSnapshot{ cursor_offset: 3, menu_kind: .completions, menu_visible: true }
	count := fixture.calls.len
	view.trigger_completion_menu(&w, &h)
	assert fixture.calls.len == count
	fixture.snapshot = EditorSnapshot{ cursor_offset: 3, menu_kind: .completions, menu_visible: false }
	view.trigger_completion_menu(&w, &h)
	assert fixture.text == 'é@@' && fixture.calls.last() == 'complete'
	assert fixture.entities[6].strong_count() == 2 && fixture.entities[7].strong_count() == 2
}

fn test_unlink_preserves_crease_mentions_focus_and_replaces_subscription() {
	mock_reset()
	h := mock_host()
	mut view := mock_buffer_view(&h)
	w := Window{}
	fixture.text = '@file'
	fixture.mentions = [MentionEntry{ id: 1, value: mock_ref(10) }]
	fixture.snapshot = EditorSnapshot{
		creases: [
			SnapshotCrease{ id: 1, range: OffsetRange{ start: 1, end: 5 }, metadata: [CreaseMetadata{ label: 'file', icon_path: 'file.svg' }] },
			SnapshotCrease{ id: 2, range: OffsetRange{}, metadata: [CreaseMetadata{ label: 'ignored' }] },
		]
	}
	old_subscription := view.editor_subscriptions[0].id
	view.unlink(&w, &h)
	assert view.editor.get().id == fixture.entities[14].get().id && fixture.mentions[0].id == 55
	assert fixture.configs[1].placeholder == 'Add a prompt…' && !fixture.configs[1].context_menu_override
	assert 'anchor:1:after' in fixture.calls && 'anchor:5:before' in fixture.calls && 'focus' in fixture.calls
	assert fixture.releases[old_subscription] == 1 && fixture.entities[6].strong_count() == 1
	assert fixture.entities[10].strong_count() == 2
}

fn test_render_variants_margin_mutex_and_exact_theme_capture_release() {
	mock_reset()
	h := mock_host()
	view := mock_buffer_view(&h)
	w := Window{}
	margins := view.editor_margins()
	assert margins.get().snapshot().right == 11
	margins.get().replace(EditorMargins{ gutter_full_width: 40, gutter_margin: 6, right: 5 })
	assert margins.get().snapshot().right == 5
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .done }, alternative_count: 3, active_alternative: 1, description: some_text('Explanation') }
	baseline := fixture.entities[12].strong_count()
	rendered := view.render(&w, &h)
	assert rendered.key_context == 'InlineAssistant' && rendered.style.pad_right_px == 14 && rendered.style.pad_bottom_px == 2
	assert rendered.children[0].children[0].style.width_px == 43 && rendered.children.len == 2
	assert 'markdown:Explanation' in fixture.calls
	cycle := view.render_cycle_controls(&fixture.codegen, &h)
	assert cycle.children[0].tooltip_meta.text == 'Default' && cycle.children[2].tooltip_meta.text == 'Third'
	assert !cycle.children[0].disabled && cycle.children[1].text == '2/3'
	assert fixture.entities[12].strong_count() == baseline + 2
	drop_owned(rendered)
	drop_owned(cycle)
	assert fixture.entities[12].strong_count() == baseline && fixture.entities[11].strong_count() == 1
	assert fixture.entities[9].strong_count() == 1
	assert fixture.entities[10].strong_count() == 1
	fixture.codegen = CodegenSnapshot{ status: CodegenStatus{ kind: .idle }, alternative_count: 1 }
	without_explanation := view.render(&w, &h)
	assert without_explanation.children.len == 1
	drop_owned(without_explanation)
	assert fixture.entities[12].strong_count() == baseline
	assert fixture.entities[11].strong_count() == 1
	assert fixture.entities[9].strong_count() == 1
}
