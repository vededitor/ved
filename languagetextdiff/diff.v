module languagetextdiff

import sync.arc
import encoding.utf8

pub struct Range { pub: start int end int }
pub fn (r Range) len() int { return r.end-r.start }
pub fn (r Range) is_empty() bool { return r.start==r.end }
fn int_min(a int,b int) int { return if a<b { a } else { b } }
fn int_max(a int,b int) int { return if a>b { a } else { b } }
pub struct LanguageScope { pub: word_characters string }
pub enum CharKind { word whitespace punctuation }
pub fn classify(ch rune, scope &LanguageScope) CharKind {
	if ch==`_` || rust_is_alphanumeric(ch) || scope.word_characters.runes().contains(ch) { return .word }
	if utf8.is_space(ch) { return .whitespace }
	return .punctuation
}
pub struct DiffOptions {
pub:
	language_scope ?arc.Arc[LanguageScope]
	max_word_diff_len int = 512
	max_word_diff_line_count int = 8
	// Placeholder for imara_diff::Histogram. Default is a deterministic LCS;
	// native integrations replace this to reproduce Histogram tie selection.
	compute LineDiffAdapter = line_diff_adapter
}
pub fn default_options() DiffOptions { return DiffOptions{} }
pub struct Input { pub: before []string after []string }
pub struct Change { pub: old_bytes Range new_bytes Range old_rows Range new_rows Range }
pub struct Edit { pub: range Range replacement arc.Arc[string] }
pub struct WordRanges { pub: old []Range new []Range }
pub struct BorrowedEdit['a] {
pub:
	range Range
	source &'a string
	replacement_range Range
}
pub fn (edit &BorrowedEdit['a]) replacement['a]() &'a string {
	return &(*edit.source)[edit.replacement_range.start..edit.replacement_range.end]
}

