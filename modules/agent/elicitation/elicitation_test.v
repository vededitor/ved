// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module elicitation

__global (
	fixture Fixture
)

struct Fixture {
mut:
	texts           []string
	closes          []u64
	events          []string
	handler_drops   int
	editor_drops    int
	pattern_outcome PatternOutcome
	pattern_calls   int
	last_pattern    string
	last_format     string
	last_options    PatternOptions
}

struct TestFactory {}

struct TestEditor implements Drop {
	id u64
}

fn (_ &TestFactory) single_line(initial &string) !EditorApi {
	id := u64(fixture.texts.len)
	fixture.texts << initial.clone()
	return TestEditor{ id: id }
}

fn (editor &TestEditor) text() string { return fixture.texts[int(editor.id)].clone() }

fn (editor &TestEditor) set_text(value &string) { fixture.texts[int(editor.id)] = value.clone() }

fn (editor &TestEditor) focus_id() u64 { return editor.id + 1 }

fn (editor &TestEditor) close() { fixture.closes << editor.id }

@[markused]
fn (mut _ TestEditor) drop() { fixture.editor_drops++ }

struct TestValidator {}

fn (_ &TestValidator) validate(pattern &string, has_pattern bool, format &string, _ &string, options PatternOptions) PatternOutcome {
	fixture.pattern_calls++
	fixture.last_pattern = if has_pattern { pattern.clone() } else { '' }
	fixture.last_format = format.clone()
	fixture.last_options = options
	return fixture.pattern_outcome
}

struct TestUrls {}

fn (_ &TestUrls) parse_host(url &string) ?string {
	if !url.starts_with('https://') { return none }
	return 'xn--example.test'.to_owned()
}

fn (_ &TestUrls) scan_host(_ &string) HostScan {
	return HostScan{ decoded_host: 'exаmple.test', suspicious: true }
}

struct TestHandler implements Drop {
	marker string
}

fn (_ &TestHandler) call(event &HandlerEvent, mut _ Window, mut _ App) ! {
	fixture.events << '${event.kind}:${event.elicitation_id}:${event.field_name}:${event.value}:${event.selected}'
}

@[markused]
fn (mut _ TestHandler) drop() { fixture.handler_drops++ }

fn make_handlers_fixture() ElicitationCardHandlers {
	return new_handlers(new_handler(TestHandler{'submit'.to_owned()}), new_handler(TestHandler{'decline'.to_owned()}),
		new_handler(TestHandler{'cancel'.to_owned()}), new_handler(TestHandler{'dismiss'.to_owned()}),
		new_handler(TestHandler{'url'.to_owned()}), new_handler(TestHandler{'boolean'.to_owned()}),
		new_handler(TestHandler{'select'.to_owned()}), new_handler(TestHandler{'multi'.to_owned()}))
}

fn test_defaults_order_whitespace_and_optional_values() {
	fixture = Fixture{}
	schema := ElicitationSchema{
		required:   ['name', 'choice']
		properties: [
			Property{ name: 'name', schema: PropertySchema{ kind: .string, string_default: '  ' } },
			Property{ name: 'number', schema: PropertySchema{ kind: .number } },
			Property{ name: 'choice', schema: PropertySchema{ kind: .string, string_default: 'bad', enum_values: [
				'one',
				'two',
			] } },
			Property{ name: 'optional_choice', schema: PropertySchema{ kind: .string, string_default: 'bad', enum_values: [
				'one',
				'two',
			] } },
			Property{ name: 'false_absent', schema: PropertySchema{ kind: .boolean } },
			Property{ name: 'false_default', schema: PropertySchema{ kind: .boolean, boolean_default: false } },
			Property{ name: 'hidden', schema: PropertySchema{ kind: .string, renderable: false } },
			Property{
				name:   'multi'
				schema: PropertySchema{
					kind:          .array
					items_kind:    .strings
					array_default: [
						'b',
						'a',
						'a',
					]
					items:         [
						ElicitationOption{ value: 'b' },
						ElicitationOption{ value: 'a' },
					]
				}
			},
		]
	}
	mut state := new_form(&schema, &EditorFactory(TestFactory{}), &PatternValidator(TestValidator{})) or { panic(err) }
	assert state.field_count() == 7
	name := 'name'
	editor := state.editor(&name) or { panic('missing editor') }
	assert editor.text() == '  '
	snapshot := state.snapshot()
	result := snapshot.validate(&schema, &PatternValidator(TestValidator{}))
	assert result.is_ok()
	assert result.content.len == 4
	assert result.content[0].name == 'name'
	assert result.content[0].value.text == '  '
	assert result.content[1].name == 'choice'
	assert result.content[1].value.text == 'one'
	assert result.content[2].name == 'false_default'
	assert !result.content[2].value.boolean
	assert result.content[3].value.values == ['a', 'b']
}

