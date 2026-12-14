module docspreprocessor

import modules.settings.keymapfile
import os
import modules.foundation.utilpaths

#include "@VMODROOT/tooling/docspreprocessor/validator_checks.h"

fn C.docs_validator_reset()
fn C.docs_validator_release(u64)
fn C.docs_validator_count() int
fn C.docs_record_owned_name(voidptr)
fn C.docs_owned_name_released() int
fn C.docs_log_reset()
fn C.docs_log_record(int)
fn C.docs_log_count() int
fn C.docs_log_at(int) int

fn drop_owned_resources_scope() {
	resources := Resources{ manifest: ActionManifest{ actions: [ActionDef{ name: 'owned action'.to_owned() }] } }
	C.docs_record_owned_name(resources.manifest.actions[0].name.str)
}

fn test_resources_drop_releases_original_descendant_storage() {
	drop_owned_resources_scope()
	assert C.docs_owned_name_released() == 1
}

fn make_book(content string) Book {
	return Book{ items: [BookItem{ kind: .chapter, chapter: Chapter{ name: 'Guide', parent_names: ['Docs'], path: 'guide.md', source_path: 'guide.md', content: content } }] }
}

fn make_resources() Resources {
	mac := '[{"bindings":{"cmd-x":"editor::Save","cmd-late":["editor::Save",{}]}}]'
	linux := '[{"bindings":{"ctrl-x":"editor::Save"}},{"bindings":{"ctrl-last":"editor::Save"}}]'
	overlay := '[{"bindings":{"alt-s":"editor::Save"}}]'
	return Resources{
		manifest:        ActionManifest{ actions: [ActionDef{ name: 'editor::Save', human_name: 'Save', deprecated_aliases: ['editor::OldSave'], docs: '<Save & keep>' }] }
		macos:           keymapfile.parse(&mac) or { panic(err) }
		linux:           keymapfile.parse(&linux) or { panic(err) }
		windows:         keymapfile.parse(&linux) or { panic(err) }
		jetbrains_linux: keymapfile.parse(&overlay) or { panic(err) }
	}
}

fn test_frontmatter_metadata_breadcrumbs_and_last_action_table() {
	mut book := make_book(' \n---\ntitle: First\ntitle: Second\nbad line\ndescription: More: detail\n---\n{#ACTIONS_TABLE#}\n{#ACTIONS_TABLE#}')
	mut errors := []PreprocessorError{}
	handle_frontmatter(mut book, mut errors)
	assert errors.len == 1
	assert errors[0].str() == 'Invalid frontmatter line: [Some("guide.md")] Docs > Guide: bad line'
	assert book.items[0].chapter.content.contains('"title":"Second"')
	assert book.items[0].chapter.content.contains('"description":"More: detail"')
	resources := make_resources()
	template_big_table_of_actions(mut book, &resources)
	assert book.items[0].chapter.content.count('{#ACTIONS_TABLE#}') == 1
	assert book.items[0].chapter.content.contains('&lt;Save &amp; keep&gt;'), book.items[0].chapter.content
	assert book.items[0].chapter.content.contains('Deprecated Alias(es): <code>editor::OldSave</code>, ')
}

fn test_keymap_reverse_exact_and_overlay_fallback() {
	resources := make_resources()
	action := 'editor::Save'
	assert find_binding(&resources, .macos, &action)? == 'cmd-x'
	assert find_binding(&resources, .linux, &action)? == 'ctrl-last'
	assert find_binding_with_overlay(&resources, .macos, &action, .jetbrains)? == 'cmd-x'
	assert find_binding_with_overlay(&resources, .windows, &action, .jetbrains)? == 'alt-s'
	assert name_for_action('"editor::Save", {"x": 1}') == 'editor::Save'
	assert name_for_action('editor::Save') == 'editor::Save'
	assert format_binding('ctrl-\\') == 'ctrl-\\\\'
	missing := 'missing'
	assert find_binding(&resources, .linux, &missing) == none
}

