// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.editor.editorrewrap as rw
import modules.language.languagetextdiff
import regex

// Rewrap is Zed's editor::Rewrap (Cmd+K Q): it refills the paragraph at
// each caret, or the selected lines, to the preferred line length of 80
// columns, keeping each line's indentation and comment prefix. The
// translated editorrewrap module does the work; this host gives it the
// buffer, Zed's language settings and comment configuration, a comment scope
// from the syntax highlights, and the word diff that keeps carets on their
// words.

// rewrap_scope is the comment and rewrap-prefix configuration of a
// language's config.toml in Zed 1.31.0.
fn rewrap_scope(language SourceLanguage) rw.LanguageScope {
	return match language {
		.rust {
			rw.LanguageScope{ line_comment_prefixes: ['// ', '/// ', '//! '], block_comment: star_block(), documentation_comment: c_docs() }
		}
		.c, .golang, .vlang {
			rw.LanguageScope{ line_comment_prefixes: ['// '], block_comment: c_block(), documentation_comment: c_docs() }
		}
		.cpp {
			rw.LanguageScope{ line_comment_prefixes: ['// ', '/// ', '//! '], block_comment: c_block(), documentation_comment: c_docs() }
		}
		.javascript, .typescript, .tsx {
			rw.LanguageScope{ line_comment_prefixes: ['// '], block_comment: star_block(), documentation_comment: js_docs() }
		}
		.jsonc { rw.LanguageScope{ line_comment_prefixes: ['// '], block_comment: c_block() } }
		.json, .gomod { rw.LanguageScope{ line_comment_prefixes: ['// '] } }
		.css { rw.LanguageScope{ block_comment: star_block() } }
		.python {
			rw.LanguageScope{ line_comment_prefixes: ['# '], block_comment: rw.BlockCommentConfig{ start: '"""', prefix: '', end: '"""', tab_size: 1 } }
		}
		.shell, .env, .yaml { rw.LanguageScope{ line_comment_prefixes: ['# '] } }
		.markdown {
			rw.LanguageScope{ block_comment: rw.BlockCommentConfig{ start: '<!--', prefix: '', end: '-->', tab_size: 1 }, rewrap_prefixes: ['[-*+]\\s+', '\\d+\\.\\s+', '>\\s*', '[-*+]\\s+\\[[\\sx]\\]\\s+'] }
		}
		.plain, .diff { rw.LanguageScope{} }
	}
}

fn c_block() rw.BlockCommentConfig { return rw.BlockCommentConfig{ start: '/*', prefix: '', end: '*/', tab_size: 1 } }

fn c_docs() rw.BlockCommentConfig { return rw.BlockCommentConfig{ start: '/*', prefix: '* ', end: '*/', tab_size: 1 } }

fn star_block() rw.BlockCommentConfig { return rw.BlockCommentConfig{ start: '/*', prefix: '* ', end: '*/', tab_size: 1 } }

fn js_docs() rw.BlockCommentConfig { return rw.BlockCommentConfig{ start: '/**', prefix: '* ', end: '*/', tab_size: 1 } }

struct RewrapHost {
	text      string
	selected  []rw.Selection
	language  SourceLanguage
	tab_size  u32
	// The byte ranges that the highlights mark as comments.
	comments  []SelectionRange
	starts    []int
mut:
	edits     []rw.AnchoredEdit
	errors    []string
}

fn (h &RewrapHost) snapshot_text() string { return h.text.clone() }

fn (h &RewrapHost) selections() []rw.Selection { return h.selected.clone() }

// language_settings_at follows Zed's defaults: rewrapping in comments,
// anywhere in Markdown and Plain Text, at 80 columns.
fn (h &RewrapHost) language_settings_at(_ rw.Point) rw.LanguageSettings {
	return rw.LanguageSettings{
		tab_size: h.tab_size
		allow_rewrap: if h.language in [.markdown, .plain] { rw.RewrapBehavior.anywhere } else { .in_comments }
		preferred_line_length: 80
	}
}