fn test_submission_guard_stale_values_and_error_clearing() {
	borrowed_literal_0 := 'remember'
	borrowed_literal_1 := 'environment'
	borrowed_literal_2 := 'scopes'
	fixture = Fixture{}
	schema := preview_form_schema()
	mut state := new_form(&schema, &EditorFactory(TestFactory{}), &PatternValidator(TestValidator{})) or { panic(err) }
	submission := state.begin_submission() or { panic('first submission failed') }
	assert state.begin_submission() == none
	assert state.validation_matches_current_values(&submission)
	name := 'account_name'
	editor := state.editor(&name) or { panic('missing editor') }
	new_text := 'Changed'.to_owned()
	editor.set_text(&new_text)
	assert !state.validation_matches_current_values(&submission)
	assert !state.is_submitting
	state.set_field_error('remember', 'bad value')
	state.set_boolean(&borrowed_literal_0, false)
	assert state.errors().len == 0
	state.set_field_error('environment', 'bad choice')
	state.set_single_select(&borrowed_literal_1, 'production'.to_owned())
	assert state.errors().len == 0
	state.set_field_error('scopes', 'bad list')
	state.set_multi_select(&borrowed_literal_2, 'profile'.to_owned(), false)
	assert state.errors().len == 0
	state.is_submitting = true
	state.set_errors({
		'x': 'all errors'
	})
	assert !state.is_submitting
}

fn test_all_errors_and_numeric_boundaries() {
	assert number_text(1.0) == '1'
	assert number_text(0.000001) == '0.000001'
	assert number_text(1.0e20) == '100000000000000000000'
	assert number_text(-0.0) == '-0'
	unicode_number := ' 12　'
	unicode_empty := ' 　'
	assert trim_unicode(&unicode_number) == '12'
	assert trim_unicode(&unicode_empty) == ''
	numeric_property := Property{ name: 'number', schema: PropertySchema{ kind: .number } }
	integer_property := Property{ name: 'integer', schema: PropertySchema{ kind: .integer } }
	unicode_field := FieldValue{ kind: .text, text: unicode_number.clone() }
	validator := PatternValidator(TestValidator{})
	parsed_number := validate_field(&numeric_property, &unicode_field, true, none, &validator) or { panic(err) }
	parsed_integer := validate_field(&integer_property, &unicode_field, true, none, &validator) or { panic(err) }
	assert parsed_number.value.number == 12.0
	assert parsed_integer.value.integer == 12

	borrowed_literal_0 := 'choice'
	borrowed_literal_1 := 'number'
	borrowed_literal_2 := 'NaN'
	borrowed_literal_3 := 'integer'
	borrowed_literal_4 := '9223372036854775808'
	borrowed_literal_5 := '+5'
	borrowed_literal_6 := '6'
	borrowed_literal_7 := '1_0'
	fixture = Fixture{}
	schema := ElicitationSchema{
		required:   ['text', 'number', 'integer', 'choice', 'multi']
		properties: [
			Property{ name: 'text', schema: PropertySchema{ kind: .string } },
			Property{ name: 'number', schema: PropertySchema{ kind: .number } },
			Property{ name: 'integer', schema: PropertySchema{ kind: .integer } },
			Property{ name: 'choice', schema: PropertySchema{ kind: .string, enum_values: ['ok'] } },
			Property{
				name:   'multi'
				schema: PropertySchema{
					kind:       .array
					min_items:  u64(1)
					items_kind: .strings
					items:      [ElicitationOption{ value: 'ok' }]
				}
			},
		]
	}
	mut state := new_form(&schema, &EditorFactory(TestFactory{}), &PatternValidator(TestValidator{})) or { panic(err) }
	state.set_single_select(&borrowed_literal_0, 'invalid'.to_owned())
	number := state.editor(&borrowed_literal_1) or { panic('number') }
	number.set_text(&borrowed_literal_2)
	integer := state.editor(&borrowed_literal_3) or { panic('integer') }
	integer.set_text(&borrowed_literal_4)
	snapshot := state.snapshot()
	result := snapshot.validate(&schema, &PatternValidator(TestValidator{}))
	assert result.errors.len == 5
	assert result.content.len == 0
	assert result.errors['number'] == 'number must be a finite number'
	assert result.errors['integer'] == 'integer must be an integer'
	title := 'N'
	property := PropertySchema{ kind: .integer, integer_minimum: i64(-2), integer_maximum: i64(5) }
	assert validate_integer_value(&title, &property, &borrowed_literal_5) or { panic(err) } == 5
	if _ := validate_integer_value(&title, &property, &borrowed_literal_6) {
		assert false
	} else {
		assert err.msg() == 'N must be at most 5'
	}
	if _ := validate_integer_value(&title, &property, &borrowed_literal_7) {
		assert false
	} else {
		assert err.msg() == 'N must be an integer'
	}
}