fn test_action_and_binding_templates_unknown_alias_and_unavailable_manifest() {
	resources := make_resources()
	mut book := make_book('{#action editor::Save} {#kb:jetbrains editor::Save} {#action editor::OldSave} {#kb:no_such editor::Save} {#kbno-space}')
	mut errors := []PreprocessorError{}
	template_and_validate_keybindings(mut book, &resources, mut errors)
	template_and_validate_actions(mut book, &resources, mut errors)
	assert book.items[0].chapter.content.contains('<code class="hljs">Save</code>')
	assert book.items[0].chapter.content.contains('<kbd class="keybinding">cmd-x&#124;alt-s</kbd>')
	assert book.items[0].chapter.content.contains('{#kbno-space}')
	assert errors.len == 2
	assert errors[0].kind == .unknown_overlay
	assert errors[1].str() == 'Deprecated action used: editor::OldSave should be editor::Save'
	empty := Resources{}
	mut incomplete := make_book('{#action not::Known} {#kb not::Known}')
	mut no_errors := []PreprocessorError{}
	template_and_validate_actions(mut incomplete, &empty, mut no_errors)
	template_and_validate_keybindings(mut incomplete, &empty, mut no_errors)
	assert no_errors.len == 0
	assert incomplete.items[0].chapter.content == '<code class="hljs">not::Known</code> <div>No default binding</div>'
}

fn fixture_read(path &string) !string {
	if *path == 'missing' { return error('file absent') }
	if *path == 'bad' { return '[' }
	return '{"actions":[{"name":"z::Last","human_name":"Last","deprecated_aliases":[]},{"name":"a::First","human_name":"First","deprecated_aliases":["old::First"],"documentation":"A doc","schema":true}],"schema_definitions":{"Payload":{"type":"string"}}}'
}

fn discard_warning(_ &string) {}

fn fixture_asset(_ &string) !string { return '[{"bindings":{"x":"a::First"}}]' }

fn test_manifest_sort_schema_fields_missing_file_and_keymap_loader() {
	host := Host{ read_file: fixture_read, warning: discard_warning, asset: fixture_asset }
	path := 'actions.json'
	manifest := load_all_actions(&path, false, &host) or { panic(err) }
	assert manifest.actions[0].name == 'a::First'
	assert manifest.actions[0].docs? == 'A doc'
	assert manifest.schema_definitions.keys == ['Payload']
	missing := 'missing'
	assert (load_all_actions(&missing, false, &host) or { panic(err) }).actions.len == 0
	if _ := load_all_actions(&missing, true, &host) {
		assert false
	} else {
		assert err.msg().contains('actions.json not found')
	}
	bad := 'bad'
	if _ := load_all_actions(&bad, false, &host) {
		assert false
	} else {
		assert err.msg().contains('Failed to parse actions.json')
	}
	map_path := 'keymaps/default-macos.json'
	parsed_keymap := load_keymap(&map_path, &host) or { panic(err) }
	assert parsed_keymap.section_entries[0].binding_entries[0].keystrokes == 'x'
}

fn schema_fixture() !keymapfile.JsonValue { return keymapfile.json_bool(true) }

fn compile_fixture(_ &keymapfile.JsonValue) !Validator {
	return Validator{ id: 1, validate: validate_fixture, release: release_fixture }
}

fn release_fixture(id u64) { C.docs_validator_release(id) }

fn validate_fixture(_ u64, value &keymapfile.JsonValue) []string {
	if value.kind == .object_value && 'bad' in value.keys {
		return ['first problem', 'second problem']
	}
	return []string{}
}

fn typed_fixture(label &string, value &keymapfile.JsonValue) ! {
	if *label == 'icon-theme' && value.kind != .object_value {
		return error('icon theme object required')
	}
	if *label != 'icon-theme' && value.kind != .array_value {
		return error('task/rule array required')
	}
}

fn validation_host() Host {
	return Host{ settings_schema: schema_fixture, compile_schema: compile_fixture, validate_typed: typed_fixture, warning: discard_warning }
}