// language_scope_at is the language's scope, with the `comment` override
// where the highlights mark a comment, as Zed's overrides.scm queries do.
fn (h &RewrapHost) language_scope_at(point rw.Point) ?rw.LanguageScope {
	scope := rewrap_scope(h.language)
	offset := h.offset(point)
	for range in h.comments {
		if range.start <= offset && offset < range.end {
			return rw.LanguageScope{
				override_name: 'comment'
				documentation_comment: scope.documentation_comment
				block_comment: scope.block_comment
				line_comment_prefixes: scope.line_comment_prefixes
				rewrap_prefixes: scope.rewrap_prefixes
			}
		}
	}
	return scope
}

fn (h &RewrapHost) offset(point rw.Point) int {
	row := int(point.row)
	if row >= h.starts.len { return h.text.len }
	return h.starts[row] + int(point.column)
}

// indent_size_for_line counts the leading spaces and tabs, of the first
// one's kind, as Zed's indent_size_for_text does.
fn (h &RewrapHost) indent_size_for_line(row u32) rw.IndentSize {
	mut size := rw.IndentSize{}
	if int(row) >= h.starts.len { return size }
	for at := h.starts[int(row)]; at < h.text.len; at++ {
		kind := match h.text[at] {
			` ` { rw.IndentKind.space }
			`\t` { rw.IndentKind.tab }
			else { break }
		}
		if size.len == 0 { size.kind = kind }
		size.len++
	}
	return size
}

fn (h &RewrapHost) regex_find(pattern &string, text &string) ?rw.RegexMatch {
	mut re := regex.regex_opt(*pattern) or { return none }
	start, end := re.find(*text)
	if start < 0 { return none }
	return rw.RegexMatch{ start: start, end: end }
}

fn (h &RewrapHost) text_diff(old_text &string, new_text &string, options rw.DiffOptions) []rw.RelativeEdit {
	max_int := u64(0x7fffffff)
	edits := languagetextdiff.text_diff_with_options(old_text, new_text, languagetextdiff.DiffOptions{
		max_word_diff_len: int(if options.max_word_diff_len > max_int { max_int } else { options.max_word_diff_len })
		max_word_diff_line_count: int(if options.max_word_diff_line_count > max_int { max_int } else { options.max_word_diff_line_count })
	})
	mut out := []rw.RelativeEdit{cap: edits.len}
	for edit in edits {
		out << rw.RelativeEdit{ start: edit.range.start, end: edit.range.end, text: (*edit.replacement.get()).clone() }
	}
	return out
}

fn (h &RewrapHost) anchor_after(offset int) rw.Anchor { return rw.Anchor{ offset: offset } }

fn (mut h RewrapHost) apply_edits(edits []rw.AnchoredEdit) { h.edits = edits.clone() }

fn (mut h RewrapHost) log_error(message string) { h.errors << message.clone() }

// rewrap rewraps the paragraphs at the selections as one undo step. It
// reports whether it changed the text.
pub fn (mut d Document) rewrap(mut highlights SyntaxHighlights) !bool {
	if d.read_only { return error('The document is read-only.') }
	highlights.prepare(d, d.line_count())
	mut comments := []SelectionRange{}
	for row in 0 .. d.line_count() {
		start := d.line_start(row)
		for span in highlights.line(row) {
			if span.kind in [.comment, .comment_doc] {
				comments << SelectionRange{ start: start + span.start, end: start + span.end }
			}
		}
	}
	mut selected := []rw.Selection{}
	for selection in d.selections() {
		range := selection.range()
		selected << rw.Selection{
			start: d.rewrap_point(range.start)
			end: d.rewrap_point(range.end)
			reversed: selection.cursor < selection.anchor
		}
	}
	mut host := RewrapHost{
		text: d.text()
		selected: selected
		language: highlights.language
		tab_size: u32(d.indent_width())
		comments: comments
		starts: d.line_starts.clone()
	}
	editor := rw.Editor{}
	editor.rewrap(rw.RewrapOptions{}, mut host)
	if host.edits.len == 0 { return false }
	mut edits := host.edits.clone()
	edits.sort(a.start.offset < b.start.offset)
	mut ranges := []SelectionRange{cap: edits.len}
	mut texts := []string{cap: edits.len}
	for edit in edits {
		ranges << SelectionRange{ start: edit.start.offset, end: edit.end.offset }
		texts << edit.text.clone()
	}
	d.replace_ranges(&ranges, &texts)!
	return true
}

fn (d &Document) rewrap_point(offset int) rw.Point {
	row := d.position(offset).row
	return rw.Point{ row: u32(row), column: u32(offset - d.line_start(row)) }
}
