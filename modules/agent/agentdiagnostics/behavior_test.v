// SPDX-License-Identifier: GPL-3.0-or-later
module agentdiagnostics

import modules.language.diagnosticset
import modules.language.languagediagnostic
import strings
import modules.foundation.utilpaths

fn test_fences() {
	assert codeblock_fence_for_path(none, none) == '```untitled\n'
	assert codeblock_fence_for_path('a.b/main.test.rs', RowRange{0, 7}) == '```rs a.b/main.test.rs:1-8\n'
	assert codeblock_fence_for_path('.env', none) == '```.env\n'
	assert codeblock_fence_for_path('file.', none) == '``` file.\n'
	assert codeblock_fence_for_path(none, RowRange{1, 1}) == '```untitled:2-2\n'
}

fn make_entry(severity languagediagnostic.DiagnosticSeverity, start u32, end u32, message string) diagnosticset.DiagnosticEntryRef[u32] {
	return diagnosticset.DiagnosticEntryRef[u32]{
		range: languagediagnostic.Range[u32]{start, end}
		diagnostic: diagnosticset.shared_diagnostic(languagediagnostic.Diagnostic{
			severity: severity
			message: languagediagnostic.plain(message)
		})
	}
}

fn test_excerpt_boundaries_and_multiline_unicode() {
	snapshot := BufferSnapshot{
		text: 'skip\r\nfirst\r\nsecond\r\nthird\r\nfourth\r\nfifth\r\nsixth\r\nskip'
		fence_language: 'v'
		groups: [diagnosticset.DiagnosticGroup[u32]{
			entries: [make_entry(.warning, 0, 0, 'related'), make_entry(.error, 3, 4, 'bad\nmore')]
			primary_ix: 1
		}]
	}
	mut text := strings.new_builder(0)
	options := DiagnosticsOptions{include_errors: true, include_warnings: true}
	assert collect_buffer_diagnostics(mut text, &snapshot, &options)
	assert text.str() == '```v\nfirst\nsecond\nthird\n// error: bad\n//        more\nfourth\nfifth\nsixth\n```\n'
	long := '🚀'.repeat(2000)
	warning := BufferSnapshot{
		text: 'x'
		groups: [diagnosticset.DiagnosticGroup[u32]{entries: [make_entry(.warning, 0, 0, long + 'extra')]}]
	}
	mut output := strings.new_builder(0)
	assert collect_buffer_diagnostics(mut output, &warning, &options)
	assert output.str() == '```\nx\n// warning: ' + long + '\n```\n'
}

struct Fixture {
mut:
	opened []string
	errors []string
	dropped bool
}

fn (_ &Fixture) path_style(_ u64) utilpaths.PathStyle { return .windows }
fn (_ &Fixture) find_project_path(_ u64, source &string) bool { return *source == 'root/a.v' }
fn (_ &Fixture) worktree_root(_ u64, tree u64) ?string {
	if tree != 1 { return none }
	return 'root'
}

fn (_ &Fixture) diagnostic_summaries(id u64, include_ignored bool) []Summary {
	assert id == 9 && !include_ignored
	return [Summary{2, 'gone', 9, 9}, Summary{1, 'empty', 0, 0},
		Summary{1, 'missing', 2, 0}, Summary{1, 'a.v', 1, 1}, Summary{1, 'other', 0, 1}]
}

fn (mut fixture Fixture) open_buffer(id u64, summary &Summary) !OpenResult {
	assert id == 9
	if fixture.dropped { return error('project dropped') }
	fixture.opened << summary.path.clone()
	if summary.path == 'missing' { return OpenResult{error_message: 'unavailable'} }
	if summary.path == 'other' {
		return OpenResult{snapshot: BufferSnapshot{groups: [
			diagnosticset.DiagnosticGroup[u32]{entries: [make_entry(.hint, 0, 0, 'hidden')]},
		]}}
	}
	return OpenResult{snapshot: BufferSnapshot{
		text: 'source\n'
		groups: [
			diagnosticset.DiagnosticGroup[u32]{entries: [make_entry(.error, 0, 0, 'err')]},
			diagnosticset.DiagnosticGroup[u32]{entries: [make_entry(.warning, 0, 0, 'warn')]},
		]
	}}
}

fn (mut fixture Fixture) log_error(message &string) { fixture.errors << message.clone() }

fn matcher(source string) utilpaths.PathMatcher {
	return utilpaths.PathMatcher{sources: [utilpaths.MatcherSource{pattern: source.clone(), relative: source}]}
}

fn test_project_summary_and_failed_open() {
	mut fixture := Fixture{}
	task := collect_diagnostics(9, DiagnosticsOptions{include_errors: true, include_warnings: true}, &fixture)
	assert fixture.opened.len == 0
	report := task.run(mut fixture)!
	assert fixture.opened == ['missing', 'a.v', 'other']
	assert fixture.errors == ['unavailable']
	assert report.text? == 'Diagnostics: 3 errors, 2 warnings\ndiagnostics\nroot\\missing\nroot\\a.v\n```\nsource\n// error: err\n```\n```\nsource\n// warning: warn\n```\nroot\\other\n'
}

fn test_exact_and_directory_filters() {
	mut fixture := Fixture{}
	exact := collect_diagnostics(9, DiagnosticsOptions{include_warnings: true, path_matcher: matcher('root/a.v')}, &fixture)
	assert exact.run(mut fixture)!.text? == 'Diagnostics (root/a.v): 1 warnings\ndiagnostics: root/a.v\n```\nsource\n// warning: warn\n```\n'
	assert fixture.opened == ['a.v']
	directory := collect_diagnostics(9, DiagnosticsOptions{include_errors: true, path_matcher: matcher('root')}, &fixture)
	assert directory.run(mut fixture)!.text? == 'Diagnostics (root): 3 errors\ndiagnostics: root\nroot\\missing\nroot\\a.v\n```\nsource\n// error: err\n```\n'
}

fn test_no_diagnostics_and_dropped_project() {
	mut fixture := Fixture{}
	disabled := collect_diagnostics(9, DiagnosticsOptions{}, &fixture)
	assert disabled.run(mut fixture)!.text == none
	assert fixture.opened.len == 0
	hints := collect_diagnostics(9, DiagnosticsOptions{include_warnings: true, path_matcher: matcher('other')}, &fixture)
	assert hints.run(mut fixture)!.text == none
	task := collect_diagnostics(9, DiagnosticsOptions{include_errors: true}, &fixture)
	fixture.dropped = true
	if _ := task.run(mut fixture) { assert false } else { assert err.msg() == 'project dropped' }
}