fn validate_blocks_in_scope() {
	host := validation_host()
	resources := Resources{}
	mut book := make_book('```json [settings]\n// heading\n"good": 1\n```\n```json [keymap]\nnot JSON without actions\n```\n```json [tasks]\n{"label":"run"}\n```\n```json [settings]\n"bad": true\n```\n```json [unknown]\n{}\n```')
	mut errors := []PreprocessorError{}
	template_and_validate_json_snippets(mut book, &resources, &host, mut errors) or { panic(err) }
	assert errors.len == 2
	assert errors[0].detail == 'first problem\nsecond problem'
	assert errors[1].detail == 'Unexpected JSON code block tag: unknown'
	assert book.items[0].chapter.content.count('[settings]') == 1
	assert !book.items[0].chapter.content.contains('[keymap]')
	assert !book.items[0].chapter.content.contains('[tasks]')
}

fn test_json_blocks_normalization_errors_and_validator_drop() {
	C.docs_validator_reset()
	validate_blocks_in_scope()
	assert C.docs_validator_count() == 1
}

fn test_json_block_malformed_tags_locations_and_comment_only_termination() {
	host := validation_host()
	validator := compile_fixture(&keymapfile.JsonValue{}) or { panic(err) }
	mut book := make_book('first\n```json [settings\n{}\n```\n```json [tasks]\n[]')
	mut errors := []PreprocessorError{}
	for_each_labeled_code_block_mut(mut book, &host, &validator, &validator, false, mut errors)
	assert errors.len == 2
	assert errors[0].line == 2
	assert errors[0].detail == 'Unclosed JSON block tag'
	assert errors[1].detail == 'Missing closing code block'
	label := 'settings'
	comment := '// no final newline'
	validate_snippet(&label, &comment, &host, &validator, &validator, false) or { panic(err) }
}

fn action_names_schema(names &[]string, _ &map[string]string, _ &map[string]string, _ &map[string]string) keymapfile.JsonValue {
	mut schema := keymapfile.json_object()
	mut values := []keymapfile.JsonValue{}
	for name in names { values << keymapfile.json_string(name.clone()) }
	schema.put('enum', keymapfile.json_array(values))
	return schema
}

fn test_keymap_schema_includes_definitions_aliases_and_docs() {
	resources := make_resources()
	host := Host{ keymap_host: keymapfile.Host{ action_name_schema: action_names_schema } }
	mut definitions := keymapfile.json_object()
	definitions.put('Payload', keymapfile.json_bool(true))
	schema := keymap_schema_for_actions(&resources.manifest.actions, &definitions, &host)
	text := schema.str()
	assert text.contains('Payload')
	assert text.contains('editor::OldSave')
	assert text.contains('editor::Save')
	assert text.contains('ActionWithArguments')
}

fn fixture_render(mut context RenderContext) ! {
	assert 'html' in context.outputs
	assert 'zed-html' !in context.outputs
	os.mkdir_all(context.destination.clone())!
	os.write_file(os.join_path(context.destination, 'guide.html'), '<html><head><title> Guide - Zed </title>#noindex#<meta content="#description#"></head><body><!-- ZED_META {"title":"Reference","description":"Example description"} -->#amplitude_key# #consent_io_instance# <a href="https://zed.dev/docs/guide.html">Guide</a></body></html>')!
	os.write_file(os.join_path(context.destination, 'toc.html'), 'unchanged #description#')!
}

fn test_postprocessing_metadata_channels_discovery_aliases_and_ignored_toc() {
	root := os.join_path(os.getenv('TMPDIR'), 'docspreprocessor_behavior')
	os.mkdir_all(root.clone()) or { panic(err) }
	defer { os.rmdir_all(root.clone()) or {} }
	destination := os.join_path(root, 'docs')
	mut context := RenderContext{
		book:        make_book('<!-- ZED_META {"description":"Guide text"} -->\n# Guide\nRead /docs/guide.html')
		destination: destination.clone()
		outputs:     {
			'zed-html': RenderOptions{ default_title: 'Zed', default_description: 'Default' }
		}
	}
	environment := Environment{ docs_channel: 'preview', amplitude_key: 'amp', consent_io_instance: 'consent' }
	host := Host{ render: fixture_render, warning: discard_warning }
	handle_postprocessing(mut context, &environment, &host) or { panic(err) }
	contents := os.read_file(os.join_path(destination, 'guide.html')) or { panic(err) }
	assert contents.contains('<title>Guide | Reference</title>')
	assert contents.contains('noindex, nofollow')
	assert contents.contains('Example description')
	assert contents.contains('amp consent')
	assert !contents.contains('ZED_META')
	assert contents.contains('/docs/preview/guide.html'), contents
	assert contents.contains('rel="alternate"')
	assert os.exists(os.join_path(destination, 'llms.txt'))
	assert os.exists(os.join_path(destination, 'sitemap.xml'))
	assert os.exists(os.join_path(destination, 'guide.md'))
	assert (os.read_file(os.join_path(destination, 'toc.html')) or { panic(err) }) == 'unchanged #description#'
}