fn test_pattern_limits_and_error_categories() {
	borrowed_literal_0 := 'é中'
	borrowed_literal_1 := 'bad'
	borrowed_literal_2 := 'x'
	fixture = Fixture{}
	title := 'Name'
	mut property := PropertySchema{ kind: .string, min_length: u64(2), max_length: u64(3) }
	validator := PatternValidator(TestValidator{})
	validate_string_value(&title, &property, none, &borrowed_literal_0, &validator) or { panic(err) }
	assert fixture.pattern_calls == 0
	property = PropertySchema{ kind: .string, format: .email }
	fixture.pattern_outcome = .invalid
	if _ := validate_string_value(&title, &property, none, &borrowed_literal_1, &validator) {
		assert false
	} else {
		assert err.msg() == 'Name must be an email address'
	}
	assert fixture.last_format == 'email'
	assert fixture.last_options.backtrack_limit == 10000
	assert fixture.last_options.compiled_size_limit == 1024 * 1024
	assert fixture.last_options.dfa_size_limit == 1024 * 1024
	fixture.pattern_outcome = .backtrack_limit
	if _ := validate_string_value(&title, &property, '.*', &borrowed_literal_1, &validator) {
		assert false
	} else {
		assert err.msg() == 'Name has a validation pattern that is too complex'
	}
	fixture.pattern_outcome = .build_error
	if _ := validate_string_value(&title, &property, '(', &borrowed_literal_1, &validator) {
		assert false
	} else {
		assert err.msg() == 'Name has an invalid validation pattern'
	}
	too_long := 'a'.repeat(16385)
	before := fixture.pattern_calls
	if _ := validate_string_value(&title, &property, too_long, &borrowed_literal_2, &validator) {
		assert false
	} else {
		assert err.msg() == 'Name has an invalid validation pattern'
	}
	assert fixture.pattern_calls == before
	long_input := 'x'.repeat(1024 * 1024 + 1)
	if _ := validate_string_value(&title, &property, '.', &long_input, &validator) {
		assert false
	} else {
		assert err.msg() == 'Name is too long to validate safely'
	}
}

fn test_url_visibility_segments_and_callback_order() {
	fixture = Fixture{}
	text := 'https://example.com/a/long/path?query=a&query=b#fragment-' + '界'.repeat(70)
	segments := display_url_segments(&text)
	assert segments.clone().join('') == text
	for segment in segments {
		assert segment.runes().len <= 64
	}
	services := UrlServices(TestUrls{})
	presentation := url_host_presentation(&text, &services) or { panic('presentation') }
	assert presentation.suspicious_decoded_host or { '' } == 'exаmple.test'
	request := Elicitation{ id: 'entry', mode: .url, status: .pending, url: 'https://example.com' }
	assert should_render_elicitation(&request)
	card := new_card(9, &request, 'Agent', none, make_handlers_fixture())
	root := card.render(&services)
	assert root.tab_group
	assert root.focus_actions == [.next, .previous]
	buttons := &root.children[root.children.len - 1]
	assert buttons.children.len == 3
	mut window := Window{}
	mut app := App{}
	buttons.children[0].bindings[0].invoke(mut window, mut app) or { panic(err) }
	assert fixture.events == ['open_url:entry::https://example.com:false', 'submit:entry:::false']
	accepted := Elicitation{ id: 'accepted', mode: .url, status: .accepted, url: 'https://example.com' }
	accepted_card := new_card(10, &accepted, 'Agent', none, make_handlers_fixture())
	accepted_root := accepted_card.render(&services)
	accepted_buttons := &accepted_root.children[accepted_root.children.len - 1]
	assert accepted_buttons.children.len == 2
	assert accepted_buttons.children[0].text == 'Open Again'
	accepted_buttons.children[0].bindings[0].invoke(mut window, mut app) or { panic(err) }
	assert fixture.events.len == 3
	accepted_buttons.children[1].bindings[0].invoke(mut window, mut app) or { panic(err) }
	assert fixture.events[3].starts_with('dismiss_url:accepted:')
}

fn retained_unrendered_card() ElicitationCard {
	schema := preview_form_schema()
	state := new_form(&schema, &EditorFactory(TestFactory{}), &PatternValidator(TestValidator{})) or { panic(err) }
	request := Elicitation{ id: 'retained'.to_owned(), mode: .form, status: .pending, schema: schema }
	card := new_card(1, &request, 'Agent'.to_owned(), &state, make_handlers_fixture())
	return card
}

fn use_retained_render() {
	card := retained_unrendered_card()
	root := card.render(&UrlServices(TestUrls{}))
	assert fixture.closes.len == 0
	assert root.children.len == 3
	mut window := Window{}
	mut app := App{}
	root.children[2].children[0].bindings[0].invoke(mut window, mut app) or { panic(err) }
	assert fixture.events == ['submit:retained:::false']
}

fn test_native_editors_and_handlers_outlive_borrowed_card_then_release() {
	fixture = Fixture{}
	use_retained_render()
	assert fixture.closes == [u64(0)]
	assert fixture.editor_drops == 1
	assert fixture.handler_drops == 8
}

fn test_component_preview_catalogue() {
	fixture = Fixture{}
	root := component_preview(&EditorFactory(TestFactory{}), &PatternValidator(TestValidator{}), &UrlServices(TestUrls{})) or { panic(err) }
	assert root.children.len == 3
	assert root.children[0].children.len == 2
	assert root.children[1].children.len == 1
	assert root.children[2].children.len == 2
}
