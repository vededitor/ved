module toolpermissionssetup

import sync.arc

__global (
	next_native     u64
	native_releases [8192]int
	regex_patterns  map[u64]string
)

fn release_native(id u64) {
	native_releases[id]++
	assert native_releases[id] == 1
	regex_patterns.delete(id)
}

fn native() arc.Arc[Resource] {
	next_native++
	return resource(next_native, release_native)
}

fn rule(pattern string) CompiledRule {
	owner := native()
	regex_patterns[owner.get().id] = pattern.clone()
	return CompiledRule{ pattern: pattern, regex: owner }
}

struct Fixture implements Drop {
mut:
	settings      arc.Arc[Permissions]
	parsed        []string
	parse_success bool = true
	decision      Decision
	writes        []SettingsWrite
	editors       map[string]arc.Arc[Resource]
	text          string
	subscriptions []arc.Arc[Resource]
	events        []string
	offset        Point = Point{ x: 3, y: 100 }
}

fn fixture(rules map[string]ToolRules) Fixture {
	return Fixture{ settings: arc.new(Permissions{ default_mode: .confirm, tools: rules }), decision: Decision{ mode: .confirm } }
}

fn window() SettingsWindow { return SettingsWindow{ identity: native() } }

@[markused]
fn (mut host Fixture) drop() {
	host.writes = []SettingsWrite{}
	host.editors = map[string]arc.Arc[Resource]{}
	host.subscriptions = []arc.Arc[Resource]{}
	host.settings.drop()
}

fn (mut host Fixture) permissions() arc.Arc[Permissions] { return host.settings.clone() }

fn (mut host Fixture) regex_matches(regex &Resource, input &string) bool {
	return input.contains(regex_patterns[regex.id])
}

fn (mut host Fixture) extract_commands(_ &string) ?[]string {
	host.events << 'parse'
	if !host.parse_success { return none }
	return host.parsed.clone()
}

fn (mut host Fixture) system_shell() ShellKind {
	host.events << 'shell'
	return ShellKind{ name: 'test-shell' }
}

fn (mut host Fixture) permission_from_input(tool_id &string, inputs []string, permissions &Permissions, shell ShellKind) Decision {
	host.events << 'engine:${*tool_id}:${inputs[0]}:${shell.name}'
	assert permissions.default_mode == .confirm
	return host.decision.clone()
}

fn (mut host Fixture) compile_regex(pattern &string) !arc.Arc[Resource] {
	host.events << 'compile:${*pattern}'
	if *pattern == '[' { return error('unclosed class') }
	return native()
}

fn (mut host Fixture) fs() arc.Arc[Resource] { return native() }

fn (mut host Fixture) schedule_settings_write(write SettingsWrite) {
	host.writes << write
	host.events << 'write'
}

fn (mut host Fixture) buffer_font_family() string { return 'Test Mono'.to_owned() }

fn (mut host Fixture) keyed_editor(id string, placeholder string, family string, size f32) arc.Arc[Resource] {
	assert placeholder == 'Enter a tool input to test your rules…'
	assert family == 'Test Mono'
	assert size == 0.75
	if id !in host.editors { host.editors[id.clone()] = native() }
	return host.editors[id].clone()
}

fn (mut host Fixture) editor_text(_ &Resource) string { return host.text.clone() }

fn (mut host Fixture) observe_editor(_ &Resource, _ &Resource) arc.Arc[Resource] {
	host.events << 'observe'
	return native()
}

fn (mut host Fixture) detach_subscription(subscription arc.Arc[Resource]) {
	host.subscriptions << subscription
}

fn (mut host Fixture) focus_next() { host.events << 'focus-next' }

fn (mut host Fixture) focus_previous() { host.events << 'focus-previous' }

fn (mut host Fixture) scroll_offset(_ &Resource) Point { return host.offset }

fn (mut host Fixture) set_scroll_offset(_ &Resource, point Point) { host.offset = point }

