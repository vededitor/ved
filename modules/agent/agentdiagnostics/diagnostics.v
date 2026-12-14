// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent_ui/src/diagnostics.rs at 1ee5d079.
module agentdiagnostics

import modules.language.diagnosticset
import strings
import modules.foundation.utilcore
import modules.foundation.utilpaths

pub struct RowRange implements Copy {
pub:
	start u32
	end u32
}

pub fn codeblock_fence_for_path(path ?string, rows ?RowRange) string {
	mut fence := '```'
	if value := path {
		local := utilpaths.path(value.clone(), utilpaths.local_style())
		filename := utilpaths.file_name(&local)
		parts := utilpaths.stem_and_extension(&filename.text)
		if parts.has_extension { fence += parts.extension + ' ' }
		fence += value
	} else {
		fence += 'untitled' // MultiBuffer::DEFAULT_TITLE
	}
	if range := rows { fence += ':${range.start + 1}-${range.end + 1}' }
	return fence + '\n'
}

pub struct DiagnosticsOptions implements Owned {
pub:
	include_errors bool
	include_warnings bool
	path_matcher ?utilpaths.PathMatcher
}

pub struct Summary {
pub:
	worktree_id u64
	path string
	error_count int
	warning_count int
}

// The project resolves anchors to zero-based rows in the same snapshot.
pub struct BufferSnapshot implements Owned {
pub:
	text string
	fence_language string
	groups []diagnosticset.DiagnosticGroup[u32]
}

pub struct OpenResult {
pub:
	snapshot ?BufferSnapshot
	error_message string
}

pub interface Project {
	path_style(id u64) utilpaths.PathStyle
	find_project_path(id u64, source &string) bool
	diagnostic_summaries(id u64, include_ignored bool) []Summary
	worktree_root(id u64, worktree_id u64) ?string
mut:
	// A dropped project fails the task. Individual file errors are logged and skipped.
	open_buffer(id u64, summary &Summary) !OpenResult
	log_error(message &string)
}

struct File {
	summary Summary
	full_path string
}

pub struct DiagnosticsTask implements Owned {
	project_id u64
	style utilpaths.PathStyle
	options DiagnosticsOptions
	source ?string
	exact bool
	files []File
}

pub struct Report {
pub:
	text ?string
}

/// Collects project diagnostics into a formatted string.
///
/// Returns `None` if no matching diagnostics were found.
pub fn collect_diagnostics(project_id u64, options DiagnosticsOptions, project &Project) DiagnosticsTask {
	style := project.path_style(project_id)
	source, exact := filter_source(project_id, &options, project)
	mut files := []File{}
	for summary in project.diagnostic_summaries(project_id, false) {
		root := project.worktree_root(project_id, summary.worktree_id) or { continue }
		full := if root == '' { summary.path.clone() } else if summary.path == '' {
			root.clone()
		} else { root + '/' + summary.path }
		files << File{summary, full}
	}
	return DiagnosticsTask{project_id, style, options, source, exact, files}
}

fn filter_source(project_id u64, options &DiagnosticsOptions, project &Project) (?string, bool) {
	mut source := ?string(none)
	mut exact := false
	if matcher := options.path_matcher {
		sources := utilpaths.matcher_sources(&matcher)
		assert sources.values.len == 1
		source = sources.values[0].clone()
		exact = project.find_project_path(project_id, &sources.values[0])
	}
	return source, exact
}

fn matches(options &DiagnosticsOptions, path &string) bool {
	if matcher := options.path_matcher { return utilpaths.matcher_is_match(&matcher, path) }
	return true
}

pub fn (task DiagnosticsTask) run(mut project Project) !Report {
	mut text := strings.new_builder(256)
	mut label := 'Diagnostics'
	if source := task.source {
		text.writeln('diagnostics: ' + source)
		label += ' (' + source + ')'
	} else {
		text.writeln('diagnostics')
	}
	mut found := false
	mut errors := 0
	mut warnings := 0
	for file in task.files {
		if !matches(&task.options, &file.full_path) { continue }
		if !(task.options.include_errors && file.summary.error_count > 0)
			&& !(task.options.include_warnings && file.summary.warning_count > 0) { continue }
		if task.options.include_errors { errors += file.summary.error_count }
		if task.options.include_warnings { warnings += file.summary.warning_count }
		if !task.exact {
			text.writeln(if task.style == .windows { file.full_path.replace('/', '\\') } else { file.full_path.clone() })
		}
		opened := project.open_buffer(task.project_id, &file.summary)!
		if snapshot := opened.snapshot {
			if collect_buffer_diagnostics(mut text, &snapshot, &task.options) { found = true }
		} else {
			project.log_error(&opened.error_message)
		}
	}
	if !found { return Report{} }
	mut counts := []string{}
	if errors > 0 { counts << '${errors} errors' }
	if warnings > 0 { counts << '${warnings} warnings' }
	if counts.len > 0 { label += ': ' + counts.join(', ') }
	// Prepend the summary label to the output.
	return Report{text: label + '\n' + text.str()}
}

/// Collects diagnostics from a buffer snapshot into the text output.
///
/// Returns `true` if any diagnostics were written.
fn collect_buffer_diagnostics(mut text strings.Builder, snapshot &BufferSnapshot, options &DiagnosticsOptions) bool {
	lines := utilcore.line_ranges(&snapshot.text)
	mut found := false
	for group in snapshot.groups {
		entry := &group.entries[group.primary_ix]
		if collect_diagnostic(mut text, entry, snapshot, &lines, options) { found = true }
	}
	return found
}

/// Formats a single diagnostic entry as a code excerpt with the diagnostic message.
///
/// Returns `true` if the diagnostic was written (i.e. it matched severity filters).
fn collect_diagnostic(mut text strings.Builder, entry &diagnosticset.DiagnosticEntryRef[u32],
	snapshot &BufferSnapshot, lines &[]utilcore.ByteRange, options &DiagnosticsOptions) bool {
	diagnostic := entry.diagnostic.borrow()
	kind := match diagnostic.severity {
		.warning {
			if !options.include_warnings { return false }
			'warning'
		}
		.error {
			if !options.include_errors { return false }
			'error'
		}
		else { return false }
	}
	first := if entry.range.start > 2 { int(entry.range.start) - 2 } else { 0 }
	last := if i64(entry.range.end) + 3 < lines.len { int(entry.range.end) + 3 } else { lines.len }
	text.writeln('```' + snapshot.fence_language)
	for row in first .. last {
		line := (*lines)[row]
		text.writeln(snapshot.text[line.start..line.end])
		if row == int(entry.range.start) {
			prefix := ' ' + kind + ': '
			message := utilcore.truncate(diagnostic.message.as_str(), 2000)
			text.writeln('//' + prefix + message.replace('\n', '\n//' + ' '.repeat(prefix.len)))
		}
	}
	text.writeln('```')
	return true
}
