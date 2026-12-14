module main

import tooling.aidiscovery
import modules.llm.providers.bedrockcapabilities
import modules.language.languages.clangdadapter
import modules.debugger.codelldbadapter
import modules.settings.editorconfigstore
import modules.editor.editorpersistence
import modules.gpui.gpuianimationexample
import modules.gpui.gpuitestingexample
import modules.agent.edit_prediction.keptrate
import modules.language.languagetextdiff
import modules.agent.edit_prediction.licensedetection
import modules.project.lspdocumentsymbols
import modules.agent.edit_prediction.sweepprompt
import sync.arc
import modules.tasks.taskcore
import modules.agent.terminaltoolheader
import modules.workspace.themepreview
import modules.ui.uidropdownmenu
import modules.vim.vimincrement
import modules.platform.graphics.wgpuatlas
import modules.telemetry.zlogfilter

fn check_text_algorithms() {
	number := '009'.to_owned()
	assert vimincrement.increment_decimal_string(&number, 1) == '010'
	assert number == '009'
	license_text := '  HELLO, World! '.to_owned()
	assert licensedetection.canonicalize_license_text(&license_text) == 'hello world'
	before := 'hello old'.to_owned()
	after := 'hello new'.to_owned()
	edits := languagetextdiff.text_diff(&before, &after)
	assert edits.len == 1 && *edits[0].replacement.get() == 'new'
	left := ['a'.to_owned(), 'b'.to_owned()]
	right := ['a'.to_owned(), 'c'.to_owned()]
	keep_left, keep_right := keptrate.lcs_keep_masks(&left, &right)
	assert keep_left == [true, false] && keep_right == [true, false]
}

fn check_prompts_and_symbols() {
	input := sweepprompt.SweepPromptInput{
		file_path: arc.new('a.v'.to_owned())
		original_window: 'old'.to_owned()
		current_window: 'new'.to_owned()
	}
	assert sweepprompt.build_prompt(&input).contains('<|file_sep|>updated/a.v')
	snapshot := lspdocumentsymbols.Snapshot{text: 'struct Foo'.to_owned()}
	name := 'Foo'.to_owned()
	label := lspdocumentsymbols.enriched_symbol_text(&name,
		lspdocumentsymbols.PointUtf16{},
		lspdocumentsymbols.PointUtf16{column: 7},
		lspdocumentsymbols.PointUtf16{column: 10}, &snapshot) or { panic('missing label') }
	assert label.text == 'struct Foo'
}

fn check_settings_and_logs() {
	entry := arc.new(editorconfigstore.ConfigEntry{content: 'indent_size=4'.to_owned()})
	view := editorconfigstore.ConfigRef{
		path: editorconfigstore.LocalSettingsPath{path: 'src'.to_owned()}
		entry: entry.clone()
	}
	assert view.entry.get().content == 'indent_size=4'
	assert entry.strong_count() == 2
	filter := zlogfilter.new_filter()
	settings := {'smoke': 'debug'}
	filter.refresh_from_settings(&settings)
	name := 'smoke.part'.to_owned()
	scope := zlogfilter.scope_alloc_from_scope_str(&name) or { panic('scope') }
	assert filter.is_scope_enabled(&scope, none, .debug)
	assert !filter.is_scope_enabled(&scope, none, .trace)
}

fn check_services() {
	text := 'https://zed.dev/docs/guide'.to_owned()
	site := '/docs/nightly/'
	assert aidiscovery.rewrite_docs_links(&text, &site) == 'https://zed.dev/docs/nightly/guide'
	assert text == 'https://zed.dev/docs/guide'
	wire := '{"amazon-bedrock":{"models":{"model":{"name":"Model","limit":{"context":100}}}}}'
	catalog := bedrockcapabilities.parse(&wire) or { panic(err) }
	id := 'model'
	assert catalog.describe(&id, &id).max_tokens == 100
	assert !catalog.is_empty()
	clangd := clangdadapter.CLspAdapter{platform: 'linux', arch: 'x86_64'}
	clangd.ensure_arch_compatibility() or { panic(err) }
	assert clangd.name() == 'clangd'
	diagnostic := clangdadapter.Diagnostic{inactive_region: true}
	assert clangd.retain_old_diagnostic(&diagnostic)
	assert !clangd.underline_diagnostic(&diagnostic)
	lldb := codelldbadapter.CodeLldbDebugAdapter{}
	scenario := lldb.config_from_zed_format(codelldbadapter.ZedDebugConfig{
		adapter: 'CodeLLDB'
		label: 'run'
		launch: codelldbadapter.LaunchConfig{program: '/bin/app'}
	}) or { panic(err) }
	assert scenario.label == 'run'
	assert lldb.name() == 'CodeLLDB'
	_ := lldb.dap_schema()
}

fn check_task_ownership() {
	context := taskcore.shared_context(taskcore.TaskContext{cwd: '/work'.to_owned()})
	other := context.clone()
	assert context.strong_count() == 2
	assert (other.deref().cwd or { '' }) == '/work'
	variable := taskcore.VariableName{kind: .file}
	assert variable.str() == 'ZED_FILE'
}

fn check_ui() {
	animation := gpuianimationexample.AnimationExample{}
	animation_tree := animation.render()
	assert animation_tree.children.len == 1
	assert gpuianimationexample.phase_style(1).width == 224
	mut counter_cx := gpuitestingexample.ModelContext{}
	counter := gpuitestingexample.new_counter(mut counter_cx)
	counter.increment()
	assert counter.count() == 1
	mut preview_cx := themepreview.PreviewContext{}
	mut preview := themepreview.new_preview(mut preview_cx)
	preview.select_page(.typography)
	theme := themepreview.Theme{name: 'Smoke'}
	assert preview.render(&theme).children[1].id == 'theme-preview-typography'
	menu := uidropdownmenu.new_menu([uidropdownmenu.MenuItem{label: 'First'}])
	popover := uidropdownmenu.new_dropdown('smoke', 'First', menu).render()
	popover.expand()
	assert popover.handle.is_deployed()
	header_theme := terminaltoolheader.Theme{}
	header := terminaltoolheader.new_header('smoke', 'group', '/tmp', false)
		.elapsed(terminaltoolheader.Duration{seconds: 83}).render(&header_theme)
	assert header.children[0].children[2].text == '(1m 23s)'
}

fn check_atlas() {
	bytes := [u8(0x10), 0x20, 0x30, 0x40]
	rgba := wgpuatlas.swizzle_upload_data(&bytes, .rgba8_unorm)
	assert rgba == [u8(0x30), 0x20, 0x10, 0x40]
	assert bytes[0] == 0x10
}

fn check_sqlite() ! {
	db := editorpersistence.open_memory()!
	for query in ['PRAGMA foreign_keys=ON', 'CREATE TABLE workspaces(workspace_id INTEGER PRIMARY KEY)'] {
		db.execute(&query)!
	}
	db.migrate()!
	query := 'INSERT INTO workspaces(workspace_id) VALUES (1)'
	db.execute(&query)!
	db.save_serialized_editor(1, 1, editorpersistence.SerializedEditor{
		contents: 'owned text'.to_owned()
		language: 'V'.to_owned()
	})!
	editor := (db.get_serialized_editor(1, 1)!).value or { panic('editor missing') }
	assert (editor.contents or { panic('text missing') }) == 'owned text'
}

fn main() {
	check_text_algorithms()
	check_prompts_and_symbols()
	check_settings_and_logs()
	check_services()
	check_task_ownership()
	check_ui()
	check_atlas()
	check_sqlite() or { panic(err) }
	println('All 20 batch 9 modules passed the combined ownership example.')
}