fn (mut host Fixture) push_subpage(_ &Resource, title string, parent string, path ?string, scroll bool, render RenderToolFn) {
	assert path == none
	assert scroll
	host.events << 'push:${title}:${parent}'
	_ = render
}

fn (mut host Fixture) notify(_ u64) { host.events << 'notify' }

fn (mut host Fixture) log_error(message string) { host.events << 'error:${message}' }

fn labels(node &Element) []string {
	mut result := [node.text.clone()]
	for i in 0 .. node.children.len { result << labels(node.children[i]) }
	return result
}

fn test_tool_index_modes_and_utf8_inline_code() {
	assert tools.len == 10
	for i in 0 .. tools.len {
		assert tool_index(&tools[i].id) == i
	}
	a := 'abc'.to_owned()
	b := 'abd'.to_owned()
	assert const_str_eq(&a, &a)
	assert !const_str_eq(&a, &b)
	text := 'é `路径` x `unterminated'.to_owned()
	styled := render_inline_code_markdown(&text)
	assert styled.text == 'é 路径 x unterminated'
	assert styled.highlights.len == 1
	assert styled.highlights[0].start == 3
	assert styled.highlights[0].end == 9
	for mode in [ToolPermissionMode.allow, .deny, .confirm] {
		assert decision_to_mode(&Decision{ mode: mode }) == mode
		assert render_verdict_label(mode).children[1].text == mode_display_label(mode)
	}
}

fn test_match_precedence_and_all_terminal_commands() {
	mut host := fixture({
		'terminal': ToolRules{ always_allow: [rule('read'), rule('write')], always_confirm: [rule('write')], always_deny: [rule('danger')] }
	})
	tool := 'terminal'.to_owned()
	input := 'read x && write y && danger'.to_owned()
	host.parsed = ['read x', 'write y', 'danger']
	matched := find_matched_patterns(&tool, &input, mut host)
	assert matched.len == 4
	assert matched[0].rule_type == .deny
	assert !matched[0].is_overridden
	assert matched[1].rule_type == .confirm
	assert matched[1].is_overridden
	assert matched[2].is_overridden
	assert matched[3].is_overridden
	assert implied_mode_from_patterns(&matched, .allow) == .deny
	mut partial := fixture({
		'terminal': ToolRules{ always_allow: [rule('read')] }
	})
	partial.parsed = ['read x', 'write y']
	only := find_matched_patterns(&tool, &input, mut partial)
	assert only.len == 1
	assert only[0].is_overridden
	assert implied_mode_from_patterns(&only, .confirm) == .confirm
	partial.parsed = ['read x', 'read y']
	all := find_matched_patterns(&tool, &input, mut partial)
	assert !all[0].is_overridden
	partial.parse_success = false
	failed := find_matched_patterns(&tool, &input, mut partial)
	assert failed[0].is_overridden
	partial.parse_success = true
	partial.parsed = []string{}
	assert find_matched_patterns(&tool, &input, mut partial).len == 0
}

fn test_nonterminal_rule_view_and_empty_missing_tools() {
	mut host := fixture({
		'fetch': ToolRules{ default_mode: .deny, always_allow: [rule('example')], invalid_patterns: [InvalidPatternView{ pattern: '[', rule_type: 'always_deny', error: 'bad' }] }
	})
	tool := 'fetch'.to_owned()
	input := 'https://example.com'.to_owned()
	matched := find_matched_patterns(&tool, &input, mut host)
	assert matched.len == 1
	assert !matched[0].is_overridden
	assert 'parse' !in host.events
	view := get_tool_rules(&tool, mut host)
	assert view.default_mode == .deny
	assert view.always_allow == ['example']
	assert view.invalid_patterns[0].pattern == '['
	missing := 'missing'.to_owned()
	assert get_tool_rules(&missing, mut host).default_mode == .confirm
	assert find_matched_patterns(&missing, &input, mut host).len == 0
}