// Compute the unified diff between two strings.
pub fn unified_diff(old_text &string,new_text &string) string { return unified_diff_with_offsets(old_text,new_text,0,0) }
// Adjust unified hunk headers for the supplied zero-based starting line numbers.
pub fn unified_diff_with_offsets(old_text &string,new_text &string,old_start_line u32,new_start_line u32) string {
	return unified_diff_with_context(old_text,new_text,old_start_line,new_start_line,3)
}
// Rust str::lines drops line terminators and a trailing empty line, retaining
// empty internal lines and stripping CR only when it is part of CRLF.
pub fn source_lines(text &string) []string {
	mut out := []string{}
	mut start := 0
	for i,ch in text.bytes() {
		if ch==`\n` {
			end := if i>start && (*text)[i-1]==`\r` { i-1 } else { i }
			out << text[start..end]
			start=i+1
		}
	}
	if start<text.len { out << text[start..] }
	return out
}
fn lines_with_terminators(text &string) []string {
	mut out := []string{}
	mut start := 0
	for i,ch in text.bytes() { if ch==`\n` { out << text[start..i+1]; start=i+1 } }
	if start<text.len { out << text[start..] }
	return out
}
// Return the old and new row ranges changed between two strings.
pub fn line_diff(old_text &string,new_text &string) []LineChange {
	input:=Input{lines_with_terminators(old_text),lines_with_terminators(new_text)}
	mut edits:=[]LineChange{}
	for change in diff_internal(&input,line_diff_adapter) { edits << LineChange{change.old_rows,change.new_rows} }
	return edits
}
// Return edits as old byte ranges and replacement strings. First diff lines,
// then refine replacement hunks containing small numbers of lines by words.
pub fn text_diff(old_text &string,new_text &string) []Edit { return text_diff_with_options(old_text,new_text,default_options()) }
// Return the changed word byte ranges separately for old and new text.
pub fn word_diff_ranges(old_text &string,new_text &string,options DiffOptions) WordRanges {
	input:=Input{tokenize(old_text,&options),tokenize(new_text,&options)}
	mut old:=[]Range{}
	mut new:=[]Range{}
	for change in diff_internal(&input,options.compute) {
		if !change.old_bytes.is_empty() {
			if old.len>0 && old[old.len-1].end>=change.old_bytes.start { old[old.len-1]=Range{old[old.len-1].start,change.old_bytes.end} }
			else { old << change.old_bytes }
		}
		if !change.new_bytes.is_empty() {
			if new.len>0 && new[new.len-1].end>=change.new_bytes.start { new[new.len-1]=Range{new[new.len-1].start,change.new_bytes.end} }
			else { new << change.new_bytes }
		}
	}
	return WordRanges{old,new}
}
// Compute character-level edits. Usually text_diff's word-level edits are
// preferable; these replacements borrow the caller's new text.
pub fn char_diff['a](old_text &'a string,new_text &'a string) []BorrowedEdit['a] {
	input:=Input{tokenize_chars(old_text),tokenize_chars(new_text)}
	mut edits:=[]BorrowedEdit['a]{}
	for change in diff_internal(&input,line_diff_adapter) {
		edits << BorrowedEdit['a]{change.old_bytes,new_text,change.new_bytes}
	}
	return edits
}
// Use a supplied language scope's word characters for word-level refinement.
pub fn text_diff_with_options(old_text &string,new_text &string,options DiffOptions) []Edit {
	empty:=arc.new(''.to_owned())
	input:=Input{lines_with_terminators(old_text),lines_with_terminators(new_text)}
	mut edits:=[]Edit{}
	for change in diff_internal(&input,options.compute) {
		if should_perform_word_diff_within_hunk(change.old_rows,change.old_bytes,change.new_rows,change.new_bytes,&options) {
			old_piece:=old_text[change.old_bytes.start..change.old_bytes.end]
			new_piece:=new_text[change.new_bytes.start..change.new_bytes.end]
			hunk:=Input{tokenize(&old_piece,&options),tokenize(&new_piece,&options)}
			for sub in diff_internal(&hunk,options.compute) {
				old_range:=Range{change.old_bytes.start+sub.old_bytes.start,change.old_bytes.start+sub.old_bytes.end}
				new_range:=Range{change.new_bytes.start+sub.new_bytes.start,change.new_bytes.start+sub.new_bytes.end}
				replacement:=if new_range.is_empty() { empty.clone() } else { arc.new(new_text[new_range.start..new_range.end]) }
				edits << Edit{old_range,replacement}
			}
		} else {
			replacement:=if change.new_bytes.is_empty() { empty.clone() } else { arc.new(new_text[change.new_bytes.start..change.new_bytes.end]) }
			edits << Edit{change.old_bytes,replacement}
		}
	}
	return edits
}
pub fn should_perform_word_diff_within_hunk(old_rows Range,old_bytes Range,new_rows Range,new_bytes Range,options &DiffOptions) bool {
	return !old_bytes.is_empty() && !new_bytes.is_empty() && old_bytes.len()<=options.max_word_diff_len && new_bytes.len()<=options.max_word_diff_len && old_rows.len()<=options.max_word_diff_line_count && new_rows.len()<=options.max_word_diff_line_count
}
pub fn diff_internal(input &Input,compute LineDiffAdapter) []Change {
	mut old_offset:=0
	mut new_offset:=0
	mut old_token_ix:=0
	mut new_token_ix:=0
	mut result:=[]Change{}
	for hunk in compute(&input.before,&input.after) {
		old_skipped:=input.before[old_token_ix..hunk.before.start]
		new_skipped:=input.after[new_token_ix..hunk.after.start]
		old_offset += token_len(&old_skipped)
		new_offset += token_len(&new_skipped)
		old_tokens:=input.before[hunk.before.start..hunk.before.end]
		new_tokens:=input.after[hunk.after.start..hunk.after.end]
		old_bytes:=Range{old_offset,old_offset+token_len(&old_tokens)}
		new_bytes:=Range{new_offset,new_offset+token_len(&new_tokens)}
		old_token_ix=hunk.before.end
		new_token_ix=hunk.after.end
		old_offset=old_bytes.end
		new_offset=new_bytes.end
		result << Change{old_bytes,new_bytes,hunk.before,hunk.after}
	}
	return result
}
pub fn tokenize_chars(text &string) []string {
	mut out:=[]string{}
	mut offset:=0
	for ch in text.runes() { end:=offset+ch.length_in_bytes(); out << text[offset..end]; offset=end }
	return out
}
pub fn tokenize(text &string,options &DiffOptions) []string {
	mut out:=[]string{}
	mut previous:=rune(0)
	mut previous_kind:=CharKind.word
	mut has_previous:=false
	mut start:=0
	mut offset:=0
	for ch in text.runes() {
		kind:=options.classify_char(ch)
		if has_previous && (kind!=previous_kind || (kind==.punctuation && ch!=previous)) { out << text[start..offset]; start=offset }
		previous=ch;previous_kind=kind;has_previous=true
		offset+=ch.length_in_bytes()
	}
	if start<text.len { out << text[start..] }
	return out
}
fn (options &DiffOptions) classify_char(ch rune) CharKind {
	if scope:=options.language_scope {return classify(ch,scope.get())}
	return classify(ch,&LanguageScope{})
}
pub fn token_len(tokens &[]string) int {
	mut sum:=0
	for token in *tokens { sum+=token.len }
	return sum
}

// diffy owns patch parsing and application. Its explicit adapter keeps parse
// errors distinct from application errors and receives a reversed owned patch.
pub struct Patch { pub: text string reversed bool }
pub interface PatchEngine {
	parse(text &string) !Patch
	reverse(patch Patch) Patch
	apply(base &string,patch &Patch) !string
}
pub fn apply_diff_patch(base_text &string,patch_text &string,engine &PatchEngine) !string {
	patch:=engine.parse(patch_text) or { return error('Failed to parse patch: '+err.msg()) }
	return engine.apply(base_text,&patch)
}
pub fn apply_reversed_diff_patch(base_text &string,patch_text &string,engine &PatchEngine) !string {
	patch:=engine.parse(patch_text) or { return error('Failed to parse patch: '+err.msg()) }
	reversed:=engine.reverse(patch)
	return engine.apply(base_text,&reversed)
}
