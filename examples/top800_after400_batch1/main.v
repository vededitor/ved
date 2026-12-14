// SPDX-License-Identifier: GPL-3.0-or-later
// Public API smoke checks for the ten translations selected from top800.txt.
module main

import modules.agent.agenttemplates
import modules.language.languages.cppconfig
import tooling.gpuicrategraph
import modules.agent.patternextraction
import modules.gpui.platformscheduler
import modules.gpui.tabstop
import modules.terminal.terminalpathtarget
import modules.agent.terminalupdates
import modules.foundation.utilarchive
import modules.tasks.vscodetasks

// A typed sample asset/parser pair supplies the external grammar boundary.
fn grammar_asset(path &string) ?cppconfig.GrammarFile {
	assert *path == 'cpp/semantic_token_rules.json'
	return cppconfig.GrammarFile{data: '[{"token_type":"type"}]'.bytes()}
}

fn parse_rules(text &string) !cppconfig.SemanticTokenRules {
	assert *text == '[{"token_type":"type"}]'
	return cppconfig.SemanticTokenRules{rules: [cppconfig.SemanticTokenRule{
		token_type: 'type'.to_owned()
		style: ['type'.to_owned()]
	}]}
}

fn check_cpp_rules() {
	host := cppconfig.Host{get_file: grammar_asset, parse_json_with_comments: parse_rules}
	rules := cppconfig.semantic_token_rules(&host)
	assert rules.rules.len == 1 && rules.rules[0].style == ['type']
}

fn check_templates() {
	project := agenttemplates.ProjectContext{}
	prompt := agenttemplates.SystemPromptTemplate{
		project: &project
		available_tools: ['terminal'.to_owned()]
		date: '2026-01-01'.to_owned()
	}
	input := prompt.as_template()
	assert input.template_name == 'system_prompt.hbs'
	assert input.value.object['date'].text == '2026-01-01'
	helper := agenttemplates.Helper{parameters: [
		agenttemplates.Value{kind: .array, array: [agenttemplates.Value{kind: .text, text: 'terminal'}]},
		agenttemplates.Value{kind: .text, text: 'terminal'},
	]}
	mut output := agenttemplates.Output{}
	agenttemplates.contains(&helper, mut output) or { panic(err) }
	assert output.text == 'true'
}

fn check_crate_graph() {
	graph := gpuicrategraph.PackageGraph{
		packages: [
			gpuicrategraph.Package{name: 'gpui', workspace: true},
			gpuicrategraph.Package{name: 'util', workspace: true},
			gpuicrategraph.Package{name: 'dev_only', workspace: true},
		]
		links: [gpuicrategraph.Dependency{from: 0, to: 1}, gpuicrategraph.Dependency{from: 0, to: 2, dev_only: true}]
	}
	selected := gpuicrategraph.gpui_crates(&graph) or { panic(err) }
	assert selected.len() == 2
	names := selected.names(.forward)
	assert 'gpui' in names && 'util' in names && 'dev_only' !in names
}

fn check_patterns() {
	text := 'git-lfs (pull)'.to_owned()
	assert patternextraction.escape_for_pattern(&text) == r'git-lfs \(pull\)'
	assert text == 'git-lfs (pull)'
	path := r'C:\project\src'
	assert patternextraction.normalize_separators(&path) == 'C:/project/src'
}

fn check_scheduler() {
	scheduler := platformscheduler.new(
		platformscheduler.PlatformDispatcher{owner: platformscheduler.empty_handle()},
		platformscheduler.SchedulerServices{owner: platformscheduler.empty_handle()}, true)
	copy := scheduler.clone()
	executor := copy.foreground_executor()
	assert executor.session_id == 0
	assert scheduler.next_session_id() == 1
	assert scheduler.foreground_runnable_counter().load() == 0
}

fn check_tab_order() {
	mut stops := tabstop.new_map()
	later := tabstop.new_focus_handle(2, 20, true)
	earlier := tabstop.new_focus_handle(1, 10, true)
	stops.insert(&later)
	stops.insert(&earlier)
	first := stops.next(none) or { panic('missing first tab stop') }
	second := stops.next(first.id) or { panic('missing second tab stop') }
	assert first.id == 1 && second.id == 2
	assert earlier.id == 1 && later.id == 2
}

fn check_terminal_target() {
	result := terminalpathtarget.resolved_target(terminalpathtarget.OpenTarget{
		kind: .worktree
		display_path: '/work/main.v'.to_owned()
		native_path: '/work/main.v'.bytes()
		worktree_id: 7
	})
	target := result.target() or { panic(err) }
	assert target.worktree_id == 7 && target.native_path == '/work/main.v'.bytes()
	assert result.found()
	view := terminalpathtarget.new_terminal()
	assert !view.get().has_hover()
}

fn check_terminal_update() {
	encoded := '/wA='
	assert terminalupdates.decode_standard_base64(&encoded) or { panic(err) } == [u8(255), 0]
	mut log := terminalupdates.WarningLog{}
	outcome := terminalupdates.decode_terminal_notification(terminalupdates.UpdateSessionNotification{
		session_id: 'session-1'
		kind: .terminal_output_chunk
		chunk: terminalupdates.TerminalOutputChunk{terminal_id: 'terminal-1', data: encoded.clone()}
	}, mut log) or { panic(err) }
	notification := terminalupdates.into_notification(outcome) or { panic(err) }
	assert notification.update.data == [u8(255), 0]
	assert log.messages.len == 0
}

fn check_archive_paths() {
	ordinary := 'src/main.v'
	traversal := '../outside'
	assert utilarchive.archive_path_is_normal(&ordinary, .unix)
	assert !utilarchive.archive_path_is_normal(&traversal, .unix)
	windows_absolute := r'C:\outside'
	assert !utilarchive.archive_path_is_normal(&windows_absolute, .windows)
}

fn check_vscode_tasks() {
	input := '{"tasks":[{"type":"shell","command":"echo hello"}]}'
	converted := vscodetasks.decode_templates(&input) or { panic(err) }
	assert converted.templates.len == 1 && converted.errors.len == 0
	assert converted.templates[0].command == 'echo hello'
	assert input.len > 0
}

fn main() {
	check_cpp_rules()
	check_templates()
	check_crate_graph()
	check_patterns()
	check_scheduler()
	check_tab_order()
	check_terminal_target()
	check_terminal_update()
	check_archive_paths()
	check_vscode_tasks()
	println('top800 batch: all 10 module smoke checks passed')
}