fn test_deferred_settings_moves_deduplication_and_case_preservation() {
	mut host := fixture(map[string]ToolRules{})
	tool := 'terminal'.to_owned()
	old := 'old'.to_owned()
	save_pattern(&tool, .allow, old.clone(), mut host)
	mut settings := SettingsContent{}
	fs_id := host.writes[0].fs.get().id
	assert native_releases[fs_id] == 0
	host.writes[0].apply(mut settings)
	assert settings.agent_present && settings.permissions_present
	assert settings.tools[tool].always_allow.present
	assert settings.tools[tool].always_allow.entries.len == 1
	assert settings.tools[tool].always_allow.entries[0].case_sensitive == none
	host.writes = []SettingsWrite{}
	assert native_releases[fs_id] == 1
	save_pattern(&tool, .allow, old.clone(), mut host)
	host.writes[0].apply(mut settings)
	assert settings.tools[tool].always_allow.entries.len == 1
	settings.tools[tool].always_allow.entries[0].case_sensitive = false
	assert update_pattern(&tool, .allow, &old, 'new'.to_owned(), mut host)
	host.writes[1].apply(mut settings)
	assert settings.tools[tool].always_allow.entries[0].pattern == 'new'
	assert settings.tools[tool].always_allow.entries[0].case_sensitive or { true } == false
	next := 'new'.to_owned()
	delete_pattern(&tool, .allow, &next, mut host)
	host.writes[2].apply(mut settings)
	assert settings.tools[tool].always_allow.entries.len == 0
	set_global_default_permission(.allow, mut host)
	host.writes[3].apply(mut settings)
	assert settings.default_mode or { ToolPermissionMode.confirm } == .allow
	set_default_mode(&tool, .deny, mut host)
	host.writes[4].apply(mut settings)
	assert settings.tools[tool].default_mode or { ToolPermissionMode.confirm } == .deny
}

fn test_update_duplicate_guards_and_missing_old_entry() {
	mut host := fixture({
		'terminal': ToolRules{ always_allow: [rule('exists')] }
	})
	tool := 'terminal'.to_owned()
	old := 'old'.to_owned()
	assert !update_pattern(&tool, .allow, &old, 'exists'.to_owned(), mut host)
	assert host.writes.len == 0
	assert update_pattern(&tool, .deny, &old, 'new'.to_owned(), mut host)
	mut content := SettingsContent{
		tools: {
			'terminal': ToolRulesContent{
				always_deny: RuleList{
					present: true
					entries: [
						RuleContent{ pattern: 'old' },
						RuleContent{ pattern: 'new' },
					]
				}
			}
		}
	}
	host.writes[0].apply(mut content)
	assert content.tools[tool].always_deny.entries[0].pattern == 'old'
	assert update_pattern(&tool, .confirm, &old, 'unknown'.to_owned(), mut host)
	host.writes[1].apply(mut content)
	assert !content.tools[tool].always_confirm.present
	missing := 'absent'.to_owned()
	delete_pattern(&missing, .deny, &old, mut host)
	host.writes[2].apply(mut content)
	assert missing !in content.tools
}

fn test_pattern_confirm_saves_invalid_regex_and_reports_duplicate() {
	mut host := fixture({
		'terminal': ToolRules{ always_allow: [rule('exists')] }
	})
	mut win := window()
	tool := 'terminal'.to_owned()
	add := render_add_pattern_input(&tool, .allow, &win)
	confirm_pattern(mut win, &add, '\u2003[\u3000'.to_owned(), mut host)
	assert host.events == ['write', 'compile:[', 'notify']
	assert win.regex_validation_error[0] == 'Invalid regex: unclosed class. Pattern saved but will block this tool until fixed or removed.'
	row := render_user_pattern_row(&tool, .allow, 0, 'old'.to_owned(), &win)
	host.events = []string{}
	confirm_pattern(mut win, &row, 'exists'.to_owned(), mut host)
	assert host.events == ['notify']
	assert win.regex_validation_error[0] == 'A pattern with that name already exists in this rule list.'
	confirm_pattern(mut win, &row, 'old'.to_owned(), mut host)
	confirm_pattern(mut win, &row, none, mut host)
	assert host.events == ['notify']
	dismiss := Element{ action: 'dismiss-error' }
	dispatch_element(mut win, &dismiss, mut host)
	assert win.regex_validation_error.len == 0
}