fn uppercase_chapter(mut chapter Chapter) { chapter.content = chapter.content.to_upper() }

fn test_borrowed_paths_title_pattern_command_supports_and_chapter_walk() {
	path := '/docs/sub/guide.html'.to_owned()
	root := '/docs'.to_owned()
	assert *pretty_path(&path, &root) == 'sub/guide.html'
	other := '/documents'
	assert *pretty_path(&path, &other) == path
	page := '<title>\n  Guide - Zed \n</title>'
	assert extract_title_from_page(&page, &path)! == 'Guide'
	bad := '<title>Line\nBreak</title>'
	if _ := extract_title_from_page(&bad, &path) {
		assert false
	} else {
		assert err.msg().contains('Failed to find title')
	}
	args := ['supports', 'html']
	no := ['supports', 'not-supported']
	empty := ''
	host := Host{}
	environment := Environment{}
	assert (run(&args, &empty, &environment, &host) or { panic(err) }).exit_code == 0
	assert (run(&no, &empty, &environment, &host) or { panic(err) }).exit_code == 1
	mut book := make_book('text')
	for_each_chapter_mut(mut book, uppercase_chapter)
	assert book.items[0].chapter.content == 'TEXT'
}

fn assert_relative_path(path string, root string, expected string, style utilpaths.PathStyle) {
	view := pretty_path_for_style(&path, &root, style)
	assert *view == expected, '${path} relative to ${root}: ${*view}'
	assert *pretty_path_for_style(&path, &root, style) == expected
}

