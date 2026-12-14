// Zed crates/language_core/src/queries.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1122.
module languagequeryfiles

import json

pub enum QueryFile { highlights brackets outline indents injections overrides redactions runnables debugger text_objects }
pub fn (file QueryFile) file_name() string {
	return match file {
		.highlights { 'highlights.scm' }
		.brackets { 'brackets.scm' }
		.outline { 'outline.scm' }
		.indents { 'indents.scm' }
		.injections { 'injections.scm' }
		.overrides { 'overrides.scm' }
		.redactions { 'redactions.scm' }
		.runnables { 'runnables.scm' }
		.debugger { 'debugger.scm' }
		.text_objects { 'textobjects.scm' }
	}
}
pub fn parse_query_file(name &string) ?QueryFile {
	for file in all_query_files() {
		if file.file_name() == *name { return file }
	}
	return none
}
pub fn all_query_files() []QueryFile {
	return [QueryFile.highlights, .brackets, .outline, .indents, .injections, .overrides, .redactions, .runnables, .debugger, .text_objects]
}
pub struct QueryFiles implements Copy {
pub:
	bits u16
}
pub fn from_query_file(file QueryFile) QueryFiles { return QueryFiles{bits: u16(1) << int(file)} }
pub fn from_files(files &[]QueryFile) QueryFiles {
	mut bits := u16(0)
	for file in *files { bits |= from_query_file(file).bits }
	return QueryFiles{bits: bits}
}
pub fn (files QueryFiles) query_files() []QueryFile {
	mut result := []QueryFile{}
	for file in all_query_files() {
		if files.bits & from_query_file(file).bits != 0 { result << file }
	}
	return result
}
pub fn (files QueryFiles) serialize() string { return files.bits.str() }
pub fn deserialize(data &string) !QueryFiles {
	return QueryFiles{bits: json.decode(u16, data.clone())!}
}
pub struct QueryFileContents {
pub:
	query_file QueryFile
	contents string
}
pub fn new_query_file_contents(query_file QueryFile, contents string) QueryFileContents {
	return QueryFileContents{query_file: query_file, contents: contents}
}
// Tree-sitter language queries for a given language.
pub struct LanguageQueries {
pub mut:
	highlights ?string
	brackets ?string
	indents ?string
	outline ?string
	injections ?string
	overrides ?string
	redactions ?string
	runnables ?string
	text_objects ?string
	debugger ?string
}
// Cow<'static, str> is represented by owned strings; the array and its
// contents transfer to the new query set. Later files replace earlier ones.
pub fn language_queries_from_files(files []QueryFileContents) LanguageQueries {
	mut queries := LanguageQueries{}
	for i in 0 .. files.len {
		contents := files[i].contents.clone()
		match files[i].query_file {
			.highlights { queries.highlights = contents }
			.brackets { queries.brackets = contents }
			.indents { queries.indents = contents }
			.outline { queries.outline = contents }
			.injections { queries.injections = contents }
			.overrides { queries.overrides = contents }
			.redactions { queries.redactions = contents }
			.runnables { queries.runnables = contents }
			.text_objects { queries.text_objects = contents }
			.debugger { queries.debugger = contents }
		}
	}
	return queries
}