fn test_verification_authoritative_disagreement_branches() {
	mut host := fixture({
		'terminal': ToolRules{ always_allow: [rule('safe')] }
	})
	win := window()
	tool := 'terminal'.to_owned()
	host.text = 'safe'.to_owned()
	host.parsed = ['safe']
	host.decision = Decision{ mode: .deny, reason: 'built-in security rule blocked it' }
	hardcoded := render_verification_section(&tool, &win, mut host)
	hard_labels := labels(&hardcoded)
	assert 'Deny' in hard_labels
	assert !('Always Allow' in hard_labels)
	assert host.events.any(it.contains('verdict disagreement'))
	host.decision = Decision{ mode: .deny, reason: 'policy blocked' }
	denied := render_verification_section(&tool, &win, mut host)
	assert 'Denied: policy blocked' in labels(&denied)
	host.decision = Decision{ mode: .confirm }
	mismatch := render_verification_section(&tool, &win, mut host)
	assert 'Pattern preview differs from engine — showing authoritative result.' in labels(&mismatch)
	host.decision = Decision{ mode: .allow }
	agree := render_verification_section(&tool, &win, mut host)
	assert 'Always Allow' in labels(&agree)
	assert 'Allow' in labels(&agree)
	host.text = ''.to_owned()
	host.events = []string{}
	empty := render_verification_section(&tool, &win, mut host)
	assert 'Result:' !in labels(&empty)
	assert host.events == ['observe']
}

fn test_page_render_navigation_and_native_callback_cleanup() {
	mut host := fixture(map[string]ToolRules{})
	mut win := window()
	scroll := native()
	scroll_id := scroll.get().id
	page := render_tool_permissions_setup_page(&win, &scroll, mut host)
	assert page.children[1].children.len == 21
	assert scroll.strong_count() == 4
	navigate(&page, true, mut host)
	assert host.offset == Point{ x: 3, y: 60 }
	navigate(&page, false, mut host)
	assert host.offset.y == 100
	item := render_tool_list_item(&win, &tools[0], 0, mut host)
	dispatch_element(mut win, &item.children[1], mut host)
	assert host.events[host.events.len - 1] == 'push:Terminal:Tool Permissions'
	mut config := render_terminal_tool_config(&win, &scroll, mut host)
	navigate(&config, true, mut host)
	assert host.offset.y == 20
	editor_id := host.editors['terminal-verification-input'].get().id
	subscription_id := host.subscriptions[0].get().id
	host.editors = map[string]arc.Arc[Resource]{}
	assert native_releases[editor_id] == 0
	config.drop()
	assert native_releases[editor_id] == 1
	host.subscriptions = []arc.Arc[Resource]{}
	assert native_releases[subscription_id] == 1
	assert native_releases[scroll_id] == 0
	add := render_add_pattern_input(&tools[0].id, .allow, &win)
	win.identity.drop()
	confirm_pattern(mut win, &add, 'valid'.to_owned(), mut host)
	assert host.events[host.events.len - 1].contains('no longer available')
}

fn test_native_settings_owners_release_on_completion_and_cancellation() {
	compiled := rule('native-owner'.to_owned())
	regex_id := compiled.regex.get().id
	mut host := fixture({
		'fetch': ToolRules{ always_allow: [compiled] }
	})
	tool := 'fetch'.to_owned()
	snapshot := get_tool_rules(&tool, mut host)
	assert snapshot.always_allow == ['native-owner']
	save_pattern(&tool, .allow, 'queued'.to_owned(), mut host)
	fs_id := host.writes[0].fs.get().id
	assert native_releases[regex_id] == 0
	assert native_releases[fs_id] == 0
	host.drop()
	assert native_releases[regex_id] == 1
	assert native_releases[fs_id] == 1
}