fn test_pretty_path_component_matching_and_platform_rules() {
	assert_relative_path('/docs/a.html', '', '/docs/a.html', .unix)
	assert_relative_path('/docs//a.html', '/docs/', 'a.html', .unix)
	assert_relative_path('/docs//./a.html', '//docs/.//', 'a.html', .unix)
	assert_relative_path('/docs/./a//./b/./', '/docs', 'a//./b', .unix)
	assert_relative_path('/docs/a.html', '/doc', '/docs/a.html', .unix)
	assert_relative_path('/docs2/a', '/docs', '/docs2/a', .unix)
	assert_relative_path('/docs/a', 'docs', '/docs/a', .unix)
	assert_relative_path('./docs/a', 'docs', './docs/a', .unix)
	assert_relative_path('./docs/a', './docs', 'a', .unix)
	assert_relative_path('/docs/../a', '/docs', '../a', .unix)
	assert_relative_path('/docs/a', '/docs/..', '/docs/a', .unix)
	assert_relative_path(r'/docs\a', '/docs', r'/docs\a', .unix)
	assert_relative_path(r'/docs\/a', r'/docs\', 'a', .unix)
	assert_relative_path('/docs//', '/docs/', '', .unix)
	assert_relative_path('/docs/a/./', '', '/docs/a', .unix)
	assert_relative_path('//docs///a', '', '//docs///a', .unix)
	assert_relative_path(r'C:\docs\\.\a.html', 'c:/docs/', 'a.html', .windows)
	assert_relative_path(r'C:\Docs\a', r'c:\docs', r'C:\Docs\a', .windows)
	assert_relative_path(r'C:\docs\a', 'C:', r'\docs\a', .windows)
	assert_relative_path(r'C:docs\a', 'c:docs', 'a', .windows)
	assert_relative_path(r'C:\docs\a', 'C:docs', r'C:\docs\a', .windows)
	assert_relative_path(r'\\server\share\docs\a', '//server/share/docs', 'a', .windows)
	assert_relative_path(r'\\SERVER\share\docs\a', r'\\server\share', r'\\SERVER\share\docs\a', .windows)
	assert_relative_path(r'\\?\C:\docs\.\a', r'\\?\c:\docs', r'.\a', .windows)
	assert_relative_path(r'\\?\C:\docs/a', r'\\?\c:\docs', r'\\?\C:\docs/a', .windows)
	path := '/docs/a.html'.to_owned()
	empty := ''.to_owned()
	assert *pretty_path(&path, &empty) == path
}

fn fixture_log_setup(step LogSetup) {
	C.docs_log_record(if step == .initialize { 1 } else { 2 })
}

fn fixture_logged_context(input &string) !RenderContext {
	assert *input == 'render request'
	C.docs_log_record(3)
	return RenderContext{
		book:        make_book('# Guide')
		destination: os.join_path(os.getenv('TMPDIR'), 'docspreprocessor_logging')
		outputs:     {
			'zed-html': RenderOptions{ default_title: 'Zed', default_description: 'Fallback description' }
		}
	}
}

fn fixture_logging_render(mut context RenderContext) ! {
	C.docs_log_record(4)
	assert 'html' in context.outputs
	os.mkdir_all(context.destination.clone())!
	os.write_file(os.join_path(context.destination, 'guide.html'), '<html><head><title>Guide - Zed</title><meta content="#description#"></head><body><!-- ZED_META {"custom":"unused"} --></body></html>')!
	os.write_file(os.join_path(context.destination, 'toc.html'), 'untouched')!
}

fn fixture_render_log(event &LogEvent) {
	assert event.scope == 'render'
	match event.level {
		.info {
			if event.message.starts_with('Ignoring ') {
				assert event.message == 'Ignoring ' + os.join_path(os.getenv('TMPDIR'), 'docspreprocessor_logging', 'toc.html')
				C.docs_log_record(5)
			} else {
				assert event.message == 'Processing 1 `.html` files'
				C.docs_log_record(6)
			}
		}
		.warning {
			if event.message.starts_with('Unrecognized ') {
				assert event.message == 'Unrecognized frontmatter key: custom in "guide.html"'
				C.docs_log_record(7)
			} else {
				assert event.message == 'No meta description found for "guide.html"'
				C.docs_log_record(8)
			}
		}
		.debug {
			assert event.message == 'No meta title found for "guide.html"'
			C.docs_log_record(9)
		}
		.trace {
			assert event.message == 'Updating "guide.html"'
			C.docs_log_record(10)
		}
	}
}

fn test_logging_setup_scope_events_levels_and_source_order() {
	root := os.join_path(os.getenv('TMPDIR'), 'docspreprocessor_logging')
	defer { os.rmdir_all(root.clone()) or {} }
	host := Host{ setup_logging: fixture_log_setup, log: fixture_render_log, parse_render_context: fixture_logged_context, render: fixture_logging_render }
	environment := Environment{}
	input := 'render request'
	supports := ['supports', 'html']
	C.docs_log_reset()
	assert (run(&supports, &input, &environment, &host) or { panic(err) }).exit_code == 0
	assert C.docs_log_count() == 2
	assert C.docs_log_at(0) == 1
	assert C.docs_log_at(1) == 2
	bad := ['supports']
	C.docs_log_reset()
	if _ := run(&bad, &input, &environment, &host) {
		assert false
	} else {
		assert err.msg() == 'Required argument'
	}
	assert C.docs_log_count() == 2
	assert C.docs_log_at(0) == 1
	assert C.docs_log_at(1) == 2
	C.docs_log_reset()
	postprocess := ['postprocess']
	assert (run(&postprocess, &input, &environment, &host) or { panic(err) }).exit_code == 0
	assert C.docs_log_count() == 10
	for i in 0 .. 10 {
		assert C.docs_log_at(i) == i + 1
	}
	contents := os.read_file(os.join_path(root, 'guide.html')) or { panic(err) }
	assert contents.contains('<title>Guide | Zed</title>')
	assert contents.contains('content="Fallback description"')
	assert (os.read_file(os.join_path(root, 'toc.html')) or { panic(err) }) == 'untouched'
}
